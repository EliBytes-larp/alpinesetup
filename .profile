
# Load ash interactive settings
ENV="$HOME/.ashrc"
export ENV

# XDG runtime directory (fallback for systems without a session manager)
if [ -z "$XDG_RUNTIME_DIR" ]; then
  XDG_RUNTIME_DIR="/tmp/xdg-runtime-$(id -u)"
  mkdir -p "$XDG_RUNTIME_DIR"
  chmod 700 "$XDG_RUNTIME_DIR"
  export XDG_RUNTIME_DIR
fi

# Set up XDG_RUNTIME_DIR for D-Bus and desktop apps
export XDG_RUNTIME_DIR="/tmp/xdg-$(id -u)-runtime"
mkdir -p "$XDG_RUNTIME_DIR"
chmod 0700 "$XDG_RUNTIME_DIR"
