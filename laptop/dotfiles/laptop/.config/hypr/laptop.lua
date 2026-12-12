-- Laptop profile only: stowed by ./setup.sh --profile laptop and loaded from hyprland.lua.

-- Lid: lock on close unless docked; internal panel off while docked with the lid closed
hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd("clamshell close"), { locked = true, description = "Lid closed" })
hl.bind("switch:off:Lid Switch", hl.dsp.exec_cmd("clamshell open"), { locked = true, description = "Lid opened" })

hl.config({
  input = {
    touchpad = {
      natural_scroll = true,
    },
  },
})

-- Swipe three fingers horizontally to change workspace
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

hl.on("hyprland.start", function()
  hl.exec_cmd("uwsm-app -- battery-monitor")
  -- Also applies clamshell mode when the session starts with the lid already closed
  hl.exec_cmd("uwsm-app -- clamshell watch")
end)

-- ThinkPad TrackPoint: the global flat acceleration in input.lua makes it crawl.
-- Device names vary by vendor (hyprctl devices); missing ones are ignored.
for _, trackpoint in ipairs({ "ibm", "elan", "synaptics", "alps" }) do
  hl.device({ name = "tpps/2-" .. trackpoint .. "-trackpoint", accel_profile = "adaptive" })
end
