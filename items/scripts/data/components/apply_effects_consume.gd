class_name ApplyEffectsConsume
extends ConsumeEffect
## Give the consumer some status effects, each time with this chance.

@export var effects: Array[EffectInstance]
@export_range(0.0, 1.0, 0.01) var probability: float = 1.0


## The consumer needs an `add_effect(EffectInstance)` method; without one nothing happens (and it warns once).
func apply(target: Node) -> void:
	if randf() > probability:
		return
	if not target.has_method("add_effect"):
		push_warning("ApplyEffectsConsume: %s has no add_effect(); effects not applied" % target)
		return
	for e in effects:
		target.add_effect(e)
