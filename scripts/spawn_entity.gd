class_name SpawnEntity



const PASSIVE_MOBS := {
	&"pig": preload("uid://cklif0t5p80ej"),
	&"pig_baby": preload("uid://cwqv3wfbtpt53"),
	&"chicken": preload("uid://cp4gvss1tri6i"),
	&"chicken_baby": preload("uid://dnmxq0sbwcuot"),
	&"cow": preload("uid://y4kxawccfa18"),
	&"cow_baby": preload("uid://ymrxgdlr7ffj"),
	&"sheep": preload("uid://cu00mooctc7b5"),
	#&"rabbit": preload("yoloyo"),
	#&"rabbit_baby": preload("yoloyo"),
	#&"sheep_baby": preload("yoloyo"),
	#&"cod": preload("yoloyo"),
	#&"salmon": preload("yoloyo"),
	#&"cat": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
}

const NEUTRAL_MOBS := {
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
}

const HOSTILE_MOBS := {
	&"creeper": preload("uid://bbnqxxkrt56m0"),
	&"zombie": preload("uid://b76qcri4gl1we"),
	#&"zombie_baby": preload(""),
	#&"zombie_villager": preload(""),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
	#&"zombie_baby": preload("yoloyo"),
}



static func get_scene(id: StringName) -> PackedScene:
	return HOSTILE_MOBS.merged(NEUTRAL_MOBS.merged(PASSIVE_MOBS))[id]

static func passive_scenes() -> Array[PackedScene]:
	return PASSIVE_MOBS.values()

static func neutral_scenes() -> Array[PackedScene]:
	return NEUTRAL_MOBS.values()

static func hostile_scenes() -> Array[PackedScene]:
	return HOSTILE_MOBS.values()
