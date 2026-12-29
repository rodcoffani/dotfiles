# dotfiles
Arch Hyprland dotfiles

## Browser shortcuts

- `SUPER + SHIFT + B` — default browser (`browser-launcher.sh`)
- `SUPER + SHIFT + ALT + B` — default browser in private/incognito mode

The default browser is resolved through XDG (`xdg-settings` / `xdg-mime`). Private mode
uses the browser's `new-private-window` desktop action when available, with fallbacks
for Firefox, Zen, Vivaldi, Chrome/Chromium, and Opera commands.

## Quick settings menus

- `SUPER + CTRL + N` — Wi-Fi menu (`nmcli` + `wofi`)
- `SUPER + CTRL + B` — Bluetooth menu (`bluetoothctl` + `wofi`)
- `SUPER + CTRL + A` — Audio menu (`wpctl` + `wofi`)

Each menu includes an **Advanced** entry that opens the full tool when available
(`nmtui` or `nm-connection-editor`, `blueman-manager`/`bluetui`, and
`pavucontrol`/`wiremix`). The Waybar network, Bluetooth, audio, and microphone
clicks use the same scripts.

Packages: `wofi`, `networkmanager`, `bluez-utils`, `wireplumber`, and
`libnotify`. Optional advanced tools: `blueman` or `bluetui`, and `pavucontrol`,
`wiremix`, or `pulsemixer`.
