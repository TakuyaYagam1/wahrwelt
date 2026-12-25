local wahrwelt = require("lib.wahrwelt")
local v = require("variables")

local noctalia = wahrwelt.hypr .. "/scripts/noctalia-msg.sh"

wahrwelt.bind_exec(v.kbSession, noctalia .. " session-menu-toggle")
wahrwelt.bind_exec(v.kbShowSidebar, noctalia .. " control-center-toggle")
wahrwelt.bind_exec(v.kbClearNotifs, noctalia .. " notifications-clear", { locked = true })
wahrwelt.bind_exec(v.kbShowPanels, noctalia .. " settings-toggle")
wahrwelt.bind_exec(v.kbLock, noctalia .. " lock")

wahrwelt.bind_exec(v.kbRestoreLock, wahrwelt.hypr .. "/scripts/restore-lock.sh noctalia", { locked = true })

local common = require("shell-common-keybinds")
common.bind_media(wahrwelt.bind_exec, {
	brightness_up = noctalia .. " brightness-up",
	brightness_down = noctalia .. " brightness-down",
	toggle = noctalia .. " media toggle",
	next = noctalia .. " media next",
	previous = noctalia .. " media previous",
	stop = noctalia .. " media stop",
})

wahrwelt.bind_exec("SUPER + V", noctalia .. " clipboard-toggle")
wahrwelt.bind_exec("SUPER + ALT + V", noctalia .. " clipboard-toggle")
wahrwelt.bind_exec("SUPER + Period", noctalia .. " emoji-toggle")
