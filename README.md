# rustdesk-hyprland-autoshare

Unattended RustDesk access to a **Hyprland** desktop (including [Omarchy](https://omarchy.org/)),
without the black screen, plus a key to switch which monitor you're looking at.

## The problem

On Wayland, RustDesk can't read the screen itself. It asks `xdg-desktop-portal-hyprland`,
which opens a "what do you want to share?" picker **on the remote machine's own screen**.
If nobody is sitting there to click it, the request times out after about 60 seconds and you
get a **black screen**. RustDesk's log on the host shows:

```
Wayland portal handshake failed: wl-stage:select-sources:no-response
```

Two more things get in the way once you work around that:

- **RustDesk pins the first monitor.** After a share it saves a portal *restore token*
  (`wayland-restore-token` in `~/.config/rustdesk/RustDesk_local.toml`). Hyprland's token
  contains the monitor's name, so on every later connection the portal says "restore data
  valid, not prompting" and shares that same monitor again: the picker never runs.
- **One monitor per connection.** The portal shares a single output, so RustDesk's display
  menu only ever lists one screen. This is a Wayland/portal limit; nothing here changes it.

## What this does

On the **host** (the machine you connect to):

- `xdph-auto-share` replaces the portal's picker window. It answers instantly with one monitor:
  the one you chose, or else the focused monitor. No click needed.
- The portal is set to `allow_token_by_default = false` and the picker grants no token.
- `rustdesk-share-monitor` picks the monitor for the next connection (`next`, `prev` or a name)
  and clears RustDesk's saved token so the choice takes effect.

On the **client** (the machine you connect from), optional:

- `rustdesk-switch-monitor` runs that over SSH and reconnects RustDesk, so one key press
  moves you to the host's next monitor, even inside RustDesk fullscreen.

## Install on the host

Needs Hyprland, `xdg-desktop-portal-hyprland`, `jq`, and RustDesk with unattended access set up.

```bash
git clone https://github.com/uaziz1/rustdesk-hyprland-autoshare
cd rustdesk-hyprland-autoshare/host
./install.sh
```

This copies two scripts to `~/.local/bin`, edits `~/.config/hypr/xdph.conf` (backed up to
`xdph.conf.before-autoshare`), clears RustDesk's saved token, and restarts the portal.
Connect again: you should see a screen instead of black.

Choose the monitor for the next connection, on the host or over SSH:

```bash
rustdesk-share-monitor list      # monitors, left to right
rustdesk-share-monitor DP-3      # this one
rustdesk-share-monitor 2         # the second from the left
rustdesk-share-monitor next      # or next / prev
```

Then reconnect RustDesk.

## Switch monitors from the client (optional)

Needs key-based SSH from the client to the host.

```bash
install -m 755 client/rustdesk-switch-monitor ~/.local/bin/
cp client/rustdesk-switch-monitor.conf.example ~/.config/rustdesk-switch-monitor.conf
# edit HOST (SSH host) and PEER (the host's RustDesk ID)
rustdesk-switch-monitor          # next monitor; or prev / 2 / DP-1 / ...
```

On a **Hyprland client** it closes the RustDesk window and reconnects for you. Bind it to a key
with `dont_inhibit`, so it still works while RustDesk has grabbed the keyboard:

```lua
-- ~/.config/hypr/bindings.lua (Lua config, Hyprland 0.55+ / Omarchy 4.5+)
o.bind("SUPER + CTRL + ALT + U", "RustDesk: next remote monitor", "rustdesk-switch-monitor next", { dont_inhibit = true })
for n = 1, 5 do -- Super + Ctrl + Alt + 1-5: remote monitor N, left to right
  o.bind("SUPER + CTRL + ALT + code:" .. (n + 9), "RustDesk: remote monitor " .. n, "rustdesk-switch-monitor " .. n, { dont_inhibit = true })
end
```

```ini
# hyprland.conf (older hyprlang config)
bindp = SUPER CTRL ALT, U, exec, rustdesk-switch-monitor next
bindp = SUPER CTRL ALT, 1, exec, rustdesk-switch-monitor 1   # and so on for 2, 3...
```

On macOS or Windows, run it from a terminal and reconnect by hand.

## Things to know

- **Any app on the host that asks to share the screen gets it without a prompt** (video calls,
  OBS, browsers), on the monitor last chosen. Only install this on a machine where that's fine.
- **One monitor at a time.** Switching means reconnecting, which takes a few seconds.
- Omarchy ships its own `xdph.conf`. An Omarchy migration or `omarchy refresh` may put the
  default picker back; run `./install.sh` again if the black screen returns.
- Which monitor was shared is logged to `~/.cache/xdph-auto-share.log` on the host.

## Uninstall

```bash
cd rustdesk-hyprland-autoshare/host
./install.sh --uninstall
```

## Tested with

RustDesk 1.5.3, xdg-desktop-portal-hyprland 1.4.1, Hyprland 0.56.2, Omarchy 4.5, on x86_64
with three monitors (host) and an Apple Silicon laptop running Hyprland (client).

## License

MIT
