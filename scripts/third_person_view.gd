class_name ThirdPersonView
extends Node
## Third-person camera: a boom arm on the head pivot. One script for both views; `front` flips it.

@export var distance := 4.0            # blocks, like vanilla
@export var margin := 0.25             # keep the camera this far off walls
@export var collision_mask := 1

var front := false
var enabled := false
var anim: PlayerAnimator
var player: Player
var camera: Camera3D
var _allowed := 4.0                    # how far the boom may extend this physics frame
var _dist := 4.0                       # smoothed distance actually used


func setup(animator: PlayerAnimator, cam: Camera3D) -> void:
	anim = animator
	player = animator.player
	camera = cam
	_allowed = distance
	_dist = distance


func _physics_process(_delta: float) -> void:
	if not enabled or camera == null:
		return
	var head := player.head
	var scale_x := head.global_basis.get_scale().x
	var eye := Vector3(0.0, anim.eye_local_y, 0.0)
	var dir := Vector3.FORWARD if front else Vector3.BACK

	var from := head.to_global(eye)
	var to := head.to_global(eye + dir * distance / scale_x)
	var space := player.get_world_3d().direct_space_state
	if space == null:
		_allowed = distance
		return
	var query := PhysicsRayQueryParameters3D.create(from, to, collision_mask, [player.get_rid()])
	var hit := space.intersect_ray(query)
	_allowed = distance if hit.is_empty() else maxf(from.distance_to(hit.position) - margin, 0.0)


func _process(delta: float) -> void:
	if not enabled or camera == null or player.is_game_paused:
		return
	var head := player.head
	var scale_x := head.global_basis.get_scale().x
	var eye := Vector3(0.0, anim.eye_local_y, 0.0)
	var dir := Vector3.FORWARD if front else Vector3.BACK

	# Snap in instantly, ease back out.
	_dist = _allowed if _allowed < _dist else lerpf(_dist, _allowed, 1.0 - pow(0.001, delta))

	var basis := Basis(Vector3.UP, PI) if front else Basis.IDENTITY
	camera.transform = Transform3D(basis, eye + dir * _dist / scale_x)
