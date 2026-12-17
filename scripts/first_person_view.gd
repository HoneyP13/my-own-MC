class_name FirstPersonView
extends Node3D
## Everything you see of yourself in first person: the bare arm, the item in your hand and how
## both move (swing, equip, eat, bow draw, crossbow), plus view bobbing, hand sway when you turn
## and the spyglass zoom. Created and fed by PlayerAnimator; it sits under the player's Camera3D.
##
## The numbers follow Minecraft's ItemInHandRenderer. The empty-arm pose (ARM_DIR / ARM_ROLL_DEG)
## is a hand-tuned guess at its final orientation: nudge those two if the arm looks off.

## Which way the arm points, from the shoulder to the fist, in camera space (-Z is forward).
@export var arm_dir := Vector3(-0.3, 0.45, -0.84)
@export var arm_roll_deg := 0.0
## FOV multiplier while looking through the spyglass (vanilla: 0.1).
@export var scope_zoom := 0.1
@export var hand_sway := true

const ARM_REACH := 0.625                # pivot to fist, in blocks

var anim: PlayerAnimator
var player: Player
var camera: Camera3D

var _hand_root: Node3D
var _arm: Node3D
var _item_holder: Node3D
var _item: Node3D
var _item_kind := HeldItem.Kind.SPRITE
var _shown_id: StringName = &"?"       # forces the first build
var _equip := 0.0                      # 0 lowered .. 1 raised
var _bob := 0.0
var _bob_dist := 0.0
var _xbob := 0.0
var _ybob := 0.0
var _zoom := 0.0
var _base_fov := 75.0
var _fp_bit := 1
var _scope: ColorRect


func setup(animator: PlayerAnimator, cam: Camera3D, arm_source: Node3D, layer_bit: int) -> void:
	anim = animator
	player = animator.player
	camera = cam
	_fp_bit = layer_bit
	_base_fov = cam.fov
	cam.add_child(self)

	_hand_root = Node3D.new()
	add_child(_hand_root)
	_arm = arm_source.duplicate() as Node3D           # shoulder pivot + skin + sleeve layer
	_arm.name = "FirstPersonArm"
	_hand_root.add_child(_arm)
	# The hand root is turned 45 degrees before the arm is drawn (as in vanilla), so aim relative to that.
	var d := (Basis(Vector3.UP, -PI / 4.0) * arm_dir.normalized()).normalized()
	var aim := Basis(Quaternion(Vector3.DOWN, d))
	aim = Basis(d, deg_to_rad(arm_roll_deg)) * aim
	_arm.transform = Transform3D(aim, -d * ARM_REACH)  # fist at the hand root's origin
	_item_holder = Node3D.new()
	_hand_root.add_child(_item_holder)
	HeldItem.set_layers(self, _fp_bit, true)
	_build_scope()


func _build_scope() -> void:
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
void fragment() {
	vec2 res = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 p = (UV - 0.5) * vec2(res.x / res.y, 1.0);
	float edge = smoothstep(0.5, 0.503, length(p));
	float cross_h = step(abs(p.y), 0.0007) * step(length(p), 0.5);
	float cross_v = step(abs(p.x), 0.0007) * step(length(p), 0.5);
	COLOR = vec4(0.0, 0.0, 0.0, max(edge, max(cross_h, cross_v)));
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	_scope = ColorRect.new()
	_scope.name = "SpyglassScope"
	_scope.material = mat
	_scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scope.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scope.visible = false
	player.hud.add_child(_scope)
	player.hud.move_child(_scope, 0)                  # under the hotbar and hearts, over the world


func _exit_tree() -> void:
	if is_instance_valid(_scope):
		_scope.queue_free()


# ---------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if anim == null or not visible:
		return
	var scoping := anim.using and anim.held_use_type == PlayerAnimator.Use.SPYGLASS
	_update_zoom(delta, scoping)
	_update_equip(delta)
	_update_bob(delta)
	_update_sway(delta)

	var shown := not scoping and not player.is_dead
	var empty := _shown_id == &""
	_arm.visible = shown and empty
	_item_holder.visible = shown and not empty
	_scope.visible = scoping or _zoom > 0.02
	if empty:
		_layout_arm()
	else:
		_layout_item()

# --- spyglass ---------------------------------------------------------------------------------

func _update_zoom(delta: float, scoping: bool) -> void:
	if _zoom < 0.001 and not scoping:
		_base_fov = camera.fov                         # pick up FOV changes made in settings
	_zoom += ((1.0 if scoping else 0.0) - _zoom) * (1.0 - pow(0.5, delta * 20.0))
	camera.fov = lerpf(_base_fov, _base_fov * scope_zoom, _zoom)
	player.look_scale = camera.fov / _base_fov         # turn slower while zoomed


# --- equip / item swap ------------------------------------------------------------------------

func _update_equip(delta: float) -> void:
	# The held item dips after each click and rises as the attack cooldown refills; changing slot
	# lowers the old item, swaps it, then raises the new one.
	var target := 0.0 if _shown_id != anim.held_id else pow(anim.attack_strength, 3.0)
	_equip = move_toward(_equip, target, 8.0 * delta)
	if _equip < 0.1 and _shown_id != anim.held_id:
		_swap_item()


func _swap_item() -> void:
	_shown_id = anim.held_id
	if is_instance_valid(_item):
		_item.queue_free()
	_item = null
	if _shown_id == &"":
		return
	var built := HeldItem.build(_shown_id, anim.get_mesh_libraries(), player.world)
	if built.is_empty():
		return
	_item = built["node"] as Node3D
	_item_kind = built["kind"]
	_item.transform = HeldItem.display_transform(_item_kind, true)
	_item_holder.add_child(_item)
	HeldItem.set_layers(_item, _fp_bit, true)


# --- view bob and hand sway -------------------------------------------------------------------

func _update_bob(delta: float) -> void:
	var speed := Vector2(player.velocity.x, player.velocity.z).length()
	_bob_dist += speed * 0.6 * delta                   # vanilla walkDist: 0.6 per block walked
	var target := minf(0.1, speed / 20.0) if player.is_on_floor() else 0.0
	_bob += (target - _bob) * (1.0 - pow(0.6, delta * 20.0))


func _update_sway(delta: float) -> void:
	var mc_pitch := -rad_to_deg(player.look_rotation.x)    # vanilla's signs: down and right are positive
	var mc_yaw := -rad_to_deg(player.look_rotation.y)
	var k := 1.0 - pow(0.5, delta * 20.0)
	_xbob += (mc_pitch - _xbob) * k
	_ybob += (mc_yaw - _ybob) * k

	var bob_t := _bob_transform() if anim.view_bobbing else Transform3D.IDENTITY
	# The whole view bobs: the camera moves by the opposite of the bob and the hand by the bob itself.
	camera.transform = Transform3D(Basis.IDENTITY, Vector3(0, anim.eye_local_y, 0)) * bob_t.affine_inverse()
	var sway := Basis.IDENTITY
	if hand_sway:
		sway = Basis(Vector3.RIGHT, deg_to_rad((mc_pitch - _xbob) * 0.1)) \
				* Basis(Vector3.UP, deg_to_rad((mc_yaw - _ybob) * 0.1))
	transform = bob_t * Transform3D(sway, Vector3.ZERO)


func _bob_transform() -> Transform3D:
	var f1 := -_bob_dist
	var origin := Vector3(sin(f1 * PI) * _bob * 0.5, -absf(cos(f1 * PI) * _bob), 0.0)
	var b := Basis(Vector3.BACK, deg_to_rad(sin(f1 * PI) * _bob * 3.0)) \
			* Basis(Vector3.RIGHT, deg_to_rad(absf(cos(f1 * PI - 0.2) * _bob) * 5.0))
	return Transform3D(b, origin)


# --- layouts ----------------------------------------------------------------------------------

## The bare arm (nothing in hand).
func _layout_arm() -> void:
	var sp := anim.swing_progress
	var s1 := sqrt(sp)
	var origin := Vector3(-0.3 * sin(s1 * PI) + 0.64000005,
			0.4 * sin(s1 * TAU) - 0.6 - 0.6 * (1.0 - _equip),
			-0.4 * sin(sp * PI) - 0.72)
	var b := Basis(Vector3.UP, deg_to_rad(45.0)) \
			* Basis(Vector3.UP, sin(s1 * PI) * deg_to_rad(70.0)) \
			* Basis(Vector3.BACK, sin(sp * sp * PI) * deg_to_rad(-20.0))
	_hand_root.transform = Transform3D(b, origin)


## A held item: the usual hand position, then whatever the item is being used for.
func _layout_item() -> void:
	var sp := anim.swing_progress
	var s1 := sqrt(sp)
	var arm_t := Transform3D(Basis.IDENTITY, Vector3(0.56, -0.52 - 0.6 * (1.0 - _equip), -0.72))
	var use: int = anim.held_use_type if anim.using else PlayerAnimator.Use.NONE
	var xf: Transform3D
	match use:
		PlayerAnimator.Use.EAT, PlayerAnimator.Use.DRINK:
			xf = _eat_transform() * arm_t
		PlayerAnimator.Use.BOW:
			xf = arm_t * _bow_transform()
		PlayerAnimator.Use.CROSSBOW:
			xf = arm_t * _crossbow_transform()
		_:
			var swing_t := Transform3D(Basis.IDENTITY, Vector3(-0.4 * sin(s1 * PI), 0.2 * sin(s1 * TAU), -0.2 * sin(sp * PI)))
			var attack := Basis(Vector3.UP, deg_to_rad(45.0 - 20.0 * sin(sp * sp * PI))) \
					* Basis(Vector3.BACK, sin(s1 * PI) * deg_to_rad(-20.0)) \
					* Basis(Vector3.RIGHT, sin(s1 * PI) * deg_to_rad(-80.0)) \
					* Basis(Vector3.UP, deg_to_rad(-45.0))
			xf = swing_t * arm_t * Transform3D(attack, Vector3.ZERO)
			if _item_kind == HeldItem.Kind.CROSSBOW and anim.crossbow_loaded and sp < 0.001:
				xf = xf * Transform3D(Basis(Vector3.UP, deg_to_rad(10.0)), Vector3(-0.641864, 0.0, 0.0))
	_hand_root.transform = xf


func _eat_transform() -> Transform3D:
	var dur := PlayerAnimator.CONSUME_TIME * 20.0
	var f := (PlayerAnimator.CONSUME_TIME - anim.use_time) * 20.0 + 1.0
	var f1 := clampf(f / dur, 0.0, 1.0)
	var lift := absf(cos(f / 4.0 * PI) * 0.1) if f1 < 0.8 else 0.0
	var f3 := 1.0 - pow(f1, 27.0)
	var rot := Basis(Vector3.UP, f3 * PI / 2.0) * Basis(Vector3.RIGHT, deg_to_rad(f3 * 10.0)) \
			* Basis(Vector3.BACK, deg_to_rad(f3 * 30.0))
	return Transform3D(Basis.IDENTITY, Vector3(0, lift, 0)) * Transform3D(rot, Vector3(f3 * 0.6, f3 * -0.5, 0.0))


func _bow_transform() -> Transform3D:
	var xf := Transform3D(
			Basis(Vector3.RIGHT, deg_to_rad(-13.935)) * Basis(Vector3.UP, deg_to_rad(35.3)) * Basis(Vector3.BACK, deg_to_rad(-9.785)),
			Vector3(-0.2785682, 0.18344387, 0.15731531))
	var ticks := anim.use_time * 20.0
	var f := ticks / 20.0
	f = minf((f * f + f * 2.0) / 3.0, 1.0)
	if f > 0.1:
		xf = xf * Transform3D(Basis.IDENTITY, Vector3(0.0, sin((ticks - 0.1) * 1.3) * (f - 0.1) * 0.004, 0.0))
	xf = xf * Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 1.0 + f * 0.2)), Vector3(0.0, 0.0, f * 0.04))
	return xf * Transform3D(Basis(Vector3.UP, deg_to_rad(45.0)), Vector3.ZERO)


func _crossbow_transform() -> Transform3D:
	var xf := Transform3D(
			Basis(Vector3.RIGHT, deg_to_rad(-11.935)) * Basis(Vector3.UP, deg_to_rad(65.3)) * Basis(Vector3.BACK, deg_to_rad(-9.785)),
			Vector3(-0.4785682, -0.094387, 0.05731531))
	var ticks := anim.use_time * 20.0
	var f := clampf(anim.use_time / PlayerAnimator.CROSSBOW_CHARGE_TIME, 0.0, 1.0)
	if f > 0.1:
		xf = xf * Transform3D(Basis.IDENTITY, Vector3(0.0, sin((ticks - 0.1) * 1.3) * (f - 0.1) * 0.004, 0.0))
	xf = xf * Transform3D(Basis.from_scale(Vector3(1.0, 1.0, 1.0 + f * 0.2)), Vector3(0.0, 0.0, f * 0.04))
	return xf * Transform3D(Basis(Vector3.UP, deg_to_rad(45.0)), Vector3.ZERO)
