class_name RandomTicker
extends Node
## Java's random ticks. Twenty times a second, `random_tick_speed` random blocks in every 16x16x16 section
## near a player get a chance to do something: grass spreads onto dirt, grass buried under stone turns back
## into dirt. Crops, saplings, fire, ice and vines belong here too once they exist.
##
## Needs from the world: `world.ticks`, `world.rules`, `world.chunks`, and the world forwarding its
## chunk_ready / chunk_unloading callbacks to chunk_added() / chunk_removed() below.
## Add your own random-tick blocks to the match in _random_tick().

const TICK := 0.05
const MAX_CATCH_UP := 3           # if a frame was slow, run at most this many ticks at once
const SIMULATION_CHUNKS := 4      # chunks around each player that get random ticks
const SECTION := 16
const VERTICAL_RADIUS := 32       # blocks above and below each player that get random ticks
const MAX_SPEED := 64             # /gamerule randomTickSpeed 100000 shouldn't be able to freeze the game

var world: Node3D
var _loaded := {}                 # Vector2i chunk -> true, for chunks that are drawn and have collision
var _accum := 0.0


func setup(p_world: Node3D) -> void:
	world = p_world


func chunk_added(chunk: Vector2i) -> void:
	_loaded[chunk] = true


func chunk_removed(chunk: Vector2i) -> void:
	_loaded.erase(chunk)


func _process(delta: float) -> void:
	if world == null or not world.ticks.running:
		return
	var speed := mini(world.rules.random_tick_speed, MAX_SPEED)
	if speed <= 0:
		_accum = 0.0
		return
	_accum += delta     # delta already follows /tick rate, because Engine.time_scale scales it
	var ran := 0
	while _accum >= TICK and ran < MAX_CATCH_UP:
		_accum -= TICK
		ran += 1
		_tick(speed)
	if _accum > TICK * MAX_CATCH_UP:
		_accum = 0.0    # fell far behind: skip ahead instead of spiralling


func _tick(speed: int) -> void:
	var chunk_size: int = TerrainGenerator.CHUNK_SIZE
	var lowest := floori(float(world.MIN_BUILD_HEIGHT) / SECTION)
	var highest := floori(float(world.MAX_BUILD_HEIGHT) / SECTION)
	# chunk -> (first section, last section) that is near any player. Two players near the same chunk tick it once.
	var targets := {}
	for player: Node3D in get_tree().get_nodes_in_group(&"players"):
		var home: Vector2i = world.chunks.chunk_of_pos(player.global_position)
		var first := maxi(floori((player.global_position.y - VERTICAL_RADIUS) / SECTION), lowest)
		var last := mini(floori((player.global_position.y + VERTICAL_RADIUS) / SECTION), highest)
		for dx in range(-SIMULATION_CHUNKS, SIMULATION_CHUNKS + 1):
			for dz in range(-SIMULATION_CHUNKS, SIMULATION_CHUNKS + 1):
				var chunk := home + Vector2i(dx, dz)
				if not _loaded.has(chunk):
					continue
				if targets.has(chunk):
					var old: Vector2i = targets[chunk]
					targets[chunk] = Vector2i(mini(old.x, first), maxi(old.y, last))
				else:
					targets[chunk] = Vector2i(first, last)
	for chunk: Vector2i in targets:
		var sections: Vector2i = targets[chunk]
		for section in range(sections.x, sections.y + 1):
			for i in speed:
				_random_tick(Vector3i(
					chunk.x * chunk_size + randi() % chunk_size,
					section * SECTION + randi() % SECTION,
					chunk.y * chunk_size + randi() % chunk_size))


## One random block got picked. Do whatever that kind of block does.
func _random_tick(cell: Vector3i) -> void:
	var block: BlockDef = world.block_at_cell(cell)
	if block == null:
		return
	match block.id:
		&"grass_block":
			_tick_grass(cell)


# --- Grass ------------------------------------------------------------------------------------------
# There is no per-block light level in the game, so "light" is approximated like the mob spawner does it:
# a spot is dark when at least DARK_DEPTH opaque blocks sit above it.

const DARK_DEPTH := 4

func _tick_grass(cell: Vector3i) -> void:
	# Buried under a solid block (not leaves, which let light through): back to dirt.
	if _smothered(cell + Vector3i.UP):
		_replace_block(cell, &"dirt")
		return
	# Otherwise try to spread onto one random block in the 3 x 5 x 3 box around us.
	var target := cell + Vector3i(randi_range(-1, 1), randi_range(-3, 1), randi_range(-1, 1))
	var b: BlockDef = world.block_at_cell(target)
	if b == null or b.id != &"dirt":
		return
	var above := target + Vector3i.UP
	if _smothered(above) or world.cover_depth(above, DARK_DEPTH) >= DARK_DEPTH:
		return
	if world.fluid_at(world.cell_center(above)) != &"":
		return    # no grass under water
	_replace_block(target, &"grass_block")


func _smothered(cell: Vector3i) -> bool:
	if not world.is_opaque_at(cell):
		return false
	var b: BlockDef = world.block_at_cell(cell)
	return b == null or not String(b.id).ends_with("leaves")


func _replace_block(cell: Vector3i, block_id: StringName) -> void:
	world.set_block(cell, block_id)    # does nothing if there is no block with that id
