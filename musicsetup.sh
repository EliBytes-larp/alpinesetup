#!/bin/sh
set -e

if command -v pacman >/dev/null 2>&1; then
    sudo pacman -S --needed --noconfirm cmus yt-dlp ffmpeg
elif command -v apt-get >/dev/null 2>&1; then
    sudo apt-get update && sudo apt-get install -y cmus yt-dlp ffmpeg
elif command -v dnf >/dev/null 2>&1; then
    sudo dnf install -y cmus yt-dlp ffmpeg
elif command -v apk >/dev/null 2>&1; then
    sudo apk add cmus yt-dlp ffmpeg
fi

mkdir -p "$HOME/Music" "$HOME/.local/bin"

cat << 'EOF' > "$HOME/.local/bin/getyt"
#!/bin/sh
url="$1"
folder="${2:-downloads}"

if [ -z "$url" ]; then
    echo "Usage: getyt <url_or_id> [folder_name]"
    exit 1
fi

dest="$HOME/Music/$folder"
mkdir -p "$dest"

yt-dlp -x --audio-format mp3 --audio-quality 0 --split-chapters \
    -o "chapter:$dest/%(section_number)02d - %(section_title)s.%(ext)s" \
    -o "$dest/%(title)s.%(ext)s" \
    --exec "after_video:sh -c 'set -- \"$dest/01 - \"*; [ -e \"\$1\" ] && rm -f \"\$2\"' _ \"\$0\" {}" \
    "$url"

if pgrep -x cmus >/dev/null 2>&1; then
    cmus-remote -C "add $dest"
fi
EOF

chmod +x "$HOME/.local/bin/getyt"

for rc in "$HOME/.profile" "$HOME/.bashrc" "$HOME/.zshrc"; do
    if [ -f "$rc" ] && ! grep -q '\.local/bin' "$rc"; then
        printf '\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$rc"
    fi
done

if command -v fish >/dev/null 2>&1; then
    fish -c 'fish_add_path ~/.local/bin'
fi
