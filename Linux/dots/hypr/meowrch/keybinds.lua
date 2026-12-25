local wahrwelt = require("lib.wahrwelt")
local v = require("variables")
local common = require("shell-common-keybinds")

local function island(widget)
	return "fabric-cli invoke-action mewline dynamic-island-toggle " .. widget
end

wahrwelt.bind_exec(v.kbSession, island("power-menu"))
wahrwelt.bind_exec(v.kbShowSidebar, island("date-notification"))
wahrwelt.bind_exec(v.kbClearNotifs, "fabric-cli invoke-action mewline notifications-clear", { locked = true })
wahrwelt.bind_exec(v.kbShowPanels, "meowrch-control-center")
wahrwelt.bind_exec(v.kbLock, wahrwelt.hypr .. "/scripts/lock-active.sh meowrch")
wahrwelt.bind_exec(v.kbRestoreLock, wahrwelt.hypr .. "/scripts/restore-lock.sh meowrch", { locked = true })
wahrwelt.bind_exec(v.kbWindowPip, "caelestia resizer pip")

common.bind_media(wahrwelt.bind_exec, {
	brightness_up = "brightnessctl set +5%",
	brightness_down = "brightnessctl -n 1 set 5%-",
	toggle = "playerctl play-pause",
	next = "playerctl next",
	previous = "playerctl previous",
	stop = "playerctl stop",
})

wahrwelt.bind_exec("SUPER + V", island("clipboard"))
wahrwelt.bind_exec("SUPER + ALT + V", island("clipboard"))
wahrwelt.bind_exec("SUPER + Period", island("emoji"))
wahrwelt.bind_exec("SUPER + SHIFT + P", wahrwelt.config_home .. "/meowrch/bin/rofi-menus/network-manager.sh", {
	description = "Open Meowrch network menu",
})
