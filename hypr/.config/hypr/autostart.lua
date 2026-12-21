local home = os.getenv("HOME") or ""

hl.on("hyprland.start", function()
  hl.exec_cmd("systemctl --user import-environment XDG_CURRENT_DESKTOP XDG_SESSION_TYPE")
  hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")

  hl.exec_cmd(home .. "/.config/hypr/scripts/watch_battery.sh")

  -- Generate XCompose before starting the input method.
  hl.exec_cmd(home .. "/.config/xcompose/generate.sh && exec fcitx5 --replace --disable notificationitem")

  hl.exec_cmd("waybar")
  hl.exec_cmd("nm-applet --indicator")
  hl.exec_cmd("swaync")
  hl.exec_cmd("hypridle")
  hl.exec_cmd("hyprpaper")
  hl.exec_cmd("steam -silent")
  hl.exec_cmd("syncthing serve")
  hl.exec_cmd("copyq --start-server")
  hl.exec_cmd("spotify-launcher", { workspace = "1 silent" })
  hl.exec_cmd("obsidian", { workspace = "1 silent" })
  hl.exec_cmd("zen-browser", { workspace = "2" })
end)
