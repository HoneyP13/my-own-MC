extends Node
## Run:  godot --headless --path <project> res://tests/items_test.tscn

var failures := 0

func check(ok: bool, what: String) -> void:
	if ok:
		print("  ok    ", what)
	else:
		failures += 1
		print("  FAIL  ", what)

class FakePlayer extends Node:
	var got := []
	func add_effect(e: EffectInstance) -> void: got.append(e)

func _ready() -> void:
	_run()
	get_tree().quit(1 if failures > 0 else 0)

func _mod(type: StringName, amount: float, op := "add_value", slot := "mainhand") -> AttributeModifier:
	var m := AttributeModifier.new()
	m.type = type; m.amount = amount; m.operation = op; m.slot = slot
	return m

func _run() -> void:
	print("Tags")
	check(ItemDef.Tag.PLANKS == &"#planks" and ItemDef.Tag.HEAD_ARMOR == &"#head_armor", "tag constants are readable names")
	var d := {"#planks": 1}
	check(d.has(&"#planks") and d[&"#planks"] == 1, "String and StringName tags are the same dictionary key")
	var stick := ItemDef.new()
	stick.id = &"stick"
	stick.tags = ["#planks"]
	check(stick.has_tag(ItemDef.Tag.PLANKS) and not stick.has_tag(ItemDef.Tag.LOGS), "has_tag with the constants")
	check(stick.name_text() == "Stick", "name comes from the id when display_name is blank")

	print("Attributes")
	var sword := ItemDef.new()
	sword.id = &"iron_sword"
	var am := AttributeModifiersComponent.new()
	am.modifiers = [_mod(&"attack_damage", 6.0), _mod(&"attack_speed", -2.4)]
	var weapon := WeaponComponent.new()
	var dur := MaxDamageComponent.new()
	dur.max_damage = 250
	sword.components = [am, weapon, dur]
	check(is_equal_approx(sword.attack_damage(), 7.0), "iron sword: base 1 + 6 = 7 damage")
	check(sword.max_durability() == 250 and stick.max_durability() == 0, "durability from the component, 0 without one")
	check(stick.attack_damage() == 1.0, "no modifiers = plain 1 damage")
	var calc := AttributeModifiersComponent.new()
	calc.modifiers = [_mod(&"x", 2.0), _mod(&"x", 0.5, "add_multiplied_base"), _mod(&"x", 0.1, "add_multiplied_total")]
	check(is_equal_approx(calc.total(&"x", "mainhand", 10.0), 19.8), "operations apply in Java's order: (10+2) * 1.5 * 1.1")
	var boots := AttributeModifiersComponent.new()
	boots.modifiers = [_mod(&"armor", 2.0, "add_value", "feet")]
	check(boots.total(&"armor", "feet") == 2.0 and boots.total(&"armor", "head") == 0.0, "a modifier only applies in its slot")
	check(_mod(&"a", 1.0, "add_value", "armor").applies_to("chest") and not _mod(&"a", 1.0, "add_value", "armor").applies_to("mainhand"), "the 'armor' slot group covers the armor slots")

	print("Tool rules (stacked groups)")
	var pick := ItemDef.new()
	pick.id = &"iron_pickaxe"
	var tool := ToolComponent.new()
	tool.default_mining_speed = 1.0
	var r1 := ToolRule.new()
	r1.blocks = [&"#mineable/pickaxe"]
	r1.speed = 6.0
	r1.correct_for_drops = "yes"
	var r2 := ToolRule.new()
	r2.blocks = [&"cobweb"]
	r2.speed = 15.0
	var r3 := ToolRule.new()
	r3.blocks = [&"#incorrect_for_iron_tool"]
	r3.correct_for_drops = "no"
	tool.rules = [r3, r1, r2]
	pick.components = [tool]
	var t := pick.tool()
	check(t.mining_speed(&"stone", [&"#mineable/pickaxe"]) == 6.0, "a block with the tag is mined at that rule's speed")
	check(t.mining_speed(&"cobweb") == 15.0, "a block named directly matches too")
	check(t.mining_speed(&"dirt") == 1.0, "anything else uses the default speed")
	check(t.is_correct_for_drops(&"stone", [&"#mineable/pickaxe"]) and not t.is_correct_for_drops(&"dirt"), "correct_for_drops follows the rules")
	check(not t.is_correct_for_drops(&"obsidian", [&"#mineable/pickaxe", &"#incorrect_for_iron_tool"]), "the first matching rule with a value wins (a rule listed earlier can veto)")
	check(t.mining_speed(&"obsidian", [&"#incorrect_for_iron_tool", &"#mineable/pickaxe"]) == 6.0, "a rule with no speed doesn't stop later rules from setting one")

	print("Effects and consumables")
	var speed := MobEffectDef.new()
	speed.id = &"speed"; speed.category = "beneficial"
	ResourceSaver.save(speed, "user://tmp_speed.tres")
	speed = load("user://tmp_speed.tres")
	var inst := EffectInstance.new()
	inst.effect = speed; inst.duration_ticks = 200; inst.amplifier = 1
	var ap := ApplyEffectsConsume.new()
	ap.effects = [inst]
	var cons := ConsumableComponent.new()
	cons.on_consume_effects = [ap, ClearEffectsConsume.new(), PlaySoundConsume.new()]
	var food := FoodComponent.new()
	food.nutrition = 4; food.saturation = 9.6
	var apple := ItemDef.new()
	apple.id = &"golden_apple"
	apple.components = [food, cons]
	check(apple.is_food() and apple.food().nutrition == 4 and not sword.is_food(), "is_food comes from having a FoodComponent")
	check(inst.seconds() == 10.0, "20 ticks = 1 second")
	var fp := FakePlayer.new()
	add_child(fp)
	apple.get_component(ConsumableComponent).finish(fp)
	check(fp.got.size() == 1 and fp.got[0].effect.id == &"speed" and fp.got[0].amplifier == 1, "consuming applies its effects to the consumer")
	check(cons.on_consume_effects[1] is ClearEffectsConsume and cons.on_consume_effects[2] is PlaySoundConsume, "one list holds different kinds of entry")

	print("Saving an item to a .tres file")
	var all := ItemDef.new()
	all.id = &"test_everything"
	all.tags = ["#swords", "#planks"]
	all.components = [am, weapon, dur, tool, food, cons]
	check(ResourceSaver.save(all, "user://tmp_item.tres") == OK, "saved")
	var back: ItemDef = ResourceLoader.load("user://tmp_item.tres", "", ResourceLoader.CACHE_MODE_IGNORE)
	check(back.components.size() == 6 and back.get_component(ToolComponent).rules.size() == 3, "components and their nested rule lists survive")
	check(back.get_component(ToolComponent).rules[1].blocks[0] == &"#mineable/pickaxe" and back.tool().mining_speed(&"cobweb") == 15.0, "and still work")
	check(back.get_component(ConsumableComponent).on_consume_effects[0].effects[0].effect.id == &"speed", "an effect reference is kept")
	check(back.tags == ["#swords", "#planks"], "string tags survive")
	print("    (first lines of the saved file:)")
	var f := FileAccess.open("user://tmp_item.tres", FileAccess.READ)
	var lines := f.get_as_text().split("\n")
	for i in mini(14, lines.size()):
		print("      ", lines[i])

	print("Components on a single stack")
	var stack := {"id": &"iron_sword", "count": 1}
	check(ItemStacks.get_component(stack, sword, DamageComponent) == null, "no damage yet")
	check(ItemStacks.get_component(stack, sword, MaxDamageComponent) != null, "a stack without its own copy falls back to the item's")
	var dmg := DamageComponent.new()
	dmg.damage = 12
	ItemStacks.set_component(stack, dmg)
	check((ItemStacks.get_component(stack, sword, DamageComponent) as DamageComponent).damage == 12, "this stack remembers its damage")
	var bytes := var_to_bytes(stack)       # what a save file does
	var reloaded: Dictionary = bytes_to_var(bytes)
	check((ItemStacks.get_component(reloaded, sword, DamageComponent) as DamageComponent).damage == 12, "and it survives being saved")
	var other := {"id": &"iron_sword", "count": 1}
	check(not ItemStacks.same_kind(stack, other) and ItemStacks.same_kind(other, {"id": &"iron_sword", "count": 3}), "stacks with different damage don't merge")
	ItemStacks.remove_component(other, MaxDamageComponent)
	check(ItemStacks.get_component(other, sword, MaxDamageComponent) == null, "a stack can drop a component its item has by default")
	ItemStacks.reset_component(other, MaxDamageComponent)
	check(ItemStacks.get_component(other, sword, MaxDamageComponent) != null and not other.has("components"), "and get it back")

	print("Banner patterns (a stacked group on a stack)")
	var banner := {"id": &"white_banner", "count": 1}
	var bp := BannerPatternsComponent.new()
	for pair in [["stripe_left", "red"], ["creeper", "black"]]:
		var layer := BannerLayer.new()
		layer.pattern = pair[0]
		layer.color = pair[1]
		bp.layers.append(layer)
	ItemStacks.set_component(banner, bp)
	var restored := ItemStacks.get_component(bytes_to_var(var_to_bytes(banner)), null, BannerPatternsComponent) as BannerPatternsComponent
	check(restored != null and restored.layers.size() == 2 and restored.layers[1].pattern == &"creeper" and restored.layers[1].color == "black", "two layers, in order, with their colours")
	check(restored.layers[0] is BannerLayer, "and they come back as real BannerLayer records")
	check(ComponentData.from_dict({"type": "NoSuchThing"}) == null, "an unknown saved type is skipped, not a crash")

	print("")
	print("FAILED: %d" % failures if failures > 0 else "ALL PASSED")
