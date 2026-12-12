-- Home use only: stowed by ./setup.sh --usage home and loaded from hyprland.lua.

-- Navidrome music server (scripts/configure-home.sh)
hl.bind("SUPER + SHIFT + M", hl.dsp.exec_cmd("uwsm-app -- firefox --new-tab http://127.0.0.1:4533/"), { description = "Music" })
