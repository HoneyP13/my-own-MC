class_name Commands
extends Node

static func execute_command(input: String, player: Player, world: Node3D):
	var parts := input.substr(1).to_lower().split(" ", false)
	var cmd := parts[0] if parts.size() > 0 else ""
	var arg_1
	match cmd:
		"help":
			if parts.size() == 1:
				player.hud._chat_print("Available commands: /clear, /give, /gamemode, /time, /summon")
			else:
				arg_1 = parts[1] if parts.size() > 1 else ""
				match arg_1:
					"clear":
						player.hud._chat_print("Usage: /clear (clears chat history)")
					"give":
						player.hud._chat_print("Usage: /give(self) [item] [amount]")
					"gamemode":
						player.hud._chat_print("Usage: /gamemode s (survival) / c (creative)")
					_:
						player.hud._chat_print("Unknown command: \"" + cmd + "\"")
		"clear":
			player.hud.chat_history.clear()
		"give":
			var item_id := StringName(parts[1]) if parts.size() > 1 else &""
			if Registry.get_item(item_id) == null:
				player.hud._chat_print("Unknown item: " + str(item_id))
			else:
				var amount := maxi(1, int(parts[2])) if parts.size() > 2 else 1
				player.inv.add_item(item_id, amount)
				player.hud._chat_print("Gave %s: %d %s" % [player.username, amount, item_id])
		"gamemode":
			arg_1 = parts[1] if parts.size() > 1 else ""
			match arg_1:
				"c", "creative":
					player.current_gamemode = player.Gamemode.CREATIVE
				"s", "survival":
					player.current_gamemode = player.Gamemode.SURVIVAL
		"time":
			var dn: DayNight = world.day_night
			var sub := parts[1] if parts.size() > 1 else ""
			var val := parts[2] if parts.size() > 2 else ""
			match sub:
				"set":
					var t := -1.0
					match val:
						"sunrise": t = 0.0
						"day": t = 0.06
						"noon": t = 0.25
						"sunset": t = 0.5
						"night": t = 0.56
						"midnight": t = 0.75
						_:
							if val.is_valid_float(): t = float(val)
					if t < 0.0:
						player.hud._chat_print("Usage: /time set sunrise|day|noon|sunset|night|midnight|<0-1>")
					else:
						dn.set_time_fraction(t)
						player.hud._chat_print("Time set to " + dn.get_clock_string())
				"freeze":
					dn.paused = not dn.paused
					player.hud._chat_print("Time is " + ("frozen" if dn.paused else "running"))
				_:
					player.hud._chat_print("Day %d, %s. Usage: /time set <value> | /time freeze" % [dn.day_count + 1, dn.get_clock_string()])
		"summon":
			var mob_name := StringName(parts[1]) if parts.size() > 1 else &""
			var spawned = world.spawn_mob(mob_name, player.global_position + player.get_look_direction() * 4.0)
			player.hud._chat_print("Unknown mob: " + str(mob_name) if spawned == null else "Summoned " + str(mob_name))
		_:
			player.hud._chat_print("Unknown command: \"/" + cmd + "\"")
