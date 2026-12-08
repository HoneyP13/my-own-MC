class_name RemoveEffectsConsume
extends ConsumeEffect
## Take specific status effects away (milk removes everything, honey removes poison).

@export var effects: Array[MobEffectDef]


func apply(target: Node) -> void:
	if target.has_method("remove_effect"):
		for e in effects:
			target.remove_effect(e)
