class_name Player
extends CharacterBody3D

@export var username : StringName
## Can we move around?
@export var can_move : bool = true
## Are we affected by gravity?
@export var has_gravity : bool = true
## Can we press to jump?
@export var can_jump : bool = true
## Can we hold to run?
@export var can_sprint : bool = true
## Can we press to enter freefly mode (noclip)?
@export var can_freefly : bool = false

@export_group("Speeds")
## Look around rotation speed.
@export var look_speed : float = 0.002
@export var joy_look_speed : int = 1000
## Normal speed.
@export var base_speed : float = 4.317
## Speed of jump.
@export var jump_velocity : float = 9.0 # exact 1 block height is 8.08
## How fast do we run?
@export var sprint_speed : float = 5.612
## How fast do we freefly?
@export var freefly_speed : float = 11
@export var freefly_descend_speed : float = 7.5
@export var crouch_speed : float = 1.3
@export var swim_speed : float = 1.97
@export var boat_speed : float = 8.0


@export_group("Input Actions")
## Name of Input Action to move Left.
@export var input_left : String = "strafe left"
## Name of Input Action to move Right.
@export var input_right : String = "strafe right"
## Name of Input Action to move Forward.
@export var input_forward : String = "walk forward"
## Name of Input Action to move Backward.
@export var input_back : String = "walk backward"
## Name of Input Action to Jump.
@export var input_jump : String = "jump"
## Name of Input Action to Sprint.
@export var input_sprint : String = "run"
## Name of Input Action to toggle freefly mode.
@export var input_crouch : String = "crouch"
@export var input_hit : String = "hit"
@export var input_use : String = "use"
@export var input_open_inventory : String = "open inventory"
@export var input_drop_item : String = "drop item"
@export var input_debug_menu : String = "debug menu"
@export var input_open_chat : String = "open chat"
@export var input_open_command : String = "type command"
@export var input_scroll_up : String = "scroll up"
@export var input_scroll_down : String = "scroll down"
@export var input_select : String = "select block"
@export var input_hide_ui : String = "hide ui"
@export var input_go_back : String = "go back"
@export var input_accept : String = "accept"
@export var input_settings : String = "settings"
@export var input_look_left : String = "look left"
@export var input_look_right : String = "look right"
@export var input_look_up : String = "look up"
@export var input_look_down : String = "look down"
@export var input_perspective : String = "toggle perspective"




@export_group("Block Targeting")
## How far (in world units) we can reach to hit/use a block.
@export var reach : float = 5.0


const FULL_HEALTH := 20
const FULL_HUNGER := 20
var health = FULL_HEALTH
var hunger = FULL_HUNGER
var player_id: StringName
var effects = null # {"id": &"", "strength": int, "duration": float}

var mouse_captured : bool = false
var look_rotation : Vector2
var move_speed : float = 0.0
var freeflying : bool = false
var sprint_toggled : bool = false

var is_moving : bool
## True while any screen (inventory, chat, pause menu, death screen...) is up.
## The world sets this through set_menu_open().
var is_menu_open : bool = false
## True while the pause menu is up. The world sets this through set_game_paused().
var is_game_paused : bool = false
signal is_dead_changed(is_true : bool)
var is_dead : bool = false:
	set(value):
		is_dead = value
		is_dead_changed.emit(is_dead)

## The player only REPORTS what was pressed. The world decides what that means right now
## (e.g. the inventory key closes the inventory, but does nothing on the death screen).
signal open_inventory()
signal open_menu()
signal open_chat(is_command: bool)
signal open_debug_info()
signal player_died()
## Hit / use was pressed while looking around. The world does the targeting (see VoxelRaycast),
## starting from get_eye_position() and looking along get_look_direction().
signal hit_pressed()
signal use_pressed()
signal select_pressed()
signal drop_item_pressed()
signal go_back()
signal scrolled(is_up: bool)
enum Gamemode { SURVIVAL, CREATIVE, SPECTATOR, HARDCORE }
signal current_gamemode_changed(Gamemode)
signal input_changed()
var current_gamemode = Gamemode.SURVIVAL:
	set(value):
		current_gamemode = value
		current_gamemode_changed.emit(current_gamemode)
var can_be_hurt : bool = true
var _fall_peak := -INF
var step_height := 0.5
var perspective := View.FIRST_PERSON
enum View { FIRST_PERSON, THIRD_PERSON, THIRD_PERSON_FRONT }
enum { LIQUID, ENTITY, BLOCK }
var bed_spawn := Vector3i(0, -999999, 0)   # cell of the foot of the bed you last used (NO_CELL = none)
# Always reflects the selected slot
var held_item:
	get:
		return inv.hotbar[hud.current_hotbar_slot]

## IMPORTANT REFERENCES
@onready var head: Node3D = $player_model/Waist/Head2
@onready var collider: CollisionShape3D = $Collider
@onready var hud: CanvasLayer = $"../HUD"
@onready var world := get_parent()
@onready var inv: Inventory = $Inventory
@onready var dimension: int = 0
@onready var viewport: SubViewportContainer = $"../.."
@onready var sub_viewport: SubViewport = $".."
@onready var name_tag: Label3D = $NameTag


var is_debug_enabled : bool = false
var is_crouching : bool = false
var crouch_height : float = 1.667   # Minecraft's sneaking hitbox (adjusted from 1.5, with the player scale now reduced to 0.9)
@onready var stand_height : float = collider.shape.size.y  # 1.8, read from the scene
@onready var head_stand_y : float = head.position.y         # 0.5, read from the scene

## Poses the body model and runs the first-person arm/hand (player_animator.gd).
var animator: PlayerAnimator
## Scales mouse/stick turning; the spyglass sets this below 1 while zoomed in.
var look_scale := 1.0

func _ready() -> void:
	if username.length() < 4 or username.length() > 20:
		username = &"InvalidUser"
	name_tag.text = str(username)
	var p: int = 1 if not get_tree().has_group(&"p1") else 2 if not \
	get_tree().has_group(&"p2") else 3 if not get_tree().has_group(&"p3") \
	else 4 if not get_tree().has_group(&"p4") else 0
	if p == 0: return
	collider.shape = collider.shape.duplicate()   # own capsule per player: crouching resizes it
	if player_slot < 1 or player_slot > 4: return
	var group := StringName("p%d" % player_slot)
	viewport.add_to_group(group, true)
	sub_viewport.add_to_group(group, true)
	self.add_to_group(group, true)
	hud.add_to_group(group, true)
	self.add_to_group(&"players", true)
	hud.add_to_group(&"UIs", true)
	player_id = username + group
	check_input_mappings()
	look_rotation.y = rotation.y
	look_rotation.x = head.rotation.x
	capture_mouse()
	animator = PlayerAnimator.new()
	animator.name = "PlayerAnimator"
	add_child(animator)

var uses_mouse := true
var player_slot := 1                                    # 1-4: which splitscreen player this is
var device_id := InputEvent.DEVICE_ID_KEYBOARD          # the keyboard or joypad this player uses

func bind_to_device(slot: int, device: int, use_keyboard: bool) -> void:
	uses_mouse = use_keyboard
	player_slot = slot
	device_id = device
	for prop in get_property_list():
		if prop.name.begins_with("input_") and prop.type == TYPE_STRING:
			var base: String = get(prop.name)
			if not InputMap.has_action(base): continue
			var new_name := "%s p%d" % [base, slot]
			# A player who left may have used this slot: rebuild the action for the new device.
			if InputMap.has_action(new_name):
				InputMap.erase_action(new_name)
			InputMap.add_action(new_name, InputMap.action_get_deadzone(base))
			for ev in InputMap.action_get_events(base):
				if ev is InputEventJoypadButton or ev is InputEventJoypadMotion:
					var e := ev.duplicate()
					e.device = device
					InputMap.action_add_event(new_name, e)
				elif use_keyboard:
					InputMap.action_add_event(new_name, ev.duplicate())
			set(prop.name, new_name)

var double_tapped := false
var can_use := true

func _unhandled_input(event: InputEvent) -> void:
	# Mouse capturing. React to the click event itself, and let the click that grabs the
	# mouse be only that, so it doesn't also count as a "hit".
	# Only while no screen is up, so clicking around in a menu never grabs the mouse.
	if not mouse_captured and not is_menu_open and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		capture_mouse()
		return

	# Look around
	if mouse_captured and uses_mouse and event is InputEventMouseMotion:
		rotate_look(event.relative)
	# Scroll through the hotbar
	if mouse_captured and event.is_action_pressed(input_scroll_up):
		scrolled.emit(true)
	if mouse_captured and event.is_action_pressed(input_scroll_down):
		scrolled.emit(false)
	# Attack, break, use and open
	if mouse_captured and event.is_action_pressed(input_hit):
		hit_pressed.emit()
	if mouse_captured and event.is_action_pressed(input_use) and can_use:
		use_pressed.emit(); can_use = false
		await get_tree().create_timer(0.15, true, false, true).timeout; can_use = true
		
	# Select a block
	if mouse_captured and event.is_action_pressed(input_select):
		select_pressed.emit()
	# Drop an item, but this currently erases it
	if mouse_captured and event.is_action_pressed(input_drop_item):
		drop_item_pressed.emit()
	if mouse_captured and event.is_action_pressed(input_open_chat):
		open_chat.emit(false)
	if mouse_captured and event.is_action_pressed(input_debug_menu):
		open_debug_info.emit()
	if mouse_captured and event.is_action_pressed(input_open_command):
		open_chat.emit(true)
	if mouse_captured and animator != null and event.is_action_pressed(input_perspective):
		perspective = ((perspective + 1) % 3) as View
		animator.set_perspective(perspective)

	# These two are always reported (no mouse_captured check), because they have to be able to
	# CLOSE a screen too. The world ignores them when they don't apply.
	if event.is_action_pressed(input_open_inventory):
		open_inventory.emit()
	if event.is_action_pressed(input_settings) and event.device != InputEvent.DEVICE_ID_KEYBOARD:
		open_menu.emit()
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		open_menu.emit()
	if event.is_action_pressed(input_go_back):
		go_back.emit()

	# Toggle freefly mode.
	# Use the event itself here, not Input.is_action_just_pressed(): _unhandled_input runs once per
	# event, and "just pressed" stays true for the whole frame, so a mouse move arriving in the same
	# frame as the key press would toggle it twice (on, then straight back off).
	if can_freefly and not is_menu_open and event.is_action_pressed(input_jump):
		if double_tapped:
			if not freeflying:
				enable_freefly()
			else:
				disable_freefly()
		else:
			double_tapped = true
			await get_tree().create_timer(0.25, true, false, true).timeout
			double_tapped = false

var _step_dist := 0.0
var _was_on_floor := true
var _fall_speed := 0.0

func _physics_process(delta: float) -> void:
	if is_dead or is_game_paused: return
	
	# If freeflying, handle freefly and nothing else.
	# (The menu check is nested inside, so opening a screen while flying just stops you moving.
	# Falling through to the gravity code below would drop you through the world, because
	# the collider is switched off while flying.)
	if can_freefly and freeflying:
		if not is_menu_open:
			var input_dir := Input.get_vector(input_left, input_right, input_forward, input_back)
			var input_height := Input.get_axis(input_crouch, input_jump)
			var speed := Input.get_action_strength(input_sprint)
			var motion := (collider.global_basis * Vector3(input_dir.x, input_height, input_dir.y)).normalized()
			motion.x *= ((freefly_speed * 2) * delta) if speed > 0 else (freefly_speed * delta)
			motion.y *= (freefly_descend_speed * delta)
			motion.z *= ((freefly_speed * 2) * delta) if speed > 0 else (freefly_speed * delta)
			move_and_collide(motion)
		return
	
	# Apply gravity to velocity
	var fluid: StringName = world.fluid_at(global_position)
	var in_fluid := fluid != &""
	var was_in_fluid := false
	_update_breath(delta)
	
	if has_gravity and not is_on_floor():
		velocity += get_gravity() * delta * (0.15 if in_fluid else 1.0)
	if in_fluid:
		velocity.y = clampf(velocity.y, -2.0, 4.0)
		if Input.is_action_pressed(input_jump) and not is_menu_open:
			velocity.y = swim_speed
	if in_fluid and not was_in_fluid:
		world.spawn_puff(global_position + Vector3.UP * 0.5, 10, Color(0.6, 0.75, 1, 0.9), 2.0, 0.15)
	was_in_fluid = in_fluid
	
	# Apply jumping
	if can_jump and not is_menu_open:
		if Input.is_action_just_pressed(input_jump) and is_on_floor():
			velocity.y = jump_velocity
	
	
	# Hold to crouch; only stand back up if there's room above you
	var want_crouch := Input.is_action_pressed(input_crouch) and not is_menu_open
	if want_crouch and not is_crouching:
		set_crouching(true)
	elif not want_crouch and is_crouching and can_stand():
		set_crouching(false)
	
	# Modify speed based on sprinting
	# Crouch is checked first so it beats sprint
	if is_crouching:
		sprint_toggled = false
		move_speed = crouch_speed
	if Input.get_action_strength(input_forward) < 0.1: # Deadzone
		sprint_toggled = false
	elif can_sprint and sprint_toggled:
		move_speed = sprint_speed
	elif Input.is_action_pressed(input_sprint):
		sprint_toggled = true
	else:
		move_speed = base_speed
	if in_fluid: move_speed = swim_speed if fluid == &"water" else swim_speed * 0.5
	
	# Apply desired movement to velocity
	if can_move:
		var input_dir := Input.get_vector(input_left, input_right, input_forward, input_back)
		var move_dir := (transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
		if move_dir and not is_menu_open:
			velocity.x = move_dir.x * move_speed
			velocity.z = move_dir.z * move_speed
		else:
			velocity.x = move_toward(velocity.x, 0, move_speed)
			velocity.z = move_toward(velocity.z, 0, move_speed)
	else:
		velocity.x = 0
		velocity.z = 0
	
	
	# Use velocity to actually move
	velocity.x += knockback.x
	velocity.z += knockback.z
	knockback = knockback.move_toward(Vector3.ZERO, 25.0 * delta)
	var stuck: Vector3 = world.stuck_factor_at(global_position, collider.shape.size.y)
	var is_stuck := stuck != Vector3.ONE
	if is_stuck: velocity *= stuck
	move_and_slide()
	if is_stuck: velocity = Vector3.ZERO   # like vanilla, momentum doesn't build up inside it
	
	# Fall distance = how far below the highest point since you last stood on something or were in a fluid.
	if in_fluid or freeflying:
		_fall_peak = global_position.y
	elif is_on_floor():
		if not _was_on_floor:
			var dist := _fall_peak - global_position.y
			if dist > 3.0 and can_be_hurt and world.rules.fall_damage:
				hurt(ceili(dist - 3.0))
		_fall_peak = global_position.y
	else:
		_fall_peak = maxf(_fall_peak, global_position.y)
	
	if is_on_floor() and not in_fluid:
		if not _was_on_floor and _fall_speed < -6.0:   # just landed from a real fall
			Sfx.play_at("%s" % world.sound_at_cell(world.world_to_cell(global_position + Vector3.DOWN * 0.1)),
					global_position, world, -2.0)
		_step_dist += Vector2(velocity.x, velocity.z).length() * delta
		var stride := 2.2 if move_speed >= sprint_speed else 1.6
		if _step_dist >= stride:
			_step_dist = 0.0
			if not is_crouching:    # sneaking is silent, like Minecraft
				Sfx.play_at("%s" % world.sound_at_cell(world.world_to_cell(global_position + Vector3.DOWN * 0.1)),
						global_position, world, -8.0, 0.15)
	_was_on_floor = is_on_floor()
	_fall_speed = velocity.y

var taking_damage := false

## A shove from a zombie's hit or an explosion. Added on top of normal movement each physics frame
## and fading out, so it still works while you're holding a movement key.
var knockback := Vector3.ZERO

func apply_knockback(dir: Vector3, strength: float) -> void:
	dir.y = 0.0
	if dir.is_zero_approx(): return
	knockback = dir.normalized() * strength
	velocity.y = maxf(velocity.y, 4.0)

var hunger_timer := 0.0
var regen_timer := 0.0
var input_check_timer := 0.0

func _process(delta: float) -> void:
	if is_game_paused: return
	if not is_menu_open and not is_dead:
		var joy_input := Input.get_vector(input_look_left, input_look_right, input_look_up, input_look_down)
		if joy_input != Vector2.ZERO:
			rotate_look(joy_input * joy_look_speed * delta)

	if current_gamemode == Gamemode.CREATIVE: return
	if health < FULL_HEALTH and not is_dead and not taking_damage and is_satiated and world.rules.natural_health_regeneration:
		regen_timer += delta
		if regen_timer >= 3.0:
			regen_timer = 0.0
			hurt(-1)
	elif hunger > 0 and not is_dead:
		hunger_timer += delta
		if hunger_timer >= 50.0:
			hunger_timer = 0.0
			feast(-1)
	else:
		regen_timer = 0.0


# ---------------------------------------------------------------------------------------------
# Things the world asks of the player (the world calls these directly; nothing here is a signal)
# ---------------------------------------------------------------------------------------------

## Where the camera is, in world space. This is where a targeting ray starts.
func get_eye_position() -> Vector3:
	# Head2 is the neck pivot; the eyes sit a little above it, and drop when sneaking.
	if animator == null: return head.global_position
	return head.to_global(Vector3(0.0, animator.eye_local_y, 0.0))

## The direction we're looking in, in world space (unit length).
## A node looks down its own -Z axis, and the Head carries both the yaw and the pitch.
func get_look_direction() -> Vector3:
	return -head.global_basis.z

## Called by the world whenever a screen opens or closes. Frees the mouse while one is up,
## and grabs it back when you're playing again.
func set_menu_open(is_open: bool) -> void:
	is_menu_open = is_open
	if is_open: release_mouse()
	else: capture_mouse()

## Called by the world while the pause menu is up.
func set_game_paused(paused: bool) -> void:
	is_game_paused = paused

signal health_changed(hp: int)
var _last_hurt_snd := 0

func hurt(value: int) -> void:
	if value == null or value == 0: return
	if value > 0:
		health = clampi(health - value, 0, FULL_HEALTH)
	if value < 0: # Heals too, I guess
		health = clampi(health + absi(value), 0, FULL_HEALTH)
	health_changed.emit(health)
	if health == 0: die()

	if value > 0 and Time.get_ticks_msec() - _last_hurt_snd > 400:   # lava ticks would machine-gun it
		_last_hurt_snd = Time.get_ticks_msec()
		Sfx.play_at("entity/player/hurt", global_position + Vector3.UP, world)

signal hunger_changed(value: int)
var is_satiated := true
var is_starving := false
func feast(value: int, item: Variant = null) -> void:
	if value == null or value == 0: return
	if value < 0:
		hunger = clampi(hunger - absi(value), 0, FULL_HUNGER)
	if hunger == FULL_HUNGER: return
	if value > 0:
		hunger = clampi(hunger + value, 0, FULL_HUNGER)
	hunger_changed.emit(hunger)
	if item: world._consume_held_item(self)
	is_satiated = true if hunger >= 17 else false
	is_starving = true if hunger == 0 else false

## Kill the player. Anything can call this (the void, lava, a health bar hitting zero...).
## The world listens for player_died to show the death screen.
func die() -> void:
	if is_dead: return
	is_dead = true
	velocity = Vector3.ZERO
	if not world.rules.keep_inventory:
		for slots in [hud.inventory, hud.hotbar, hud.player_armor]:
			for stack in slots:
				if stack != null:
					world.spawn_drop(stack.id, stack.count, global_position + Vector3.UP,
					Vector3(randf_range(-2, 2), 4, randf_range(-2, 2)))
		hud.player_armor.fill(null)
		hud.inventory.fill(null)
		hud.hotbar.fill(null)
		hud.cursor_item = null
		hud.refresh_slots()
	player_died.emit()
	Sfx.play_at("entity/player/hurt", global_position + Vector3.UP, world)

## Bring the player back to life at `pos`.
func respawn(pos: Vector3) -> void:
	_fall_peak = pos.y
	velocity = Vector3.ZERO
	knockback = Vector3.ZERO
	global_position = pos
	hurt(-20)
	feast(20)
	is_dead = false

var air := 15.0   # seconds of breath
var _drown_timer := 0.0

func _update_breath(delta: float) -> void:
	var underwater: bool = world.fluid_at(get_eye_position()) == &"water"
	if not underwater or not can_be_hurt or is_dead:
		air = minf(air + delta * 4.0, 15.0)
		_drown_timer = 0.0
		return
	air -= delta
	if air > 0.0: return
	_drown_timer -= delta
	if _drown_timer <= 0.0:
		_drown_timer = 1.0
		if world.rules.drowning_damage: hurt(2)


@onready var collider_stand_y : float = collider.position.y   # 0.9, read from the scene

func set_crouching(value: bool) -> void:
	is_crouching = value
	var h := crouch_height if value else stand_height
	collider.shape.size.y = h
	# keep the capsule's feet where they were
	collider.position.y = collider_stand_y - (stand_height - h) / 2.0
	# (the head and camera are lowered smoothly by PlayerAnimator, not snapped here)

func can_stand() -> bool:
	# Sweep the crouched body upward; if it hits something, there's no headroom
	return not test_move(global_transform, Vector3.UP * (stand_height - crouch_height))

## Rotate us to look around.
## Base of controller rotates around y (left/right). Head rotates around x (up/down).
## Modifies look_rotation based on rot_input, then resets basis and rotates by look_rotation.
func rotate_look(rot_input : Vector2):
	rot_input *= look_scale
	look_rotation.x -= rot_input.y * look_speed
	look_rotation.x = clamp(look_rotation.x, deg_to_rad(-85), deg_to_rad(85))
	look_rotation.y -= rot_input.x * look_speed
	transform.basis = Basis()
	rotate_y(look_rotation.y)
	head.transform.basis = Basis()
	head.rotate_x(look_rotation.x)

func enable_freefly():
	#collider.disabled = true   <- only in sprectator
	freeflying = true
	velocity = Vector3.ZERO

func disable_freefly():
	#collider.disabled = false
	freeflying = false

func capture_mouse():
	if uses_mouse: Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	else: Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)
	mouse_captured = true

func release_mouse():
	if uses_mouse: Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	mouse_captured = false if uses_mouse else true

## Checks if some Input Actions haven't been created.
## Disables functionality accordingly.
func check_input_mappings():
	if can_move and not InputMap.has_action(input_left):
		push_error("Movement disabled. No InputAction found for input_left: " + input_left)
		can_move = false
	if can_move and not InputMap.has_action(input_right):
		push_error("Movement disabled. No InputAction found for input_right: " + input_right)
		can_move = false
	if can_move and not InputMap.has_action(input_forward):
		push_error("Movement disabled. No InputAction found for input_forward: " + input_forward)
		can_move = false
	if can_move and not InputMap.has_action(input_back):
		push_error("Movement disabled. No InputAction found for input_back: " + input_back)
		can_move = false
	if can_jump and not InputMap.has_action(input_jump):
		push_error("Jumping disabled. No InputAction found for input_jump: " + input_jump)
		can_jump = false
	if can_sprint and not InputMap.has_action(input_sprint):
		push_error("Sprinting disabled. No InputAction found for input_sprint: " + input_sprint)
		can_sprint = false

func _on_is_dead_changed(is_true: bool) -> void:
	if is_true and world.rules.show_death_messages: hud._chat_print(username+" died.")

func _on_current_gamemode_changed(gamemode: Variant) -> void:
	can_be_hurt = false if gamemode == Gamemode.CREATIVE or gamemode == Gamemode.SPECTATOR else true
	can_freefly = true if current_gamemode == Gamemode.CREATIVE or gamemode == Gamemode.SPECTATOR else false 


func _on_hud_current_hotbar_slot_changed(slot: int) -> void:
	held_item = inv.hotbar[slot]


func _on_inventory_refresh_slots() -> void:
	hud.refresh_slots()
