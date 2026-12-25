local wahrwelt = require("lib.wahrwelt")
local v = require("variables")

wahrwelt.bind_dispatch(v.kbSession, "global caelestia:session")
wahrwelt.bind_dispatch(v.kbShowSidebar, "global caelestia:sidebar")
wahrwelt.bind_dispatch(v.kbClearNotifs, "global caelestia:clearNotifs", { locked = true })
wahrwelt.bind_dispatch(v.kbShowPanels, "global caelestia:showall")
wahrwelt.bind_dispatch(v.kbLock, "global caelestia:lock")

wahrwelt.bind_exec(v.kbRestoreLock, wahrwelt.hypr .. "/scripts/restore-lock.sh caelestia", { locked = true })

local common = require("shell-common-keybinds")
common.bind_media(wahrwelt.bind_dispatch, {
	brightness_up = "global caelestia:brightnessUp",
	brightness_down = "global caelestia:brightnessDown",
	toggle = "global caelestia:mediaToggle",
	next = "global caelestia:mediaNext",
	previous = "global caelestia:mediaPrev",
	stop = "global caelestia:mediaStop",
})

wahrwelt.bind_exec("CTRL + SUPER + SHIFT + R", "qs -c caelestia kill", { release = true })
wahrwelt.bind_exec(
	"CTRL + SUPER + ALT + R",
	"qs -c caelestia kill; sleep .1; " .. wahrwelt.hypr .. "/scripts/start-shell.sh caelestia",
	{ release = true }
)

wahrwelt.bind_exec(v.kbWindowPip, "caelestia resizer pip")

wahrwelt.bind_exec("SUPER + ALT + R", "caelestia record -s")
wahrwelt.bind_exec("CTRL + ALT + R", "caelestia record")
wahrwelt.bind_exec("SUPER + SHIFT + ALT + R", "caelestia record -r")

wahrwelt.bind_exec("SUPER + V", "pkill fuzzel || caelestia clipboard")
wahrwelt.bind_exec("SUPER + ALT + V", "pkill fuzzel || caelestia clipboard -d")
wahrwelt.bind_exec("SUPER + Period", "pkill fuzzel || caelestia emoji -p")
