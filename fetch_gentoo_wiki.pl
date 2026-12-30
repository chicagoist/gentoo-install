#!/usr/bin/env perl
use v5.36;
use utf8;
use open ':std', ':encoding(UTF-8)';

# --- Auto-install dependencies on first run ----------------------------------
# Everything the script needs is installed into ./local next to it
# (cpanm --local-lib local), so the first run downloads missing modules and
# later runs work without network. Installed and new enough modules are kept.
BEGIN {
    $| = 1;    # show install progress immediately

    my $dir = __FILE__;
    $dir =~ s{[^/\\]+$}{};    # script directory without the file name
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

    # 0 = module missing, 1 = present and version is OK, 2 = present but older.
    # Read the version from the file (Module::Metadata), not via require:
    # otherwise the old version stays in %INC after installing the new one.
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

    say 'First run: installing into '
      . "$local: "
      . join( ', ', map { $_->[0] } @install ) . ' ...';

    my $cpanm;
    for my $path ( split /:/, ( $ENV{PATH} // '' ) ) {
        my $candidate = ( $path eq '' ? '.' : $path ) . '/cpanm';
        if ( -f $candidate && -x _ ) { $cpanm = $candidate; last }
    }

    my $manual = 'cpanm --local-lib ' . $local . ' ' . join( ' ', map { $_->[0] } @install );
    die "cpanm not found. Install App::cpanminus (cpan App::cpanminus) "
      . "or install the dependencies manually:\n  $manual\n"
      unless $cpanm;

    my $rc = system( $cpanm, '--local-lib', $local, '--notest', map { $_->[0] } @install );
    die "Failed to install dependencies (cpanm returned code " . ( $rc >> 8 ) . ").\n"
      . "Try manually:\n  $manual\n"
      if $rc != 0;

    my @broken = grep { $state->(@$_) != 1 } @requires;
    die 'Still missing after install: '
      . join( ', ', map { $_->[0] } @broken )
      . "\nCheck $local/lib/perl5\n"
      if @broken;

    say 'Dependencies installed.';
}

use HTTP::Tiny;
use HTTP::CookieJar;
use JSON::PP qw(decode_json);
use File::Path qw(make_path);
use File::Spec;
use Getopt::Long qw(GetOptions);
use Time::HiRes qw(sleep);
use Encode qw(encode_utf8);

# The BEGIN block above installs dependencies (cpanm --local-lib local).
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

# Skip translations (/ru, /de, /zh-cn, /pt-br)
my $LANG_SUFFIX_RE = qr{/[a-z]{2}(?:-[a-z]{2,4})?$}i;

# Real translation subpages use lowercase (/ru, /pt-br). A case-only match
# is a likely false positive (Wi-Fi, IO-AIO).
my $LANG_LOWERCASE_RE = qr{/[a-z]{2}(?:-[a-z]{2,4})?$};

# Initialize the HTTP client with cookie support
my $jar = HTTP::CookieJar->new;
my %default_headers = (
    'User-Agent'      => 'Mozilla/5.0 (X11; Linux x86_64; rv:128.0) Gecko/20100101 Firefox/128.0',
    'Accept'          => 'application/json, text/plain, */*',
    'Accept-Language' => 'en-US,en;q=0.5',
);

# Browser cookie passed via the GENTOO_COOKIE environment variable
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
            say "Rate limit (429). Waiting $wait s...";
            sleep($wait);
            next;
        }

        if ( $res->{status} == 403 ) {
            my $snippet = substr( $res->{content} // '', 0, 140 );
            $snippet =~ s/\s+/ /g;
            die "Access denied (403). Server response: $snippet\n"
              . "Hint: copy the Cookie from the browser (F12 -> Network) and run:\n"
              . "GENTOO_COOKIE='name=value' perl fetch_gentoo_wiki.pl\n";
        }

        if ( !$res->{success} ) {
            say "HTTP error $res->{status} ($res->{reason}), attempt $attempt/4...";
            sleep( 5 * $attempt );
            next;
        }

        my $data = eval { decode_json( $res->{content} ) };
        if ($@) {
            say "JSON parse error (attempt $attempt/4): $@";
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

# --- clean wikitext via Text::MediaWiki::Parser ------------------------------

# Converts wikitext to Markdown with the same rules as the Python version.
# Templates and wiki links expand through the parse tree, so the parser handles
# nesting, nowiki, <gallery> and other exceptions itself.
sub clean_gentoo_wikitext ($raw_text) {
    my $wikicode = parse($raw_text);

    # Go from inner templates to outer ones, like reversed(filter_templates()).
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

    # MediaWiki headings -> Markdown
    $text =~ s/^======\s*(.+?)\s*======$/###### $1/gm;
    $text =~ s/^=====\s*(.+?)\s*=====$/##### $1/gm;
    $text =~ s/^====\s*(.+?)\s*====$/#### $1/gm;
    $text =~ s/^===\s*(.+?)\s*===$/### $1/gm;
    $text =~ s/^==\s*(.+?)\s*==$/## $1/gm;

    # Bold text and italics
    $text =~ s/'''(.+?)'''/**$1**/g;
    $text =~ s/''(.+?)''/*$1*/g;

    # Code blocks and lists
    $text =~ s{<syntaxhighlight[^>]*>(.*?)</syntaxhighlight>}{\n```bash\n$1\n```\n}gs;
    $text =~ s{<pre>(.*?)</pre>}{\n```\n$1\n```\n}gs;
    $text =~ s/^\*\s*/- /gm;
    $text =~ s/^#\s*/1. /gm;

    # Remove extra blank lines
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

    say "Connecting to $API_URL ...";
    my @namespaces = detect_target_namespaces();
    say "API access OK! Target namespaces: " . join( ', ', @namespaces ) . "\n";

    # 1. Collect English article titles
    my @all_titles;
    my @lang_suspects;
    for my $ns (@namespaces) {
        say "Collecting English article titles from namespace $ns...";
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
        say "Found $ns_count articles in namespace $ns.";
    }

    if (@lang_suspects) {
        say "\nWarning: the translation filter skipped "
          . scalar(@lang_suspects)
          . " articles that may be false positives (suffix not lowercase):";
        say "  - $_" for sort @lang_suspects;
    }

    # Filter out already downloaded articles. With --update also compare the
    # remote timestamp with the updated field in the local Markdown file.
    my @pending_titles;
    if ($opt{update}) {
        say 'Checking article update dates against wiki.gentoo.org...';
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
        say 'Articles to update: ' . scalar(@pending_titles) . '.';
    }
    else {
        @pending_titles = grep {
            my $path = File::Spec->catfile( $OUTPUT_DIR, sanitize_filename($_) );
            !-e $path;
        } @all_titles;
    }

    say "\nTotal found: " . scalar(@all_titles) . " | Remaining to download: " . scalar(@pending_titles) . ".";

    # 2. Batch download, 20 articles per batch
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
            open my $fh, '>:encoding(UTF-8)', $filepath or die "Cannot open $filepath: $!";
            print {$fh} $frontmatter . "# $title\n\n" . $clean_md;
            close $fh;
        }

        my $processed = $end + 1;
        say "Processed: $processed / $total";
        sleep(2.0);
    }

    say "\nDone! All files saved in '$OUTPUT_DIR/'.";
}

# Mirrors Python repr(): the category list prints the same way as in the Python version.
sub py_repr_str {
    my ($s) = @_;

    # Python uses double quotes only if the string has ' and no "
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
