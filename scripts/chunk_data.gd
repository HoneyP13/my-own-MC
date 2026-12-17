class_name ChunkData
extends RefCounted
## The real storage for one chunk column: every block in it, buried ones included.
##
## A column is HEIGHT blocks tall and split into 16-high sections. A section is a PackedInt32Array of
## 16*16*16 packed cells (see Cell). A section that is entirely air is an EMPTY array and costs nothing,
## which is most of the sky.
##
## To make the world taller or lower, change MIN_Y and HEIGHT only (HEIGHT must be a multiple of 16).
## Java Minecraft is MIN_Y = -64, HEIGHT = 384.
##
## Coordinates: x and z are LOCAL to the chunk (0..15). y is a WORLD y (MIN_Y .. MIN_Y + HEIGHT - 1).
## Out-of-range reads return air, out-of-range writes are ignored, so callers never have to bounds-check y.

const SIZE := 16
const SECTION_HEIGHT := 16
const SECTION_VOLUME := SIZE * SIZE * SECTION_HEIGHT   # 4096
const MIN_Y := -64
const HEIGHT := 384
const SECTION_COUNT := HEIGHT / SECTION_HEIGHT
const ALL_SECTIONS_MASK := (1 << SECTION_COUNT) - 1

## Chunk coordinates: x is the X index, y is the Z index (same convention as ChunkManager).
var pos: Vector2i

## One PackedInt32Array per section. EMPTY = all air.
var sections: Array[PackedInt32Array] = []

## Bit i set = section i must be re-meshed. The mesher clears bits as it goes.
var dirty_mask := ALL_SECTIONS_MASK

## True once a player (or a game rule) changed something after generation. Only these chunks are saved:
## everything else regenerates from the seed.
var modified := false

var _counts := PackedInt32Array()   # non-air cells per section, so empty sections can be freed

var light := PackedByteArray()   # high nibble = sky, low nibble = block


func get_light(x: int, y: int, z: int) -> int:
	var yy := y - MIN_Y
	if yy < 0 or yy >= HEIGHT:
		return 0
	return light[(yy << 8) | (z << 4) | x]

## Returns true if the value changed.
func set_light(x: int, y: int, z: int, v: int) -> bool:
	var yy := y - MIN_Y
	if yy < 0 or yy >= HEIGHT:
		return false
	var i := (yy << 8) | (z << 4) | x
	if light[i] == v:
		return false
	light[i] = v
	return true

func _init(p_pos := Vector2i.ZERO) -> void:
	pos = p_pos
	for i in SECTION_COUNT:
		sections.append(PackedInt32Array())
	_counts.resize(SECTION_COUNT)
	light.resize(HEIGHT * SIZE * SIZE)   # one byte per cell of the whole column, zero-filled


static func index_in_section(x: int, y_in_section: int, z: int) -> int:
	return (y_in_section << 8) | (z << 4) | x


## The cell at local (x, z) and world y. Air outside the column.
func get_cell(x: int, y: int, z: int) -> int:
	var yy := y - MIN_Y
	if yy < 0 or yy >= HEIGHT:
		return 0
	var s := sections[yy >> 4]
	if s.is_empty():
		return 0
	return s[((yy & 15) << 8) | (z << 4) | x]


## Shared all-air row. Read-only: never modify it.
static var ZERO_ROW := _make_zero_row()

static var ZERO_LIGHT_ROW := _make_zero_light_row()

static func _make_zero_light_row() -> PackedByteArray:
	var a := PackedByteArray()
	a.resize(SIZE)
	return a

func get_light_row(y: int, z: int) -> PackedByteArray:
	var yy := y - MIN_Y
	if yy < 0 or yy >= HEIGHT:
		return ZERO_LIGHT_ROW
	var i := (yy << 8) | (z << 4)
	return light.slice(i, i + 16)


static func _make_zero_row() -> PackedInt32Array:
	var a := PackedInt32Array()
	a.resize(SIZE)
	return a


## The 16 cells along x at local z and world y, as a copy (or a shared all-air row: don't modify the result).
## This is what lets the mesher gather a section and its borders without 5000 get_cell() calls.
func get_row(y: int, z: int) -> PackedInt32Array:
	var yy := y - MIN_Y
	if yy < 0 or yy >= HEIGHT:
		return ZERO_ROW
	var s := sections[yy >> 4]
	if s.is_empty():
		return ZERO_ROW
	var i := ((yy & 15) << 8) | (z << 4)
	return s.slice(i, i + 16)


## Returns true if the cell actually changed.
## `player_edit` = false is for the generator: it still schedules meshing but doesn't mark the chunk as
## needing a save.
func set_cell(x: int, y: int, z: int, cell: int, player_edit := true) -> bool:
	var yy := y - MIN_Y
	if yy < 0 or yy >= HEIGHT:
		return false
	var si := yy >> 4
	var s := sections[si]
	if s.is_empty():
		if cell == 0:
			return false
		s.resize(SECTION_VOLUME)   # zero-filled. Packed arrays are shared by reference, so this IS sections[si]
	var i := ((yy & 15) << 8) | (z << 4) | x
	var old := s[i]
	if old == cell:
		return false
	s[i] = cell
	if old == 0:
		_counts[si] += 1
	elif cell == 0:
		_counts[si] -= 1
		if _counts[si] <= 0:
			sections[si] = PackedInt32Array()   # all air again: free it
	dirty_mask |= 1 << si
	# A change on a section's top or bottom layer also changes how the section next to it is drawn.
	# (Neighbouring CHUNKS are the world's job: it knows who they are.)
	if yy & 15 == 0 and si > 0:
		dirty_mask |= 1 << (si - 1)
	elif yy & 15 == 15 and si < SECTION_COUNT - 1:
		dirty_mask |= 1 << (si + 1)
	if player_edit:
		modified = true
	return true



## Hand over a column the generator built in one go: `flat` holds the cells of the whole column in section order
## (y-major, the same layout every section uses), and sections 0..top_section are copied out of it. Sections above
## top_section stay empty (all air). Much cheaper than calling set_cell() for every block.
## The per-section counts are set to "full" on purpose: they only decide when a section is freed after digging, and an
## over-estimate just means a fully-dug-out section keeps its (small) array.
func adopt_flat(flat: PackedInt32Array, top_section: int) -> void:
	for si in range(mini(top_section + 1, SECTION_COUNT)):
		sections[si] = flat.slice(si * SECTION_VOLUME, (si + 1) * SECTION_VOLUME)
		_counts[si] = SECTION_VOLUME
	dirty_mask = ALL_SECTIONS_MASK

func is_section_empty(section_index: int) -> bool:
	return sections[section_index].is_empty()


## World y of the highest cell in the column whose block isn't air (fluid alone doesn't count),
## or MIN_Y - 1 if the column is empty. Handy for spawning and for "is the sky above me clear".
func top_y(x: int, z: int) -> int:
	for si in range(SECTION_COUNT - 1, -1, -1):
		var s := sections[si]
		if s.is_empty():
			continue
		for ly in range(SECTION_HEIGHT - 1, -1, -1):
			if s[(ly << 8) | (z << 4) | x] & Cell.ID_MASK != 0:
				return MIN_Y + si * SECTION_HEIGHT + ly
	return MIN_Y - 1


func mark_all_dirty() -> void:
	dirty_mask = ALL_SECTIONS_MASK


# --- Saving ---------------------------------------------------------------------------------------------------

## Only non-empty sections are written, each zstd-compressed (a generated section shrinks a lot).
func to_save() -> Dictionary:
	var out := {}
	for i in SECTION_COUNT:
		var s := sections[i]
		if s.is_empty():
			continue
		out[i] = s.to_byte_array().compress(FileAccess.COMPRESSION_ZSTD)
	return {"sections": out}


## `remap` comes from make_remap(); leave it empty when the save's block ids already match.
static func from_save(p_pos: Vector2i, saved: Dictionary, remap := PackedInt32Array()) -> ChunkData:
	var c := ChunkData.new(p_pos)
	var packed: Dictionary = saved.get("sections", {})
	for key in packed:
		var si := int(key)
		if si < 0 or si >= SECTION_COUNT:
			continue   # the world got shorter since this was saved
		var bytes: PackedByteArray = (packed[key] as PackedByteArray).decompress(SECTION_VOLUME * 4, FileAccess.COMPRESSION_ZSTD)
		var s := bytes.to_int32_array()
		if s.size() != SECTION_VOLUME:
			continue
		var count := 0
		for i in SECTION_VOLUME:
			var v := s[i]
			if v == 0:
				continue
			if not remap.is_empty():
				var old_id := v & Cell.ID_MASK
				v = (v & ~Cell.ID_MASK) | (remap[old_id] if old_id < remap.size() else 0)
				s[i] = v
			count += 1
		if count > 0:
			c.sections[si] = s
			c._counts[si] = count
	c.modified = true
	c.mark_all_dirty()
	return c


## The block names, in runtime-id order, that go next to the chunks in the save file (index 0 is air).
static func name_table(runtime_blocks: Array) -> Array:
	var names := []
	for b in runtime_blocks:
		names.append(&"" if b == null else b.id)
	return names


## saved_names[i] = the block that had runtime id i when the game was saved. Returns old id -> current id
## (0 for a block that no longer exists), or an empty array if nothing moved so there's nothing to do.
static func make_remap(saved_names: Array, runtime_of: Dictionary) -> PackedInt32Array:
	var remap := PackedInt32Array()
	remap.resize(saved_names.size())
	var identity := true
	for i in saved_names.size():
		var n: StringName = saved_names[i]
		var now: int = 0 if n == &"" else runtime_of.get(n, 0)
		if n != &"" and now == 0:
			push_warning("ChunkData: saved block '%s' doesn't exist any more; those cells become air." % n)
		remap[i] = now
		if now != i:
			identity = false
	return PackedInt32Array() if identity else remap
