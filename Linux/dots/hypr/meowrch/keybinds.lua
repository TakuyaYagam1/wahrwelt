local wahrwelt = require("lib.wahrwelt")

local meowrch_bin = wahrwelt.home .. "/.config/meowrch/bin"

local function menu(name)
	return "bash " .. meowrch_bin .. "/rofi-menus/" .. name
end

-- Keep Super + Shift + W reserved for the global shell selector.
wahrwelt.bind_exec(
	"SUPER + SHIFT + V",
	menu("clipboard-manager.sh"),
	{ description = "Open Meowrch clipboard history" }
)
wahrwelt.bind_exec("SUPER + SHIFT + P", menu("network-manager.sh"), { description = "Open Meowrch control center" })

require("shell-common-keybinds")
