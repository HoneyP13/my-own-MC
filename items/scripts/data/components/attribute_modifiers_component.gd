class_name AttributeModifiersComponent
extends ItemComponent
## Everything an item changes about its holder or wearer: weapon damage, armor points, speed...

@export var modifiers: Array[AttributeModifier]


func get_id() -> StringName:
	return &"attribute_modifiers"


## The final value of `attribute` for something starting at `base`, using the same order of operations as Java:
## add all "add_value", then multiply by (1 + sum of "add_multiplied_base"), then multiply by each (1 + "add_multiplied_total").
func total(attribute: StringName, where := "mainhand", base := 0.0) -> float:
	var value := base
	var base_mult := 0.0
	var total_mults: Array[float] = []
	for m in modifiers:
		if m == null or m.type != attribute or not m.applies_to(where):
			continue
		match m.operation:
			"add_value": value += m.amount
			"add_multiplied_base": base_mult += m.amount
			"add_multiplied_total": total_mults.append(m.amount)
	value *= 1.0 + base_mult
	for t in total_mults:
		value *= 1.0 + t
	return value


func has_attribute(attribute: StringName, where := "mainhand") -> bool:
	for m in modifiers:
		if m != null and m.type == attribute and m.applies_to(where):
			return true
	return false
