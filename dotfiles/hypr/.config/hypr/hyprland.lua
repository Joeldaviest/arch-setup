-- Portable Hyprland configuration
require("./environment.lua")
require("./looknfeel.lua")
require("./input.lua")

-- Assign application workspaces before loading app-specific rules so later
-- exceptions (for example Firefox's sharing indicator) can override them.
hl.window_rule({ match = { class = "^Alacritty$" }, workspace = "1 silent" })
hl.window_rule({ match = { class = "^[fF]irefox" }, workspace = "2 silent", group = "set" })
hl.window_rule({ match = { class = "^(codium|VSCodium)$" }, workspace = "3 silent", group = "set" })
hl.window_rule({ match = { class = "^steam$" }, workspace = "4 silent" })
hl.window_rule({ match = { class = "^(Lutris|lutris)$" }, workspace = "5 silent" })

require("./windows.lua")
require("./media.lua")
require("./clipboard.lua")
require("./tiling.lua")
require("./bindings.lua")
require("./autostart.lua")

-- Safe fallback for every output; machine-specific monitor rules below can override it.
hl.monitor({
  output = "",
  mode = "preferred",
  position = "auto",
  scale = 1.0,
})

-- Per-machine, untracked overrides
local function requireLocal(name)
  local ok, err = pcall(require, "./local/" .. name .. ".lua")
  if not ok then
    print("arch-setup: skipping local/" .. name .. ".lua (" .. tostring(err) .. ")")
  end
end

-- Laptop profile only: ./setup.sh --profile laptop links ~/.config/hypr/laptop.lua
local laptop_ok, laptop_err = pcall(require, "./laptop.lua")
if not laptop_ok then
  print("arch-setup: no laptop.lua, desktop profile (" .. tostring(laptop_err) .. ")")
end

-- Home use only: ./setup.sh --usage home links ~/.config/hypr/home.lua
local home_ok, home_err = pcall(require, "./home.lua")
if not home_ok then
  print("arch-setup: no home.lua, work machine (" .. tostring(home_err) .. ")")
end

requireLocal("monitors")

-- Laptop profile: `clamshell` writes this while the lid is closed and an
-- external display is in use, so reloads keep the internal panel off.
local clamshell = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/arch-setup/clamshell.lua"
-- A leftover file must never blank the only screen at login: skip it when the
-- ACPI lid reads open (`clamshell watch` then removes it).
local function lid_open()
  for _, name in ipairs({ "LID0", "LID", "LID1", "LID2" }) do
    local state = io.open("/proc/acpi/button/lid/" .. name .. "/state", "r")
    if state then
      local text = state:read("*a") or ""
      state:close()
      return text:find("open") ~= nil
    end
  end
  return false
end
local clamshell_file = io.open(clamshell, "r")
if clamshell_file then
  clamshell_file:close()
  if not lid_open() then
    pcall(dofile, clamshell)
  end
end
requireLocal("input")
requireLocal("environment")
requireLocal("autostart")
