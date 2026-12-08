class_name ClearEffectsConsume
extends ConsumeEffect
## Remove every status effect.


func apply(target: Node) -> void:
	if target.has_method("clear_effects"):
		target.clear_effects()
