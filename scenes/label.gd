extends Label

@export var base_scale: float = 1.0
@export var pulse_intensity: float = 0.12 # Lower = subtler bounce (vanilla is 1.0)
@export var pulse_speed: float = 1.5      # Lower = slower bounce (vanilla is 2.0)

func _ready() -> void:
	pivot_offset = size / 2.0

func _process(_delta: float) -> void:
	pivot_offset = size / 2.0
	
	var time_sec: float = Time.get_ticks_msec() / 1000.0
	# Creates the sharp "bounce" curve, scaled by pulse_intensity
	var bounce: float = (1.0 - abs(sin(time_sec * PI * pulse_speed))) * pulse_intensity
	var final_scale: float = base_scale + bounce
	
	scale = Vector2(final_scale, final_scale)
