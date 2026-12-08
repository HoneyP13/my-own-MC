class_name UseRemainderComponent
extends ItemComponent
## What is left behind after the item is used up (a bowl after stew, a bucket after milk).

@export var item: StringName
@export var count: int = 1


func get_id() -> StringName:
	return &"use_remainder"
