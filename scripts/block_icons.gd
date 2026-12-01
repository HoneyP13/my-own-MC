class_name BlockIcons
extends Node
## Renders Minecraft-style 3D inventory icons for blocks.
##
## Blocks are drawn in batches: up to COLS*ROWS blocks per frame, laid out in a grid inside one
## SubViewport and seen by one orthographic camera (an orthographic view looks identical wherever
## the object sits, so every tile gets the same angle). Each tile is then cut out as its own
## ImageTexture. ~1000 blocks take about 16 frames and are cached for the rest of the session.
##
## Which items get a 3D icon uses the same rule as dropped_item.gd: a BlockItemDef whose id ==
## block_id, whose block is not in world.NEEDS_SUPPORT, and whose mesh_name is in the MeshLibrary.
## Everything else keeps its flat sprite (def.icon).

## Emitted once the whole queue has been rendered, so the HUD can redraw its slots one time.
signal icons_ready

const TILE := 64                 # pixel size of each rendered icon
const COLS := 8
const ROWS := 8
const SPACING := 1.8             # world units per tile; a full cube is ~1.63 tall, so it fills ~90%
const TILT_DEG := 30.0           # camera looks down at the block this much
const SPIN_DEG := 45.0           # turns the block so you see two sides plus the top
const LIGHT_DEG := Vector3(-55, -25, 0)   # top brightest, left side medium, right side darkest
const AMBIENT := Color(0.55, 0.55, 0.55)

## Flat plant sprites are greyscale in the files and get their green from the biome tint in the world,
## so in a slot they need a default tint. Vanilla's default colours, written from memory: if your
## biome_tint.gd has its own default colours, use those here instead. Add ids to either list.
const GRASS_TINT := Color("79c05a")
const FOLIAGE_TINT := Color("59ae30")
const GRASS_TINTED: Array[StringName] = [&"short_grass", &"grass", &"tall_grass", &"fern", &"large_fern", &"sugar_cane"]
const FOLIAGE_TINTED: Array[StringName] = [&"vine"]

## Colour to multiply a FLAT icon by (white = leave as is). Not needed for the 3D renders,
## which already get their tint from the "as_item" shader parameter.
static func tint_for(id: StringName) -> Color:
	if id in GRASS_TINTED:
		return GRASS_TINT
	if id in FOLIAGE_TINTED:
		return FOLIAGE_TINT
	return Color.WHITE


## Static so several HUDs (split-screen) share one set of icons.
static var _cache := {}          # item id -> Texture2D (or the flat sprite / null as a fallback)

var _world: Node3D
var _queue: Array = []
var _queued := {}
var _busy := false
var _viewport: SubViewport
var _stage: Node3D


func setup(world: Node3D) -> void:
	_world = world
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(TILE * COLS, TILE * ROWS)
	_viewport.own_world_3d = true
	_viewport.transparent_bg = true
	_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = AMBIENT
	var cam := Camera3D.new()
	cam.environment = env
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = ROWS * SPACING
	cam.position = Vector3(0, 0, 20)
	_viewport.add_child(cam)

	var light := DirectionalLight3D.new()
	light.rotation_degrees = LIGHT_DEG
	_viewport.add_child(light)

	_stage = Node3D.new()
	_viewport.add_child(_stage)


## Returns the rendered icon, or null if it isn't ready yet (it gets queued; icons_ready fires later).
func get_icon(id: StringName) -> Texture2D:
	if _cache.has(id):
		return _cache[id]
	if not _queued.has(id):
		_queued[id] = true
		_queue.append(id)
	return null


func _process(_delta: float) -> void:
	if _busy or _queue.is_empty():
		return
	var grid = _world.get("grid_map")        # the world sets this up after the HUD, so wait for it
	if grid == null or grid.mesh_library == null:
		return
	_render_batch(grid.mesh_library)


func _render_batch(lib: MeshLibrary) -> void:
	_busy = true
	var batch := _queue.slice(0, COLS * ROWS)
	_queue = _queue.slice(batch.size())

	var tiled: Array = []                     # ids that got a tile, in tile order
	for id: StringName in batch:
		var mesh := _block_mesh(id, lib)
		if mesh == null:
			var def := Registry.get_item(id)
			_cache[id] = def.icon if def != null else null    # not a 3D block: keep the flat sprite
			continue
		_add_tile(mesh, tiled.size())
		tiled.append(id)

	if not tiled.is_empty():
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		var img := _viewport.get_texture().get_image()
		for n in tiled.size():
			var col := n % COLS
			var row := floori(n / float(COLS))
			var tile := img.get_region(Rect2i(col * TILE, row * TILE, TILE, TILE))
			tile.generate_mipmaps()           # so shrinking to 16px in a slot stays smooth
			var tex := ImageTexture.create_from_image(tile)
			tex.set_meta(&"block_render", true)
			_cache[tiled[n]] = tex

	for c in _stage.get_children():
		c.free()
	_busy = false
	if _queue.is_empty():
		_queued.clear()
		icons_ready.emit()


func _block_mesh(id: StringName, lib: MeshLibrary) -> Mesh:
	var def := Registry.get_item(id)
	if not (def is BlockItemDef and def.id == def.block_id):
		return null
	var block: BlockDef = Registry.get_block(def.block_id)
	if block == null or block.id in _world.NEEDS_SUPPORT:
		return null
	var i := lib.find_item_by_name(block.mesh_name)
	return lib.get_item_mesh(i) if i != GridMap.INVALID_CELL_ITEM else null


func _add_tile(mesh: Mesh, n: int) -> void:
	var tilt := Node3D.new()                  # tilts the whole block toward the camera
	tilt.position = Vector3(
		(n % COLS - (COLS - 1) / 2.0) * SPACING,
		((ROWS - 1) / 2.0 - floori(n / float(COLS))) * SPACING,
		0.0)
	tilt.rotation_degrees.x = TILT_DEG
	var spin := Node3D.new()                  # turns it around its own vertical axis first
	spin.rotation_degrees.y = SPIN_DEG
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	# Recentre: x/z on the mesh's own middle, y so the mesh keeps its place inside the cell
	# (bottom slabs stay low, full blocks end up centred) whether the origin is a corner or the centre.
	var box := mesh.get_aabb()
	mi.position = -Vector3(box.get_center().x, box.position.y + 0.5, box.get_center().z)
	mi.set_instance_shader_parameter("as_item", 1.0)   # same "item look" the dropped items use
	spin.add_child(mi)
	tilt.add_child(spin)
	_stage.add_child(tilt)
