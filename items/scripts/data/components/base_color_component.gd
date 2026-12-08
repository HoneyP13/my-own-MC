class_name BaseColorComponent
extends ItemComponent
## The dye colour of a banner or shield's base.

@export_enum("white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray", "light_gray", "cyan", "purple", "blue", "brown", "green", "red", "black") var color: String = "white"


func get_id() -> StringName:
	return &"base_color"
