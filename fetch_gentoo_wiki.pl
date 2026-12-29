#!/usr/bin/env perl
use v5.36;
use utf8;
use open ':std', ':encoding(UTF-8)';

# --- Автоустановка зависимостей при первом запуске ---------------------------
# Всё, что нужно скрипту, ставится в ./local рядом с ним (cpanm --local-lib local),
# поэтому первый запуск сам скачивает недостающие модули, а последующие
# запускаются без сети. Уже установленные и достаточно новые модули не трогаются.
BEGIN {
    $| = 1;    # прогресс установки виден сразу

    my $dir = __FILE__;
    $dir =~ s{[^/\\]+$}{};    # каталог скрипта без имени файла
    $dir = '.' if $dir eq '';
    my $local = "$dir/local";

    unshift @INC, "$local/lib/perl5";

    my @requires = (
        ['HTTP::Tiny'],
        ['HTTP::CookieJar'],
        ['JSON::PP'],
        ['File::Path'],
        ['File::Spec'],
        ['Time::HiRes'],
        ['Encode'],
        ['Module::Metadata'],
        [ 'Text::MediaWiki::Parser' => '0.002' ],
    );

    # 0 = модуля нет, 1 = есть и версия подходит, 2 = есть, но старее нужной.
    # Версия читается из файла (Module::Metadata), а не через require: иначе
    # старая версия попала бы в %INC и осталась в памяти после установки новой.
    my $state = sub {
        my ( $module, $min ) = @_;
        require Module::Metadata;
        my $meta = Module::Metadata->new_from_module( $module, inc => \@INC )
          or return 0;
        return 1 unless defined $min;
        my $have = $meta->version or return 0;
        require version;
        return version->parse($have) >= version->parse($min) ? 1 : 2;
    };

    my @install = grep { $state->(@$_) != 1 } @requires;
    return unless @install;

    say 'Первый запуск: устанавливаю в '
      . "$local: "
      . join( ', ', map { $_->[0] } @install ) . ' ...';

    my $cpanm;
    for my $path ( split /:/, ( $ENV{PATH} // '' ) ) {
        my $candidate = ( $path eq '' ? '.' : $path ) . '/cpanm';
        if ( -f $candidate && -x _ ) { $cpanm = $candidate; last }
    }

    my $manual = 'cpanm --local-lib ' . $local . ' ' . join( ' ', map { $_->[0] } @install );
    die "Не найден cpanm. Установите App::cpanminus (cpan App::cpanminus) "
      . "или поставьте зависимости вручную:\n  $manual\n"
      unless $cpanm;

    my $rc = system( $cpanm, '--local-lib', $local, '--notest', map { $_->[0] } @install );
    die "Не удалось установить зависимости (cpanm вернул код " . ( $rc >> 8 ) . ").\n"
      . "Попробуйте вручную:\n  $manual\n"
      if $rc != 0;

    my @broken = grep { $state->(@$_) != 1 } @requires;
    die 'После установки не найдены: '
      . join( ', ', map { $_->[0] } @broken )
      . "\nПроверьте $local/lib/perl5\n"
      if @broken;

    say 'Зависимости установлены.';
}

use HTTP::Tiny;
use HTTP::CookieJar;
use JSON::PP qw(decode_json);
use File::Path qw(make_path);
use File::Spec;
use Getopt::Long qw(GetOptions);
use Time::HiRes qw(sleep);
use Encode qw(encode_utf8);

# Зависимости ставит BEGIN-блок выше (cpanm --local-lib local).
use Text::MediaWiki::Parser qw(parse);

die "Text::MediaWiki::Parser 0.002 or newer is required (found "
  . "$Text::MediaWiki::Parser::VERSION)\n"
  if $Text::MediaWiki::Parser::VERSION < 0.002;

my $HOST       = 'wiki.gentoo.org';
my $WIKI_BASE  = "https://$HOST";
my $API_URL    = "$WIKI_BASE/api.php";
my $OUTPUT_DIR = 'gentoo_wiki_pl_md';

my %opt = (update => 0);
GetOptions(
    'update'  => \$opt{update},
    'help|h'  => \$opt{help},
) or die "Bad option. Use --help.\n";
if ($opt{help}) {
    print <<"USAGE";
fetch_gentoo_wiki.pl - download wiki.gentoo.org pages to $OUTPUT_DIR/

Usage: $0 [options]

  --update   check remote timestamps and refresh changed pages
            (default: download only missing pages)
  -h, --help print this help and exit
USAGE
    exit 0;
}

# Отсекаем переводы (/ru, /de, /zh-cn, /pt-br)
my $LANG_SUFFIX_RE = qr{/[a-z]{2}(?:-[a-z]{2,4})?$}i;

# Настоящие подстраницы переводов пишутся строчными (/ru, /pt-br). Совпадение
# только за счёт регистра — вероятное ложное срабатывание (Wi-Fi, IO-AIO).
my $LANG_LOWERCASE_RE = qr{/[a-z]{2}(?:-[a-z]{2,4})?$};

# Инициализация HTTP-клиента с поддержкой кук
my $jar = HTTP::CookieJar->new;
my %default_headers = (
    'User-Agent'      => 'Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0',
    'Accept'          => 'application/json, text/plain, */*',
    'Accept-Language' => 'en-US,en;q=0.5',
);

# Если передана кука из браузера через переменную окружения GENTOO_COOKIE
if ( defined $ENV{GENTOO_COOKIE} && length $ENV{GENTOO_COOKIE} ) {
    $default_headers{'Cookie'} = $ENV{GENTOO_COOKIE};
}

my $http = HTTP::Tiny->new(
    agent           => $default_headers{'User-Agent'},
    cookie_jar      => $jar,
    default_headers => \%default_headers,
    timeout         => 30,
    verify_SSL      => 1,
);

sub url_encode ($str) {
    my $bytes = encode_utf8($str);
    $bytes =~ s/([^A-Za-z0-9\-_.~])/sprintf("%%%02X", ord($1))/ge;
    return $bytes;
}

sub build_query_url ($base, $params) {
    my @pairs;
    for my $k ( sort keys %$params ) {
        push @pairs, url_encode($k) . '=' . url_encode( $params->{$k} );
    }
    return $base . '?' . join( '&', @pairs );
}

sub read_local_updated ($path) {
    open my $fh, '<:encoding(UTF-8)', $path or return '';
    my ( $head, $n ) = ( '', 0 );
    while ( defined( my $line = <$fh> ) ) {
        $head .= $line;
        $n++;
        last if $n > 1 && $line =~ /^---\s*$/;
        last if $n >= 10;
    }
    close $fh;
    return $1 if $head =~ /^updated:\s*"([^"]*)"/m;
    return '';
}

sub sanitize_filename ($title) {
    my $clean = $title;
    $clean =~ s/:/_/g;
    $clean =~ s{/}{__}g;
    $clean =~ s{[\\*?:"<>|]}{}g;
    return "$clean.md";
}

sub api_get_json ($params) {
    my $url = build_query_url( $API_URL, $params );

    for my $attempt ( 1 .. 4 ) {
        my $res = $http->get($url);

        if ( $res->{status} == 429 ) {
            my $wait = 15 * $attempt;
            say "Лимит запросов (429). Пауза $wait сек...";
            sleep($wait);
            next;
        }

        if ( $res->{status} == 403 ) {
            my $snippet = substr( $res->{content} // '', 0, 140 );
            $snippet =~ s/\s+/ /g;
            die "Доступ запрещён (403 Access denied). Ответ сервера: $snippet\n"
              . "Подсказка: скопируйте Cookie из браузера (F12 -> Network) и запустите так:\n"
              . "GENTOO_COOKIE='имя=значение' perl fetch_gentoo_wiki.pl\n";
        }

        if ( !$res->{success} ) {
            say "Ошибка HTTP $res->{status} ($res->{reason}), попытка $attempt/4...";
            sleep( 5 * $attempt );
            next;
        }

        my $data = eval { decode_json( $res->{content} ) };
        if ($@) {
            say "Ошибка парсинга JSON (попытка $attempt/4): $@";
            sleep(5);
            next;
        }

        return $data;
    }

    return {};
}

sub detect_target_namespaces () {
    my $data = api_get_json(
        {
            action => 'query',
            meta   => 'siteinfo',
            siprop => 'namespaces',
            format => 'json',
        }
    );

    my $ns_map = $data->{query}{namespaces} // {};
    my %ids    = ( 0 => 1 );    # 0 = Main

    for my $id_str ( keys %$ns_map ) {
        my $name = lc( $ns_map->{$id_str}{'*'} // '' );
        if ( $name eq 'handbook' || $name eq 'project' ) {
            $ids{ int($id_str) } = 1;
        }
    }

    return sort { $a <=> $b } keys %ids;
}

# --- очистка викитекста через Text::MediaWiki::Parser -----------------------

# Превращает викитекст в Markdown по тем же правилам, что в Python-версии.
# Шаблоны и вики-ссылки раскрываются по дереву разбора, поэтому вложенность,
# nowiki, <gallery> и остальные исключения обрабатывает сам парсер.
sub clean_gentoo_wikitext ($raw_text) {
    my $wikicode = parse($raw_text);

    # Идём от внутренних шаблонов к внешним, как reversed(filter_templates()).
    for my $template ( reverse $wikicode->filter_templates ) {
        my $name = lc( _trim( $template->name->to_str ) );

        my @params = map { _trim( $_->value->to_str ) }
          grep { !$_->showkey } @{ $template->params };
        my $first_param = $params[0] // '';

        if ( $name =~ m{^(?:cmd|c|path|file|dir|kernel|kconfig)$}
            && length $first_param )
        {
            $wikicode->replace( $template, "`$first_param`" );
        }
        elsif ( $name =~ m{^(?:note|important|warning|tip)$}
            && length $first_param )
        {
            $wikicode->replace( $template,
                "\n> **" . uc($name) . ":** $first_param\n" );
        }
        elsif ( $name eq 'code' && @params ) {
            $wikicode->replace( $template,
                "\n```text\n" . $params[-1] . "\n```\n" );
        }
        elsif ( $name =~ m{^(?:use|flag)$} && length $first_param ) {
            $wikicode->replace( $template, '`USE="' . $first_param . '"`' );
        }
        else {
            $wikicode->remove($template);
        }
    }

    for my $link ( $wikicode->filter_wikilinks ) {
        my $target = _trim( $link->title->to_str );

        if ( lc($target) =~ m{^(?:category|file|image):} ) {
            $wikicode->remove($link);
            next;
        }

        my $text    = $link->text;
        my $display = ( defined $text && length $text->to_str )
          ? _trim( $text->to_str )
          : $target;
        $wikicode->replace( $link, $display );
    }

    my $text = $wikicode->to_str;

    # Заголовки MediaWiki -> Markdown
    $text =~ s/^======\s*(.+?)\s*======$/###### $1/gm;
    $text =~ s/^=====\s*(.+?)\s*=====$/##### $1/gm;
    $text =~ s/^====\s*(.+?)\s*====$/#### $1/gm;
    $text =~ s/^===\s*(.+?)\s*===$/### $1/gm;
    $text =~ s/^==\s*(.+?)\s*==$/## $1/gm;

    # Жирный текст и курсив
    $text =~ s/'''(.+?)'''/**$1**/g;
    $text =~ s/''(.+?)''/*$1*/g;

    # Блоки кода и списки
    $text =~ s{<syntaxhighlight[^>]*>(.*?)</syntaxhighlight>}{\n```bash\n$1\n```\n}gs;
    $text =~ s{<pre>(.*?)</pre>}{\n```\n$1\n```\n}gs;
    $text =~ s/^\*\s*/- /gm;
    $text =~ s/^#\s*/1. /gm;

    # Очистка лишних пустых строк
    $text =~ s/\n{3,}/\n\n/g;
    $text =~ s/^\s+|\s+$//g;

    return $text;
}

sub _trim ($s) {
    $s =~ s/^\s+|\s+$//g;
    return $s;
}

sub main () {
    make_path($OUTPUT_DIR) unless -d $OUTPUT_DIR;

    say "Подключение к $API_URL ...";
    my @namespaces = detect_target_namespaces();
    say "Доступ к API получен! Целевые namespaces: " . join( ', ', @namespaces ) . "\n";

    # 1. Сбор заголовков английских статей
    my @all_titles;
    my @lang_suspects;
    for my $ns (@namespaces) {
        say "Сбор списка английских статей из namespace $ns...";
        my %params = (
            action        => 'query',
            list          => 'allpages',
            apnamespace   => $ns,
            apfilterredir => 'nonredirects',
            aplimit       => 'max',
            format        => 'json',
        );

        my $ns_count = 0;
        while (1) {
            my $data  = api_get_json( \%params );
            my $pages = $data->{query}{allpages} // [];

            for my $item (@$pages) {
                my $t = $item->{title};
                if ( $t !~ $LANG_SUFFIX_RE ) {
                    push @all_titles, $t;
                    $ns_count++;
                }
                elsif ( $t !~ $LANG_LOWERCASE_RE ) {
                    push @lang_suspects, $t;
                }
            }

            if ( exists $data->{continue} ) {
                @params{ keys %{ $data->{continue} } } = values %{ $data->{continue} };
                sleep(0.8);
            }
            else {
                last;
            }
        }
        say "Найдено $ns_count статей в namespace $ns.";
    }

    if (@lang_suspects) {
        say "\nВнимание: фильтр переводов отсёк "
          . scalar(@lang_suspects)
          . " статей, похожих на ложное срабатывание (суффикс не в нижнем регистре):";
        say "  - $_" for sort @lang_suspects;
    }

    # Фильтруем уже скачанные статьи. С --update дополнительно сверяем
    # удалённую метку времени с полем updated в локальном Markdown-файле.
    my @pending_titles;
    if ($opt{update}) {
        say 'Сверка дат обновления статей с wiki.gentoo.org...';
        my %remote_ts;
        my $upd_batch = 20;
        for ( my $i = 0 ; $i < @all_titles ; $i += $upd_batch ) {
            my $end = $i + $upd_batch - 1;
            $end = $#all_titles if $end > $#all_titles;
            my @batch = @all_titles[ $i .. $end ];

            my $data = api_get_json(
                {
                    action  => 'query',
                    prop    => 'revisions',
                    rvprop  => 'timestamp',
                    titles  => join( '|', @batch ),
                    format  => 'json',
                }
            );
            my $pages = $data->{query}{pages} // {};
            for my $page ( values %$pages ) {
                my $t  = $page->{title} // '';
                my $ts = $page->{revisions}[0]{timestamp} // '';
                $remote_ts{$t} = $ts if length $t && length $ts;
            }
            sleep(0.5);
        }

        @pending_titles = grep {
            my $path = File::Spec->catfile( $OUTPUT_DIR, sanitize_filename($_) );
            if ( !-e $path ) { 1 }
            else {
                my $local  = read_local_updated($path);
                my $remote = $remote_ts{$_} // '';
                !length($local) || ( length($remote) && $remote gt $local );
            }
        } @all_titles;
        say 'Обновить статей: ' . scalar(@pending_titles) . '.';
    }
    else {
        @pending_titles = grep {
            my $path = File::Spec->catfile( $OUTPUT_DIR, sanitize_filename($_) );
            !-e $path;
        } @all_titles;
    }

    say "\nВсего найдено: " . scalar(@all_titles) . " | Осталось скачать: " . scalar(@pending_titles) . ".";

    # 2. Пакетная загрузка по 20 статей
    my $batch_size = 20;
    my $total      = scalar(@pending_titles);

    for ( my $i = 0 ; $i < $total ; $i += $batch_size ) {
        my $end   = $i + $batch_size - 1;
        $end      = $total - 1 if $end >= $total;
        my @batch = @pending_titles[ $i .. $end ];

        my $data = api_get_json(
            {
                action  => 'query',
                prop    => 'revisions|categories',
                rvprop  => 'content|timestamp',
                rvslots => 'main',
                titles  => join( '|', @batch ),
                format  => 'json',
            }
        );

        my $pages = $data->{query}{pages} // {};
        for my $page_id ( keys %$pages ) {
            next if int($page_id) < 0;
            my $page_data = $pages->{$page_id};
            my $title     = $page_data->{title};
            my $revs      = $page_data->{revisions} // [];
            next unless @$revs;

            my $raw_content = $revs->[0]{slots}{main}{'*'} // '';
            my $timestamp   = $revs->[0]{timestamp} // '';
            my @cats        = map {
                my $c = $_->{title};
                $c =~ s/^Category://;
                $c;
            } @{ $page_data->{categories} // [] };

            my $clean_md = clean_gentoo_wikitext($raw_content);
            next if length($clean_md) < 100;

            my $url_title = $title;
            $url_title =~ s/ /_/g;
            my $url        = "$WIKI_BASE/wiki/$url_title";
            my $safe_title = $title;
            $safe_title =~ s/"/'/g;

            my $cats_str = '[' . join( ', ', map { py_repr_str($_) } @cats ) . ']';
            my $frontmatter = "---\n"
              . qq{title: "$safe_title"\n}
              . qq{url: "$url"\n}
              . qq{updated: "$timestamp"\n}
              . "categories: $cats_str\n"
              . "---\n\n";

            my $filepath = File::Spec->catfile( $OUTPUT_DIR, sanitize_filename($title) );
            open my $fh, '>:encoding(UTF-8)', $filepath or die "Не удалось открыть $filepath: $!";
            print {$fh} $frontmatter . "# $title\n\n" . $clean_md;
            close $fh;
        }

        my $processed = $end + 1;
        say "Обработано: $processed / $total";
        sleep(2.0);
    }

    say "\nГотово! Все файлы сохранены в '$OUTPUT_DIR/'.";
}

# Повторяет repr() из Python: список категорий печатается так же, как в Python-версии.
sub py_repr_str {
    my ($s) = @_;

    # Python берёт двойные кавычки, только если в строке есть ' и нет "
    my $quote = ( index( $s, "'" ) >= 0 && index( $s, '"' ) < 0 ) ? '"' : "'";
    my %named = (
        "\\" => '\\\\',
        "\n" => '\\n',
        "\r" => '\\r',
        "\t" => '\\t',
    );

    my $out = $quote;
    for my $ch ( split //, $s ) {
        if ( $ch eq $quote ) {
            $out .= "\\$ch";
        }
        elsif ( exists $named{$ch} ) {
            $out .= $named{$ch};
        }
        elsif ( $ch lt ' ' || ord($ch) == 0x7f ) {
            $out .= sprintf( '\\x%02x', ord $ch );
        }
        else {
            $out .= $ch;
        }
    }

    return $out . $quote;
}

main() unless caller;
