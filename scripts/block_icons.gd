class_name BlockIcons
extends Node
## Renders Minecraft-style 3D inventory icons for blocks.
##
## Blocks are drawn in batches: up to COLS*ROWS blocks per frame, laid out in a grid inside one
## SubViewport and seen by one orthographic camera (an orthographic view looks identical wherever
## the object sits, so every tile gets the same angle). Each tile is then cut out as its own
## ImageTexture. ~1000 blocks take about 16 frames and are cached for the rest of the session.
##
## Which items get a 3D icon is decided by ItemDisplay.resolve() (item_display.gd): a per-item `display`
## setting, then its id lists, then the old rule (a BlockItemDef whose id == block_id and whose block is not
## in world.NEEDS_SUPPORT). dropped_item.gd and the held item should call the same function.
## Everything that resolves to SPRITE keeps its flat sprite (def.icon).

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
const LEATHER_TINT := Color("a06540")
const GRASS_TINTED: Array[StringName] = [&"short_grass", &"grass", &"tall_grass", &"fern", &"large_fern", &"bush"]
const FOLIAGE_TINTED: Array[StringName] = [&"vine", &"lily_pad"]
const LEATHER_TINTED: Array[StringName] = [&"leather_helmet", &"leather_chestplate", &"leather_leggings",
&"leather_boots", &"leather_horse_armor", &"dyed_wolf_armor"]

## Colour to multiply a FLAT icon by (white = leave as is). Not needed for the 3D renders,
## which already get their tint from the "as_item" shader parameter.
static func tint_for(id: StringName) -> Color:
	var def := Registry.get_item(id)
	if def != null and def.overlay != null:
		return Color.WHITE        # the tint is already baked into the composite (see flat_icon)
	return _raw_tint(id)


## The plain tint colour for an id, ignoring overlays.
static func _raw_tint(id: StringName) -> Color:
	if id in GRASS_TINTED:
		return GRASS_TINT
	if id in FOLIAGE_TINTED:
		return FOLIAGE_TINT
	if id in LEATHER_TINTED:
		return LEATHER_TINT
	return Color.WHITE


## Static so several HUDs (split-screen) share one set of icons.
static var _cache := {}          # item id -> Texture2D (or the flat sprite / null as a fallback)

var _world: Node3D
var _queue: Array = []
var _queued := {}
var _busy := false
var _viewport: SubViewport
var _stage: Node3D
var _waited := 0.0               # seconds the queue has been stuck waiting for a library
var _warned := false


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


func _process(delta: float) -> void:
	if _busy or _queue.is_empty():
		return
	var lib := _find_library()               # the world sets this up after the HUD, so wait for it
	if lib == null:
		_waited += delta
		if _waited > 3.0 and not _warned:
			_warned = true
			push_warning("BlockIcons: no terrain MeshLibrary found on the world (looked for `terrain_library`, " +
				"`grid_map`, and a GridMap child named \"Terrain\"), so icons can't render. " +
				"Give world.gd a `terrain_library: MeshLibrary` variable.")
		return
	_waited = 0.0
	_render_batch(lib)


## The terrain MeshLibrary, wherever the world keeps it. Tries, in order: a `terrain_library` property,
## the old `grid_map` property, then a GridMap child named "Terrain" (what world.tscn has).
func _find_library() -> MeshLibrary:
	if _world == null:
		return null
	var lib = _world.get("terrain_library")
	if lib is MeshLibrary:
		return lib
	var grid = _world.get("grid_map")
	if grid is GridMap and grid.mesh_library != null:
		return grid.mesh_library
	var node := _world.get_node_or_null("Terrain")
	if node is GridMap and node.mesh_library != null:
		return node.mesh_library
	return null

## The flat sprite for an item with its overlay layer and tint baked in. Static and cached, so the HUD and
## dropped items can use it without a BlockIcons instance or the render queue.
static var _flat_cache := {}     # item id -> Texture2D

static func flat_icon(def: ItemDef) -> Texture2D:
	if def == null:
		return null
	if _flat_cache.has(def.id):
		return _flat_cache[def.id]
	var tex: Texture2D = def.icon
	var tint := _raw_tint(def.id)
	if def.overlay != null:
		tex = _combine(def.icon, def.overlay, tint)
	elif tint != Color.WHITE:
		tex = _combine(def.icon, null, tint)
	_flat_cache[def.id] = tex
	return tex


static func _readable(tex: Texture2D) -> Image:
	var img := tex.get_image()
	if img == null: img = Image.new(); img.resize(16, 16, Image.INTERPOLATE_NEAREST); return img
	if img.is_compressed():
		img.decompress()                   # the texture may have been imported VRAM-compressed
	if img.get_format() != Image.FORMAT_RGBA8:
		img.convert(Image.FORMAT_RGBA8)
	return img


## Tints the base layer only (the overlay keeps its own colours), then draws the overlay on top.
## The canvas is the base texture's size, and the overlay is scaled to match if it differs.
static func _combine(base: Texture2D, overlay: Texture2D, base_tint: Color) -> ImageTexture:
	var img := _readable(base)
	var size := img.get_size()
	if base_tint != Color.WHITE:
		for y in size.y:
			for x in size.x:
				img.set_pixel(x, y, img.get_pixel(x, y) * base_tint)
	if overlay != null:
		var ov := _readable(overlay)
		if ov.get_size() != size:
			ov.resize(size.x, size.y, Image.INTERPOLATE_NEAREST)
		img.blend_rect(ov, Rect2i(Vector2i.ZERO, size), Vector2i.ZERO)
	return ImageTexture.create_from_image(img)


func _render_batch(lib: MeshLibrary) -> void:
	_busy = true
	var batch := _queue.slice(0, COLS * ROWS)
	_queue = _queue.slice(batch.size())

	var tiled: Array = []                     # ids that got a tile, in tile order
	for id: StringName in batch:
		var mesh := _block_mesh(id, lib)
		if mesh == null:
			var def := Registry.get_item(id)
			# not a 3D block: keep the flat sprite (with its overlay baked in, if it has one)
			if def == null:
				_cache[id] = null
			elif def.overlay != null:
				_cache[id] = flat_icon(def)
			else:
				_cache[id] = def.icon
			continue
		_add_tile(mesh, tiled.size())
		tiled.append(id)

	if not tiled.is_empty():
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			_busy = false
			return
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
	if def == null:
		return null
	var block: BlockDef = Registry.get_block(def.block_id) if def is BlockItemDef else Registry.get_block(def.id)
	var needs_support: bool = block != null and block.id in _world.NEEDS_SUPPORT
	if ItemDisplay.resolve(def, block, needs_support) != ItemDisplay.Mode.MODEL:
		return null
	# Block mesh, an item mesh ("white_bed_item"), or a multi-part block glued back together (the bed).
	return ItemDisplay.find_mesh(def, block, [lib])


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
	# Things wider than one cell (a bed is 2 long) are shrunk so they still fit the tile.
	var k := minf(1.0, 1.0 / maxf(maxf(box.size.x, box.size.z), 0.001))
	mi.scale = Vector3.ONE * k
	mi.position = -Vector3(box.get_center().x, box.position.y + 0.5, box.get_center().z) * k
	mi.set_instance_shader_parameter("as_item", 1.0)   # same "item look" the dropped items use
	spin.add_child(mi)
	tilt.add_child(spin)
	_stage.add_child(tilt)
