class_name ChunkMesher
extends RefCounted
## Turns one 16x16x16 section of cells into mesh arrays (grouped by material) and collision triangles.
##
## It is a PURE function of a snapshot: no nodes, no ChunkData, no Registry. So building a section can
## run on a worker thread (WorkerThreadPool) as soon as you want it to; only turning the result into an
## ArrayMesh (SectionView.apply) has to happen on the main thread.
##
## The snapshot is the section plus a one-cell border on every side (18x18x18, see snapshot()). The border
## is only ever read to decide which faces are hidden.
##
## Per-vertex data written for every vertex, so the SAME shaders keep working on chunk meshes:
##   VERTEX   section-local position, already turned by the cell's orientation
##   NORMAL   turned normal
##   UV       the mesh's own UV (glTF blocks like beds and chests need it)
##   UV2      the cell centre in WORLD x/z      (stand-in for MODEL_MATRIX[3].xz, used for biome tint)
##   CUSTOM0  xyz = the vertex in the block's OWN unturned space, w = 1.0 ("this is a chunk mesh")
##   CUSTOM1  xyz = the normal in the block's own unturned space
## A GridMap/item mesh has CUSTOM0 = 0, so shaders test CUSTOM0.w and fall back to VERTEX / NORMAL /
## MODEL_MATRIX[3]. See the patched shaders.

const S := 16
const P := 18            # padded size
const PP := P * P

## Top of a full fluid cell. Vanilla is 8/9; 0.9 matches the old water_surface plane.
const FLUID_TOP := 0.9

const CUSTOM_FLAGS := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)

const _NOFF: Array[int] = [1, -1, PP, -PP, P, -P]   # padded-index step for +X -X +Y -Y +Z -Z

static var _basis: Array[Basis] = []
static var _rot_dir: Array = []   # [orientation] -> PackedInt32Array: local direction -> world direction


class Builder:
	var material: Material
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var c1 := PackedFloat32Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()


class Result:
	var surfaces: Array = []                    # of {"material", "arrays", "flags"}
	var collision := PackedVector3Array()       # triangle soup for a ConcavePolygonShape3D
	var triangles := 0
	func is_empty() -> bool:
		return surfaces.is_empty() and collision.is_empty()


static func _tables() -> void:
	if not _rot_dir.is_empty():
		return
	for o in 24:
		var b := Orient.basis_of(o)
		_basis.append(b)
		var m := PackedInt32Array()
		for d in 6:
			m.append(_dir_of(b * Vector3(BlockModels.DIRS[d])))
		_rot_dir.append(m)


static func _dir_of(v: Vector3) -> int:
	if v.x > 0.5: return 0
	if v.x < -0.5: return 1
	if v.y > 0.5: return 2
	if v.y < -0.5: return 3
	if v.z > 0.5: return 4
	return 5


## The vertex colour for a face of the cell at padded index `p` looking in world direction `d` (0..5), or for the
## cell itself when d < 0. A face is lit by the cell in FRONT of it; the cell's own light is also counted so
## blocks that are not full cubes (torches, flowers, slabs) still get lit.
##   r = sky light / 15     g = block light / 15     b = 0 ("this is a chunk mesh": items and meshes without
##   vertex colours are white, so shaders can tell them apart)
## The shader turns this into brightness, which is what lets day and night change without re-meshing.
static func _face_light(lsnap: PackedByteArray, p: int, d: int) -> Color:
	var a := lsnap[p]
	var b := lsnap[p + _NOFF[d]] if d >= 0 else a
	var sky := maxi(a >> 4, b >> 4)
	var blk := maxi(a & 15, b & 15)
	return Color(sky / 15.0, blk / 15.0, 0.0, 1.0)


## Gather section `si` of `chunk` plus its border. The four neighbouring chunks may be null (treated as
## air). Cheap: it copies whole rows instead of reading cells one at a time.
static func snapshot(chunk: ChunkData, si: int, neg_x: ChunkData, pos_x: ChunkData, neg_z: ChunkData, pos_z: ChunkData) -> PackedInt32Array:
	var out := PackedInt32Array()
	var base_y := ChunkData.MIN_Y + si * S
	for yo in range(-1, S + 1):
		var y := base_y + yo
		for zo in range(-1, S + 1):
			if zo >= 0 and zo < S:
				out.append(neg_x.get_cell(15, y, zo) if neg_x != null else 0)
				out.append_array(chunk.get_row(y, zo))
				out.append(pos_x.get_cell(0, y, zo) if pos_x != null else 0)
			else:
				out.append(0)
				var nb := neg_z if zo < 0 else pos_z
				if nb != null:
					out.append_array(nb.get_row(y, 15 if zo < 0 else 0))
				else:
					out.append_array(ChunkData.ZERO_ROW)
				out.append(0)
	return out


## Same as snapshot(), but for the light bytes (high nibble = sky, low nibble = block). Same 18x18x18 layout,
## so the light of the cell at snap index p is at lsnap[p].
static func snapshot_light(chunk: ChunkData, si: int, neg_x: ChunkData, pos_x: ChunkData, neg_z: ChunkData, pos_z: ChunkData) -> PackedByteArray:
	var out := PackedByteArray()
	var base_y := ChunkData.MIN_Y + si * S
	for yo in range(-1, S + 1):
		var y := base_y + yo
		for zo in range(-1, S + 1):
			if zo >= 0 and zo < S:
				out.append(neg_x.get_light(15, y, zo) if neg_x != null else 0)
				out.append_array(chunk.get_light_row(y, zo))
				out.append(pos_x.get_light(0, y, zo) if pos_x != null else 0)
			else:
				out.append(0)
				var nb := neg_z if zo < 0 else pos_z
				if nb != null:
					out.append_array(nb.get_light_row(y, 15 if zo < 0 else 0))
				else:
					out.append_array(ChunkData.ZERO_LIGHT_ROW)
				out.append(0)
	return out


## `origin` is the world position of the section's lowest corner cell.
static func build_section(snap: PackedInt32Array, lsnap: PackedByteArray, origin: Vector3i, models: BlockModels) -> Result:
	_tables()
	var res := Result.new()
	var builders := {}   # Material -> Builder
	var occ := models.occludes
	var solid := models.full_solid
	var same := models.cull_same
	for y in S:
		for z in S:
			var p0 := ((y + 1) * P + (z + 1)) * P + 1
			for x in S:
				var p := p0 + x
				var cell := snap[p]
				if cell == 0:
					continue
				var rid := cell & Cell.ID_MASK
				if rid != 0:
					var model := models.model_for(cell)
					if model != null:
						_emit_block(snap, lsnap, p, x, y, z, cell, rid, model, models, builders, origin, res)
				if Cell.has_fluid(cell):
					_emit_fluid(snap, lsnap, p, x, y, z, cell, models, builders, origin, occ)
	for mat: Material in builders:
		var b: Builder = builders[mat]
		if b.idx.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = b.pos
		arrays[Mesh.ARRAY_NORMAL] = b.nrm
		arrays[Mesh.ARRAY_TEX_UV] = b.uv
		arrays[Mesh.ARRAY_TEX_UV2] = b.uv2
		arrays[Mesh.ARRAY_CUSTOM0] = b.c0
		arrays[Mesh.ARRAY_CUSTOM1] = b.c1
		arrays[Mesh.ARRAY_COLOR] = b.col
		arrays[Mesh.ARRAY_INDEX] = b.idx
		res.surfaces.append({"material": mat, "arrays": arrays, "flags": CUSTOM_FLAGS})
		res.triangles += b.idx.size() / 3
	return res


static func _emit_block(snap: PackedInt32Array, lsnap: PackedByteArray, p: int, x: int, y: int, z: int, cell: int, rid: int, model: BlockModels.Model,
		models: BlockModels, builders: Dictionary, origin: Vector3i, res: Result) -> void:
	var o := Cell.orientation(cell)
	var occ := models.occludes
	var vis_hidden := 0    # bit d: the neighbour in WORLD direction d hides our face
	var col_hidden := 0    # bit d: the neighbour is a full solid cube, so our collision face is hidden
	var want_vis := model.cube
	var want_col := not model.boxes.is_empty()
	if want_vis or want_col:
		for d in 6:
			var nrid := snap[p + _NOFF[d]] & Cell.ID_MASK
			if occ[nrid] == 1 or (nrid == rid and models.cull_same[rid] == 1):
				vis_hidden |= 1 << d
			if models.full_solid[nrid] == 1:
				col_hidden |= 1 << d
		# Completely buried cube: nothing to draw and no reachable collision face.
		if want_vis and vis_hidden == 63 and (not want_col or col_hidden == 63):
			return
	var basis := _basis[o]
	var center := Vector3(x + 0.5, y + 0.5, z + 0.5)
	var cell_xz := Vector2(origin.x + x + 0.5, origin.z + z + 0.5)
	var rot: PackedInt32Array = _rot_dir[o]

	for s: BlockModels.Surface in model.surfaces:
		var b: Builder = builders.get(s.material)
		if b == null:
			b = Builder.new()
			b.material = s.material
			builders[s.material] = b
		var remap := PackedInt32Array()
		remap.resize(s.pos.size())
		remap.fill(-1)
		var tri_count := s.cull.size()
		for t in tri_count:
			var cd := s.cull[t]
			if want_vis and cd < BlockModels.NEVER and (vis_hidden >> rot[cd]) & 1 == 1:
				continue
			var br := _face_light(lsnap, p, rot[cd] if cd < BlockModels.NEVER else -1)
			for k in 3:
				var vi := s.idx[t * 3 + k]
				var ni := remap[vi]
				if ni < 0:
					ni = b.pos.size()
					remap[vi] = ni
					var lv := s.pos[vi]
					var ln := s.nrm[vi]
					b.pos.append(basis * lv + center)
					b.nrm.append(basis * ln)
					b.uv.append(s.uv[vi])
					b.uv2.append(cell_xz)
					b.col.append(br)
					b.c0.append(lv.x); b.c0.append(lv.y); b.c0.append(lv.z); b.c0.append(1.0)
					b.c1.append(ln.x); b.c1.append(ln.y); b.c1.append(ln.z); b.c1.append(0.0)
				b.idx.append(ni)

	if not model.boxes.is_empty():
		var xf := Transform3D(basis, center)
		for box: AABB in model.boxes:
			_emit_box_collision(xf * box, Vector3(x, y, z), col_hidden, res.collision)


## Six faces of `bb` (section-local) as triangles, skipping faces that sit exactly on the cell boundary,
## cover the whole cell face and have a full solid cube behind them.
static func _emit_box_collision(bb: AABB, cell_min: Vector3, hidden: int, out: PackedVector3Array) -> void:
	var lo := bb.position
	var hi := bb.end
	var eps := 0.001
	for d in 6:
		var axis := d >> 1
		var plus := d & 1 == 0
		var face := hi[axis] if plus else lo[axis]
		if (hidden >> d) & 1 == 1:
			var boundary := cell_min[axis] + (1.0 if plus else 0.0)
			var a1 := (axis + 1) % 3
			var a2 := (axis + 2) % 3
			if absf(face - boundary) < eps \
					and lo[a1] <= cell_min[a1] + eps and hi[a1] >= cell_min[a1] + 1.0 - eps \
					and lo[a2] <= cell_min[a2] + eps and hi[a2] >= cell_min[a2] + 1.0 - eps:
				continue
		var q := _face_corners(d, lo, hi)
		out.append(q[0]); out.append(q[1]); out.append(q[2])
		out.append(q[0]); out.append(q[2]); out.append(q[3])


## The four corners of face `d` of the box lo..hi, in a consistent loop.
static func _face_corners(d: int, lo: Vector3, hi: Vector3) -> Array[Vector3]:
	match d:
		0: return [Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(hi.x, lo.y, hi.z)]
		1: return [Vector3(lo.x, lo.y, lo.z), Vector3(lo.x, lo.y, hi.z), Vector3(lo.x, hi.y, hi.z), Vector3(lo.x, hi.y, lo.z)]
		2: return [Vector3(lo.x, hi.y, lo.z), Vector3(lo.x, hi.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(hi.x, hi.y, lo.z)]
		3: return [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z), Vector3(lo.x, lo.y, hi.z)]
		4: return [Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
		_: return [Vector3(lo.x, lo.y, lo.z), Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, lo.y, lo.z)]


# --- Fluids -----------------------------------------------------------------------------------------------------

static func _emit_fluid(snap: PackedInt32Array, lsnap: PackedByteArray, p: int, x: int, y: int, z: int, cell: int, models: BlockModels,
		builders: Dictionary, origin: Vector3i, occ: PackedByteArray) -> void:
	var kind: StringName = &"lava" if Cell.fluid_is_lava(cell) else &"water"
	var mat: Material = models.fluid_materials.get(kind)
	if mat == null:
		return
	var b: Builder = builders.get(mat)
	if b == null:
		b = Builder.new()
		b.material = mat
		builders[mat] = b
	var cell_xz := Vector2(origin.x + x + 0.5, origin.z + z + 0.5)
	var lava := Cell.fluid_is_lava(cell)
	var above := snap[p + PP]
	var covered := Cell.has_fluid(above) and Cell.fluid_is_lava(above) == lava
	var top := 1.0 if covered else FLUID_TOP
	var lo := Vector3(x, y, z)
	var hi := Vector3(x + 1, y + top, z + 1)
	for d in 6:
		var n := snap[p + _NOFF[d]]
		var nrid := n & Cell.ID_MASK
		if occ[nrid] == 1:
			continue
		if Cell.has_fluid(n) and Cell.fluid_is_lava(n) == lava:
			# Same fluid next door: the shared face is inside the liquid. (A lower neighbour's top is
			# handled by its own cell.)
			continue
		var dir := Vector3(BlockModels.DIRS[d])
		var q := _face_corners(d, lo, hi)
		_add_quad(b, q, dir, cell_xz, _face_light(lsnap, p, d))


static func _add_quad(b: Builder, q: Array[Vector3], n: Vector3, cell_xz: Vector2, br: Color) -> void:
	# Godot front faces are clockwise seen from outside; flip the loop if this one came out the other way.
	if (q[1] - q[0]).cross(q[2] - q[0]).dot(n) > 0.0:
		q = [q[0], q[3], q[2], q[1]]
	var base := b.pos.size()
	for v in q:
		b.pos.append(v)
		b.nrm.append(n)
		b.uv.append(Vector2.ZERO)
		b.uv2.append(cell_xz)
		b.col.append(br)
		b.c0.append(0.0); b.c0.append(0.0); b.c0.append(0.0); b.c0.append(1.0)
		b.c1.append(n.x); b.c1.append(n.y); b.c1.append(n.z); b.c1.append(0.0)
	b.idx.append(base); b.idx.append(base + 1); b.idx.append(base + 2)
	b.idx.append(base); b.idx.append(base + 2); b.idx.append(base + 3)
