class_name Mob
extends CharacterBody3D

@export var mob_id: StringName
@export var max_health: int = 1
@export var walking_speed: float = 0
@export var running_speed: float = walking_speed
@export_group("drops", "drop_")
@export var drop_id_1: StringName
@export var drop_chance_1: float = 0
@export var drop_id_2: StringName
@export var drop_chance_2: float = 0
@export var drop_id_3: StringName
@export var drop_chance_3: float = 0
@export var drop_min_xp: float = 0
@export var drop_max_xp: float = 0


@export var behavior: Behavior
@export var model_node: Node3D
@export var head_pivot: Node3D
@export var FL_pivot: Node3D
@export var FR_pivot: Node3D
@export var BL_pivot: Node3D
@export var BR_pivot: Node3D
@export var has_wings := false
@export var LW_pivot: Node3D
@export var RW_pivot: Node3D
@export var base_layer: Array[MeshInstance3D]
@export var outer_layer: Array[MeshInstance3D]


@export var hit_box: CollisionShape3D
@export var eye_level: CollisionShape3D    # only its position is used: see get_eye_position()

@export_group("Sound")
## Sounds come from mob/<sfx_id>/say|hurt|death|attack. Leave empty to use mob_id. A variant can set this
## for itself in VARIANT_RULES below (so a mooshroom can sound different from a cow).
@export var sfx_id: StringName
@export var pitch: float = 1.0

@export_group("Curiosity")
## Passive mobs sometimes stop, turn their head and watch a nearby player for a few seconds.
@export var look_range := 7.0
## Chance that each "maybe look" roll (every 6-16 s) actually starts a stare. 0 turns it off.
@export var look_chance := 0.35

## These only matter for hostile mobs. Leave them at 0 in the scene and the PRESETS below fill them in.
@export_group("Hostile")
@export var attack_damage: int = 0
@export var attack_range: float = 0.0
@export var attack_cooldown: float = 0.0
@export var sight_range: float = 0.0
@export var weapon: StringName
@export var burns_in_daylight := false
@export var explodes := false
@export var fuse_time: float = 0.0
@export var explosion_radius: float = 0.0
@export var can_ride: StringName


@export_group("Variants")
@export var variants: Dictionary[StringName, Texture2D]
## Which key of `variants` this mob wears. Set it BEFORE add_child (the world does, see Mob.pick_variant).
@export var variant: StringName


## ROAM: passive mobs wander. When hurt they FLEE for a while, then go back to ROAM.
enum Behavior { ROAM,
## FLEE: passive mobs wander. When hurt they FLEE for a while, then go back to ROAM.
FLEE,
## HUNT: hostile mobs wander too, but scan for the player. The moment they notice one they CHASE.
HUNT,
## ATTACK: zombies strike on a cooldown; creepers stand still and light their fuse.
ATTACK,
## CHASE: run at the player. Close enough -> ATTACK. Lose them for a few seconds -> back to HUNT.
CHASE,
## FOLLOW: (pets) not written yet, acts like ROAM.
FOLLOW,
## GOTO: (villagers) not written yet either, acts like ROAM.
GOTO }

## Stats for the hostile mobs, keyed by mob_id. They fill in only what the scene left at 0, so
## anything you set on the scene itself wins. `behavior` is always forced to HUNT for these.
const PRESETS := {
	&"zombie": {
		"max_health": 20, "walking_speed": 1.8, "running_speed": 3.1,
		"attack_damage": 3, "attack_range": 1.7, "attack_cooldown": 1.0,
		"sight_range": 18.0, "burns_in_daylight": true,
	},
	&"creeper": {
		"max_health": 20, "walking_speed": 2.0, "running_speed": 3.0,
		"attack_range": 3.0, "sight_range": 16.0,
		"explodes": true, "fuse_time": 1.5, "explosion_radius": 3.0,
	},
}

const PATH_PRESETS := {
	&"default":  {"height": 2},
	&"zombie":   {"can_swim": true, "max_drop": 3, "max_nodes": 600},
	&"creeper":  {"max_drop": 3},
	&"villager": {"max_drop": 2, "water_cost": 12.0},
}
## Where each variant lives and what makes it different. Everything is optional.
##   "biomes": only spawns in these biomes. Leave out = can spawn anywhere (the "generic" pool).
##   "weight": how common it is within its pool (default 1).
##   anything else is a property of Mob that gets overwritten: sfx_id, max_health, walking_speed, drop_id_1 ...
## If the biome matches at least one variant's "biomes" list, ONLY those are considered there; otherwise the
## generic ones are. Biome names must match what generator.biome_at() returns (the Biome: text in your F3 screen).
## A variant that isn't listed here never spawns by itself, but /summon can still ask for it by name.
const VARIANT_RULES := {
	&"cow": {
		&"temperate": {"weight": 10},
		&"cold": {"biomes": [&"taiga", &"snowy_plains", &"snowy_taiga"]},
		&"warm": {"biomes": [&"desert", &"savanna", &"badlands"]},
		&"mooshroom_red": {"biomes": [&"mushroom_fields"], "weight": 9, "sfx_id": &"mooshroom"},
		&"mooshroom_brown": {"biomes": [&"mushroom_fields"], "weight": 1, "sfx_id": &"mooshroom"},
	},
	# Same idea for the others. Rename the keys to whatever your scene's `variants` dictionary uses:
	&"sheep": {&"white": {"weight": 81.8}, &"black": {"weight": 5}, &"gray": {"weight": 5}, &"light_gray": {"weight": 5}, &"brown": {"weight": 3}, &"pink": {"weight": 0.2}},
	&"pig": {&"temperate": {"weight": 10}, &"cold": {"biomes": [&"taiga", &"snowy_plains"]}, &"warm": {"biomes": [&"desert", &"savanna"]}},
	&"chicken": {&"temperate": {"weight": 10}, &"cold": {"biomes": [&"taiga", &"snowy_plains"]}, &"warm": {"biomes": [&"desert", &"savanna"]}},
	&"bogged": {&"default": {"biomes": [&"swamp"]}},
	&"spider": {&"default": {"weight": 10}, &"cave": {"biomes": [&"caves"]}},
	&"skeleton": {&"default": {"weight": 10}, &"wither": {"weight": 0}},
	&"zombie": {&"default": {"weight": 10}, &"frostbite": {"biomes": [&"taiga", &"snowy_plains"]}, &"husk": {"biomes": [&"desert", &"savanna"]}, &"drowned": {"biomes": [&"deep_sea", &"dead_sea"]}},
	&"villager": {&"plains": {"weight": 10}, &"snowy": {"biomes": [&"snowy_plains"]}, &"taiga": {"biomes": [&"taiga"]}, &"desert": {"biomes": [&"desert"]}, &"swamp": {"biomes": [&"swamp"]}, &"jungle": {"biomes": [&"jungle"]}, &"savanna": {"biomes": [&"savanna"]}},
	&"villager_baby": {&"plains": {"weight": 1}, &"snowy": {"biomes": [&"snowy_plains"]}, &"taiga": {"biomes": [&"taiga"]}, &"desert": {"biomes": [&"desert"]}, &"swamp": {"biomes": [&"swamp"]}, &"jungle": {"biomes": [&"jungle"]}, &"savanna": {"biomes": [&"savanna"]}},
	&"zombie_villager": {&"plains": {"weight": 10}, &"snowy": {"biomes": [&"snowy_plains"]}, &"taiga": {"biomes": [&"taiga"]}, &"desert": {"biomes": [&"desert"]}, &"swamp": {"biomes": [&"swamp"]}, &"jungle": {"biomes": [&"jungle"]}, &"savanna": {"biomes": [&"savanna"]}},
	&"zombie_villager_baby": {&"plains": {"weight": 1}, &"snowy": {"biomes": [&"snowy_plains"]}, &"taiga": {"biomes": [&"taiga"]}, &"desert": {"biomes": [&"desert"]}, &"swamp": {"biomes": [&"swamp"]}, &"jungle": {"biomes": [&"jungle"]}, &"savanna": {"biomes": [&"savanna"]}},
	&"bee": {
		&"default": {"biomes": [&"plains"], "weight": 1},
		&"angry": {"attack_damage": 1,"behavior": Behavior.CHASE},
		&"nectar": {"goto_target": "assigned_beehive","behavior": Behavior.GOTO},
		&"angry_nectar": {"attack_damage": 1,"behavior": Behavior.CHASE},
	},
}

var _agent: PathAgent
var _flee_goal := Vector3.ZERO

const FLEE_TIME := 15.0
const FORGET_TIME := 5.0    # how long a chasing mob keeps going after it loses sight of you

var goto_target: Vector3

var no_ai := false

var health : int
var hostile := false
var _dir := Vector3.ZERO
var _timer := 0.0
var _knockback := Vector3.ZERO
var _lava_timer := 0.0
var _flee_from := Vector3.ZERO
var _flee_timer := 0.0
var _attack_timer := 0.0
var _sight_timer := 0.0
var _sees_player := false
var _lost_timer := 0.0
var _burn_timer := 1.0
var _fuse := -1.0    # < 0 means "not lit"

static var _all: Array[Mob] = []    # every live mob, so separation doesn't have to ask the scene tree each frame
var _body_radius := 0.4
var _excepted := {}                 # instance ids of players this mob ignores in the physics engine
var _exc_timer := 0.0
var _stuck_timer := 0.0
var _look_cooldown := randf_range(4.0, 10.0)
var _look_time := 0.0
var _look_target: Player = null
@onready var world := get_parent()


static func is_hostile_id(id: StringName) -> bool:
	return PRESETS.has(id)


func _ready() -> void:
	_apply_variant()    # first, so a variant's stats win over the scene's but the hostile PRESETS still fill gaps
	_apply_preset()
	health = max_health
	collision_layer = 2   # mobs live on layer 2 so attack rays can target only them
	collision_mask = 1    # and they collide with terrain
	add_to_group("mobs")
	if hostile:
		add_to_group("hostile")
	if running_speed <= 0.0:
		running_speed = walking_speed * 1.6
	_agent = PathAgent.new(PathProfile.from_dict(PATH_PRESETS.get(mob_id, PATH_PRESETS[&"default"])))
	_measure_body()
	_all.append(self)
	_sync_player_exceptions(0.0)


func _exit_tree() -> void:
	_all.erase(self)

func find_nearest_player() -> Node:
	var best: Node = null
	var best_d := INF
	for p in get_tree().get_nodes_in_group(&"players"):
		var d := _flat_vector_to(p).length()   # adjust to whatever _flat_vector_to returns
		if d < best_d: best_d = d; best = p
	return best

func _apply_preset() -> void:
	if not PRESETS.has(mob_id):
		hostile = behavior == Behavior.HUNT or behavior == Behavior.CHASE or behavior == Behavior.ATTACK
		return
	hostile = true
	behavior = Behavior.HUNT
	var preset: Dictionary = PRESETS[mob_id]
	for key: String in preset:
		if not get(key):    # 0, 0.0 and false all count as "scene didn't set this"
			set(key, preset[key])
	# Scenes tend to copy walking_speed into running_speed, which would make a mob chase you no
	# faster than it wanders. For hostile mobs, "running <= walking" is treated as "not set".
	if running_speed <= walking_speed and preset.has("running_speed"):
		running_speed = maxf(preset["running_speed"], walking_speed * 1.5)

var _say_timer := randf_range(4.0, 12.0)

func _physics_process(delta: float) -> void:
	if no_ai: return
	if global_position.y < -64.0: queue_free(); return
	if not world.ticks.running: return   # /tick freeze: mobs stand perfectly still
	var all_paused := true
	for p in get_tree().get_nodes_in_group(&"players"):
		if not p.is_game_paused: all_paused = false
	if all_paused: return
	_say_timer -= delta
	if _say_timer <= 0.0:
		_say_timer = randf_range(6.0, 16.0)
		Sfx.play_at(_sfx_path("say"), global_position + Vector3.UP, world, -4.0)
	if not is_on_floor(): velocity += get_gravity() * delta
	_sync_player_exceptions(delta)
	var push := _soft_push()
	_attack_timer -= delta
	_check_cramming(delta)
	_agent.needs_jump = false

	# A player who can't be hurt (creative, flying, dead) is not a target. Give up at once, otherwise
	# CHASE and ATTACK would hand the mob back and forth every frame while it stands next to them.
	if (behavior == Behavior.CHASE or behavior == Behavior.ATTACK) and not _can_target(find_nearest_player()):
		_cancel_fuse()
		behavior = Behavior.HUNT
		_sees_player = false

	var speed := walking_speed
	var face_target := Vector3.ZERO    # where to look when standing still (attacking)
	match behavior:
		Behavior.FLEE:
			speed = running_speed
			_flee_timer -= delta
			if _flat_dist_to(_flee_goal) < 2.0:    # arrived: pick another point further on
				var away := global_position - _flee_from
				away.y = 0.0
				_flee_goal = global_position + away.normalized() * 12.0
			_dir = _agent.steer(self, _flee_goal, delta, 1.5)
			if _flee_timer <= 0.0:
				behavior = Behavior.ROAM
		Behavior.CHASE:
			speed = running_speed
			var target := find_nearest_player()
			var to_player := _flat_vector_to(target)
			_dir = _agent.steer(self, target.global_position, delta, maxf(_reach() - 0.5, 0.5))
			_update_awareness(delta, target)
			if _lost_timer <= 0.0:
				behavior = Behavior.HUNT
			elif to_player.length() < _reach() and _vertical_gap(target) < 1.6:
				behavior = Behavior.ATTACK
		Behavior.ATTACK:
			_dir = Vector3.ZERO
			face_target = _flat_vector_to(find_nearest_player())
			_update_awareness(delta, find_nearest_player())
			var close := face_target.length() < _reach() * 1.4 and _vertical_gap(find_nearest_player()) < 1.8
			if not _can_target(find_nearest_player()) or not close:
				_cancel_fuse()
				behavior = Behavior.CHASE
			elif explodes:
				_tick_fuse(delta)
			elif _attack_timer <= 0.0:
				_melee(find_nearest_player())
		Behavior.FOLLOW:
			var owner_node := find_nearest_player()
			if _flat_vector_to(owner_node).length() > 4.0:
				speed = running_speed
				_dir = _agent.steer(self, owner_node.global_position, delta, 3.0)
			else:
				_dir = Vector3.ZERO
		Behavior.GOTO:
			_dir = _agent.steer(self, goto_target, delta, 1.0)
			if _flat_dist_to(goto_target) < 1.5: behavior = Behavior.ROAM
		_:    # ROAM, HUNT
			if _look_time > 0.0 and is_instance_valid(_look_target):
				# Stopped to stare at the player. The head does the looking (see _update_head); the
				# body only turns if the head would have to twist too far.
				_look_time -= delta
				_dir = Vector3.ZERO
				var to_look := _flat_vector_to(_look_target)
				if absf(angle_difference(rotation.y, atan2(-to_look.x, -to_look.z))) > 1.0:
					face_target = to_look
			else:
				_look_target = null
				_wander(delta)
				if not hostile: _maybe_start_looking(delta)
			if hostile:
				_update_awareness(delta, find_nearest_player())
				if _sees_player:
					behavior = Behavior.CHASE
					_lost_timer = FORGET_TIME

	_dir = _avoid_hazards(_dir)    # no walking into water (unless it swims), lava, or off tall drops while wandering
	velocity.x = _dir.x * speed + _knockback.x + push.x
	velocity.z = _dir.z * speed + _knockback.z + push.z
	_knockback = _knockback.move_toward(Vector3.ZERO, 20.0 * delta)
	if _dir != Vector3.ZERO:
		rotation.y = lerp_angle(rotation.y, atan2(-_dir.x, -_dir.z), minf(delta * 8.0, 1.0))
		if is_on_floor() and (is_on_wall() or _agent.needs_jump): velocity.y = 8.0  # hop up one block
	elif face_target != Vector3.ZERO:
		rotation.y = lerp_angle(rotation.y, atan2(-face_target.x, -face_target.z), minf(delta * 10.0, 1.0))
	_animate_legs(delta)
	_update_head(delta)
	move_and_slide()
	_stuck_timer -= delta
	if _stuck_timer <= 0.0:
		_stuck_timer = 0.5
		_unstick()
	if world.fluid_at(global_position) == &"lava":
		_lava_timer -= delta
		if _lava_timer <= 0.0:
			_lava_timer = 0.5
			hurt(2, global_position)
	if world.fluid_at(global_position) == &"water": velocity.y = 4.0
	if burns_in_daylight: _burn_in_sun(delta)


var _cram_timer := randf()   # staggered, so mobs don't all check on the same frame

## Too many bodies in the same spot hurt (6 damage) once there are max_entity_cramming others. 0 turns it off.
## Your mobs only collide with terrain, so they really can pile up inside each other.
func _check_cramming(delta: float) -> void:
	var limit: int = world.rules.max_entity_cramming
	if limit <= 0: return
	_cram_timer -= delta
	if _cram_timer > 0.0: return
	_cram_timer = 0.5
	var others := 0
	for group in [&"mobs", &"players"]:
		for e: Node3D in get_tree().get_nodes_in_group(group):
			if e != self and _flat_dist_to(e.global_position) < 0.6 and absf(e.global_position.y - global_position.y) < 1.0:
				others += 1
	if others >= limit:
		_apply_damage(6, global_position, false)



func _flat_dist_to(p: Vector3) -> float: return Vector2(p.x - global_position.x, p.z - global_position.z).length()

func _wander(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = randf_range(1.5, 4.0)
		if randf() < 0.4:
			_dir = Vector3.ZERO
		else:
			var a := randf() * TAU
			_dir = Vector3(cos(a), 0, sin(a))


# --- Variants ------------------------------------------------------------------------

## Chooses a variant for a new mob from VARIANT_RULES. `available` is the mob's `variants.keys()`.
## Returns &"" when there's nothing to choose (the mob keeps the skin its scene came with).
static func pick_variant(id: StringName, biome: StringName, available: Array) -> StringName:
	var rules: Dictionary = VARIANT_RULES.get(id, {})
	var specific: Array = []
	var generic: Array = []
	for v in rules:
		if not available.has(v): continue
		var biomes: Array = rules[v].get("biomes", [])
		if biomes.is_empty(): generic.append(v)
		elif biomes.has(biome): specific.append(v)
	var pool := specific if not specific.is_empty() else generic
	if pool.is_empty(): return &""
	var total := 0.0
	for v in pool: total += float(rules[v].get("weight", 1.0))
	var roll := randf() * total
	for v in pool:
		roll -= float(rules[v].get("weight", 1.0))
		if roll <= 0.0: return v
	return pool.back()


func _apply_variant() -> void:
	if variant == &"": return
	var rules: Dictionary = VARIANT_RULES.get(mob_id, {}).get(variant, {})
	for key in rules:
		if key == "weight" or key == "biomes": continue
		if key in self: set(key, rules[key])
	if variants.has(variant) and model_node != null:
		if mob_id != &"sheep": EntitySkin.apply(self, variants[variant])
		else: EntitySkin.apply(self, variants[variant], variant)


func _sfx_path(sound: String) -> String:
	return "mob/%s/%s" % [sfx_id if sfx_id != &"" else mob_id, sound]


# --- Eyes and head ----------------------------------------------------------------------

## Where this mob's eyes are. Uses the `eye` shape's position, so each scene decides its own eye height.
func get_eye_position() -> Vector3:
	if eye_level != null: return eye_level.global_position
	return global_position + Vector3.UP * 1.5


func _maybe_start_looking(delta: float) -> void:
	_look_cooldown -= delta
	if _look_cooldown > 0.0: return
	_look_cooldown = randf_range(6.0, 16.0)
	if look_chance <= 0.0 or randf() > look_chance: return
	var p := find_nearest_player() as Player
	if p == null or p.is_dead or _flat_vector_to(p).length() > look_range: return
	_look_target = p
	_look_time = randf_range(2.0, 5.0)


## Turns head_pivot toward whoever the mob is watching (a staring animal, or the player a hostile is
## chasing) and eases it back to straight ahead otherwise.
func _update_head(delta: float) -> void:
	if head_pivot == null: return
	var target: Player = null
	if behavior == Behavior.CHASE or behavior == Behavior.ATTACK:
		target = find_nearest_player() as Player
	elif _look_time > 0.0:
		target = _look_target
	var pitch := 0.0
	var yaw := 0.0
	if target != null and is_instance_valid(target):
		# The player's eye, in the head's parent space. The model faces -Z, same as rotation.y above.
		var v: Vector3 = head_pivot.get_parent().global_transform.affine_inverse() * target.get_eye_position() - head_pivot.position
		yaw = clampf(atan2(-v.x, -v.z), -1.2, 1.2)
		pitch = clampf(atan2(v.y, Vector2(v.x, v.z).length()), -0.6, 0.6)
	var k := minf(delta * 6.0, 1.0)
	head_pivot.rotation.y = lerp_angle(head_pivot.rotation.y, yaw, k)
	head_pivot.rotation.x = lerp_angle(head_pivot.rotation.x, pitch, k)


# --- Soft collisions -------------------------------------------------------------------------
# Mobs don't physically collide with each other (mask = terrain only) or with players (collision
# exceptions below). Instead overlapping bodies nudge each other apart through `velocity`, and
# move_and_slide() still stops that velocity at walls, so nothing can be shoved into a block.

const PLAYER_RADIUS := 0.35
const PUSH_SPEED := 2.5    # blocks/sec at full overlap

func _measure_body() -> void:
	if hit_box == null: return
	if hit_box.shape is BoxShape3D:
		var s: Vector3 = hit_box.shape.size
		_body_radius = maxf(s.x, s.z) * 0.5
	elif hit_box.shape is CapsuleShape3D or hit_box.shape is CylinderShape3D or hit_box.shape is SphereShape3D:
		_body_radius = hit_box.shape.radius


func _soft_push() -> Vector3:
	var push := Vector3.ZERO
	var here := global_position
	for other in _all:
		if other == self or other._dead or not is_instance_valid(other): continue
		push += _push_from(here, other.global_position, other._body_radius)
	for p in get_tree().get_nodes_in_group(&"players"):
		push += _push_from(here, p.global_position, PLAYER_RADIUS)
	return push.limit_length(PUSH_SPEED)


func _push_from(here: Vector3, there: Vector3, other_radius: float) -> Vector3:
	var away := here - there
	if absf(away.y) > 1.0: return Vector3.ZERO    # one is above the other, not beside it
	away.y = 0.0
	var reach := _body_radius + other_radius
	var d := away.length()
	if d >= reach: return Vector3.ZERO
	if d < 0.001: away = Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)    # exactly on top: pick a side
	return away.normalized() * (reach - d) / reach * PUSH_SPEED


## Players live on the same physics layer as terrain, so the mask can't exclude them. Ignore them by body.
func _sync_player_exceptions(delta: float) -> void:
	_exc_timer -= delta
	if _exc_timer > 0.0: return
	_exc_timer = 1.0    # also catches players who drop in later
	for p in get_tree().get_nodes_in_group(&"players"):
		if p is PhysicsBody3D and not _excepted.has(p.get_instance_id()):
			add_collision_exception_with(p)
			_excepted[p.get_instance_id()] = true


## Safety net: if a mob ever ends up inside a block, lift it to the first free spot above.
func _unstick() -> void:
	var cell := Vector3i(floori(global_position.x), floori(global_position.y + 0.5), floori(global_position.z))
	if not world.is_solid_at(cell): return
	for k in range(1, 5):
		var c := cell + Vector3i(0, k, 0)
		if not world.is_solid_at(c) and not world.is_solid_at(c + Vector3i.UP):
			global_position.y = float(c.y) + 0.01
			velocity.y = 0.0
			return


# --- Hazards ------------------------------------------------------------------------------

func _can_swim() -> bool:
	return _agent.profile.can_swim


## Filters the direction a mob wants to walk. Water (unless it swims) and lava are never stepped into,
## wandering mobs also won't walk off a drop bigger than their path profile's max_drop, and a mob that
## is already in water heads for the nearest dry spot.
func _avoid_hazards(dir: Vector3) -> Vector3:
	var wandering := behavior == Behavior.ROAM or behavior == Behavior.HUNT
	if not _can_swim() and world.fluid_at(global_position + Vector3.UP * 0.2) == &"water":
		return _dir_toward_dry(dir)
	if dir == Vector3.ZERO or _step_is_safe(dir, wandering): return dir
	for a in [0.7, -0.7, 1.4, -1.4, 2.1, -2.1]:    # try turning away from the hazard
		var alt := dir.rotated(Vector3.UP, a)
		if _step_is_safe(alt, wandering): return alt
	return Vector3.ZERO


func _step_is_safe(dir: Vector3, check_drop: bool) -> bool:
	var ahead := global_position + dir * (_body_radius + 0.5)
	for dy in [0.2, -0.5]:    # a fluid at foot height, and a fluid where the ground would be
		var f: StringName = world.fluid_at(ahead + Vector3.UP * dy)
		if f == &"lava" or (f == &"water" and not _can_swim()): return false
	if check_drop:
		var cell := Vector3i(floori(ahead.x), floori(global_position.y + 0.1), floori(ahead.z))
		var max_drop: int = _agent.profile.max_drop
		for k in range(0, max_drop + 1):
			if world.is_solid_at(cell + Vector3i(0, -k - 1, 0)): return true
		return false
	return true


func _dir_toward_dry(fallback: Vector3) -> Vector3:
	for dist in [1.5, 3.0, 5.0]:
		for i in 8:
			var d := Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 8.0)
			var p: Vector3 = global_position + d * dist
			if world.fluid_at(p + Vector3.UP * 0.2) == &"" and world.fluid_at(p + Vector3.DOWN * 0.5) == &"":
				return d
	return fallback


# --- Awareness ----------------------------------------------------------------------

func _reach() -> float:
	return attack_range if attack_range > 0.0 else 1.7


## Attacking someone who can't be hurt (creative mode, flying, already dead) is pointless.
func _can_target(player: Player) -> bool:
	return not player.is_dead and player.can_be_hurt and not player.freeflying


func _flat_vector_to(player: Player) -> Vector3:
	var v := player.global_position - global_position
	v.y = 0.0
	return v


func _vertical_gap(player: Player) -> float:
	return absf(player.global_position.y - global_position.y)


## Looking through walls would be cheating, and a physics ray per mob per frame would be wasteful,
## so check four times a second, and only run the (more expensive) line-of-sight test when the
## player is further away than "right behind you".
func _update_awareness(delta: float, player: Player) -> void:
	_sight_timer -= delta
	if _sight_timer <= 0.0:
		_sight_timer = 0.25
		_sees_player = false
		if _can_target(player):
			var d := global_position.distance_to(player.global_position)
			if d < sight_range:
				_sees_player = d < 6.0 or world.has_line_of_sight(
					get_eye_position(), player.get_eye_position(), player)
		if _sees_player:
			_lost_timer = FORGET_TIME
	_lost_timer -= delta


# --- Hostile actions ----------------------------------------------------------------

func _melee(player: Player) -> void:
	_attack_timer = attack_cooldown if attack_cooldown > 0.0 else 1.0
	Sfx.play_at(_sfx_path("attack"), global_position + Vector3.UP, world)
	player.hurt(attack_damage)
	if player.has_method("apply_knockback"):
		player.apply_knockback((player.global_position - global_position).normalized(), 6.0)


static var _fuse_overlay: StandardMaterial3D

func _tick_fuse(delta: float) -> void:
	if _fuse < 0.0:
		_fuse = fuse_time
		Sfx.play_at("random/fuse", global_position + Vector3.UP, world)
	_fuse -= delta
	var progress := 1.0 - _fuse / maxf(fuse_time, 0.01)    # 0 -> 1 as it nears going off
	model_node.scale = Vector3.ONE * (1.0 + 0.3 * progress)
	if _fuse_overlay == null:
		_fuse_overlay = StandardMaterial3D.new()
		_fuse_overlay.albedo_color = Color(1, 1, 1, 0.55)
		_fuse_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_fuse_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var flash := fmod(progress * 6.0, 1.0) < 0.5    # blinks faster the longer it burns
	for p in model_node.find_children("*", "MeshInstance3D", true, false):
		p.material_overlay = _fuse_overlay if flash else null
	if _fuse <= 0.0:
		_explode()


func _cancel_fuse() -> void:
	if _fuse < 0.0: return
	_fuse = -1.0
	model_node.scale = Vector3.ONE
	for p in model_node.find_children("*", "MeshInstance3D", true, false):
		p.material_overlay = null


func _explode() -> void:
	_dead = true    # so the blast can't "hurt" the creeper that caused it
	set_physics_process(false)
	world.explode(global_position + Vector3.UP * 0.5, explosion_radius, &"mob")
	queue_free()


func _burn_in_sun(delta: float) -> void:
	_burn_timer -= delta
	if _burn_timer > 0.0: return
	_burn_timer = 1.0
	var dn = world.day_night
	if dn == null or not dn.is_daytime(): return
	if world.fluid_at(global_position) == &"water": return    # the water puts you out
	if world.is_sky_exposed(global_position + Vector3.UP * 1.8):
		_apply_damage(1, global_position, false)


# --- Damage ----------------------------------------------------------------------------

func hurt(amount: int, from: Vector3) -> void:
	if _dead: return
	_apply_damage(amount, from, true)
	if _dead: return
	_look_time = 0.0    # stop staring, you've just been hit
	if hostile:
		# Provoked: go straight for whoever hit you, even without line of sight.
		if behavior != Behavior.ATTACK: behavior = Behavior.CHASE
		_lost_timer = FORGET_TIME
	else:
		behavior = Behavior.FLEE
		_flee_from = from
		_flee_timer = FLEE_TIME
		var away := global_position - from
		away.y = 0.0
		_flee_goal = global_position + away.normalized() * 12.0


func _apply_damage(amount: int, from: Vector3, with_knockback: bool) -> void:
	if _dead: return
	_flash_red()
	Sfx.play_at(_sfx_path("hurt"), global_position + Vector3.UP, world)
	health -= amount
	if with_knockback:
		var away := global_position - from
		away.y = 0.0
		_knockback = away.normalized() * 6.0
		velocity.y = 4.0
	if health <= 0:
		_die()


var _walk_phase := 0.0

func _animate_legs(delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	_walk_phase += delta * speed * 4.0
	var amount := clampf(speed / maxf(walking_speed, 0.01), 0.0, 1.0)
	var swing := sin(_walk_phase) * 0.6 * amount
	var targets := {FL_pivot: swing, BR_pivot: swing, FR_pivot: -swing, BL_pivot: -swing}
	for leg in targets:
		if leg != null:
			leg.rotation.x = lerpf(leg.rotation.x, targets[leg], minf(delta * 20.0, 1.0))

static var _hurt_overlay: StandardMaterial3D

func _flash_red() -> void:
	if _hurt_overlay == null:
		_hurt_overlay = StandardMaterial3D.new()
		_hurt_overlay.albedo_color = Color(1, 0, 0, 0.4)
		_hurt_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_hurt_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var parts := model_node.find_children("*", "MeshInstance3D", true, false)
	for p in parts: p.material_overlay = _hurt_overlay
	await get_tree().create_timer(0.2).timeout
	for p in parts:
		if is_instance_valid(p): p.material_overlay = null


var _dead := false

func _die() -> void:
	Sfx.play_at(_sfx_path("death"), global_position + Vector3.UP, world)
	world.spawn_puff(global_position + Vector3.UP * 0.5, 14)
	_dead = true
	_cancel_fuse()
	if world.rules.mob_drops:
		if drop_id_1 != &"" and randf() <= drop_chance_1: world.spawn_drop(drop_id_1, 1, global_position + Vector3.UP * 0.5)
		if drop_id_2 != &"" and randf() <= drop_chance_2: world.spawn_drop(drop_id_2, 1, global_position + Vector3.UP * 0.5)
		if drop_id_3 != &"" and randf() <= drop_chance_3: world.spawn_drop(drop_id_3, 1, global_position + Vector3.UP * 0.5)
	collision_layer = 0                 # can't be hit or blocked while falling over
	set_physics_process(false)
	if world.entities.has(self): world.entities.erase(self)
	var tw := create_tween()
	tw.tween_property(model_node, "rotation:z", PI / 2.0, 0.3)
	tw.tween_callback(queue_free)
