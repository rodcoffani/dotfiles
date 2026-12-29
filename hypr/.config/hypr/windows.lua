-- Ignore maximize requests from apps.
hl.window_rule({
  name = "suppress-maximize-events",
  match = { class = ".*" },
  suppress_event = "maximize",
})

-- Fix some dragging issues with XWayland.
hl.window_rule({
  name = "fix-xwayland-drags",
  match = {
    class = "^$",
    title = "^$",
    xwayland = true,
    float = true,
    fullscreen = false,
    pin = false,
  },
  no_focus = true,
})

-- Spotify and Obsidian on workspace 1.
hl.window_rule({
  name = "spotify-workspace-1",
  match = { class = "^[sS]potify" },
  workspace = "1",
})

hl.window_rule({
  name = "obsidian-workspace-1",
  match = { class = "^[oO]bsidian" },
  workspace = "1",
})

-- Floating terminal tools launched from the quick-setting menus.
hl.window_rule({
  name = "quick-menu-terminal-tools",
  match = {
    class = "^com\\.mitchellh\\.ghostty$",
    title = "^(Wi-Fi|Bluetooth|Audio) Settings$",
  },
  float = true,
  center = true,
  size = "900 600",
})
