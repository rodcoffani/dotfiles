# dotfiles
Arch Hyprland dotfiles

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
