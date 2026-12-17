class_name PlayerAnimator
extends Node
## Poses the player's body model like Minecraft does, and keeps the animation state the
## first-person view reads (swing, use, crouch, attack cooldown).
##
## Added by player.gd as a child of the Player; it finds the model's pivots by name
## (Waist, Head2, Body2, Right Arm2, Left Arm2, Right Leg2, Left Leg2), so no scene edits are needed.
##
## Angle convention: Minecraft's model space has Y pointing down, so its X and Y rotations are
## the opposite sign of Godot's. Every pose below says what it is in Minecraft terms and is
## converted once (godot_x = -mc_x, godot_y = -mc_y, godot_z = mc_z). In Godot, a positive X rotation
## swings a hanging limb FORWARD, and a negative X rotation leans the body forward.

enum Use { NONE, EAT, DRINK, BOW, CROSSBOW, SPYGLASS, BLOCK }

const SWING_TIME := 0.3                 # 6 ticks
const BOW_DRAW_TIME := 1.0
const CROSSBOW_CHARGE_TIME := 1.25
const CONSUME_TIME := 1.6
const DRINK_IDS: Array[StringName] = [&"potion", &"milk_bucket", &"honey_bottle", &"ominous_bottle"]

## Render layers (1-based, as in the editor). Each splitscreen slot gets its own pair, so one
## player's camera can hide their own body and everybody else's first-person hand.
const BODY_LAYER_FIRST := 11            # slots 1-4 -> layers 11-14
const FP_LAYER_FIRST := 15              # slots 1-4 -> layers 15-18

## Where the item sits relative to the right arm's pivot (shoulder): 10 px down the arm, 2 px forward.
const HAND_OFFSET := Vector3(0.0625, -0.625, -0.125)

## MeshLibraries to find block / item meshes in, for 3D held items. If your world exposes one as
## `mesh_library`, `item_mesh_library` or `block_mesh_library` it is picked up automatically.
@export var mesh_libraries: Array[MeshLibrary] = []
## Optional: your shield scene (shield.tscn), shown on the arm while it is held.
@export var shield_scene: PackedScene
@export var shield_transform := Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0.0, -0.4, -0.3))
## Camera height above the neck pivot (Head2). 0.12 puts the standing eye at 1.62, like Minecraft.
@export var eye_offset := 0.12
## How far the head can turn before it drags the body round.
@export var max_head_turn_deg := 50.0
@export var view_bobbing := true

var player: Player
var first_person := true

## The world can set this to false while the player isn't pointing at anything breakable, so a held
## mouse button doesn't keep swinging at air.
var is_breaking_block := true

# ---- state read by FirstPersonView -------------------------------------------------------------
var swinging := false
var swing_progress := 0.0               # 0..1 while swinging, 0 otherwise
var attack_strength := 1.0              # 0..1, refills after each click (drives the item dip)
var crouch_amount := 0.0                # 0 standing .. 1 sneaking, smoothed
var limb_pos := 0.0
var limb_speed := 0.0                   # 0..1
var held_id: StringName = &""
var held_use_type: int = Use.NONE       # what holding the use button WOULD do with this item
var using := false                      # use button held and doing something
var use_time := 0.0
var crossbow_loaded := false
var eye_local_y := 0.12

# ---- internals ---------------------------------------------------------------------------------
var _def: ItemDef
var _attack_speed := 4.0
var _use_blocked := false
var _swing_t := 0.0
var _body_yaw := 0.0
var _head_rel := 0.0                    # head yaw relative to the body (Godot sign)

var _waist: Node3D
var _head: Node3D
var _body: Node3D
var _r_arm: Node3D
var _l_arm: Node3D
var _r_leg: Node3D
var _l_leg: Node3D
var _rest := {}
var _camera: Camera3D
var _hand_anchor: Node3D
var _fp: FirstPersonView
var _tp: ThirdPersonView


func _ready() -> void:
	player = get_parent() as Player
	var model := player.get_node_or_null("player_model") if player != null else null
	if model == null:
		set_process(false)
		return
	_waist = model.get_node("Waist")
	_head = _waist.get_node("Head2")
	_body = _waist.get_node("Body2")
	_r_arm = _waist.get_node("Right Arm2")
	_l_arm = _waist.get_node("Left Arm2")
	_r_leg = model.get_node("Right Leg2")
	_l_leg = model.get_node("Left Leg2")
	for n: Node3D in [_waist, _head, _body, _r_arm, _l_arm, _r_leg, _l_leg]:
		_rest[n] = n.position
	_camera = _head.find_child("Camera3D", false, false) as Camera3D
	_body_yaw = player.rotation.y

	_assign_body_layers(model)
	if _camera != null:
		# Built BEFORE the hand anchor exists, so the first-person arm is a clean copy of the bare arm.
		_fp = FirstPersonView.new()
		_fp.name = "FirstPersonView"
		_fp.setup(self, _camera, _r_arm, _fp_bit(player.player_slot))
		_tp = ThirdPersonView.new()
		_tp.name = "ThirdPersonView"
		add_child(_tp)
		_tp.setup(self, _camera)
	_hand_anchor = Node3D.new()
	_hand_anchor.name = "HandAnchor"
	# Rotated so the item's "up" points forward along the arm, as Minecraft holds it.
	_hand_anchor.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), HAND_OFFSET)
	_r_arm.add_child(_hand_anchor)

	player.hit_pressed.connect(_on_hit_pressed)
	player.use_pressed.connect(_on_use_pressed)
	set_perspective(player.perspective)


# ---------------------------------------------------------------------------------------------
# Public API
# ---------------------------------------------------------------------------------------------

## Start an arm swing (a click). The player calls this through hit_pressed already.
func swing() -> void:
	if swinging and swing_progress < 0.5:
		return                          # like Minecraft: can't restart until halfway through
	swinging = true
	_swing_t = 0.0


## Toggle between your own first-person view and showing your own body (for a third-person camera).
## This only changes what is drawn; it doesn't move the camera.
func set_perspective(view: int) -> void:
	first_person = view == Player.View.FIRST_PERSON
	if _fp != null:
		_fp.visible = first_person
	if _tp != null:
		_tp.enabled = not first_person
		_tp.front = view == Player.View.THIRD_PERSON_FRONT
	if _camera != null:
		_camera.fov = _fp._base_fov     # don't stay stuck zoomed if you switch mid-spyglass
	_apply_cull_mask()


func set_crossbow_loaded(value: bool) -> void:
	crossbow_loaded = value


func get_mesh_libraries() -> Array:
	var libs: Array = mesh_libraries.duplicate()
	var world: Object = player.world
	if world == null:
		return libs
	for prop in [&"mesh_library", &"item_mesh_library", &"block_mesh_library"]:
		var v: Variant = world.get(prop)
		if v is MeshLibrary and not libs.has(v):
			libs.append(v)
	var gm: Variant = world.get(&"grid_map")      # the old GridMap world
	if gm is GridMap and gm.mesh_library != null and not libs.has(gm.mesh_library):
		libs.append(gm.mesh_library)
	return libs


# ---------------------------------------------------------------------------------------------
# Layers: hide your own body (and other people's hands) from your own camera
# ---------------------------------------------------------------------------------------------

static func _layer_bit(layer: int) -> int:
	return 1 << (layer - 1)


static func _body_bit(slot: int) -> int:
	return _layer_bit(BODY_LAYER_FIRST + clampi(slot, 1, 4) - 1)


static func _fp_bit(slot: int) -> int:
	return _layer_bit(FP_LAYER_FIRST + clampi(slot, 1, 4) - 1)


func _assign_body_layers(model: Node) -> void:
	HeldItem.set_layers(model, _body_bit(player.player_slot))


func _apply_cull_mask() -> void:
	if _camera == null:
		return
	var slot := player.player_slot
	var mask := 0xFFFFF
	for s in range(1, 5):
		if s != slot:
			mask &= ~_fp_bit(s)         # never see another player's first-person hand
	if first_person:
		mask &= ~_body_bit(slot)        # don't see inside your own head
	else:
		mask &= ~_fp_bit(slot)
	_camera.cull_mask = mask


# ---------------------------------------------------------------------------------------------
# Per-frame update
# ---------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if player == null or player.is_game_paused:
		return
	_update_held()
	_update_use(delta)
	_update_swing(delta)
	_update_locomotion(delta)
	_update_body_yaw(delta)
	_apply_pose()


func _update_held() -> void:
	var id: StringName = &""
	var stack: Variant = player.held_item
	if stack != null:
		id = StringName(stack.id)
	if id != held_id:
		held_id = id
		_def = Registry.get_item(id) if id != &"" else null
		use_time = 0.0
		using = false
		crossbow_loaded = false         # visual only; keep the real state on the stack if you want it saved
		_use_blocked = false
		_attack_speed = _lookup_attack_speed(_def)
		_rebuild_third_person_item()
	held_use_type = _classify()


func _lookup_attack_speed(def: ItemDef) -> float:
	if def == null:
		return 4.0
	var c := def.get_component(AttributeModifiersComponent) as AttributeModifiersComponent
	return maxf(c.total(&"attack_speed", "mainhand", 4.0), 0.5) if c != null else 4.0


func _classify() -> int:
	match held_id:
		&"bow": return Use.BOW
		&"crossbow": return Use.CROSSBOW
		&"spyglass": return Use.SPYGLASS
		&"shield": return Use.BLOCK
	if held_id in DRINK_IDS:
		return Use.DRINK
	# Only hungry players eat. (Your use_on_block eats instantly, so this animation just plays while
	# the button is down; a use duration on ConsumableComponent would make the two match.)
	if _def != null and _def.is_food() and player.hunger < Player.FULL_HUNGER:
		return Use.EAT
	return Use.NONE


func _update_use(delta: float) -> void:
	var want := Input.is_action_pressed(player.input_use) and player.mouse_captured \
			and not player.is_menu_open and not player.is_dead
	if not want:
		_use_blocked = false
	using = false
	if want and not _use_blocked:
		match held_use_type:
			Use.EAT, Use.DRINK, Use.BOW, Use.SPYGLASS, Use.BLOCK:
				using = true
			Use.CROSSBOW:
				using = not crossbow_loaded
	use_time = use_time + delta if using else 0.0

	if using and held_use_type == Use.CROSSBOW and use_time >= CROSSBOW_CHARGE_TIME:
		crossbow_loaded = true
		using = false
		use_time = 0.0
		_use_blocked = true             # release the button, then press again to fire
	elif using and (held_use_type == Use.EAT or held_use_type == Use.DRINK) and use_time >= CONSUME_TIME:
		use_time = 0.0


func _update_swing(delta: float) -> void:
	attack_strength = minf(attack_strength + delta * _attack_speed, 1.0)
	var holding_hit := Input.is_action_pressed(player.input_hit) and player.mouse_captured \
			and not player.is_menu_open and not player.is_dead
	if holding_hit and is_breaking_block and not swinging:
		swing()                         # mining keeps the arm going without resetting the attack cooldown
	if swinging:
		_swing_t += delta
		swing_progress = _swing_t / SWING_TIME
		if swing_progress >= 1.0:
			swinging = false
			swing_progress = 0.0
	else:
		swing_progress = 0.0


func _update_locomotion(delta: float) -> void:
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	# Minecraft's limbSwingAmount: blocks per tick * 4, capped at 1, eased 0.4 per tick.
	var target := clampf(speed / 5.0, 0.0, 1.0)
	limb_speed += (target - limb_speed) * (1.0 - pow(0.6, delta * 20.0))
	limb_pos += limb_speed * 20.0 * delta
	var crouch_target := 1.0 if player.is_crouching else 0.0
	crouch_amount += (crouch_target - crouch_amount) * (1.0 - pow(0.5, delta * 20.0))
	eye_local_y = eye_offset - 0.0875 * crouch_amount     # total eye drop when sneaking: 0.35, like vanilla


## The body follows where you look when you move, swing or use something; standing still, the head
## can turn up to max_head_turn_deg before it pulls the body along.
func _update_body_yaw(delta: float) -> void:
	var yaw := player.rotation.y
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	if speed > 0.15 or swinging or using:
		_body_yaw += wrapf(yaw - _body_yaw, -PI, PI) * (1.0 - pow(0.7, delta * 20.0))
	var diff := clampf(wrapf(yaw - _body_yaw, -PI, PI), -deg_to_rad(max_head_turn_deg), deg_to_rad(max_head_turn_deg))
	_body_yaw = yaw - diff
	_head_rel = diff


# ---------------------------------------------------------------------------------------------
# Posing
# ---------------------------------------------------------------------------------------------

func _apply_pose() -> void:
	var c := crouch_amount
	var age := Time.get_ticks_msec() / 50.0         # Minecraft's "ageInTicks"
	var pitch := player.look_rotation.x             # negative = looking down
	var lag := -_head_rel                           # body yaw relative to the player node
	var phase := limb_pos * 0.6662
	var amp := limb_speed

	# --- walking: arm and leg on the same side swing opposite ways -----------------------------
	var r := Vector3(cos(phase) * amp, 0.0, cos(age * 0.09) * 0.05 + 0.05)
	var l := Vector3(-cos(phase) * amp, 0.0, -(cos(age * 0.09) * 0.05 + 0.05))
	r.x -= sin(age * 0.067) * 0.05                  # the idle sway
	l.x += sin(age * 0.067) * 0.05
	var r_leg_x := -cos(phase) * 1.4 * amp
	var l_leg_x := cos(phase) * 1.4 * amp

	# --- sneaking: arms drift back a little --------------------------------------------------
	r.x -= 0.4 * c
	l.x -= 0.4 * c

	# --- what the hands are doing ------------------------------------------------------------
	var special := false
	match held_use_type:
		Use.BLOCK:
			if using:                               # shield up
				r.x = r.x * 0.5 + 0.9424779
				r.y = 0.5235988
				special = true
		Use.BOW:
			if using:                               # both arms out, aimed where you look
				r.x = PI / 2.0 + pitch
				r.y = 0.1 + _head_rel
				l.x = PI / 2.0 + pitch
				l.y = -0.5 + _head_rel
				special = true
		Use.CROSSBOW:
			if using:                               # charging: off hand slides up the stock
				var f := clampf(use_time / CROSSBOW_CHARGE_TIME, 0.0, 1.0)
				r.x = 0.97079635
				r.y = 0.8
				l.x = lerpf(0.97079635, PI / 2.0, f)
				l.y = -lerpf(0.4, 0.85, f)
				special = true
			elif crossbow_loaded:                   # loaded: held up and ready
				r.x = PI / 2.0 + pitch - 0.1
				r.y = 0.3 + _head_rel
				l.x = 1.5 + pitch
				l.y = -0.6 + _head_rel
				special = true
		Use.SPYGLASS:
			if using:                               # to the eye
				r.x = -clampf(-pitch - 1.9198622 - (0.2617994 if c > 0.5 else 0.0), -2.4, 3.3)
				r.y = 0.2617994 + _head_rel
				special = true
	# Anything else in the hand: the arm tips forward a little (Minecraft's ITEM pose).
	if held_id != &"" and not special:
		r.x = r.x * 0.5 + 0.31415927

	# --- attack / mining swing --------------------------------------------------------------
	var twist := 0.0
	if swinging:
		var t := swing_progress
		var by := sin(sqrt(t) * TAU) * 0.2          # the body twist, in Minecraft's sign
		twist = -by
		var k := 1.0 - t
		k = 1.0 - k * k * k * k
		var f2 := sin(k * PI)
		var f3 := sin(t * PI) * (pitch + 0.7) * 0.75
		r.x += f2 * 1.2 + f3
		r.y += -2.0 * by                            # on top of following the body
		r.z += -0.4 * sin(t * PI)
		l.x -= by

	var upper_yaw := lag + twist
	var lower_yaw := lag
	var up_basis := Basis(Vector3.UP, upper_yaw)
	var low_basis := Basis(Vector3.UP, lower_yaw)

	# --- apply -------------------------------------------------------------------------------
	_waist.position.y = _rest[_waist].y - 0.2 * c
	_head.position.y = _rest[_head].y - 0.0625 * c

	_body.basis = Basis.from_euler(Vector3(-0.5 * c, upper_yaw, 0.0), EULER_ORDER_ZYX)
	_r_arm.position = up_basis * _rest[_r_arm]
	_r_arm.basis = Basis.from_euler(Vector3(r.x, upper_yaw + r.y, r.z), EULER_ORDER_ZYX)
	_l_arm.position = up_basis * _rest[_l_arm]
	_l_arm.basis = Basis.from_euler(Vector3(l.x, upper_yaw + l.y, l.z), EULER_ORDER_ZYX)

	var back := Vector3(0.0, 0.0, 0.25 * c)         # the legs stay under the leaning body
	_r_leg.position = low_basis * (_rest[_r_leg] + back)
	_r_leg.basis = Basis.from_euler(Vector3(r_leg_x, lower_yaw, 0.0), EULER_ORDER_ZYX)
	_l_leg.position = low_basis * (_rest[_l_leg] + back)
	_l_leg.basis = Basis.from_euler(Vector3(l_leg_x, lower_yaw, 0.0), EULER_ORDER_ZYX)


# ---------------------------------------------------------------------------------------------
# Item in the (third-person) hand
# ---------------------------------------------------------------------------------------------

func _rebuild_third_person_item() -> void:
	if _hand_anchor == null:
		return
	for child in _hand_anchor.get_children():
		child.queue_free()
	if held_id == &"":
		return
	if held_id == &"shield" and shield_scene != null:
		var shield := shield_scene.instantiate() as Node3D
		shield.transform = shield_transform
		_hand_anchor.add_child(shield)
		HeldItem.set_layers(shield, _body_bit(player.player_slot))
		return
	var built := HeldItem.build(held_id, get_mesh_libraries(), player.world)
	if built.is_empty():
		return
	var node := built["node"] as Node3D
	node.transform = HeldItem.display_transform(built["kind"], false)
	_hand_anchor.add_child(node)
	HeldItem.set_layers(node, _body_bit(player.player_slot))


# ---------------------------------------------------------------------------------------------
# Input hooks
# ---------------------------------------------------------------------------------------------

func _on_hit_pressed() -> void:
	attack_strength = 0.0               # a click (not held mining) empties the cooldown
	swing()


func _on_use_pressed() -> void:
	# Right-click with a loaded crossbow fires it.
	if held_use_type == Use.CROSSBOW and crossbow_loaded:
		crossbow_loaded = false
		_use_blocked = true
