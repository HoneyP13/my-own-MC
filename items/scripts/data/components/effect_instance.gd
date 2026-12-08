class_name EffectInstance
extends ComponentData
## "This effect, for this long, at this strength": one entry in a food's effects or a potion.

@export var effect: MobEffectDef
## 20 ticks = 1 second. -1 = lasts until removed.
@export var duration_ticks: int = 600
## 0 = level I, 1 = level II...
@export var amplifier: int = 0
@export var ambient: bool = false
@export var show_particles: bool = true
@export var show_icon: bool = true


func seconds() -> float:
	return -1.0 if duration_ticks < 0 else duration_ticks / 20.0
