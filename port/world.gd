extends Node3D

const SAVE_VERSION := 7   # 6: chunks are saved as real cells (see VoxelWorld). 5 saved GridMap snapshots, 3 and 4 one big list; all three still load
const VOID_Y := -64       # falling below this hurts, wherever you are (the world has no edge any more)
const INITIAL_CHUNK_RADIUS := 2   # chunks loaded around the spawn before the game starts; the rest stream in
const NEIGHBORS: Array[Vector3i] = [
	Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD]
const NEEDS_SUPPORT := [&"short_grass", &"poppy", &"cornflower", &"torch",
	&"redstone_torch", &"snow", &"redstone", &"cactus"]
## Blocks that use the furnace screen and ticker, and how fast they cook (blast furnaces and smokers do double).
const FURNACE_SPEED := {&"furnace": 1.0, &"blast_furnace": 2.0, &"smoker": 2.0}
const SMELT_TIME := 10.0     # the furnace UI draws its arrow out of 10, so cooking is scaled to that whatever the recipe's own time

enum World { OVERWORLD, THE_NETHER, THE_END, THE_SIFT }
var generator: TerrainGenerator
var world_seed := randi()
var chunks: VoxelWorld       # the world itself: every block of every loaded chunk, and the meshes and collision made from them
var models: BlockModels      # the terrain MeshLibrary, baked once for the chunk mesher
const MIN_BUILD_HEIGHT := -64
const MAX_BUILD_HEIGHT := 384
const SEA_LEVEL := 63


# The two GridMap nodes stay in the scene only as holders of the MeshLibraries: nothing is placed in them any more.
@onready var grid_map: GridMap = $Terrain
@onready var fluids_map: GridMap = $Fluids

var world_spawn : Vector3
var players: Array[Node]
var player_count: int
var connected_joypads: Array[int]
var _sleepers := {}
const PLAYER_SCENE := preload("uid://dljbtsjb2dre6")

var entities := []
## mob id -> scene, for spawn_mob() (the /summon command and the hostile spawner use it)

# The three systems this file now drives. They're plain child nodes, created in _ready().
var states: BlockStates      # per-cell block state: lit furnaces, bed halves, fence arms
var day_night: DayNight      # the clock, the sun and the sky
@onready var weather: Weather = $Weather   # rain and thunder (a node in world.tscn)
@onready var clouds: Clouds = $Clouds      # the cloud layer (also in world.tscn)
var spawner: MobSpawner      # hostile mobs
var rules := GameRule.new()   # this world's game rules, saved with it
var ticks: TickManager        # /tick rate and /tick freeze
var random_ticker: RandomTicker

func _ready() -> void:
	var loading := LoadingScreen.new()
	add_child(loading)
	_set_loading(true)
	loading.set_status("Preparing...", 0.05)
	await get_tree().process_frame
	await get_tree().process_frame

	var s := PLAYER_SCENE.instantiate()
	var player := s.get_child(0).get_child(0)
	var pads := Input.get_connected_joypads()
	if not Global.main_input_keyboard and not pads.is_empty():
		player.bind_to_device(1, pads[0], false)
		connected_joypads.append(pads[0])   # only the pad player 1 uses counts as taken
	else:
		player.bind_to_device(1, InputEvent.DEVICE_ID_KEYBOARD, true)
	player_count = 1
	self.add_child(s)
	viewports.append(s)
	# These have to exist before load_game(), which fills them in.
	states = BlockStates.new()
	add_child(states)
	states.setup(self)
	day_night = DayNight.new()
	add_child(day_night)
	day_night.setup(env)
	spawner = MobSpawner.new()
	add_child(spawner)
	spawner.setup(self)
	ticks = TickManager.new()
	add_child(ticks)
	random_ticker = RandomTicker.new()
	add_child(random_ticker)
	random_ticker.setup(self)
	chunks = VoxelWorld.new()
	add_child(chunks)
	chunks.chunk_loaded.connect(_on_chunk_loaded)
	chunks.chunk_ready.connect(_on_chunk_ready)
	chunks.chunk_unloading.connect(_on_chunk_unloading)
	_setup_outline()   # shared meshes/textures; each player gets their own copies in _create_fx()
	_setup_crack()
	_setup_players()
	adjust_ui()
	weather.focus = player
	day_night.weather = weather
	clouds.follow = player
	clouds.day_night = day_night
	clouds.weather = weather
	Global.settings_changed.connect(_on_setting_changed)
	if fluids_map.mesh_library == null:
		fluids_map.mesh_library = preload("uid://bt86017oxii2w")
	_setup_water_surface()
	loading.set_status("Baking block models...", 0.25)
	await get_tree().process_frame
	models = BlockModels.from_library(grid_map.mesh_library)
	models.attach(Registry.runtime_blocks)
	models.set_fluid_materials(fluids_map.mesh_library)

	loading.set_status("Generating terrain...", 0.4)
	await get_tree().process_frame
	if not load_game():
		_init_generator(randi())
		generate_world()

	loading.set_status("Finishing up...", 0.9)
	await get_tree().process_frame

	for b in Registry.blocks.values():
		if grid_map.mesh_library.find_item_by_name(b.mesh_name) == GridMap.INVALID_CELL_ITEM:
			push_warning("Block '%s': no mesh '%s' in terrain library" % [b.id, b.mesh_name])
	BlockRules.validate(grid_map.mesh_library)
	for item_id in [&"bucket", &"water_bucket", &"lava_bucket"]:
		if Registry.get_item(item_id) == null:
			push_warning("Bucket item '%s' isn't in data/items, so buckets won't fully work" % item_id)
	Pathfinder.is_solid = func(c: Vector3i) -> bool:
		if not in_world_bounds(c.x, c.z): return true    # keeps mobs from pathing off the map
		return is_solid_at(c)
	Pathfinder.fluid_at = func(c: Vector3i) -> StringName:
		return fluid_at(Vector3(c) + Vector3(0.5, 0.5, 0.5))

	_set_loading(false)
	loading.finish()

## While loading, nothing in the world should tick, and players shouldn't fall through unloaded chunks.
func _set_loading(on: bool) -> void:
	set_process(not on)
	set_physics_process(not on)
	set_process_unhandled_input(not on)   # a controller pressing Start mustn't add a player mid-load
	for v in viewports:
		v.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT



func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F6:
		var pl := get_tree().get_nodes_in_group(&"players")
		if not pl.is_empty():
			chunks.light_engine.debug_dump(VoxelWorld.cell_of_pos(players[0].global_position) + Vector3i(0, 1, 0))
	# A new controller presses Settings (Start) and joins as the next free player.
	if not event.is_action_pressed("settings") or event.device == InputEvent.DEVICE_ID_KEYBOARD:
		return
	if connected_joypads.has(event.device):
		return
	var slot := _free_slot()
	if slot == -1:
		return   # already at MAX_PLAYERS
	var container: SubViewportContainer = PLAYER_SCENE.instantiate()
	var new_player: Player = container.get_child(0).get_child(0)
	new_player.bind_to_device(slot, event.device, false)
	connected_joypads.append(event.device)
	add_child(container)
	viewports.append(container)
	_setup_players()
	_restore_saved_player(new_player)   # spawn point, or their saved data if this slot has some
	adjust_ui()
	get_viewport().set_input_as_handled()

const MAX_PLAYERS := 4
var viewports : Array[SubViewportContainer]
var _saved_players: Array = []   # per-player dictionaries from the save file

## Everything the world tracks separately for each player. All the viewports share one 3D world,
## so each player gets their own outline and crack meshes, drawn only by their own camera.
class PlayerFX:
	var outline: MeshInstance3D
	var outline_key := -1   # which outline shape is currently shown (see _outline_for)
	var crack: MeshInstance3D
	var crack_mat: ShaderMaterial
	var break_cell := Vector3i(0, -999999, 0)
	var break_progress := 0.0
	var break_cooldown := 0.0
	var hurt_timer := 0.0
	var hit_timer := 0.0
	var in_void := false
	var mob_hit := {}
	var env: Environment

var fx := {}   # Player -> PlayerFX

func spawn_break_particles(cell: Vector3i, block: BlockDef) -> void:
	var lib_id := grid_map.mesh_library.find_item_by_name(block.mesh_name)
	if lib_id == GridMap.INVALID_CELL_ITEM: return
	var p := CPUParticles3D.new()
	p.mesh = grid_map.mesh_library.get_item_mesh(lib_id)
	p.set_instance_shader_parameter("as_item", 1.0)   # same trick as dropped_item.gd
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 14
	p.lifetime = 0.7
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3.ONE * 0.4
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.5
	p.gravity = Vector3(0, -12, 0)
	p.scale_amount_min = 0.08
	p.scale_amount_max = 0.14
	p.finished.connect(p.queue_free)
	add_child(p)
	p.global_position = cell_center(cell)
	p.emitting = true


## Which sound set a cell uses.
func sound_at_cell(cell: Vector3i) -> String:
	var b := block_at_cell(cell)
	return String(b.step_sound) if b != null else "step/stone"

## A generic burst of square "smoke" bits: mob deaths, explosions, splashes.
func spawn_puff(pos: Vector3, amount := 12, color := Color.WHITE, speed := 1.5, size := 0.25) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = mat
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var p := CPUParticles3D.new()
	p.mesh = quad
	p.color = color
	p.color_ramp = fade
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = 0.8
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, 1.0, 0)   # smoke drifts up slightly
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	p.finished.connect(p.queue_free)
	add_child(p)
	p.global_position = pos
	p.emitting = true


func _free_slot() -> int:
	for i in range(1, MAX_PLAYERS + 1):
		var taken := false
		for p: Player in players:
			if p.player_slot == i:
				taken = true
		if not taken:
			return i
	return -1






## Safe to call any time: players that are already set up are skipped, so nothing is connected twice.
func _setup_players() -> void:
	for p: Player in get_tree().get_nodes_in_group(&"players"):
		if players.has(p) or p.is_queued_for_deletion():
			continue
		players.append(p)
		p.world = self
		_create_fx(p)
		p.hit_pressed.connect(_on_player_hit_pressed.bind(p))
		p.use_pressed.connect(_on_player_use_pressed.bind(p))
		p.select_pressed.connect(_on_player_select_pressed.bind(p))
		p.drop_item_pressed.connect(_on_player_drop_item_pressed.bind(p))
		var ui := p.hud
		ui.get_node("MenuBG/PauseMenu/Save").pressed.connect(_on_save_quit_pressed.bind(p))
		ui.get_node("DeathScreen/CenterContainer/VBoxContainer/resume").pressed.connect(_on_respawn_pressed.bind(p))
		ui.get_node("DeathScreen/CenterContainer/VBoxContainer/quit").pressed.connect(get_tree().quit)
	player_count = players.size()

var _outline_mat: StandardMaterial3D
var _outline_cache := {}   # key (model + orientation) -> ArrayMesh of line edges

func _setup_outline() -> void:
	_outline_mat = StandardMaterial3D.new()
	_outline_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_outline_mat.albedo_color = Color(0, 0, 0, 0.8)
	_outline_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	#_outline_mat.no_depth_test = true


## A wireframe mesh with one box per entry of `boxes` (block-local, from InteractionBoxes), cached by shape.
func _outline_for(boxes: Array, key: int) -> Mesh:
	if _outline_cache.has(key):
		return _outline_cache[key]
	var verts := PackedVector3Array()
	for box: AABB in boxes:
		var b := box.grow(0.005)   # a hair bigger so it doesn't z-fight with the faces
		for i in 8:
			var corner := Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1)
			for bit in [1, 2, 4]:
				if i & bit == 0:
					verts.append(b.position + b.size * corner)
					verts.append(b.position + b.size * (corner + Vector3(bit & 1, (bit >> 1) & 1, (bit >> 2) & 1)))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	mesh.surface_set_material(0, _outline_mat)
	_outline_cache[key] = mesh
	return mesh

const OVERLAY_BITS := 0b1111 << 14   # layers 15-18, one per player

func _create_fx(p: Player) -> PlayerFX:
	var f := PlayerFX.new()
	#var bit := 1 << (9 + p.player_slot)   # render layers 11-14, one per player
	var bit := 1 << (13 + p.player_slot)   # slots 1-4 -> layers 15-18
	f.outline = MeshInstance3D.new()
	f.outline.layers = bit
	#f.outline.layers = 1
	f.outline.visible = false
	add_child(f.outline)
	f.crack_mat = ShaderMaterial.new()
	f.crack_mat.shader = _crack_shader
	f.crack = MeshInstance3D.new()
	f.crack.mesh = _crack_box
	f.crack.material_override = f.crack_mat
	f.crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	f.crack.layers = bit
	f.crack.visible = false
	add_child(f.crack)
	# This player's camera only draws their own overlays, not the other players'.
	var cam := p.get_viewport().get_camera_3d()
	if cam:
		var e := env.duplicate()          # the Sky resource stays shared, which is what you want
		cam.environment = e
		Global.apply_quality(p.get_viewport(), e)
		f.env = e                          # add `var env: Environment` to PlayerFX
		day_night.setup(e)
		if viewports.size() > 1: cam.keep_aspect = Camera3D.KEEP_WIDTH
	fx[p] = f
	return f


# _update_fog becomes per-player
func _update_fog() -> void:
	for p: Player in players:
		var e: Environment = fx[p].env
		var kind := fluid_at(p.get_eye_position())
		e.fog_enabled = kind != &""
		if kind == &"water": e.fog_light_color = Color(0.1, 0.3, 0.6); e.fog_density = 0.08
		elif kind == &"lava": e.fog_light_color = Color(0.9, 0.3, 0.05); e.fog_density = 0.6


func _setup_water_surface() -> void:
	var lib := fluids_map.mesh_library
	if lib.find_item_by_name("water_surface") != GridMap.INVALID_CELL_ITEM: return
	var water_id := lib.find_item_by_name("water")
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	plane.material = lib.get_item_mesh(water_id).material
	var id := lib.get_last_unused_item_id()
	lib.create_item(id)
	lib.set_item_name(id, "water_surface")
	lib.set_item_mesh(id, plane)
	lib.set_item_mesh_transform(id, Transform3D(Basis.IDENTITY, Vector3(0, 0.4, 0)))
	lib.set_item_mesh(water_id, null)   # interior water: logic only, nothing drawn

@onready var env: Environment = $Environment.environment

func fluid_at(pos: Vector3) -> StringName:
	var cell := world_to_cell(pos)
	var v := chunks.get_cell(cell)
	if not Cell.has_fluid(v): return &""
	if Cell.fluid_is_lava(v): return &"lava"
	# Water: the top cell of a column only fills up to its surface, so above that you're out of the water.
	if not Cell.has_fluid(chunks.get_cell(cell + Vector3i.UP)) and pos.y - cell.y >= ChunkMesher.FLUID_TOP:
		return &""
	return &"water"


const ATTACK_DAMAGE := 2
const ANIMAL_CAP := 40              # passive mobs alive at once, over all loaded chunks
const ANIMAL_CHUNK_CHANCE := 0.3    # chance that a newly generated chunk gets a small herd

## A new chunk sometimes gets a herd of one kind of animal. Chunks restored from a save don't (their animals
## aren't saved, so they'd come back as extras), and animals don't outlive their chunk: see _on_chunk_unloading.
func _spawn_animals(chunk: Vector2i) -> void:
	if not rules.spawn_mobs: return
	if randf() > ANIMAL_CHUNK_CHANCE: return
	var animals := get_tree().get_nodes_in_group("mobs").filter(func(m: Node) -> bool: return not m.is_in_group("hostile"))
	if animals.size() >= ANIMAL_CAP: return
	var scene: PackedScene = SpawnEntity.passive_scenes().pick_random()
	var x0 := chunk.x * TerrainGenerator.CHUNK_SIZE
	var z0 := chunk.y * TerrainGenerator.CHUNK_SIZE
	var wanted := randi_range(2, 4)
	for _try in 12:   # tries, not animals: water and trees just skip
		if wanted <= 0: break
		var x := x0 + randi() % TerrainGenerator.CHUNK_SIZE
		var z := z0 + randi() % TerrainGenerator.CHUNK_SIZE
		var h := generator.height_at(x, z)
		if h <= SEA_LEVEL + 1 or generator.has_tree(x, z): continue
		var mob: Mob = scene.instantiate()
		add_child(mob)
		mob.global_position = Vector3(x + 0.5, h + 1.5, z + 0.5)
		wanted -= 1
		entities.append(mob)

func spawn_drop(item_id: StringName, count: int, pos: Vector3, vel := Vector3.ZERO) -> void:
	var d := DroppedItem.new()
	add_child(d)
	d.setup(item_id, count)
	d.global_position = pos
	d.linear_velocity = vel
	entities.append(d)

func _raycast_mobs(player: Player) -> Dictionary:
	var space := get_world_3d().direct_space_state
	if space == null: return {}    # only happens outside the physics step
	var from = player.get_eye_position()
	var to = from + player.get_look_direction() * player.reach
	var q := PhysicsRayQueryParameters3D.create(from, to, 2)   # mask: layer 2 only
	return space.intersect_ray(q)

## The mob under the crosshair, refreshed every PHYSICS frame. Physics queries are only allowed during the
## physics step: with Project Settings > Physics > 3D > "Run on Separate Thread" on, the space simply isn't
## there during _process, so asking for it from there gave "intersect_ray on a null value". _process and
## the input handlers read this cached result instead.
func _physics_process(_delta: float) -> void:
	for p: Player in players:
		var f: PlayerFX = fx.get(p)
		if f: f.mob_hit = {} if p.is_game_paused else _raycast_mobs(p)

func _on_save_quit_pressed(player: Player) -> void:
	if players.size() > 1:
		_remove_player(player)   # the others keep playing; this saves the world too
		return
	save_game()
	player.hud.hide()   # keep the pause menu out of the save icon
	await RenderingServer.frame_post_draw
	Global.save_icon(player.get_viewport().get_texture().get_image())
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

# --- Dying and respawning ---------------------------------------------------

func _on_area_3d_body_entered(body: Node3D) -> void:
	if body is Player and fx.has(body): fx[body].in_void = true

func _on_void_body_exited(body: Node3D) -> void:
	if body is Player and fx.has(body): fx[body].in_void = false

const LAVA_DAMAGE := 2
const LAVA_INTERVAL := 0.5
const STARVING_DAMAGE := 1
const STARVING_INTERVAL := 5.0





func _process(delta: float) -> void:
	var active: Array = players.filter(func(p): return not p.is_game_paused)
	# One switch for the clock: the advance_time rule, /tick freeze, or everybody being in the pause menu.
	day_night.paused = not rules.advance_time or not ticks.running or active.is_empty()
	weather.set_process(not day_night.paused)
	weather.cycle_enabled = rules.advance_weather
	if active.is_empty(): return   # everyone is paused
	if not _sleepers.is_empty() and not day_night.is_night(): _sleepers.clear()
	_update_fog()
	_tick_furnaces(ticks.sim_delta(delta))
	for player: Player in active:
		var f: PlayerFX = fx[player]
		var t := get_targeted_block(player)
		#print(t != null, " ", player.hud.ui_state)
		f.outline.visible = t != null and player.hud.ui_state == player.hud.UIState.PLAYING
		if f.outline.visible:
			f.outline.global_position = cell_center(t.cell)
			var boxes := InteractionBoxes.boxes_for(self, t.cell, t.value)
			var key := boxes.hash()
			if key != f.outline_key:   # only swap the mesh when the targeted shape actually changed (fence arms too)
				f.outline_key = key
				f.outline.mesh = _outline_for(boxes, key)
		_update_breaking(delta, player)
		if rules.reduced_debug_info:
			player.hud.get_node("DebugInfo/coordinates").text = "Reduced debug info"
		else: if player.is_debug_enabled:
			var pos := player.global_position
			player.hud.get_node("DebugInfo/coordinates").text = "X: %.1f Y: %.1f Z: %.1f  Biome: %s  Day %d %s" % [pos.x, pos.y, pos.z, generator.biome_at(floori(pos.x), floori(pos.z)), day_night.day_count + 1, day_night.get_clock_string()]
		var in_lava: bool = rules.fire_damage and (fluid_at(player.global_position) == &"lava" \
			or fluid_at(player.global_position + Vector3.DOWN * 0.8) == &"lava")
		if (f.in_void or player.global_position.y < VOID_Y or in_lava or player.is_starving) and not player.is_dead and player.can_be_hurt:
			player.taking_damage = true
			f.hurt_timer += delta
			var interval := LAVA_INTERVAL if in_lava else STARVING_INTERVAL if player.is_starving else 0.8
			if f.hurt_timer >= interval:
				f.hurt_timer = 0.0
				player.hurt(LAVA_DAMAGE if in_lava else STARVING_DAMAGE if player.is_starving else 5)
		else:
			f.hurt_timer = 0.0
			player.taking_damage = false

func _on_character_body_3d_player_died(player: Player) -> void:
	if rules.immediate_respawn:
		_respawn_now.call_deferred(player)   # deferred: die() is still busy dropping the inventory
		return
	player.hud.set_ui_state(player.hud.UIState.DEAD)

func _respawn_now(player: Player) -> void:
	if player.is_dead:   # (this can be called twice if both death signals are connected)
		player.respawn(_respawn_point(player))

func _on_respawn_pressed(player: Player) -> void:
	if player.hud.ui_state != player.hud.UIState.DEAD: return
	player.respawn(_respawn_point(player))
	player.hud.set_ui_state(player.hud.UIState.PLAYING)

func _on_player_is_dead_changed(is_true: bool, player: Player) -> void:
	if is_true: _on_character_body_3d_player_died(player)

# --- Targeting blocks -------------------------------------------------------

func get_targeted_block(player: Player) -> VoxelRaycast.Hit:
	var hit := VoxelRaycast.cast_ray(chunks, player.get_eye_position(), player.get_look_direction(), player.reach, false, _interaction_boxes)
	if hit != null:
		_resolve_hit(hit)
	return hit

## What the targeting raycast and the outline both use, so they always agree. See interaction_boxes.gd.
func _interaction_boxes(cell: Vector3i, value: int) -> Array:
	return InteractionBoxes.boxes_for(self, cell, value)


## Fills in what the raycast can't know: the BlockDef of the cell it hit, and the old-style MeshLibrary item id.
func _resolve_hit(hit: VoxelRaycast.Hit) -> void:
	hit.block = BlockLookup.block_of(hit.value, Registry.runtime_blocks)
	hit.item = grid_map.mesh_library.find_item_by_name(BlockLookup.mesh_name_of(hit.value, Registry.runtime_blocks))


func _on_player_hit_pressed(player: Player) -> void:
	var target := get_targeted_block(player)
	var mob := _mob_in_front(target, player)
	if mob != null:
		mob.hurt(_held_attack_damage(player), player.global_position)
		Sfx.play_at("entity/player/attack/weak", player.global_position, get_parent(), -6.0, 0.25)

func _held_attack_damage(player: Player) -> int:
	var held = player.held_item
	if held == null: return 1
	var def: ItemDef = Registry.get_item(held.id)
	return roundi(def.attack_damage()) if def != null else 1

signal update_furnace()
signal smelted_item()

var furnaces := {}  # Vector3i -> {slots=[input,fuel,output], burn, burn_max, cook}
func _tick_furnaces(delta: float) -> void:   # call from _process
	for cell in furnaces:
		if not in_world_bounds(cell.x, cell.z): continue   # its chunk isn't loaded: paused
		var fblock := block_at_cell(cell)
		if fblock == null or not FURNACE_SPEED.has(fblock.id): continue
		var speed: float = FURNACE_SPEED[fblock.id]
		var f = furnaces[cell]
		var s: Array = f.slots
		# Registry.smelts_to / fuel_time understand tags (logs -> charcoal, sand -> glass, planks as fuel);
		# the old code looked ids up in the plain tables, and read the fuel time from the cook-time table.
		var out_id = Registry.smelts_to(s[0].id) if s[0] else null
		var out_def: ItemDef = Registry.get_item(out_id) if out_id != null else null
		var can: bool = out_def != null and (s[2] == null or (s[2].id == out_id and s[2].count < out_def.max_stack))
		if f.burn <= 0.0 and can and s[1] != null:
			var t := Registry.fuel_time(s[1].id)
			if t > 0.0:
				f.burn = t; f.burn_max = t
				if s[1].id == &"lava_bucket":
					s[1] = {"id": &"bucket", "count": 1}
				else:
					s[1].count -= 1
					if s[1].count <= 0: s[1] = null
		if f.burn > 0.0:
			f.burn -= delta
			if can:
				f.cook += delta * speed * (SMELT_TIME / Registry.cook_time(s[0].id))
			else:
				f.cook = 0.0
			if can and f.cook >= SMELT_TIME:
				f.cook = 0.0
				s[0].count -= 1
				if s[0].count <= 0: s[0] = null
				if s[2] == null: s[2] = {"id": out_id, "count": 1}
				else: s[2].count += 1
				smelted_item.emit()
		else:
			f.cook = 0.0
		# Light the furnace mesh while fuel is burning. set_state does nothing if nothing changed.
		states.set_state(cell, &"lit", f.burn > 0.0)
		update_furnace.emit()

var chests := {}
func _new_chest() -> Dictionary:
	var slots := []
	slots.resize(27)
	return {"slots": slots}


func _on_player_use_pressed(player: Player) -> void:
	var target := get_targeted_block(player)
	var hit_block : BlockDef
	if target != null: hit_block = target.block
	if hit_block != null and hit_block.id == &"crafting_table" and not player.is_crouching:
		player.hud.set_ui_state(player.hud.UIState.CONTAINER)
		return
	if hit_block != null and FURNACE_SPEED.has(hit_block.id) and not player.is_crouching:
		if not furnaces.has(target.cell):
			furnaces[target.cell] = {"slots": [null, null, null], "burn": 0.0, "burn_max": 0.0, "cook": 0.0}
		player.hud.open_furnace(furnaces[target.cell].slots)
		return
	if hit_block != null and BlockRules.kind_for(hit_block) == &"chest" and not player.is_crouching:
		if not chests.has(target.cell) or not (chests[target.cell].slots is Array):
			chests[target.cell] = _new_chest()
		player.hud.open_chest(chests[target.cell].slots)
		return
	if hit_block != null and BlockRules.kind_for(hit_block) == &"bed" and not player.is_crouching:
		_use_bed(target.cell, player)
		return
	if hit_block != null and not player.is_crouching and states.interact(target.cell, player):
		return
	if _use_bucket(player):
		return
	if target != null:
		if target.place_cell.y < MIN_BUILD_HEIGHT:
			player.hud._chat_print("Cannot build below Y:0")
			return
		if target.place_cell.y > MAX_BUILD_HEIGHT:
			player.hud._chat_print("Cannot build above Y:64")
			return
	if player.held_item == null: return
	var def: ItemDef = Registry.get_item(player.held_item.id)
	if def == null: return
	if target == null:
		if not def.is_food():
			return
	# use_on_block() used to be called up to three times per click (the second `if` repeated the
	# first, and its body was a third call). Once is enough, and blocks are consumed on success.
	if def.use_on_block(self, target, player) and def is BlockItemDef:
		_consume_held_item(player)

func _consume_held_item(player: Player) -> void:
	if player.current_gamemode == Player.Gamemode.CREATIVE: return
	var slot = player.hud.current_hotbar_slot
	player.inv.hotbar[slot].count -= 1
	if player.inv.hotbar[slot].count <= 0:
		player.inv.hotbar[slot] = null
	player.hud.refresh_slots()

func place_block(block_id: StringName, hit: VoxelRaycast.Hit, player: Player) -> bool:
	var block: BlockDef = Registry.get_block(block_id)
	if block == null: return false
	var frac := _hit_fraction(hit, player)
	if BlockRules.is_multi(block_id):    # bed, door (and later double chests...)
		var turns := _facing_turns(player)
		if not states.can_place_multi(block_id, hit.place_cell, turns, player): return false
		var extra := {}
		if BlockRules.kind_of(block_id) == &"door":
			extra["hinge"] = states.door_hinge(block_id, hit.place_cell, turns, frac)
		states.place_multi(block_id, hit.place_cell, turns, extra)
		Sfx.play_at("%s" % block.place_sound, cell_center(hit.place_cell), self)
		return true
	var rid: int = Registry.runtime_of.get(block_id, 0)
	var cell := hit.place_cell
	if rid == 0: return false
	var placement := BlockRules.placement_for(block)
	if placement == BlockRules.Placement.SLAB and _merge_slab(hit, block, rid, player):
		return true
	var existing := chunks.get_cell(cell)
	if existing & Cell.ID_MASK != 0: return false
	if _cell_overlaps_player(cell, player): return false
	var info := BlockRules.place_info(placement, hit.normal, player.get_look_direction(), frac)
	var value := Cell.make(rid, info["orientation"], info["part"])
	if Cell.has_fluid(existing) and BlockRules.is_waterloggable(block) and not Cell.fluid_is_lava(existing):
		value = Cell.with_fluid(value, Cell.fluid_level(existing), false)   # a fence keeps the water around it; anything else pushes it out
	chunks.set_cell(cell, value)
	if not info["state"].is_empty():
		states.init_state(cell, info["state"])      # stairs facing, trapdoor / gate turns
	Sfx.play_at("%s" % block.place_sound, cell_center(cell), self)
	states.refresh(cell)               # e.g. a new fence looks around for neighbours; stairs find their corner shape
	states.refresh_neighbors(cell)     # ...and the neighbours look at it
	#if block.luminous != 0:
	#	var le := LightEngine.new()
	#	le.add_light(hit.place_cell)
	#	for d in le.DIRS:
	#		le._spread(ChunkData.light)
	#		le._get_block_light(d)
	return true

## Where inside the NEW cell the click landed (0..1 on each axis). The raycast doesn't hand over the exact point, so
## it is worked out by running the player's view ray against the plane of the face that was hit.
func _hit_fraction(hit: VoxelRaycast.Hit, player: Player) -> Vector3:
	var n := Vector3(hit.normal)
	var dir := player.get_look_direction()
	var denom := dir.dot(n)
	var middle := Vector3(0.5, 0.5, 0.5)
	if absf(denom) < 0.0001:
		return middle
	var on_face := Vector3(hit.cell) + middle + n * 0.5          # a point on the clicked face of the block that was hit
	var t := (on_face - player.get_eye_position()).dot(n) / denom
	var point := player.get_eye_position() + dir * t
	var f := point - Vector3(hit.place_cell)
	return Vector3(clampf(f.x, 0.0, 1.0), clampf(f.y, 0.0, 1.0), clampf(f.z, 0.0, 1.0))

## Placing a slab on the open half of the same slab makes a double slab (part 2) instead of a new block.
func _merge_slab(hit: VoxelRaycast.Hit, block: BlockDef, rid: int, player: Player) -> bool:
	var c := hit.cell
	var v := chunks.get_cell(c)
	if v & Cell.ID_MASK != rid: return false
	var part := Cell.part(v)
	if not ((part == 0 and hit.normal == Vector3i.UP) or (part == 1 and hit.normal == Vector3i.DOWN)): return false
	if _cell_overlaps_player(c, player): return false
	chunks.set_cell(c, Cell.with_part(v, 2))
	Sfx.play_at("%s" % block.place_sound, cell_center(c), self)
	states.refresh_neighbors(c)
	return true

## How many quarter-turns the player is facing away from -Z (0..3).
func _facing_turns(player: Player) -> int:
	return posmod(roundi(player.look_rotation.y / (PI / 2.0)), 4)

func _facing_orientation(player: Player) -> int:
	var yaw := roundf(player.look_rotation.y / (PI / 2.0)) * (PI / 2.0)
	return Orient.from_basis(Basis(Vector3.UP, yaw))

## Orientation index that points a log's end caps along the clicked face.
## Both caps use the same texture, so we only care about the axis, not the sign.
func _log_orientation(normal: Vector3i) -> int:
	var b := Basis.IDENTITY                       # clicked top/bottom: upright
	if normal.x != 0:
		b = Basis(Vector3.BACK, PI / 2.0)         # clicked an X face: lay it along X
	elif normal.z != 0:
		b = Basis(Vector3.RIGHT, PI / 2.0)        # clicked a Z face: lay it along Z
	return Orient.from_basis(b)

func _on_player_select_pressed(player: Player) -> void:
	if player.current_gamemode != player.Gamemode.CREATIVE: return
	var target := get_targeted_block(player)
	if target == null: return
	player.hud.object_info.set_text(str(target.cell, " ", target.normal, " ", target.place_cell))
	var block: BlockDef = target.block
	if block == null: return
	var def: ItemDef = Registry.get_item(block.id)
	if def == null: return
	player.inv.hotbar[player.hud.current_hotbar_slot] = {"id": block.id, "count": def.max_stack}
	player.hud.refresh_slots()

func _on_player_drop_item_pressed(player: Player) -> void:
	var held = player.held_item
	if held == null: return
	spawn_drop(held.id, held.count, player.get_eye_position(), player.get_look_direction() * 5.0)
	player.inv.hotbar[player.hud.current_hotbar_slot] = null
	player.hud.refresh_slots()
	#spawn_drop(held.id, 1, player.get_eye_position(), player.get_look_direction() * 5.0)
	#_consume_held_item()

func _cell_overlaps_player(cell: Vector3i, player: Player) -> bool:
	var cell_box := AABB(Vector3(cell), Vector3.ONE)
	var player_box := AABB(player.global_position - Vector3(0.4, 0.9, 0.4), Vector3(0.8, 1.8, 0.8))
	return cell_box.intersects(player_box)

## The cell a world position is in. (The world node sits at the origin, so this is just floor().)
func world_to_cell(world_pos: Vector3) -> Vector3i:
	return VoxelWorld.cell_of_pos(world_pos)

## The middle of a cell in world space.
func cell_center(cell: Vector3i) -> Vector3:
	return Vector3(cell) + Vector3(0.5, 0.5, 0.5)

## The packed cell value (see Cell) at a cell: block, orientation, fluid. 0 = air.
func cell_at(cell: Vector3i) -> int:
	return chunks.get_cell(cell)

## The block in a cell, or null for air.
func block_at_cell(cell: Vector3i) -> BlockDef:
	return BlockLookup.block_of(chunks.get_cell(cell), Registry.runtime_blocks)

## Replace the block in a cell with another one, keeping its orientation (unless `orientation` >= 0) and any
## fluid in it. For things like a hoe turning dirt into farmland. Returns false if the block doesn't exist.
func set_block(cell: Vector3i, block_id: StringName, orientation := -1) -> bool:
	var rid: int = Registry.runtime_of.get(block_id, 0)
	if rid == 0: return false
	var old := chunks.get_cell(cell)
	var o := orientation if orientation >= 0 else Cell.orientation(old)
	chunks.set_cell(cell, Cell.make(rid, o) | Cell.fluid_only(old))
	states.refresh(cell)
	states.refresh_neighbors(cell)
	return true

func stuck_factor_at(pos: Vector3, height: float) -> Vector3:
	var f := Vector3.ONE
	for y in [0.1, height * 0.5, height - 0.1]:
		var b := block_at_cell(world_to_cell(pos + Vector3(0, y, 0)))
		if b != null:
			f = Vector3(minf(f.x, b.move_factor.x), minf(f.y, b.move_factor.y), minf(f.z, b.move_factor.z))
	return f

const DESTROY_STAGE_0 = preload("uid://biwuj483br6ms")
const DESTROY_STAGE_1 = preload("uid://bntlslvxmypj8")
const DESTROY_STAGE_2 = preload("uid://ktsw34ff5srf")
const DESTROY_STAGE_3 = preload("uid://ddk2voj10g7bq")
const DESTROY_STAGE_4 = preload("uid://c23tvj2xl2sa5")
const DESTROY_STAGE_5 = preload("uid://ifxkru1qwggn")
const DESTROY_STAGE_6 = preload("uid://bgmr86grb6qax")
const DESTROY_STAGE_7 = preload("uid://dvflv6k2sbv5f")
const DESTROY_STAGE_8 = preload("uid://cm8l7nkx8v4ny")
const DESTROY_STAGE_9 = preload("uid://cihqmwkwgsexy")

const DESTROY_OIT_STAGE_0 = preload("uid://dj46kf3vpnmsg")
const DESTROY_OIT_STAGE_1 = preload("uid://iiuqd6q5aofl")
const DESTROY_OIT_STAGE_2 = preload("uid://dyqhjh4dj7e6x")
const DESTROY_OIT_STAGE_3 = preload("uid://p62prked1fom")
const DESTROY_OIT_STAGE_4 = preload("uid://ct8lm45pulf3")
const DESTROY_OIT_STAGE_5 = preload("uid://qd200uyo37x4")
const DESTROY_OIT_STAGE_6 = preload("uid://1fybcupsd1p3")
const DESTROY_OIT_STAGE_7 = preload("uid://cd33k4myd7nwa")
const DESTROY_OIT_STAGE_8 = preload("uid://dnmap03umvtvd")
const DESTROY_OIT_STAGE_9 = preload("uid://b8gl7i2uer6lg")

const CRACK_STAGES := 10
const NO_CELL := Vector3i(0, -999999, 0)
const TOOL_SPEED := {"wooden": 2.0, "stone": 4.0, "copper": 5.0, "iron": 6.0, "diamond": 8.0, "netherite": 9.0, "golden": 12.0}

var _crack_textures: Array[Texture2D] = [DESTROY_STAGE_0, DESTROY_STAGE_1, DESTROY_STAGE_2, DESTROY_STAGE_3, DESTROY_STAGE_4, DESTROY_STAGE_5, DESTROY_STAGE_6, DESTROY_STAGE_7, DESTROY_STAGE_8, DESTROY_STAGE_9]
#var _crack_oit: Array[Texture2D] = [DESTROY_OIT_STAGE_0, DESTROY_OIT_STAGE_1, DESTROY_OIT_STAGE_2, DESTROY_OIT_STAGE_3, DESTROY_OIT_STAGE_4, DESTROY_OIT_STAGE_5, DESTROY_OIT_STAGE_6, DESTROY_OIT_STAGE_7, DESTROY_OIT_STAGE_8, DESTROY_OIT_STAGE_9]
var _crack_shader: Shader
var _crack_box: BoxMesh

## BoxMesh UVs are one atlas split over all six faces, so the crack texture is mapped per face from the
## vertex position instead. If the DESTROY_STAGE textures have no alpha, switch to the OIT set or use
## `ALPHA = c.a * (1.0 - c.r);`.
const CRACK_SHADER_CODE := """
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, cull_back;
uniform sampler2D crack_tex : source_color, filter_nearest;
varying vec3 v_pos;
varying vec3 v_nrm;
void vertex() { v_pos = VERTEX; v_nrm = NORMAL; }
void fragment() {
	vec3 p = v_pos / 1.003 + 0.5;
	vec3 n = abs(v_nrm);
	vec2 uv;
	if (n.x > n.y && n.x > n.z) uv = vec2(p.z, 1.0 - p.y);
	else if (n.y > n.z)         uv = vec2(p.x, p.z);
	else                        uv = vec2(p.x, 1.0 - p.y);
	vec4 c = texture(crack_tex, uv);
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
"""

func _setup_crack() -> void:
	_crack_box = BoxMesh.new()
	_crack_box.size = Vector3.ONE * 1.003
	_crack_shader = Shader.new()
	_crack_shader.code = CRACK_SHADER_CODE

## The BlockDef for a cell's mesh. Variant meshes ("furnace_lit", "bed_head"...) are looked up
## FIRST, so they always resolve to their base block however the Registry happens to list them.
func _block_for_item(item: int) -> BlockDef:
	var mesh_name := grid_map.mesh_library.get_item_name(item)
	var base := BlockRules.block_for_mesh(mesh_name)
	if base != &"":
		var b: BlockDef = Registry.get_block(base)
		if b == null: b = Registry.blocks_by_mesh.get(String(base))   # "<mesh>_lit" when the block's id differs from its mesh name
		if b != null: return b
	return Registry.blocks_by_mesh.get(mesh_name)

## Seconds needed to break `block` with whatever is in the player's hand.
func _break_time(block: BlockDef, player: Player) -> float:
	if player.current_gamemode == player.Gamemode.CREATIVE: return 0.0
	var speed := 1.0
	var held = player.held_item
	if held != null:
		var parts := String(held.id).split("_", false, 1)   # "stone_pickaxe" -> ["stone", "pickaxe"]
		if parts.size() == 2 and StringName(parts[1]) == block.tool_kind and TOOL_SPEED.has(parts[0]):
			speed = TOOL_SPEED[parts[0]]
	return block.hardness / speed

func _mob_in_front(target: VoxelRaycast.Hit, player: Player) -> Mob:
	var f: PlayerFX = fx.get(player)
	if f == null: return null
	var mob_hit: Dictionary = f.mob_hit
	if mob_hit.is_empty() or not is_instance_valid(mob_hit.get("collider")): return null   # nothing there, or it was just freed
	var d := player.get_eye_position().distance_to(mob_hit.position)
	if target == null or d < target.distance:
		return mob_hit.collider as Mob
	return null

func _stop_breaking(player: Player) -> void:
	var f: PlayerFX = fx[player]
	f.break_cell = NO_CELL
	f.break_progress = 0.0
	f.crack.visible = false

func _update_breaking(delta: float, player: Player) -> void:
	var f: PlayerFX = fx[player]
	f.break_cooldown = maxf(f.break_cooldown - delta, 0.0)
	f.hit_timer = maxf(f.hit_timer - delta, 0.0)
	var holding : bool = Input.is_action_pressed(player.input_hit) and player.mouse_captured \
			and player.hud.ui_state == player.hud.UIState.PLAYING
	var t: VoxelRaycast.Hit = get_targeted_block(player) if holding else null
	if t == null or _mob_in_front(t, player) != null:
		_stop_breaking(player)
		return
	var block := t.block
	if block == null or block.hardness < 0.0:
		_stop_breaking(player)
		return
	if f.hit_timer <= 0:
		Sfx.play_at("%s" % block.hit_sound, player.global_position, get_parent(), -6.0, 0.25)
		f.hit_timer = 0.25
	if t.cell != f.break_cell:
		f.break_cell = t.cell
		f.break_progress = 0.0
	if f.break_cooldown > 0.0: return
	f.break_progress += delta
	var needed := _break_time(block, player)
	if f.break_progress >= needed:
		_break_block(t.cell, block, player)
		_stop_breaking(player)
		f.break_cooldown = 0.25
		return
	f.crack.global_position = cell_center(t.cell)
	var stage := clampi(int(f.break_progress / needed * CRACK_STAGES), 0, CRACK_STAGES - 1)
	f.crack_mat.set_shader_parameter("crack_tex", _crack_textures[stage])
	f.crack.visible = true

## Mining level of each tool material (and of a block's `req_tier`). Golden counts as wooden, copper as stone.
## TIERS.find() used to do this, which gave -1 for copper and netherite, so those tools couldn't harvest anything.
const TIER_LEVEL := {&"wooden": 0, &"golden": 0, &"stone": 1, &"copper": 1, &"iron": 2, &"diamond": 3, &"netherite": 4}

func _tier_level(tier: StringName) -> int:
	return TIER_LEVEL.get(tier, 0)

func _tool_tier(block: BlockDef, player: Player) -> int:   # -1 = no matching tool
	var held = player.held_item
	if held == null: return -1
	var parts := String(held.id).split("_", false, 1)
	if parts.size() != 2 or StringName(parts[1]) != block.tool_kind: return -1
	return TIER_LEVEL.get(StringName(parts[0]), -1)


## `drop` is false for blocks that should leave nothing behind; `quiet` skips the sound. `player` may be null (an explosion).
func _break_block(cell: Vector3i, block: BlockDef, player: Variant, drop := true, quiet := false) -> void:
	# A multi-cell block (a bed, a door) goes as a whole. Only the cell that was mined drops anything.
	var center := cell_center(cell)
	var removed_value := chunks.get_cell(cell)       # kept so a double slab can drop both halves
	if not quiet: Sfx.play_at("%s" % block.break_sound, center, self)
	for other in states.cells_of(cell):
		if other == cell: continue
		states.erase(other)
		_remove_block(other)
		states.refresh_neighbors(other)
	states.erase(cell)
	_remove_block(cell)
	states.refresh_neighbors(cell)     # fences next to it lose their arm, stairs next to it lose their corner
	var up_cell := cell + Vector3i.UP
	var up_def := block_at_cell(up_cell)
	if up_def != null:
		var door_above: bool = BlockRules.kind_for(up_def) == &"door" and states.get_state(up_cell).get("part", &"") == &"bottom"
		if up_def.id in NEEDS_SUPPORT or door_above:       # a door can't hang in the air either
			_break_block(up_cell, up_def, player, drop, quiet)
	if FURNACE_SPEED.has(block.id) and furnaces.has(cell):
		for stack in furnaces[cell].slots:
			if stack != null: spawn_drop(stack.id, stack.count, center, Vector3(randf_range(-1, 1), 3, randf_range(-1, 1)))
		furnaces.erase(cell)
	if BlockRules.kind_for(block) == &"chest" and chests.has(cell):
		for stack in chests[cell].slots:
			if stack != null: spawn_drop(stack.id, stack.count, center, Vector3(randf_range(-1, 1), 3, randf_range(-1, 1)))
		chests.erase(cell)
	# Drops. This used to bail out for player == null before reaching here, so explosions never dropped anything,
	# and drop_chance / drop_id_2 were commented out.
	if not drop or not rules.block_drops: return
	if player != null and player.current_gamemode == Player.Gamemode.CREATIVE: return
	var can_harvest: bool = player == null or block.req_tier == &"" or _tool_tier(block, player) >= _tier_level(block.req_tier)
	if not can_harvest: return
	var toss := Vector3(randf_range(-1, 1), 3, randf_range(-1, 1))
	if block.drop_id != &"" and (block.drop_chance >= 100 or randi() % 100 < block.drop_chance):
		var count := randi_range(block.drop_min, block.drop_max)
		if BlockRules.kind_for(block) == &"slab" and Cell.part(removed_value) == 2:
			count *= 2                  # a double slab is two slabs
		spawn_drop(block.drop_id, count, center, toss)
	if block.drop_id_2 != &"" and randi() % 100 < block.drop_chance_2:
		spawn_drop(block.drop_id_2, 1, center, toss)

## Take the block out of a cell. Fluid that was in the cell (a waterlogged fence) stays.
func _remove_block(cell: Vector3i) -> void:
	chunks.set_cell(cell, Cell.fluid_only(chunks.get_cell(cell)))

# --- Save / load ------------------------------------------------------------
func _pack_player(p: Player) -> Dictionary:
	return {
		"player_slot": p.player_slot,
		"username": p.username,
		"slot": p.hud.current_hotbar_slot,
		"player_pos": p.global_position,
		"player_look": p.look_rotation,
		"gamemode": p.current_gamemode,
		"hotbar": p.inv.hotbar,
		"player_health": p.health,
		"player_hunger": p.hunger,
		"player_armor": p.inv.player_armor,
		"inventory": p.inv.inventory,
		"bed_spawn": p.bed_spawn,
	}

func save_game() -> void:
	var packed: Array = players.map(_pack_player)
	var live_slots := players.map(func(p): return p.player_slot)
	for d in _saved_players:
		if not live_slots.has(int(d.get("player_slot", 1))):
			packed.append(d)
	var data := {
		"version": SAVE_VERSION,
		"chunks": chunks.pack(),
		"seed": world_seed,
		"furnaces": furnaces,
		"chests": chests,
		"block_states": states.pack(),
		"clock": day_night.to_dict(),
		"weather": weather.to_dict(),
		"players": packed,
		"gamerules": rules.to_dict(),
	}
	var f := FileAccess.open(Global.save_path, FileAccess.WRITE)
	if f == null:
		push_error("Couldn't save: " + error_string(FileAccess.get_open_error()))
		return
	f.store_var(data)

func load_game() -> bool:
	if not FileAccess.file_exists(Global.save_path): return false
	var f := FileAccess.open(Global.save_path, FileAccess.READ)
	if f == null: return false
	var data = f.get_var()
	if typeof(data) != TYPE_DICTIONARY or not data.get("version", 0) in [3, 4, 5, 6, SAVE_VERSION]:   # older saves just lack the new fields
		push_warning("Save file missing or from another version, ignoring it.")
		return false

	_init_generator(data["seed"])
	if data["version"] >= 6:
		chunks.unpack(data["chunks"])
	else:
		_import_old_save(data)
	states.unpack(data.get("block_states", {}))
	day_night.from_dict(data.get("clock", {}))
	weather.from_dict(data.get("weather", {}))
	rules.from_dict(data.get("gamerules", {}))

	world_spawn = generator.find_spawn()
	furnaces = data.get("furnaces", {})
	chests = data.get("chests", {})
	# Saves from before splitscreen have one "player_data" entry, which belongs to player 1.
	_saved_players = data.get("players", [])
	if _saved_players.is_empty() and data.has("player_data"):
		_saved_players = [data["player_data"]]
	for p: Player in players:
		_restore_saved_player(p)
	return true

## Versions 3 to 5 stored GridMap cells plus a list of dug-out cells. LegacyImport rebuilds real chunks from them:
## it regenerates each changed chunk from the seed, then applies the dug-out cells and the stored blocks and fluids.
## (Version 3 and 4 kept the whole world in two lists; version 5 kept per-chunk snapshots.)
func _import_old_save(data: Dictionary) -> void:
	var snapshots: Dictionary
	if data.has("chunks"):
		snapshots = data["chunks"]
	else:
		snapshots = LegacyImport.snapshots_from_lists(data["terrain"], data["fluids"])
	var cell_for_mesh := func(mesh_name: String, orientation: int) -> int:
		return BlockLookup.cell_for_mesh(mesh_name, orientation, Registry.blocks_by_mesh, Registry.runtime_of)
	chunks.import_legacy(snapshots, data.get("broken", PackedInt32Array()), grid_map.mesh_library, fluids_map.mesh_library, cell_for_mesh)

## Puts a player at the world spawn, then applies their saved data if this slot has any.
## Used for loading a save and for players who join later.
func _restore_saved_player(p: Player) -> void:
	p.velocity = Vector3.ZERO
	p.global_position = world_spawn
	for d: Dictionary in _saved_players:
		if int(d.get("player_slot", 1)) != p.player_slot: continue
		p.bed_spawn = d.get("bed_spawn", NO_CELL)
		p.global_position = d["player_pos"]
		p.look_rotation = d["player_look"]
		p.health = d["player_health"]
		p.hunger = d["player_hunger"]
		p.inv.player_armor = d["player_armor"]
		p.rotate_look(Vector2.ZERO)  # re-applies look_rotation to the body and head
		p.current_gamemode = d["gamemode"]
		p.inv.hotbar = d["hotbar"]
		p.inv.inventory = d["inventory"]
		p.hud.current_hotbar_slot = d["slot"]
		p.hud.refresh_slots()
		break
	chunks.load_around(p.global_position, 2)   # so they never start in mid-air over an unloaded chunk

## Makes the generator (and everything that depends on it) for a seed. New worlds and loaded saves both start here.
func _init_generator(p_seed: int) -> void:
	world_seed = p_seed
	generator = TerrainGenerator.new(world_seed, SEA_LEVEL)
	chunks.setup(generator, models, Registry.runtime_blocks, Registry.runtime_of)   # drops every loaded chunk
	BiomeTint.setup(generator, [grid_map.mesh_library])             # before any chunk loads: they fill its texture in

func generate_world() -> void:
	furnaces.clear()
	chests.clear()
	states.clear()
	world_spawn = generator.find_spawn()
	chunks.load_around(world_spawn, INITIAL_CHUNK_RADIUS)
	for player in get_tree().get_nodes_in_group(&"players"):
		player.velocity = Vector3.ZERO
		player.global_position = world_spawn
		player.bed_spawn = NO_CELL

# --- Chunks coming and going ----------------------------------------------------------------------------------

var _fresh_chunks := {}   # chunks generated from the seed that haven't had their animals yet (they spawn once the ground exists)

func _on_chunk_loaded(chunk: Vector2i, fresh: bool) -> void:
	BiomeTint.bake_chunk(chunk)
	states.refresh_chunk(chunk, not fresh)         # lit furnaces, door poses and fence arms (a fresh chunk can't have fences)
	if fresh:
		_fresh_chunks[chunk] = true

## The chunk is drawn and has collision: now things can safely stand on it.
func _on_chunk_ready(chunk: Vector2i) -> void:
	random_ticker.chunk_added(chunk)
	for d in get_children():                       # items that were waiting here can fall again
		if d is DroppedItem and d.has_meta(&"chunk_frozen") and VoxelWorld.chunk_of_pos(d.global_position) == chunk:
			d.freeze = false
			d.remove_meta(&"chunk_frozen")
	if _fresh_chunks.erase(chunk):
		_spawn_animals(chunk)

func _on_chunk_unloading(chunk: Vector2i) -> void:
	random_ticker.chunk_removed(chunk)
	_fresh_chunks.erase(chunk)
	for m: Node3D in get_tree().get_nodes_in_group("mobs"):
		if VoxelWorld.chunk_of_pos(m.global_position) == chunk:
			m.queue_free()
	for d in get_children():                       # nothing to land on: hold items still instead of letting them fall
		if d is DroppedItem and VoxelWorld.chunk_of_pos(d.global_position) == chunk:
			d.freeze = true
			d.set_meta(&"chunk_frozen", true)
	states.remove_overlays_in_chunk(chunk)         # overlays (fence arms) are nodes, not cells, so they need removing


# --- Looking at the world (used by mobs and the spawner) -----------------------------------------------
# Every block of a loaded chunk is stored, so these just read the cells.

const NO_Y := -999999
## Solid blocks that still let light through (so the sky counts as "visible" through them).
const SEE_THROUGH := [&"glass", &"ice"]

## The world has no edge now. "In bounds" means "its chunk is loaded and drawn", so mobs treat the unloaded distance
## (and chunks that are still being built, which have no collision yet) as a wall, and the spawner only picks spots
## that exist.
func in_world_bounds(x: int, z: int) -> bool:
	return chunks != null and chunks.is_ready_at(x, z)

## Would this cell stop a walking body? Plants and torches don't; stone, logs and leaves do.
func is_solid_at(cell: Vector3i) -> bool:
	var v := chunks.get_cell(cell)
	if v & Cell.ID_MASK != 0:
		var b := BlockLookup.block_of(v, Registry.runtime_blocks)
		if b == null: return true
		if b.id in NEEDS_SUPPORT or not b.collides: return false
		match BlockRules.kind_for(b):
			&"trapdoor", &"fence_gate":
				return not Cell.is_open(v)
			&"door":
				return not states.get_state(cell).get("open", false)     # you can walk through an open door
		return true
	return cell.y < MIN_BUILD_HEIGHT     # below the world is solid; anything unloaded is open

func is_opaque_at(cell: Vector3i) -> bool:
	if not is_solid_at(cell): return false
	var b := block_at_cell(cell)
	return b == null or not b.id in SEE_THROUGH

## How many opaque blocks sit above `cell` (counting stops at `limit`, since that's all callers need).
func cover_depth(cell: Vector3i, limit := 8) -> int:
	var n := 0
	for y in range(cell.y + 1, MAX_BUILD_HEIGHT + 2):
		if is_opaque_at(Vector3i(cell.x, y, cell.z)):
			n += 1
			if n >= limit: break
	return n

func is_sky_exposed(pos: Vector3) -> bool:
	return cover_depth(world_to_cell(pos), 1) == 0

## The highest cell between `around_y + 12` and `around_y - 24` where a 2-block-tall body fits while
## standing on something solid. NO_Y if the column has none. Anchoring on the player's own height is
## what makes this find cave floors when you're underground and the surface when you're not.
func find_standing_y(x: int, z: int, around_y: int) -> int:
	var top := mini(around_y + 12, MAX_BUILD_HEIGHT)
	var low := maxi(around_y - 24, MIN_BUILD_HEIGHT + 1)
	for y in range(top, low - 1, -1):
		var c := Vector3i(x, y, z)
		if is_solid_at(c + Vector3i.DOWN) and not is_solid_at(c) and not is_solid_at(c + Vector3i.UP):
			return y
	return NO_Y

## True if nothing solid is between the two points (terrain layer only; the player is ignored).
func has_line_of_sight(from: Vector3, to: Vector3, player: Player) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [player.get_rid()]
	var space := get_world_3d().direct_space_state
	if space == null: return true    # can't ask right now (outside the physics step): assume clear
	return space.intersect_ray(q).is_empty()

func spawn_mob(id: StringName, pos: Vector3) -> Mob:
	var scene: PackedScene = SpawnEntity.get_scene(id)
	if scene == null: return null
	var node := scene.instantiate()
	var mob := node as Mob
	if mob == null:    # a scene whose root doesn't use mob.gd
		node.queue_free()
		return null
	mob.mob_id = id    
	Mob.pick_variant(id, generator.biome_at(floori(pos.x), floori(pos.z)), mob.variants.keys())# set BEFORE add_child so the mob's _ready() applies the right preset
	add_child(mob)
	mob.global_position = pos
	entities.append(mob)
	return mob


# --- Explosions ---------------------------------------------------------------------------------------------

## Blow a round hole. Bedrock (hardness < 0) survives. About a third of destroyed blocks drop, up to a dozen items,
## and only one sound plays instead of one per block.
## `source` is what caused it, and decides which rules apply: &"mob" (creeper), &"tnt" or &"block".
func explode(center: Vector3, radius := 3.0, source: StringName = &"block") -> void:
	Sfx.play_at("random/explode", center, self, 6.0, 0.15)
	spawn_puff(center, 40, Color(0.6, 0.6, 0.6, 0.9), 4.0, 0.6)
	var breaks_blocks: bool = source != &"mob" or rules.mob_griefing
	var decay: bool = rules.mob_explosion_drop_decay if source == &"mob" \
			else rules.tnt_explosion_drop_decay if source == &"tnt" \
			else rules.block_explosion_drop_decay
	# With decay each block only drops with a 1/radius chance. Without it everything drops, but
	# the cap keeps a big blast from creating hundreds of item entities.
	var drop_chance := 1.0 / maxf(radius, 1.0) if decay else 1.0
	var drops_left := 12 if decay else 64
	var c := world_to_cell(center)
	var r := ceili(radius)
	if breaks_blocks:
		for dx in range(-r, r + 1):
			for dy in range(-r, r + 1):
				for dz in range(-r, r + 1):
					if Vector3(dx, dy, dz).length() > radius: continue
					var cell := c + Vector3i(dx, dy, dz)
					if cell.y < MIN_BUILD_HEIGHT or cell.y > MAX_BUILD_HEIGHT: continue
					if not chunks.is_loaded_at(cell.x, cell.z): continue
					var b := block_at_cell(cell)
					if b != null and b.hardness >= 0.0:
						var drop := drops_left > 0 and randf() < drop_chance
						if drop: drops_left -= 1
						_break_block(cell, b, null, drop, true)
					set_fluid_if(cell, &"")
	# Whoever is nearby gets hurt, less the further they are.
	var reach := radius * 2.0
	for player in get_tree().get_nodes_in_group(&"players"):
		var d = player.global_position.distance_to(center)
		if d < reach and not player.is_dead and player.can_be_hurt:
			player.hurt(maxi(1, roundi(16.0 * (1.0 - d / reach))))
			if player.has_method("apply_knockback"):
				player.apply_knockback((player.global_position - center).normalized(), 9.0)
	for m: Mob in get_tree().get_nodes_in_group("mobs"):
		var md := m.global_position.distance_to(center)
		if md < reach: m.hurt(maxi(1, roundi(16.0 * (1.0 - md / reach))), center)

## Remove fluid at `cell`, but only if kind == &"" (used by explosions; avoids touching empty cells).
func set_fluid_if(cell: Vector3i, kind: StringName) -> void:
	if kind == &"" and fluid_kind_at_cell(cell) != &"":
		set_fluid(cell, &"")


# --- Fluids and buckets -------------------------------------------------------------------------------------
# Water in this game doesn't flow (yet), so every fluid cell is effectively a "source block".
# Scooping removes the top cell of the column you point at; pouring fills one cell.

const BUCKET_FILLED := {&"water_bucket": &"water", &"lava_bucket": &"lava"}

func fluid_kind_at_cell(cell: Vector3i) -> StringName:
	var v := chunks.get_cell(cell)
	if not Cell.has_fluid(v): return &""
	return &"lava" if Cell.fluid_is_lava(v) else &"water"

## Put `kind` (&"water", &"lava", or &"" to empty it) in a cell. Whether it's drawn as a full block or a thin
## surface is decided by the mesher from what is above it, so nothing else needs fixing up.
func set_fluid(cell: Vector3i, kind: StringName) -> void:
	var v := chunks.get_cell(cell)
	match kind:
		&"": v = Cell.with_fluid(v, 0)
		&"water": v = Cell.with_fluid(v, Cell.FLUID_FULL, false)
		&"lava": v = Cell.with_fluid(v, Cell.FLUID_FULL, true)
	chunks.set_cell(cell, v)

## The fluid cell the player is pointing at, unless solid terrain is in the way.
func _targeted_fluid(player: Player) -> VoxelRaycast.Hit:
	var fh := VoxelRaycast.cast_ray(chunks, player.get_eye_position(), player.get_look_direction(), player.reach, true)
	if fh == null: return null
	var t := get_targeted_block(player)
	if t != null and t.distance <= fh.distance: return null
	return fh

func _in_build_limits(cell: Vector3i, player: Player) -> bool:
	if cell.y < MIN_BUILD_HEIGHT:
		player.hud._chat_print("Cannot build below Y:0")
		return false
	if cell.y > MAX_BUILD_HEIGHT:
		player.hud._chat_print("Cannot build above Y:64")
		return false
	return true

## Handles right-clicking with any bucket. Returns true if the held item WAS a bucket, so the caller stops.
func _use_bucket(player: Player) -> bool:
	var held = player.held_item
	if held == null: return false
	var id: StringName = held.id
	var creative: bool = player.current_gamemode == player.Gamemode.CREATIVE

	if id == &"bucket":    # scoop
		var scoop_hit := _targeted_fluid(player)
		if scoop_hit == null: return true
		var scoop_cell := scoop_hit.cell
		var scooped := fluid_kind_at_cell(scoop_cell)
		while fluid_kind_at_cell(scoop_cell + Vector3i.UP) == scooped:    # always take the top of the column
			scoop_cell += Vector3i.UP
		set_fluid(scoop_cell, &"")
		if not creative:
			_swap_held(&"water_bucket" if scooped == &"water" else &"lava_bucket", player)
		return true

	if not BUCKET_FILLED.has(id): return false
	var kind: StringName = BUCKET_FILLED[id]
	var target := get_targeted_block(player)
	var fh := _targeted_fluid(player)
	var cell: Vector3i
	if fh != null:
		cell = fh.cell                # pouring into/onto a fluid: replace it
	elif target != null:
		cell = target.place_cell
		var hit_block := target.block
		if kind == &"water" and hit_block != null and BlockRules.is_waterloggable(hit_block):
			cell = target.cell        # waterlog the fence you're pointing at instead of the air beside it
	else:
		return true                   # nothing to pour onto
	if not _in_build_limits(cell, player): return true

	var occupant := chunks.get_cell(cell)
	if occupant & Cell.ID_MASK != 0:
		var ob := block_at_cell(cell)
		if kind != &"water" or ob == null or not BlockRules.is_waterloggable(ob):
			return true               # a solid block is there (only water can share a cell, and only with a fence-like block)
	var existing := fluid_kind_at_cell(cell)
	if existing == kind: return true  # already full
	if existing != &"":               # water meets lava: the cell turns to stone
		set_fluid(cell, &"")
		var stone := &"obsidian" if kind == &"water" else &"cobblestone"
		var stone_rid: int = Registry.runtime_of.get(stone, 0)
		if stone_rid != 0:
			chunks.set_cell(cell, Cell.make(stone_rid))
	else:
		set_fluid(cell, kind)
	if not creative: _swap_held(&"bucket", player)
	return true

## Turn the held stack's first item into `new_id` (one bucket in the stack becomes a full one).
func _swap_held(new_id: StringName, player: Player) -> void:
	var slot: int = player.hud.current_hotbar_slot
	var stack = player.inv.hotbar[slot]
	if stack == null: return
	if stack.count <= 1:
		player.inv.hotbar[slot] = {"id": new_id, "count": 1}
	else:
		stack.count -= 1
		var left: int = player.inv.add_item(new_id, 1)
		if left > 0:
			spawn_drop(new_id, left, player.get_eye_position(), player.get_look_direction() * 3.0)
	player.hud.refresh_slots()


# --- Beds and respawning ----------------------------------------------------------------------------------------

func _use_bed(cell: Vector3i, player: Player) -> void:
	var origin: Vector3i = states.get_state(cell).get("origin", cell)
	player.bed_spawn = origin
	if not day_night.is_night():
		player.hud._chat_print("Respawn point set. You can only sleep at night.")
		return
	for m: Mob in get_tree().get_nodes_in_group("hostile"):
		var d := m.global_position - player.global_position
		if Vector2(d.x, d.z).length() < 10.0 and absf(d.y) < 5.0:
			player.hud._chat_print("You may not rest now, there are monsters nearby.")
			return
	_sleepers[player] = true
	var needed := maxi(1, ceili(players.size() * rules.players_sleeping_percentage / 100.0))
	if _sleepers.size() < needed:
		player.hud._chat_print("%d/%d players sleeping" % [_sleepers.size(), needed])
		return
	_sleepers.clear()
	day_night.skip_to_morning()
	weather.on_slept()
	player.hud._chat_print("Good morning!")

func _is_bed(cell: Vector3i) -> bool:
	return BlockRules.kind_of(states.get_state(cell).get("block", &"")) == &"bed"

## Where the player comes back: your bed if it still stands, else the world spawn.
func _respawn_point(player: Player) -> Vector3:
	if player.bed_spawn != NO_CELL:
		if _is_bed(player.bed_spawn):
			return cell_center(player.bed_spawn) + Vector3.UP * 1.0
		player.hud._chat_print("Your home bed was missing or obstructed.")
		player.bed_spawn = NO_CELL
	return _scatter(world_spawn)

## respawn_radius: land somewhere within this many blocks of the world spawn (only the world spawn, not beds).
func _scatter(center: Vector3) -> Vector3:
	var radius: int = rules.respawn_radius
	if radius <= 0: return center
	for _try in 10:
		var x := floori(center.x) + randi_range(-radius, radius)
		var z := floori(center.z) + randi_range(-radius, radius)
		if not in_world_bounds(x, z): continue
		var y := find_standing_y(x, z, floori(center.y))
		if y != NO_Y: return Vector3(x + 0.5, y + 0.05, z + 0.5)
	return center

func _on_hud_disconnect_player(player: Player) -> void:
	_remove_player(player)

func _remove_player(player: Player) -> void:
	var d := _pack_player(player)
	_saved_players = _saved_players.filter(func(x): return x.get("player_slot", 1) != player.player_slot)
	_saved_players.append(d)
	connected_joypads.erase(player.device_id)
	players.erase(player)
	_sleepers.erase(player)
	var f: PlayerFX = fx.get(player)
	if f:
		f.outline.queue_free()
		f.crack.queue_free()
	fx.erase(player)
	var container := player.viewport
	viewports.erase(container)
	container.queue_free()   # frees the player and their HUD too, they live inside it
	player_count = players.size()
	adjust_ui()

func _on_setting_changed(key: String, _value) -> void:
	if key == "splitscreen_orientation":
		adjust_ui()

## Where viewport `index` goes on screen, as fractions of the window.
## Orientation X = side by side, Y = stacked (swap them if that's backwards for you).
func _layout_rect(index: int, count: int) -> Rect2:
	if count <= 1:
		return Rect2(0.0, 0.0, 1.0, 1.0)
	if count == 2:
		if Global.settings["splitscreen_orientation"] == Global.Ori.X:
			return Rect2(0.5 * index, 0.0, 0.5, 1.0)
		return Rect2(0.0, 0.5 * index, 1.0, 0.5)
	if count == 3:
		return Rect2(0.5 * index, 0.0, 0.5, 0.5) if index < 2 else Rect2(0.0, 0.5, 1.0, 0.5)
	return Rect2(0.5 * (index % 2), 0.5 * floorf(index / 2.0), 0.5, 0.5)

func adjust_ui() -> void:
	for i in viewports.size():
		var r := _layout_rect(i, viewports.size())
		var v := viewports[i]
		v.anchor_left = r.position.x
		v.anchor_top = r.position.y
		v.anchor_right = r.end.x
		v.anchor_bottom = r.end.y
		v.offset_left = 0.0
		v.offset_top = 0.0
		v.offset_right = 0.0
		v.offset_bottom = 0.0
