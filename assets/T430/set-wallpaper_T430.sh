#!/bin/sh
# T430-set-wallpaper [en|ru]
# With no argument: keep the user's current wallpaper if it exists and is
# readable; otherwise set the English default. Use "ru" for the Russian
# original or "en" to force the English image.
MODE="${1:-auto}"
case "$MODE" in
    ru|RU) WP=/usr/share/backgrounds/T430/vim-cheatsheet-ru.png; FORCE=1 ;;
    en|EN) WP=/usr/share/backgrounds/T430/vim-cheatsheet.png; FORCE=1 ;;
    *)     WP=/usr/share/backgrounds/T430/vim-cheatsheet.png; FORCE=0 ;;
esac
[ -r "$WP" ] || exit 0

set_prop() {
    path=$1
    type=$2
    value=$3
    if xfconf-query -c xfce4-desktop -p "$path" >/dev/null 2>&1; then
        xfconf-query -c xfce4-desktop -p "$path" -s "$value" >/dev/null 2>&1 || true
    else
        xfconf-query -c xfce4-desktop -p "$path" -n -t "$type" -s "$value" >/dev/null 2>&1 || true
    fi
}

# Wait for Xorg, xrandr and xfconfd/xfce4-desktop.
MONITORS=""
for _i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    if command -v xrandr >/dev/null 2>&1; then
        MONITORS=$(xrandr --query 2>/dev/null | awk '/ connected/{print $1}')
    fi
    [ -n "$MONITORS" ] && break
    sleep 0.5
done

apply_one() {
    base=$1
    if [ "$FORCE" = 1 ]; then
        set_prop "$base/last-image" string "$WP"
        set_prop "$base/image-style" int 3
        set_prop "$base/color-style" int 0
        return
    fi
    cur=$(xfconf-query -c xfce4-desktop -p "$base/last-image" 2>/dev/null || true)
    if [ -z "$cur" ] || [ ! -r "$cur" ]; then
        set_prop "$base/last-image" string "$WP"
        set_prop "$base/image-style" int 3
        set_prop "$base/color-style" int 0
    fi
}

# Explicitly handle connected outputs (LVDS-1/eDP-1 on T430, Virtual-1 in QEMU).
for m in $MONITORS; do
    apply_one "/backdrop/screen0/monitor${m}/workspace0"
done

# Also handle every backdrop property that XFCE already created.
for p in $(xfconf-query -c xfce4-desktop -l 2>/dev/null | grep '/last-image$'); do
    apply_one "${p%/last-image}"
done
exit 0
