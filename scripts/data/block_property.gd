# scripts/data/block_property.gd
class_name BlockProperty
extends Resource

## One state property a block type can have: facing, half, open, powered, hinge...
## `values` is untyped on purpose so booleans stay real bools ([false, true]); BlockStates already stores
## "open" / "lit" as bools, and a StringName like &"false" would be TRUTHY in an `if`.
@export var name: StringName
@export var values: Array = [false, true]
@export var default_index: int = 0

func default_value() -> Variant:
	return values[default_index]

func allows(value: Variant) -> bool:
	return values.has(value)
