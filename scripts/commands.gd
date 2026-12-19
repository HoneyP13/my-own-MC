class_name Commands
extends Node

## Commands that change the game, so log_admin_commands tells the other players about them.
const ADMIN_COMMANDS := ["give", "gamemode", "time", "summon", "gamerule", "tick"]


## "It worked" messages. They obey the send_command_feedback rule. Errors and usage hints always show.
static func _feedback(player: Player, world: Node3D, line: String) -> void:
	if world.rules.send_command_feedback:
		player.hud._chat_print(line)


static func execute_command(input: String, player: Player, world: Node3D):
	var parts := input.substr(1).to_lower().split(" ", false)
	var cmd := parts[0] if parts.size() > 0 else ""
	var arg_1
	match cmd:
		"help":
			if parts.size() == 1:
				player.hud._chat_print("Available commands: /clear, /give, /gamemode, /time, /summon, /gamerule, /tick, /weather")
			else:
				arg_1 = parts[1] if parts.size() > 1 else ""
				match arg_1:
					"clear":
						player.hud._chat_print("Usage: /clear (clears chat history)")
					"give":
						player.hud._chat_print("Usage: /give(self) [item] [amount]")
					"gamemode":
						player.hud._chat_print("Usage: /gamemode s (survival) / c (creative)")
					"gamerule":
						player.hud._chat_print("Usage: /gamerule <rule> [value]. randomTickSpeed and random_tick_speed both work")
					"weather":
						player.hud._chat_print("Usage: /weather clear|rain|thunder [seconds]")
					"tick":
						player.hud._chat_print("Usage: /tick query | rate <n> | freeze | unfreeze | step [n]")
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
				_feedback(player, world, "Gave %s: %d %s" % [player.username, amount, item_id])
		"gamemode":
			arg_1 = parts[1] if parts.size() > 1 else ""
			match arg_1:
				"c", "creative":
					player.current_gamemode = player.Gamemode.CREATIVE
					_feedback(player, world, "Set own game mode to Creative")
				"s", "survival":
					player.current_gamemode = player.Gamemode.SURVIVAL
					_feedback(player, world, "Set own game mode to Survival")
				_:
					player.hud._chat_print("Usage: /gamemode s (survival) / c (creative)")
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
						_feedback(player, world, "Time set to " + dn.get_clock_string())
				"freeze":
					# The clock freezing IS the advance_time rule: one switch, so /time freeze and
					# /gamerule advance_time can never disagree. World._process copies it onto dn.paused.
					world.rules.set_rule(&"advance_time", not world.rules.advance_time)
					_feedback(player, world, "Time is " + ("running" if world.rules.advance_time else "frozen"))
				_:
					player.hud._chat_print("Day %d, %s. Usage: /time set <value> | /time freeze" % [dn.day_count + 1, dn.get_clock_string()])
		"summon":
			var mob_name := StringName(parts[1]) if parts.size() > 1 else &""
			var spawned = world.spawn_mob(mob_name, player.global_position + player.get_look_direction() * 4.0)
			if spawned == null:
				player.hud._chat_print("Unknown mob: " + str(mob_name))
			else:
				_feedback(player, world, "Summoned " + str(mob_name))
		"gamerule":
			_gamerule(parts, player, world)
		"tick":
			_tick(parts, player, world)
		"weather":
			var kind := parts[1] if parts.size() > 1 else ""
			var secs := float(parts[2]) if parts.size() > 2 and parts[2].is_valid_float() else -1.0
			match kind:
				"clear": world.weather.set_clear(secs)
				"rain": world.weather.set_rain(secs)
				"thunder": world.weather.set_thunder(secs)
				_:
					player.hud._chat_print("Usage: /weather clear|rain|thunder [seconds]")
					return
			_feedback(player, world, "Weather set to " + kind)
		"kill":
			var target := parts[1] if parts.size() > 1 else ""
			match target:
				"@e":
					for e in world.entities:
						if e is Mob:
							(e as Mob)._die()
							_feedback(player, world, "Killed " + str(e.mob_id))
						if e is DroppedItem:
							(e as DroppedItem).queue_free()
							_feedback(player, world, "Killed " + str(e.count) + " " + str(e.item_id))
						world.entities.clear()
				"@s", "@p": player.die()
				_: player.hud._chat_print("Invalid target: " + str(target))
		#"play":
			#var sfx := parts[1] if parts.size() > 1 else ""
		_:
			player.hud._chat_print("Unknown command: \"/" + cmd + "\"")

	if world.rules.log_admin_commands and cmd in ADMIN_COMMANDS:
		for other in world.players:
			if other != player:
				other.hud._chat_print("[%s: %s]" % [player.username, input])


static func _gamerule(parts: PackedStringArray, player: Player, world: Node3D) -> void:
	var rules: GameRule = world.rules
	if parts.size() < 2:
		player.hud._chat_print("Usage: /gamerule <rule> [value]")
		return
	var rule := rules.find_rule(parts[1])
	if rule == &"":
		player.hud._chat_print("Unknown game rule: " + parts[1])
		return
	if parts.size() == 2:
		player.hud._chat_print("Game rule %s is currently set to: %s" % [rule, str(rules.get(rule)).to_lower()])
		return
	var value = rules.parse_value(rule, parts[2])
	if value == null:
		if typeof(rules.get(rule)) == TYPE_BOOL:
			player.hud._chat_print("%s needs true or false" % rule)
		else:
			var r := rules.range_of(rule)
			player.hud._chat_print("%s needs a whole number from %d to %d" % [rule, r.x, r.y])
		return
	rules.set_rule(rule, value)
	var note := "" if rules.is_implemented(rule) else " (nothing in the game uses this yet)"
	_feedback(player, world, "Game rule %s has been set to: %s%s" % [rule, str(value).to_lower(), note])


static func _tick(parts: PackedStringArray, player: Player, world: Node3D) -> void:
	var ticks: TickManager = world.ticks
	var sub := parts[1] if parts.size() > 1 else "query"
	match sub:
		"query":
			player.hud._chat_print("The game is running at " + ticks.describe())
		"rate":
			if parts.size() < 3 or not parts[2].is_valid_float():
				player.hud._chat_print("Usage: /tick rate <ticks per second>, normally 20")
			else:
				var wanted := float(parts[2])
				var got := ticks.set_rate(wanted)
				var note := "" if is_equal_approx(got, wanted) else " (limited to %.0f..%.0f)" % [ticks.MIN_RATE, ticks.MAX_RATE]
				_feedback(player, world, "Set the tick rate to %.1f per second%s" % [got, note])
		"freeze":
			ticks.set_frozen(true)
			_feedback(player, world, "The game is frozen. Mobs, furnaces and the clock stop; you can still move and build")
		"unfreeze":
			ticks.set_frozen(false)
			_feedback(player, world, "The game is running again")
		"step":
			var n := int(parts[2]) if parts.size() > 2 and parts[2].is_valid_int() else 1
			if ticks.step(n):
				_feedback(player, world, "Stepping %d tick%s" % [maxi(n, 1), "" if n == 1 else "s"])
			else:
				player.hud._chat_print("The game has to be frozen to step. Use /tick freeze first")
		_:
			player.hud._chat_print("Usage: /tick query | rate <n> | freeze | unfreeze | step [n]")
