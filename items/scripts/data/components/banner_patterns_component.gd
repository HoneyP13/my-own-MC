class_name BannerPatternsComponent
extends ItemComponent
## The patterns on a banner, bottom layer first. This belongs on a STACK, not on the "banner" ItemDef: every banner
## you craft looks different. (Put one on the ItemDef only for a banner that always has the same design.)

@export var layers: Array[BannerLayer]


func get_id() -> StringName:
	return &"banner_patterns"
