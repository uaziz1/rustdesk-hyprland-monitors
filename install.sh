#!/bin/bash
# rustdesk-hyprland-monitors installer
#
#   install.sh host                         on the Hyprland desktop you connect TO
#   install.sh client <ssh-host> <id>       on the machine you connect FROM
#                                           (<id> = the desktop's RustDesk ID)
#       --no-keys                           client: don't add the ⌃⌥⌘ key bindings
#   install.sh uninstall                    undo either one
#
# One line, without cloning:
#   curl -fsSL https://raw.githubusercontent.com/uaziz1/rustdesk-hyprland-monitors/main/install.sh | bash -s host
#   curl -fsSL https://raw.githubusercontent.com/uaziz1/rustdesk-hyprland-monitors/main/install.sh | bash -s client my-desktop 123456789

set -euo pipefail

REPO="uaziz1/rustdesk-hyprland-monitors"
BIN="$HOME/.local/bin"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
HYPR="$CONF/hypr"
XDPH_CONF="$HYPR/xdph.conf"
XDPH_BACKUP="$XDPH_CONF.before-rustdesk-monitors"
XDPH_CREATED="$XDPH_CONF.created-by-rustdesk-monitors"
CLIENT_CONF="$CONF/rustdesk-monitor.conf"
KEYS_LUA="$HYPR/rustdesk-monitors.lua"
KEYS_CONF="$HYPR/rustdesk-monitors.conf"
MARK="# rustdesk-hyprland-monitors"

say() { printf '\033[1m%s\033[0m\n' "$*"; }
warn() { printf '\033[33m%s\033[0m\n' "$*" >&2; }
die() { printf '\033[31m%s\033[0m\n' "$*" >&2; exit 1; }
need() { for c in "$@"; do command -v "$c" >/dev/null || die "Missing '$c'. Install it and run again."; done; }

# Files come from next to this script, or from GitHub when piped through bash.
src=""
fetch_sources() {
  local here
  here="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" 2>/dev/null && pwd || true)"
  if [ -n "$here" ] && [ -f "$here/bin/rustdesk-monitor" ]; then
    src="$here"
    return
  fi
  need curl tar
  src="$(mktemp -d)"
  trap 'rm -rf -- "$src"' EXIT
  curl -fsSL "https://github.com/$REPO/archive/refs/heads/main.tar.gz" | tar -xz -C "$src" --strip-components=1
}

restart_portal() {
  if systemctl --user restart xdg-desktop-portal-hyprland 2>/dev/null; then
    echo "Restarted xdg-desktop-portal-hyprland."
  else
    warn "Couldn't restart xdg-desktop-portal-hyprland: log out and back in to apply."
  fi
}

# Set key = value inside the screencopy { } block of xdph.conf.
xdph_set() {
  if grep -qE "^\s*$1\s*=" "$XDPH_CONF"; then
    sed -i -E "s|^(\s*)$1\s*=.*|\1$1 = $2|" "$XDPH_CONF"
  elif grep -qE "^\s*screencopy\s*\{" "$XDPH_CONF"; then
    sed -i -E "0,/^\s*screencopy\s*\{/s||&\n    $1 = $2|" "$XDPH_CONF"
  else
    printf 'screencopy {\n    %s = %s\n}\n' "$1" "$2" >>"$XDPH_CONF"
  fi
}

# ------------------------------------------------------------------ host
install_host() {
  need hyprctl jq
  fetch_sources
  mkdir -p "$BIN" "$HYPR"
  install -m 755 "$src/bin/rustdesk-monitor" "$src/bin/xdph-auto-share" "$BIN/"

  if [ -f "$XDPH_CONF" ]; then
    [ -f "$XDPH_BACKUP" ] || cp "$XDPH_CONF" "$XDPH_BACKUP"
  else
    : >"$XDPH_CONF"
    touch "$XDPH_CREATED"
  fi
  # Our picker answers the portal's "what to share?" question, so nobody has to click it,
  # and no restore token is handed out (it would pin one monitor).
  xdph_set custom_picker_binary "$BIN/xdph-auto-share"
  xdph_set allow_token_by_default false

  local rd="$CONF/rustdesk/RustDesk_local.toml"
  [ -f "$rd" ] && sed -i "s/^wayland-restore-token = .*/wayland-restore-token = ''/" "$rd"
  restart_portal

  echo
  say "Desktop ready. Monitors, left to right:"
  "$BIN/rustdesk-monitor" --local list | sed 's/^/  /'
  echo
  echo "RustDesk connections now get a screen without anyone clicking 'share'."
  echo "Next, on the machine you connect from:"
  echo "  curl -fsSL https://raw.githubusercontent.com/$REPO/main/install.sh | bash -s client $(hostname) <this desktop's RustDesk ID>"
  command -v rustdesk >/dev/null && echo "  (this desktop's RustDesk ID: $(rustdesk --get-id 2>/dev/null || echo unknown))"
  [ -n "$(command -v rustdesk-monitor || true)" ] || warn "Add ~/.local/bin to your PATH to run rustdesk-monitor directly."
}

# ------------------------------------------------------------------ client
ask() { # prompt -> stdin may be the piped script, so read from the terminal
  local reply=""
  [ -r /dev/tty ] && read -r -p "$1" reply </dev/tty
  echo "$reply"
}

key_taken() { # mods-mask key -> true if Hyprland already binds it
  hyprctl binds -j 2>/dev/null | jq -e --argjson m "$1" --arg k "$2" \
    'any(.[]; .modmask == $m and (.key | ascii_upcase) == ($k | ascii_upcase))' >/dev/null
}

install_keys() {
  if [ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] || ! command -v hyprctl >/dev/null; then
    echo "Not running Hyprland: no key bindings added. Run 'rustdesk-monitor 2' etc. instead."
    return
  fi
  # SUPER(64) + CTRL(4) + ALT(8) = 76. Number keys use keycodes 10-14 so any layout works.
  local clash=()
  for k in U 1 2 3 4 5; do key_taken 76 "$k" && clash+=("$k"); done
  if [ ${#clash[@]} -gt 0 ]; then
    warn "Super+Ctrl+Alt + ${clash[*]} is already in use here, so no keys were added;"
    warn "bind 'rustdesk-monitor next' and 'rustdesk-monitor N' yourself (see README)."
    return
  fi

  if [ -f "$HYPR/hyprland.lua" ]; then
    cat >"$KEYS_LUA" <<'EOF'
-- rustdesk-hyprland-monitors: Super+Ctrl+Alt+1-5 show the desktop's monitor N (left to right),
-- Super+Ctrl+Alt+U cycles. dont_inhibit: works while RustDesk has the keyboard.
local cmd = os.getenv("HOME") .. "/.local/bin/rustdesk-monitor"
hl.bind("SUPER + CTRL + ALT + U", hl.dsp.exec_cmd(cmd .. " next"),
  { description = "RustDesk: next desktop monitor", dont_inhibit = true })
for n = 1, 5 do
  hl.bind("SUPER + CTRL + ALT + code:" .. (n + 9), hl.dsp.exec_cmd(cmd .. " " .. n),
    { description = "RustDesk: desktop monitor " .. n, dont_inhibit = true })
end
EOF
    grep -qF 'require("hypr.rustdesk-monitors")' "$HYPR/hyprland.lua" ||
      printf '\nrequire("hypr.rustdesk-monitors") %s\n' "-- rustdesk-hyprland-monitors" >>"$HYPR/hyprland.lua"
  elif [ -f "$HYPR/hyprland.conf" ]; then
    cat >"$KEYS_CONF" <<'EOF'
# rustdesk-hyprland-monitors: Super+Ctrl+Alt+1-5 show the desktop's monitor N, U cycles.
# bindp = works while RustDesk has the keyboard.
bindp = SUPER CTRL ALT, U, exec, ~/.local/bin/rustdesk-monitor next
bindp = SUPER CTRL ALT, code:10, exec, ~/.local/bin/rustdesk-monitor 1
bindp = SUPER CTRL ALT, code:11, exec, ~/.local/bin/rustdesk-monitor 2
bindp = SUPER CTRL ALT, code:12, exec, ~/.local/bin/rustdesk-monitor 3
bindp = SUPER CTRL ALT, code:13, exec, ~/.local/bin/rustdesk-monitor 4
bindp = SUPER CTRL ALT, code:14, exec, ~/.local/bin/rustdesk-monitor 5
EOF
    grep -qF "rustdesk-monitors.conf" "$HYPR/hyprland.conf" ||
      printf '\nsource = %s %s\n' "$KEYS_CONF" "$MARK" >>"$HYPR/hyprland.conf"
  else
    warn "No ~/.config/hypr/hyprland.lua or hyprland.conf found: no key bindings added."
    return
  fi
  hyprctl reload >/dev/null || true
  local errs
  errs=$(hyprctl configerrors 2>/dev/null | grep -v '^$' || true)
  [ -z "$errs" ] || warn "Hyprland reports config errors: $errs"
  echo "Added keys: Super+Ctrl+Alt+1-5 (monitor N) and Super+Ctrl+Alt+U (next)."
}

install_client() {
  local host="${1:-}" peer="${2:-}" keys="${3:-yes}"
  need ssh jq
  [ -n "$host" ] || host=$(ask "SSH host of your Hyprland desktop (e.g. my-desktop or user@10.0.0.5): ")
  [ -n "$peer" ] || peer=$(ask "Its RustDesk ID: ")
  [ -n "$host" ] && [ -n "$peer" ] || die "Need both: install.sh client <ssh-host> <rustdesk-id>"
  case "$peer" in *[!0-9a-zA-Z_-]*) die "That doesn't look like a RustDesk ID: $peer" ;; esac

  echo "Checking SSH to $host…"
  ssh -o ConnectTimeout=5 -o BatchMode=yes "$host" true 2>/dev/null ||
    die "Can't SSH to '$host' without a password. Set up key login first (ssh-copy-id $host)."
  ssh -o BatchMode=yes "$host" 'test -x "$HOME/.local/bin/rustdesk-monitor"' ||
    die "The desktop isn't set up yet. Run 'install.sh host' on $host first."

  fetch_sources
  mkdir -p "$BIN" "$CONF"
  install -m 755 "$src/bin/rustdesk-monitor" "$BIN/"
  printf 'HOST=%q\nPEER=%q\n' "$host" "$peer" >"$CLIENT_CONF"

  [ "$keys" = yes ] && install_keys

  echo
  say "Client ready. The desktop's monitors:"
  "$BIN/rustdesk-monitor" list | sed 's/^/  /'
  echo
  echo "Connect with RustDesk, then press Super+Ctrl+Alt+1, 2, 3… or run 'rustdesk-monitor 2'."
}

# ------------------------------------------------------------------ uninstall
uninstall() {
  local did=""
  if [ -f "$XDPH_BACKUP" ]; then
    mv "$XDPH_BACKUP" "$XDPH_CONF"; did=1; restart_portal
  elif [ -f "$XDPH_CREATED" ]; then
    rm -f "$XDPH_CONF" "$XDPH_CREATED"; did=1; restart_portal
  fi
  [ -f "$KEYS_LUA" ] && { rm -f "$KEYS_LUA"; sed -i '/require("hypr.rustdesk-monitors")/d' "$HYPR/hyprland.lua"; did=1; }
  [ -f "$KEYS_CONF" ] && { rm -f "$KEYS_CONF"; sed -i "\|rustdesk-monitors.conf|d" "$HYPR/hyprland.conf"; did=1; }
  [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && hyprctl reload >/dev/null 2>&1 || true
  rm -f "$BIN/rustdesk-monitor" "$BIN/xdph-auto-share" "$CLIENT_CONF"
  rm -f "$CONF/xdph-auto-share/monitor"
  rmdir "$CONF/xdph-auto-share" 2>/dev/null || true
  say "Uninstalled.${did:+ Previous config restored.}"
}

case "${1:-}" in
  host) install_host ;;
  client)
    shift
    args=() keys=yes
    for a in "$@"; do [ "$a" = --no-keys ] && keys=no || args+=("$a"); done
    install_client "${args[0]:-}" "${args[1]:-}" "$keys" ;;
  uninstall) uninstall ;;
  *) sed -n '2,13p' "$0" 2>/dev/null | sed 's/^# \{0,1\}//' || true
     [ -n "${1:-}" ] && exit 1 || exit 0 ;;
esac
