local wahrwelt = require("lib.wahrwelt")

wahrwelt.bind_exec(
	"SUPER + SHIFT + A",
	"rofi -show drun -theme " .. wahrwelt.home .. "/.config/rofi/themes/meowrch.rasi",
	{ description = "Open Meowrch application launcher" }
)
