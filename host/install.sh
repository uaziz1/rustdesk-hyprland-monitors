#!/bin/bash
# Install on the machine you connect TO (the Hyprland host running RustDesk).
#   ./install.sh            install
#   ./install.sh --uninstall  put the previous xdph.conf back and remove the scripts
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
bin="$HOME/.local/bin"
conf_dir="${XDG_CONFIG_HOME:-$HOME/.config}"
xdph_conf="$conf_dir/hypr/xdph.conf"
backup="$xdph_conf.before-autoshare"
created_marker="$xdph_conf.created-by-autoshare"
rustdesk_local="$conf_dir/rustdesk/RustDesk_local.toml"

restart_portal() {
  if systemctl --user restart xdg-desktop-portal-hyprland 2>/dev/null; then
    echo "Restarted xdg-desktop-portal-hyprland."
  else
    echo "Could not restart xdg-desktop-portal-hyprland; log out and back in to apply."
  fi
}

if [ "${1:-}" = "--uninstall" ]; then
  if [ -f "$backup" ]; then
    mv "$backup" "$xdph_conf"
    echo "Restored $xdph_conf"
  elif [ -f "$created_marker" ]; then
    rm -f "$xdph_conf" "$created_marker"
    echo "Removed $xdph_conf (it didn't exist before install)"
  else
    echo "No backup at $backup; edit $xdph_conf by hand."
  fi
  rm -f "$bin/xdph-auto-share" "$bin/rustdesk-share-monitor"
  rm -rf "$conf_dir/xdph-auto-share"
  restart_portal
  exit 0
fi

for cmd in hyprctl jq; do
  command -v "$cmd" >/dev/null || { echo "Missing $cmd" >&2; exit 1; }
done

mkdir -p "$bin" "$(dirname "$xdph_conf")"
install -m 755 "$here/xdph-auto-share" "$bin/xdph-auto-share"
install -m 755 "$here/rustdesk-share-monitor" "$bin/rustdesk-share-monitor"
echo "Installed scripts to $bin"

# Point the portal at our picker and stop it handing out restore tokens.
if [ -f "$xdph_conf" ] && [ ! -f "$backup" ]; then
  cp "$xdph_conf" "$backup"
  echo "Backed up $xdph_conf to $backup"
fi
if [ ! -f "$xdph_conf" ]; then
  : >"$xdph_conf"
  touch "$created_marker"
fi

set_key() { # key value
  if grep -qE "^\s*$1\s*=" "$xdph_conf"; then
    sed -i -E "s|^(\s*)$1\s*=.*|\1$1 = $2|" "$xdph_conf"
  elif grep -qE "^\s*screencopy\s*\{" "$xdph_conf"; then
    sed -i -E "0,/^\s*screencopy\s*\{/s||&\n    $1 = $2|" "$xdph_conf"
  else
    printf '\nscreencopy {\n    %s = %s\n}\n' "$1" "$2" >>"$xdph_conf"
  fi
}
set_key custom_picker_binary "$bin/xdph-auto-share"
set_key allow_token_by_default false
echo "Updated $xdph_conf:"
sed 's/^/    /' "$xdph_conf"

# RustDesk's saved token would skip the picker and keep sharing the old monitor.
if [ -f "$rustdesk_local" ]; then
  sed -i "s/^wayland-restore-token = .*/wayland-restore-token = ''/" "$rustdesk_local"
  echo "Cleared RustDesk's saved Wayland restore token."
fi

restart_portal
echo "Done. Monitors (left to right): $("$bin/rustdesk-share-monitor" list | tr '\n' ' ')"
echo "Next connection shares: $(cat "$conf_dir/xdph-auto-share/monitor" 2>/dev/null || echo 'the focused monitor')"
