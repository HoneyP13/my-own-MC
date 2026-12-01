extends Node3D

const SAVE_VERSION := 5   # 5: the world is saved as changed chunks (see ChunkManager) instead of one big list
const VOID_Y := -20       # falling below this hurts, wherever you are (the world has no edge any more)
const INITIAL_CHUNK_RADIUS := 2   # chunks loaded around the spawn before the game starts; the rest stream in
const NEIGHBORS: Array[Vector3i] = [
	Vector3i.RIGHT, Vector3i.LEFT, Vector3i.UP, Vector3i.DOWN, Vector3i.BACK, Vector3i.FORWARD]
const NEEDS_SUPPORT := [&"short_grass", &"poppy", &"cornflower", &"torch",
	&"redstone_torch", &"snow_layer", &"redstone_dust", &"cactus"]

enum World { OVERWORLD, THE_NETHER, THE_END, THE_SIFT }
var generator: TerrainGenerator
var world_seed := 0
var _broken := {}   # cells the player has dug out, so we never "refill" them
var _broken_by_chunk := {}   # Vector2i -> {cell: true}, the same cells sorted by chunk (see _reveal_from_neighbors)
var chunks: ChunkManager     # loads and unloads the world around the players
const MIN_BUILD_HEIGHT := 0
const MAX_BUILD_HEIGHT := 64
const SEA_LEVEL := 10


@onready var grid_map: GridMap = $Terrain
@onready var fluids_map: GridMap = $Fluids

var world_spawn : Vector3
var players: Array[Node]
var player_count: int
var connected_joypads: Array[int]
const PLAYER_SCENE := preload("uid://dljbtsjb2dre6")
const PIG_SCENE := preload("uid://cklif0t5p80ej")
const CHICKEN_SCENE := preload("uid://cp4gvss1tri6i")
const COW_SCENE = preload("uid://y4kxawccfa18")
const SHEEP_SCENE = preload("uid://cu00mooctc7b5")
const CREEPER_SCENE = preload("uid://bbnqxxkrt56m0")
const ZOMBIE_SCENE = preload("uid://b76qcri4gl1we")
## mob id -> scene, for spawn_mob() (the /summon command and the hostile spawner use it)
const MOB_SCENES := {
	&"pig": PIG_SCENE, &"chicken": CHICKEN_SCENE, &"cow": COW_SCENE, &"sheep": SHEEP_SCENE,
	&"creeper": CREEPER_SCENE, &"zombie": ZOMBIE_SCENE,
}

# The three systems this file now drives. They're plain child nodes, created in _ready().
var states: BlockStates      # per-cell block state: lit furnaces, bed halves, fence arms
var day_night: DayNight      # the clock, the sun and the sky
var spawner: MobSpawner      # hostile mobs

func _ready() -> void:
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
	chunks = ChunkManager.new()
	add_child(chunks)
	chunks.chunk_loaded.connect(_on_chunk_loaded)
	chunks.chunk_unloading.connect(_on_chunk_unloading)
	_setup_outline()   # shared meshes/textures; each player gets their own copies in _create_fx()
	_setup_crack()
	_setup_players()
	adjust_ui()
	Global.settings_changed.connect(_on_setting_changed)
	if fluids_map.mesh_library == null:
		fluids_map.mesh_library = preload("uid://bt86017oxii2w")
	var models = BlockModels.from_library(grid_map.mesh_library)
	models.attach(Registry.runtime_blocks)
	models.set_fluid_materials(fluids_map.mesh_library)
	_setup_water_surface()
	if not load_game():
		_init_generator(randi())
		generate_world()
	for b in Registry.blocks.values():
		if grid_map.mesh_library.find_item_by_name(b.mesh_name) == GridMap.INVALID_CELL_ITEM:
			push_warning("Block '%s': no mesh '%s' in terrain library" % [b.id, b.mesh_name])
	BlockRules.validate(grid_map.mesh_library)
	for item_id in [&"bucket", &"water_bucket", &"lava_bucket"]:
		if Registry.get_item(item_id) == null:
			push_warning("Bucket item '%s' isn't in data/items, so buckets won't fully work" % item_id)
	Pathfinder.is_solid = func(c: Vector3i) -> bool:
		if not in_world_bounds(c.x, c.z): return true    # keeps mobs from pathing off the map
		return Registry.get_block_by_mesh_name(grid_map.mesh_library.get_item_name(grid_map.get_cell_item(c))).transparent    # e.g. a BlockDef "solid" flag, not just "a cell exists"
	Pathfinder.fluid_at = func(c: Vector3i) -> StringName:
		return fluid_at(Vector3(c) + Vector3(0.5, 0.5, 0.5))

func _unhandled_input(event: InputEvent) -> void:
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
	p.global_position = grid_map.to_global(grid_map.map_to_local(cell))
	p.emitting = true


## Which sound set a cell uses. Falls back to the generator for buried natural terrain,
## since only exposed blocks are actually in the GridMap.
func sound_at_cell(cell: Vector3i) -> String:
	var item := grid_map.get_cell_item(cell)
	var b: BlockDef
	if item != GridMap.INVALID_CELL_ITEM:
		b = _block_for_item(item)
	else:
		b = Registry.get_block(generator.block_at(cell.x, cell.y, cell.z))
	return String(b.sound) if b != null else "stone"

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

var _outline_mesh: ImmediateMesh

func _setup_outline() -> void:
	_outline_mesh = ImmediateMesh.new()
	var im := _outline_mesh
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in 8:
		var a := (Vector3(i & 1, (i >> 1) & 1, (i >> 2) & 1) - Vector3.ONE * 0.5) * 1.005
		for bit in [1, 2, 4]:
			if i & bit == 0:
				var j: int = i | bit
				var b := (Vector3(j & 1, (j >> 1) & 1, (j >> 2) & 1) - Vector3.ONE * 0.5) * 1.005
				im.surface_add_vertex(a)
				im.surface_add_vertex(b)
	im.surface_end()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0, 0, 0, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	im.surface_set_material(0, mat)


func _create_fx(p: Player) -> PlayerFX:
	var f := PlayerFX.new()
	var bit := 1 << (9 + p.player_slot)   # render layers 11-14, one per player
	f.outline = MeshInstance3D.new()
	f.outline.mesh = _outline_mesh
	f.outline.layers = bit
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
	var local := fluids_map.to_local(pos)
	var cell := fluids_map.local_to_map(local)
	var item := fluids_map.get_cell_item(cell)
	if item == GridMap.INVALID_CELL_ITEM: return &""
	match fluids_map.mesh_library.get_item_name(item):
		"lava": return &"lava"
		"water": return &"water"
		"water_surface":
			return &"water" if local.y - cell.y < 0.9 else &""   # above the plane = out of the water
	return &""


const ATTACK_DAMAGE := 2
const ANIMAL_CAP := 40              # passive mobs alive at once, over all loaded chunks
const ANIMAL_CHUNK_CHANCE := 0.3    # chance that a newly generated chunk gets a small herd

## A new chunk sometimes gets a herd of one kind of animal. Chunks restored from a save don't (their animals
## aren't saved, so they'd come back as extras), and animals don't outlive their chunk: see _on_chunk_unloading.
func _spawn_animals(chunk: Vector2i) -> void:
	if randf() > ANIMAL_CHUNK_CHANCE: return
	var animals := get_tree().get_nodes_in_group("mobs").filter(func(m: Node) -> bool: return not m.is_in_group("hostile"))
	if animals.size() >= ANIMAL_CAP: return
	var scene: PackedScene = [CHICKEN_SCENE, COW_SCENE, SHEEP_SCENE, PIG_SCENE].pick_random()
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

func spawn_drop(item_id: StringName, count: int, pos: Vector3, vel := Vector3.ZERO) -> void:
	var d := DroppedItem.new()
	add_child(d)
	d.setup(item_id, count)
	d.global_position = pos
	d.linear_velocity = vel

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
	if active.is_empty(): return   # everyone is paused
	_update_fog()
	_tick_furnaces(delta)   # once per frame, not once per player
	for player: Player in active:
		var f: PlayerFX = fx[player]
		var t := get_targeted_block(player)
		f.outline.visible = t != null and player.hud.ui_state == player.hud.UIState.PLAYING
		if f.outline.visible:
			f.outline.global_position = grid_map.to_global(grid_map.map_to_local(t.cell))
		_update_breaking(delta, player)
		if player.is_debug_enabled:
			var pos := player.global_position
			player.hud.get_node("DebugInfo/coordinates").text = "X: %.1f Y: %.1f Z: %.1f  Biome: %s  Day %d %s" % [pos.x, pos.y, pos.z, generator.biome_at(floori(pos.x), floori(pos.z)), day_night.day_count + 1, day_night.get_clock_string()]
		var in_lava := fluid_at(player.global_position) == &"lava" \
				or fluid_at(player.global_position + Vector3.DOWN * 0.8) == &"lava"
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
	player.hud.set_ui_state(player.hud.UIState.DEAD)

func _on_respawn_pressed(player: Player) -> void:
	if player.hud.ui_state != player.hud.UIState.DEAD: return
	player.respawn(_respawn_point(player))
	player.hud.set_ui_state(player.hud.UIState.PLAYING)

func _on_player_is_dead_changed(is_true: bool, player: Player) -> void:
	if is_true: _on_character_body_3d_player_died(player)

# --- Targeting blocks -------------------------------------------------------

func get_targeted_block(player: Player) -> VoxelRaycast.Hit:
	return VoxelRaycast.cast_ray(grid_map, player.get_eye_position(), player.get_look_direction(), player.reach)
	
func _on_player_hit_pressed(player: Player) -> void:
	var target := get_targeted_block(player)
	var mob := _mob_in_front(target, player)
	if mob != null:
		mob.hurt(_held_attack_damage(player), player.global_position)
		Sfx.play_at("entity/player/attack/weak", player.global_position, get_parent(), -6.0, 0.25)

func _held_attack_damage(player: Player) -> int:
	var held = player.held_item
	if held == null: return 1
	var def := Registry.get_item(held.id)
	return def.attributes.get(ItemDef.Attr.ATTACK_DAMAGE) if def != null and def.attributes.has(ItemDef.Attr.ATTACK_DAMAGE) else 1

var furnaces := {}  # Vector3i -> {slots=[input,fuel,output], burn, burn_max, cook}
func _tick_furnaces(delta: float) -> void:   # call from _process
	for cell in furnaces:
		if not in_world_bounds(cell.x, cell.z): continue   # its chunk isn't loaded: paused
		var f = furnaces[cell]
		var s: Array = f.slots
		var out_id = RecipeData.SMELTING.get(s[0].id) if s[0] else null
		var can: bool = out_id != null and (s[2] == null or (s[2].id == out_id \
			and s[2].count < Registry.get_item(out_id).max_stack))
		if f.burn <= 0.0 and can and s[1] != null and RecipeData.SMELTING_INFO.has(s[1].id):
			f.burn = RecipeData.SMELTING_INFO[s[1].id]; f.burn_max = f.burn
			s[1].count -= 1
			if s[1].count <= 0: s[1] = null
		if f.burn > 0.0:
			f.burn -= delta
			f.cook = f.cook + delta if can else 0.0
			if f.cook >= 10.0:
				f.cook = 0.0
				s[0].count -= 1
				if s[0].count <= 0: s[0] = null
				if s[2] == null: s[2] = {"id": out_id, "count": 1}
				else: s[2].count += 1
		else:
			f.cook = 0.0
		# Light the furnace mesh while fuel is burning. set_state does nothing if nothing changed.
		states.set_state(cell, &"lit", f.burn > 0.0)

var chests := {}
func _new_chest() -> Dictionary:
	var slots := []
	slots.resize(27)
	return {"slots": slots}


func _on_player_use_pressed(player: Player) -> void:
	var target := get_targeted_block(player)
	var hit_block : BlockDef
	if target != null: hit_block = _block_for_item(target.item)
	if hit_block != null and hit_block.id == &"crafting_table" and not player.is_crouching:
		player.hud.set_ui_state(player.hud.UIState.CONTAINER)
		return
	if hit_block != null and hit_block.id == &"furnace" and not player.is_crouching:
		if not furnaces.has(target.cell):
			furnaces[target.cell] = {"slots": [null, null, null], "burn": 0.0, "burn_max": 0.0, "cook": 0.0}
		player.hud.open_furnace(furnaces[target.cell].slots)
		return
	if hit_block != null and hit_block.id == &"chest" and not player.is_crouching:
		if not chests.has(target.cell) or not (chests[target.cell].slots is Array):
			chests[target.cell] = _new_chest()
		player.hud.open_chest(chests[target.cell].slots)
		return
	if hit_block != null and BlockRules.kind_of(hit_block.id) == &"bed" and not player.is_crouching:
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
	var def := Registry.get_item(player.held_item.id)
	if def == null: return
	if target == null:
		if def.item_type != ItemDef.Type.FOOD:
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
	if BlockRules.is_multi(block_id):    # bed (and later doors, double chests...)
		var turns := _facing_turns(player)
		if not states.can_place_multi(block_id, hit.place_cell, turns, player): return false
		states.place_multi(block_id, hit.place_cell, turns)
		Sfx.play_at("block/%s/place" % block.sound, grid_map.to_global(grid_map.map_to_local(hit.place_cell)), self)
		return true
	var item_id := grid_map.mesh_library.find_item_by_name(block.mesh_name)
	var cell := hit.place_cell
	if item_id == GridMap.INVALID_CELL_ITEM: return false
	if grid_map.get_cell_item(cell) != GridMap.INVALID_CELL_ITEM: return false
	if _cell_overlaps_player(cell, player): return false
	var orientation := 0
	match BlockRules.placement_of(block_id):
		BlockRules.Placement.AXIS: orientation = _log_orientation(hit.normal)
		BlockRules.Placement.FACING: orientation = _facing_orientation(player)
	grid_map.set_cell_item(cell, item_id, orientation)
	chunks.mark_dirty(cell)
	Sfx.play_at("block/%s/place" % block.sound, grid_map.to_global(grid_map.map_to_local(cell)), self)
	states.refresh(cell)               # e.g. a new fence looks around for neighbours
	states.refresh_neighbors(cell)     # ...and the neighbours look at it
	return true

## How many quarter-turns the player is facing away from -Z (0..3).
func _facing_turns(player: Player) -> int:
	return posmod(roundi(player.look_rotation.y / (PI / 2.0)), 4)

func _facing_orientation(player: Player) -> int:
	var yaw := roundf(player.look_rotation.y / (PI / 2.0)) * (PI / 2.0)
	return grid_map.get_orthogonal_index_from_basis(Basis(Vector3.UP, yaw))

## Orientation index that points a log's end caps along the clicked face.
## Both caps use the same texture, so we only care about the axis, not the sign.
func _log_orientation(normal: Vector3i) -> int:
	var b := Basis.IDENTITY                       # clicked top/bottom: upright
	if normal.x != 0:
		b = Basis(Vector3.BACK, PI / 2.0)         # clicked an X face: lay it along X
	elif normal.z != 0:
		b = Basis(Vector3.RIGHT, PI / 2.0)        # clicked a Z face: lay it along Z
	return grid_map.get_orthogonal_index_from_basis(b)

func _on_player_select_pressed(player: Player) -> void:
	if player.current_gamemode != player.Gamemode.CREATIVE: return
	var target := get_targeted_block(player)
	if target == null: return
	player.hud.object_info.set_text(str(target.cell, " ", target.normal, " ", target.place_cell))
	var block: BlockDef = _block_for_item(target.item)
	if block == null: return
	var def := Registry.get_item(block.id)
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
	var center := grid_map.to_global(grid_map.map_to_local(cell))
	var cell_box := AABB(center - Vector3.ONE * 0.5, Vector3.ONE)
	var player_box := AABB(player.global_position - Vector3(0.4, 0.9, 0.4), Vector3(0.8, 1.8, 0.8))
	return cell_box.intersects(player_box)

func world_to_cell(world_pos: Vector3) -> Vector3i:
	return grid_map.local_to_map(grid_map.to_local(world_pos))

func stuck_factor_at(pos: Vector3, height: float) -> Vector3:
	var f := Vector3.ONE
	for y in [0.1, height * 0.5, height - 0.1]:
		var item := grid_map.get_cell_item(grid_map.local_to_map(grid_map.to_local(pos + Vector3(0, y, 0))))
		if item == GridMap.INVALID_CELL_ITEM: continue
		var b: BlockDef = _block_for_item(item)
		if b != null:
			f = Vector3(minf(f.x, b.move_factor.x), minf(f.y, b.move_factor.y), minf(f.z, b.move_factor.z))
	return f



const CRACK_STAGES := 10
const NO_CELL := Vector3i(0, -999999, 0)
const TOOL_SPEED := {"wooden": 2.0, "stone": 4.0, "iron": 6.0, "diamond": 8.0, "golden": 12.0}

var _crack_textures: Array[ImageTexture] = []
var _crack_shader: Shader
var _crack_box: BoxMesh

func _setup_crack() -> void:
	# Random pixels get darker as the stage goes up. Swap in your own textures here later.
	var order := range(256)
	order.shuffle()
	var rank := PackedInt32Array()
	rank.resize(256)
	for k in 256:
		rank[order[k]] = k
	for s in CRACK_STAGES:
		var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		var limit := int(256 * 0.55 * (s + 1) / CRACK_STAGES)
		for i in 256:
			if rank[i] < limit:
				img.set_pixel(i % 16, i / 16, Color(0, 0, 0, 0.65))
		_crack_textures.append(ImageTexture.create_from_image(img))

	_crack_shader = Shader.new()
	_crack_shader.code = """
shader_type spatial;
render_mode unshaded, depth_draw_never;
uniform sampler2D crack_tex : filter_nearest, repeat_disable;
varying vec3 p;
varying vec3 n;
void vertex() { p = VERTEX + vec3(0.5); n = NORMAL; }
void fragment() {
	vec3 a = abs(n);
	vec2 uv = (a.x >= a.y && a.x >= a.z) ? p.zy : ((a.y >= a.z) ? p.xz : p.xy);
	vec4 c = texture(crack_tex, uv);
	ALBEDO = c.rgb;
	ALPHA = c.a;
}
"""
	_crack_box = BoxMesh.new()
	_crack_box.size = Vector3.ONE * 1.003

## The BlockDef for a cell's mesh. Variant meshes ("furnace_lit", "bed_head"...) are looked up
## FIRST, so they always resolve to their base block however the Registry happens to list them.
func _block_for_item(item: int) -> BlockDef:
	var mesh_name := grid_map.mesh_library.get_item_name(item)
	var base := BlockRules.block_for_mesh(mesh_name)
	if base != &"":
		var b := Registry.get_block(base)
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
	var block := _block_for_item(t.item)
	if block == null or block.hardness < 0.0:
		_stop_breaking(player)
		return
	if f.hit_timer <= 0:
		var sfx := ""
		match block.sound:
			&"sand": sfx = "dig/sand"
			&"gravel": sfx = "dig/gravel"
			&"cloth": sfx = "dig/cloth"
			&"wood": sfx = "dig/wood"
			&"grass": sfx = "dig/wet_grass"
			&"snow": sfx = "dig/snow"
			&"glass": sfx = "random/glass"
			&"stone": sfx = "dig/stone"
		Sfx.play_at(sfx, player.global_position, get_parent(), -6.0, 0.25)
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
	f.crack.global_position = grid_map.to_global(grid_map.map_to_local(t.cell))
	var stage := clampi(int(f.break_progress / needed * CRACK_STAGES), 0, CRACK_STAGES - 1)
	f.crack_mat.set_shader_parameter("crack_tex", _crack_textures[stage])
	f.crack.visible = true

const TIERS := [&"wooden", &"stone", &"iron", &"diamond"]

func _tool_tier(block: BlockDef, player: Player) -> int:   # -1 = no matching tool; golden counts as wooden
	var held = player.held_item
	if held == null: return -1
	var parts := String(held.id).split("_", false, 1)
	if parts.size() != 2 or StringName(parts[1]) != block.tool_kind: return -1
	return 0 if parts[0] == "golden" else TIERS.find(StringName(parts[0]))


## `drop` is false for explosions that destroy a block without leaving anything behind.
func _break_block(cell: Vector3i, block: BlockDef, player: Variant, drop := true) -> void:
	# A multi-cell block (a bed) goes as a whole. Only the cell that was mined drops anything.
	Sfx.play_at("block/%s/break" % block.sound, grid_map.to_global(grid_map.map_to_local(cell)), self)
	for other in states.cells_of(cell):
		if other == cell: continue
		states.erase(other)
		grid_map.set_cell_item(other, GridMap.INVALID_CELL_ITEM)
		_mark_broken(other)
		_reveal_neighbors(other)
		states.refresh_neighbors(other)
	states.erase(cell)
	grid_map.set_cell_item(cell, GridMap.INVALID_CELL_ITEM)
	_mark_broken(cell)
	_reveal_neighbors(cell)
	states.refresh_neighbors(cell)     # fences next to it lose their arm
	var up := grid_map.get_cell_item(cell + Vector3i.UP)
	if up != GridMap.INVALID_CELL_ITEM:
		var up_def := _block_for_item(up)
		if up_def != null and up_def.id in NEEDS_SUPPORT:
			_break_block(cell + Vector3i.UP, up_def, player, drop)
	if block.id == &"furnace" and furnaces.has(cell):
		for stack in furnaces[cell].slots:
			if stack != null: spawn_drop(stack.id, stack.count, grid_map.to_global(grid_map.map_to_local(cell)), Vector3(randf_range(-1, 1), 3, randf_range(-1, 1)))
		furnaces.erase(cell)
	if block.id == &"chest" and chests.has(cell):
		for stack in chests[cell].slots:
			if stack != null: spawn_drop(stack.id, stack.count, grid_map.to_global(grid_map.map_to_local(cell)), Vector3(randf_range(-1, 1), 3, randf_range(-1, 1)))
		chests.erase(cell)
	if player == null: return
	var can_harvest := player == null or block.req_tier == &"" or _tool_tier(block, player) >= TIERS.find(block.req_tier)
	if drop and can_harvest and block.drop_id != &"" and player.current_gamemode != Player.Gamemode.CREATIVE:
		spawn_drop(block.drop_id, randi_range(block.drop_min, block.drop_max), grid_map.to_global(grid_map.map_to_local(cell)), Vector3(randf_range(-1, 1), 3, randf_range(-1, 1)))
		#if block.drop_id != &"" and randi() % 100 < block.drop_chance:
			#spawn_drop(block.drop_id, 1, grid_map.to_global(grid_map.map_to_local(cell)), Vector3(randf_range(-1, 1), 3, randf_range(-1, 1)))
		#if block.drop_id_2 != &"" and randi() % 100 < block.drop_chance_2:
			#spawn_drop(block.drop_id_2, 1, grid_map.to_global(grid_map.map_to_local(cell)), Vector3(randf_range(-1, 1), 3, randf_range(-1, 1)))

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
		"broken": _pack_broken(),
		"furnaces": furnaces,
		"chests": chests,
		"block_states": states.pack(),
		"clock": day_night.to_dict(),
		"players": packed,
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
	if typeof(data) != TYPE_DICTIONARY or not data.get("version", 0) in [3, 4, SAVE_VERSION]:   # older saves just lack the new fields
		push_warning("Save file missing or from another version, ignoring it.")
		return false

	_init_generator(data["seed"])
	_unpack_broken(data["broken"])
	if data.has("chunks"):
		chunks.unpack(data["chunks"])
	else:   # version 3 and 4 saves kept the whole 96x96 world in two lists
		chunks.import_legacy(data["terrain"], data["fluids"])
	states.unpack(data.get("block_states", {}))
	day_night.from_dict(data.get("clock", {}))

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
	chunks.setup(self, generator, grid_map, fluids_map)             # empties the GridMaps
	BiomeTint.setup(generator, [grid_map.mesh_library])             # before any chunk loads: they fill its texture in

func generate_world() -> void:
	_broken.clear()
	_broken_by_chunk.clear()
	furnaces.clear()
	chests.clear()
	states.clear()
	world_spawn = generator.find_spawn()
	chunks.load_around(world_spawn, INITIAL_CHUNK_RADIUS)
	for player in get_tree().get_nodes_in_group(&"players"):
		player.velocity = Vector3.ZERO
		player.global_position = world_spawn
		player.bed_spawn = NO_CELL

func _pack_broken() -> PackedInt32Array:
	var out := PackedInt32Array()
	for c: Vector3i in _broken:
		out.append(c.x); out.append(c.y); out.append(c.z)
	return out

func _unpack_broken(packed: PackedInt32Array) -> void:
	_broken.clear()
	_broken_by_chunk.clear()
	for i in range(0, packed.size(), 3):
		_index_broken(Vector3i(packed[i], packed[i + 1], packed[i + 2]))

func _index_broken(cell: Vector3i) -> void:
	_broken[cell] = true
	var c := ChunkManager.chunk_of_cell(cell)
	if not _broken_by_chunk.has(c):
		_broken_by_chunk[c] = {}
	_broken_by_chunk[c][cell] = true

## A cell the player dug out. Remembered so natural terrain never grows back into it, and the chunk is
## marked changed so it gets saved.
func _mark_broken(cell: Vector3i) -> void:
	_index_broken(cell)
	chunks.mark_dirty(cell)

## Digging exposes cells we skipped when generating. Put the natural terrain back around the hole.
## `only_chunk` limits it to one chunk (used when a chunk loads next to an old hole).
func _reveal_neighbors(cell: Vector3i, only_chunk := ChunkManager.NONE) -> void:
	for n in NEIGHBORS:
		var c := cell + n
		if c.y < MIN_BUILD_HEIGHT or _broken.has(c): continue
		var c_chunk := ChunkManager.chunk_of_cell(c)
		if not chunks.is_loaded(c_chunk): continue            # not here right now: it reveals itself when it loads
		if only_chunk != ChunkManager.NONE and c_chunk != only_chunk: continue
		if grid_map.get_cell_item(c) != GridMap.INVALID_CELL_ITEM: continue
		var block_name := generator.block_at(c.x, c.y, c.z)
		if block_name == &"": continue
		var item := grid_map.mesh_library.find_item_by_name(String(block_name))
		if item != GridMap.INVALID_CELL_ITEM:
			grid_map.set_cell_item(c, item)

## A freshly loaded chunk doesn't know about holes the player dug in the chunks next to it while it was away.
func _reveal_from_neighbors(chunk: Vector2i) -> void:
	for off: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
		var holes: Dictionary = _broken_by_chunk.get(chunk + off, {})
		for cell: Vector3i in holes:
			_reveal_neighbors(cell, chunk)


# --- Chunks coming and going ----------------------------------------------------------------------------------

func _on_chunk_loaded(chunk: Vector2i, fresh: bool) -> void:
	BiomeTint.bake_chunk(chunk)
	_reveal_from_neighbors(chunk)
	for cell: Vector3i in states.data.keys():      # lit furnaces, door poses, fence arms
		if ChunkManager.chunk_of_cell(cell) == chunk:
			states.refresh(cell)
	for d in get_children():                       # items that were waiting here can fall again
		if d is DroppedItem and d.has_meta(&"chunk_frozen") and chunks.chunk_of_pos(d.global_position) == chunk:
			d.freeze = false
			d.remove_meta(&"chunk_frozen")
	if fresh:
		_spawn_animals(chunk)

func _on_chunk_unloading(chunk: Vector2i) -> void:
	for m: Node3D in get_tree().get_nodes_in_group("mobs"):
		if chunks.chunk_of_pos(m.global_position) == chunk:
			m.queue_free()
	for d in get_children():                       # nothing to land on: hold items still instead of letting them fall
		if d is DroppedItem and chunks.chunk_of_pos(d.global_position) == chunk:
			d.freeze = true
			d.set_meta(&"chunk_frozen", true)
	for cell: Vector3i in states.data.keys():      # overlays (fence arms) are nodes, not cells, so they need removing
		if ChunkManager.chunk_of_cell(cell) == chunk:
			states._remove_overlay(cell)


# --- Looking at the world (used by mobs and the spawner) -----------------------------------------------
# The terrain GridMap leaves out buried blocks, so "empty cell" does NOT mean "air". These helpers
# answer properly by also asking the generator what natural terrain would be there.

const NO_Y := -999999
## Solid blocks that still let light through (so the sky counts as "visible" through them).
const SEE_THROUGH := [&"glass", &"ice"]

## The world has no edge now. "In bounds" means "its chunk is loaded", so mobs treat the unloaded distance
## as a wall and the spawner only picks spots that exist.
func in_world_bounds(x: int, z: int) -> bool:
	return chunks != null and chunks.is_loaded_at(x, z)

## Would this cell stop a walking body? Plants and torches don't; stone, logs and leaves do.
func is_solid_at(cell: Vector3i) -> bool:
	var item := grid_map.get_cell_item(cell)
	if item != GridMap.INVALID_CELL_ITEM:
		var b := _block_for_item(item)
		return b == null or not b.id in NEEDS_SUPPORT
	if cell.y < MIN_BUILD_HEIGHT: return true
	if _broken.has(cell) or not in_world_bounds(cell.x, cell.z): return false
	return generator.block_at(cell.x, cell.y, cell.z) != &""

func is_opaque_at(cell: Vector3i) -> bool:
	if not is_solid_at(cell): return false
	var item := grid_map.get_cell_item(cell)
	if item == GridMap.INVALID_CELL_ITEM: return true    # buried natural terrain
	var b := _block_for_item(item)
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
	var scene: PackedScene = MOB_SCENES.get(id)
	if scene == null: return null
	var node := scene.instantiate()
	var mob := node as Mob
	if mob == null:    # a scene whose root doesn't use mob.gd
		node.queue_free()
		return null
	mob.mob_id = id    # set BEFORE add_child so the mob's _ready() applies the right preset
	add_child(mob)
	mob.global_position = pos
	return mob


# --- Explosions ---------------------------------------------------------------------------------------------

## Blow a round hole. Bedrock (hardness < 0) survives. About a third of destroyed blocks drop.
func explode(center: Vector3, radius := 3.0) -> void:
	Sfx.play_at("random/explode", center, self, 6.0, 0.15)
	spawn_puff(center, 40, Color(0.6, 0.6, 0.6, 0.9), 4.0, 0.6)
	var c := world_to_cell(center)
	var r := ceili(radius)
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if Vector3(dx, dy, dz).length() > radius: continue
				var cell := c + Vector3i(dx, dy, dz)
				if cell.y < MIN_BUILD_HEIGHT or cell.y > MAX_BUILD_HEIGHT: continue
				var item := grid_map.get_cell_item(cell)
				if item != GridMap.INVALID_CELL_ITEM:
					var b := _block_for_item(item)
					if b != null and b.hardness >= 0.0:
						_break_block(cell, b, null, randf() < 0.3)
				elif not _broken.has(cell) and in_world_bounds(cell.x, cell.z):
					# Buried natural terrain isn't in the GridMap; dig it out "virtually" and
					# let _reveal_neighbors draw the new crater wall.
					var natural := generator.block_at(cell.x, cell.y, cell.z)
					var nb := Registry.get_block(natural)
					if natural != &"" and (nb == null or nb.hardness >= 0.0):
						_mark_broken(cell)
						_reveal_neighbors(cell)
				set_fluid_if(cell, &"")    # water and lava in the way are blown away too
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
	var item := fluids_map.get_cell_item(cell)
	if item == GridMap.INVALID_CELL_ITEM: return &""
	match fluids_map.mesh_library.get_item_name(item):
		"water", "water_surface": return &"water"
		"lava": return &"lava"
	return &""

## Put `kind` (&"water", &"lava", or &"" to empty it) in a cell and keep the column's surface correct:
## only the TOP water cell is drawn (as the thin surface plane), so the cell below must change when
## something is added or removed above it.
func set_fluid(cell: Vector3i, kind: StringName) -> void:
	chunks.mark_dirty(cell)
	var lib := fluids_map.mesh_library
	var water_id := lib.find_item_by_name("water")
	var surface_id := lib.find_item_by_name("water_surface")
	match kind:
		&"":
			fluids_map.set_cell_item(cell, GridMap.INVALID_CELL_ITEM)
		&"lava":
			fluids_map.set_cell_item(cell, lib.find_item_by_name("lava"))
		&"water":
			var covered := fluid_kind_at_cell(cell + Vector3i.UP) == &"water"
			fluids_map.set_cell_item(cell, water_id if covered else surface_id)
	var below := cell + Vector3i.DOWN
	if fluid_kind_at_cell(below) == &"water":
		var capped := fluid_kind_at_cell(cell) == &"water"
		fluids_map.set_cell_item(below, water_id if capped else surface_id)

## The fluid cell the player is pointing at, unless solid terrain is in the way.
func _targeted_fluid(player: Player) -> VoxelRaycast.Hit:
	var fh := VoxelRaycast.cast_ray(fluids_map, player.get_eye_position(), player.get_look_direction(), player.reach)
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
		var hit_block := _block_for_item(target.item)
		if kind == &"water" and hit_block != null and BlockRules.is_waterloggable(hit_block):
			cell = target.cell        # waterlog the fence you're pointing at instead of the air beside it
	else:
		return true                   # nothing to pour onto
	if not _in_build_limits(cell, player): return true

	var occupant := grid_map.get_cell_item(cell)
	if occupant != GridMap.INVALID_CELL_ITEM:
		var ob := _block_for_item(occupant)
		if kind != &"water" or ob == null or not BlockRules.is_waterloggable(ob):
			return true               # a solid block is there (only water can share a cell, and only with a fence-like block)
	var existing := fluid_kind_at_cell(cell)
	if existing == kind: return true  # already full
	if existing != &"":               # water meets lava: the cell turns to stone
		set_fluid(cell, &"")
		var stone := &"obsidian" if kind == &"water" else &"cobblestone"
		var stone_id := grid_map.mesh_library.find_item_by_name(String(stone))
		if stone_id != GridMap.INVALID_CELL_ITEM:
			grid_map.set_cell_item(cell, stone_id)
			chunks.mark_dirty(cell)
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
	day_night.skip_to_morning()
	player.hud._chat_print("Good morning!")

func _is_bed(cell: Vector3i) -> bool:
	return BlockRules.kind_of(states.get_state(cell).get("block", &"")) == &"bed"

## Where the player comes back: your bed if it still stands, else the world spawn.
func _respawn_point(player: Player) -> Vector3:
	if player.bed_spawn != NO_CELL:
		if _is_bed(player.bed_spawn):
			return grid_map.to_global(grid_map.map_to_local(player.bed_spawn)) + Vector3.UP * 1.0
		player.hud._chat_print("Your home bed was missing or obstructed.")
		player.bed_spawn = NO_CELL
	return world_spawn


func _on_hud_disconnect_player(player: Player) -> void:
	_remove_player(player)

func _remove_player(player: Player) -> void:
	var d := _pack_player(player)
	_saved_players = _saved_players.filter(func(x): return x.get("player_slot", 1) != player.player_slot)
	_saved_players.append(d)
	connected_joypads.erase(player.device_id)
	players.erase(player)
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
