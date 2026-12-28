#!/bin/sh
set -e

[ "$(id -u)" -eq 0 ] && su="" || { command -v doas >/dev/null 2>&1 && su="doas" || su="sudo"; }

pkgs="cmus yt-dlp ffmpeg"
if command -v pacman >/dev/null 2>&1; then
    $su pacman -S --needed --noconfirm $pkgs
elif command -v apt-get >/dev/null 2>&1; then
    $su apt-get update && $su apt-get install -y $pkgs
elif command -v dnf >/dev/null 2>&1; then
    $su dnf install -y $pkgs
elif command -v apk >/dev/null 2>&1; then
    $su apk add $pkgs
fi

mkdir -p "$HOME/Music" "$HOME/.local/bin"

cat << 'EOF' > "$HOME/.local/bin/getyt"
#!/bin/sh
[ -z "$1" ] && echo "Usage: getyt <url_or_id> [folder]" && exit 1

dest="$HOME/Music/${2:-downloads}"
mkdir -p "$dest"

yt-dlp -x --audio-format mp3 --audio-quality 0 --split-chapters \
    -o "chapter:$dest/%(section_number)02d - %(section_title)s.%(ext)s" \
    -o "$dest/%(title)s.%(ext)s" \
    --exec "after_video:sh -c 'set -- \"$dest/01 - \"*; [ -e \"\$1\" ] && rm -f \"\$2\"' _ \"\$0\" {}" \
    "$1"

pgrep -x cmus >/dev/null && cmus-remote -C "add $dest"
EOF
chmod +x "$HOME/.local/bin/getyt"

for rc in "$HOME/.profile" "$HOME/.bashrc" "$HOME/.zshrc"; do
    [ -f "$rc" ] && ! grep -q '\.local/bin' "$rc" && printf '\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$rc"
done
command -v fish >/dev/null 2>&1 && fish -c 'fish_add_path ~/.local/bin'
