class_name Orient
extends RefCounted
## The 24 ways a block can be turned. The numbering is GridMap's own (it is read from a throwaway GridMap
## once), so an orientation index from your old saves or from grid_map.get_orthogonal_index_from_basis()
## means exactly the same thing here, and nothing about a chunk needs a GridMap node any more.

static var _bases: Array[Basis] = []
static var _index := {}   # _key(basis) -> orientation index


static func _ensure() -> void:
	if not _bases.is_empty():
		return
	var g := GridMap.new()
	for i in 24:
		_bases.append(g.get_basis_with_orthogonal_index(i))
	g.free()
	for i in 24:
		_index[_key(_bases[i])] = i


## An orthogonal basis is three unit axes; each is "which axis, which sign". Pack that into an int.
static func _key(b: Basis) -> int:
	var k := 0
	for col: Vector3 in [b.x, b.y, b.z]:
		var axis := 0
		if absf(col.y) > 0.5:
			axis = 1
		elif absf(col.z) > 0.5:
			axis = 2
		var neg := 1 if col[axis] < 0.0 else 0
		k = (k << 3) | (axis << 1) | neg
	return k


static func basis_of(orientation: int) -> Basis:
	_ensure()
	return _bases[orientation]


static func from_basis(b: Basis) -> int:
	_ensure()
	return _index.get(_key(b), 0)


## `orientation` turned `quarter_turns` times about +Y (what world._facing_turns() counts).
static func turned_y(orientation: int, quarter_turns: int) -> int:
	return from_basis(Basis(Vector3.UP, quarter_turns * PI / 2.0) * basis_of(orientation))


## Orientation for "facing the way the player faces", 0..3 quarter turns.
static func from_yaw_turns(quarter_turns: int) -> int:
	return from_basis(Basis(Vector3.UP, quarter_turns * PI / 2.0))
