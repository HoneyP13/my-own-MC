class_name ConsumeEffect
extends ComponentData
## One thing that happens when an item is consumed. This is a BASE class: make a subclass per kind of effect and
## the inspector offers each one when you add an element to ConsumableComponent.on_consume_effects. That is how a
## list can hold different kinds of entries, each with its own fields.


## `target` is whatever consumed the item (normally the Player). Override in subclasses.
func apply(_target: Node) -> void:
	pass
