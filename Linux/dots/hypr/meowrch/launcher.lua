local wahrwelt = require("lib.wahrwelt")

-- Only close our drun instance, not a clipboard or settings menu.
wahrwelt.bind_exec(
	"SUPER + SUPER_L",
	[[pkill -u "$(id -u)" -f '^([^ ]*/)?(\.rofi-wrapped|rofi) -show drun -theme meowrch$' || rofi -show drun -theme meowrch]],
	{ release = true, description = "Toggle Meowrch application launcher" }
)
