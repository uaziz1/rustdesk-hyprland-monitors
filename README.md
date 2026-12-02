# rustdesk-hyprland-monitors

**Switch between your Hyprland desktop's monitors over RustDesk, with one key.**

You're on your laptop, remoted into your multi-monitor Hyprland or [Omarchy](https://omarchy.org/)
desktop. Press **⌃⌥⌘2** (Super+Ctrl+Alt+2) and you're looking at its second screen. **⌃⌥⌘3**, the third.
**⌃⌥⌘U** cycles through them.

<!-- demo.gif goes here -->

- **Every monitor, one key away.** Monitors are numbered left to right, 1 to 5.
- **Works unattended.** No black screen and nobody at the desktop has to click "Share".
- **Works in RustDesk fullscreen.** The keys still reach your laptop while RustDesk has the keyboard.

## Install

**1. On the desktop** (the Hyprland machine you connect to):

```bash
curl -fsSL https://raw.githubusercontent.com/uaziz1/rustdesk-hyprland-monitors/main/install.sh | bash -s host
```

It prints the desktop's monitors and its RustDesk ID.

**2. On your laptop** (the machine you connect from), with the desktop's SSH name and RustDesk ID:

```bash
curl -fsSL https://raw.githubusercontent.com/uaziz1/rustdesk-hyprland-monitors/main/install.sh | bash -s client my-desktop 123456789
```

The laptop needs password-less SSH to the desktop (`ssh-copy-id my-desktop`).
If the laptop runs Hyprland, the keys are added for you.

**3. Connect with RustDesk and press ⌃⌥⌘1, 2, 3…**

## Keys

| Keys (Mac keyboard) | Keys (PC keyboard) | Shows |
|---|---|---|
| ⌃⌥⌘ 1 – 5 | Super + Ctrl + Alt + 1 – 5 | the desktop's monitor 1 – 5, counted left to right |
| ⌃⌥⌘ U | Super + Ctrl + Alt + U | the next monitor |

Each switch reconnects RustDesk, which takes a few seconds.

Or use the command, from the laptop or on the desktop itself:

```bash
rustdesk-monitor list     # 1 DP-1, 2 DP-3, 3 DP-2
rustdesk-monitor 2        # second from the left
rustdesk-monitor next     # or prev
rustdesk-monitor DP-3     # by name
```

Laptop not running Hyprland (macOS, Windows, another desktop)? Install the client with `--no-keys`, run
`rustdesk-monitor 2` from a terminal (it needs `ssh` and `jq`), then reconnect RustDesk yourself.

## Good to know

- **One monitor at a time.** On Wayland the desktop can only share one screen per connection, so
  RustDesk's own display menu only ever lists one. This project makes switching between them quick.
- **Screen sharing on the desktop no longer asks.** Any app there that requests a screen share
  (video calls, OBS, browsers) gets the chosen monitor without a prompt. Only install it on a
  desktop where that's fine.
- **Key clash?** If Super+Ctrl+Alt+U or 1–5 are already used on your laptop, the installer adds no
  keys. Bind `rustdesk-monitor next` and `rustdesk-monitor N` to keys of your choice:

  ```lua
  -- ~/.config/hypr/hyprland.lua (Hyprland 0.55+, Omarchy 4.5+)
  hl.bind("SUPER + CTRL + ALT + code:11", hl.dsp.exec_cmd("~/.local/bin/rustdesk-monitor 2"), { dont_inhibit = true })
  ```

  ```ini
  # hyprland.conf (older Hyprland)
  bindp = SUPER CTRL ALT, code:11, exec, ~/.local/bin/rustdesk-monitor 2
  ```

  Use `dont_inhibit` / `bindp`, otherwise RustDesk swallows the keys in fullscreen.
- **After an Omarchy update**, if you get a black screen again, run the host install again: an
  update can put back the default screen-share picker.

## Uninstall

On either machine:

```bash
curl -fsSL https://raw.githubusercontent.com/uaziz1/rustdesk-hyprland-monitors/main/install.sh | bash -s uninstall
```

It puts back your previous `xdph.conf` and removes the keys and commands.

## How it works

<details>
<summary>The details, for the curious</summary>

On Wayland, RustDesk can't read the screen itself. It asks `xdg-desktop-portal-hyprland`, which
normally opens a "what do you want to share?" picker **on the desktop's own screen**. With nobody
there to click it, the request times out after about 60 seconds and you get a black screen
(`Wayland portal handshake failed: wl-stage:select-sources:no-response` in RustDesk's log).

- **Picker:** the host install points the portal at `xdph-auto-share` (`custom_picker_binary` in
  `~/.config/hypr/xdph.conf`), which answers right away with the chosen monitor (stored in
  `~/.config/xdph-auto-share/monitor`), or else the focused one.
- **The saved token:** after a share, RustDesk keeps a portal *restore token*
  (`wayland-restore-token` in `~/.config/rustdesk/RustDesk_local.toml`). Hyprland's token contains
  the monitor's name, so on later connections the portal skips the picker and shares the same
  monitor again. The install sets `allow_token_by_default = false`, the picker grants no token, and
  `rustdesk-monitor` clears RustDesk's saved one on every switch.
- **Switching:** on the laptop, `rustdesk-monitor 2` runs `rustdesk-monitor --local 2` on the
  desktop over SSH, then closes the RustDesk window and runs `rustdesk --connect <id>`.
- Each choice is logged to `~/.cache/xdph-auto-share.log` on the desktop.

</details>

## Tested with

RustDesk 1.5.3, xdg-desktop-portal-hyprland 1.4.1, Hyprland 0.56.2 and Omarchy 4.5. Desktop:
x86_64 with three monitors. Laptop: Apple Silicon running Omarchy.

## License

MIT
