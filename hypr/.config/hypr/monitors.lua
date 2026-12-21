-- GDK and XWayland scale.
hl.env("GDK_SCALE", "1")

-- Built-in display and external HDMI display.
hl.monitor({ output = "eDP-1", mode = "1920x1080@60.03Hz", position = "0x0", scale = 1 })
hl.monitor({ output = "HDMI-A-1", mode = "1920x1080@60.00Hz", position = "1920x0", scale = 1 })
