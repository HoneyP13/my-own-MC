# scripts/data/block_shape_rule.gd
class_name BlockShapeRule
extends Resource

## "When the block's state looks like this, its targeting boxes are these." First matching rule wins.
##
## Boxes use InteractionBoxes' space: origin at the CELL CENTRE (a full cube is AABB(-0.5,-0.5,-0.5, size 1)),
## authored for orientation 0. InteractionBoxes._turned() already rotates them by the cell's orientation,
## so there is deliberately NO rotation here (my first sketch had one and would have turned the boxes twice).
##
## Example, a floor button (6 x 2 x 4 pixels unpressed, 1 pixel thick when pressed):
##   rule 1: when {&"powered": true}   boxes [AABB(Vector3(-0.1875, -0.5, -0.125), Vector3(0.375, 0.0625, 0.25))]
##   rule 2: when {}                    boxes [AABB(Vector3(-0.1875, -0.5, -0.125), Vector3(0.375, 0.125,  0.25))]

@export var when: Dictionary = {}     # property name -> required value; empty = always matches
@export var boxes: Array[AABB]

## `state` is what BlockStates stores (only non-default values); `defaults` fills in the rest.
func matches(state: Dictionary, defaults: Dictionary) -> bool:
	for key in when:
		var have: Variant = state.get(key, defaults.get(key))
		if str(have) != str(when[key]):      # str() so &"north", "north" and true/"true" all compare sanely
			return false
	return true
