class_name VoxelRaycast
extends RefCounted
## Walks a ray through the voxel world one cell at a time and reports the first filled cell it enters
## (the "voxel DDA" / Amanatides-Woo algorithm).
##
## Unlike a physics RayCast3D it doesn't need collision shapes, so it can target flowers, short
## grass, glass, water... anything that is in a cell. It also knows which face the ray came in
## through, so there's no need to nudge the hit point to work out which side of the block it's on.
##
## Usage:
##     var hit := VoxelRaycast.cast_ray(chunks, origin, direction, reach)          # first BLOCK
##     var fh  := VoxelRaycast.cast_ray(chunks, origin, direction, reach, true)    # first FLUID
##     if hit:
##         print(hit.cell, " ", hit.normal, " ", hit.place_cell)


## What a successful cast found.
class Hit:
	## The cell that was hit.
	var cell: Vector3i
	## The face of that cell the ray came in through, as a unit step pointing AWAY from the block:
	## (0, 1, 0) is the top face, (-1, 0, 0) is the face on the -X side, and so on.
	## It's (0, 0, 0) in the rare case where the ray starts inside the block.
	var normal: Vector3i
	## The packed cell that was hit (see Cell): block id, orientation, fluid...
	var value: int
	## The BlockDef of what was hit. Filled in by world.gd (the raycast itself knows nothing about the Registry).
	var block: BlockDef
	## Old code compatibility: the terrain MeshLibrary item id of the block that was hit. Also filled in by world.gd.
	var item: int = -1
	## Where the ray touched the block, in world space.
	var point: Vector3
	## World-space distance from the ray's origin to `point`.
	var distance: float

	## The cell in front of the face that was hit: where a placed block would go.
	var place_cell: Vector3i:
		get:
			return cell + normal


## Casts a ray from `origin` along `direction` (both in world space) and returns a Hit for the
## first cell within `max_distance` that holds a block (or, with `fluids = true`, any fluid), or null.
## Cells in chunks that aren't loaded count as empty.
##
## `boxes_for` (optional) is a Callable(cell: Vector3i, value: int) -> Array[AABB] giving the boxes inside that cell
## that can be hit, in cell-local space (origin at the cell centre). When it's set, a ray that passes through a block's
## cell without touching one of those boxes keeps going, and the hit point/distance/normal come from the box face.
## An empty array means "the whole cell". Not used for fluids.
static func cast_ray(world: VoxelWorld, origin: Vector3, direction: Vector3, max_distance: float, fluids := false, boxes_for := Callable()) -> Hit:
	if world == null:
		return null
	if not origin.is_finite() or not direction.is_finite() or direction.is_zero_approx():
		return null
	if not is_finite(max_distance) or max_distance < 0.0:
		return null
	direction = direction.normalized()

	# Cell (i, j, k) covers [i, i+1) x [j, j+1) x [k, k+1), and the world node sits at the origin,
	# so world space and cell space are the same thing.
	var o := origin
	var d := direction

	var cell := Vector3i(o.floor())
	var step := Vector3i.ZERO
	# How far along the ray (in world units) until it crosses the next cell boundary, per axis...
	var t_max := Vector3(INF, INF, INF)
	# ...and how far it travels between one boundary and the next, per axis.
	var t_delta := Vector3(INF, INF, INF)
	for axis in 3:
		if d[axis] > 0.0:
			step[axis] = 1
			t_delta[axis] = 1.0 / d[axis]
			t_max[axis] = (cell[axis] + 1 - o[axis]) / d[axis]
		elif d[axis] < 0.0:
			step[axis] = -1
			t_delta[axis] = -1.0 / d[axis]
			t_max[axis] = (cell[axis] - o[axis]) / d[axis]

	var normal := Vector3i.ZERO # the face we last came in through
	var t := 0.0                # distance travelled so far
	# A ray can only cross so many cell boundaries in max_distance, so this also acts as a safety net.
	var max_steps := int(ceil((absf(d.x) + absf(d.y) + absf(d.z)) * max_distance)) + 3
	for _i in max_steps:
		var v := world.get_cell(cell)
		var filled := Cell.has_fluid(v) if fluids else (v & Cell.ID_MASK) != 0
		if filled:
			var hit_t := t
			var hit_normal := normal
			var touched := true
			if not fluids and boxes_for.is_valid():
				var boxes: Array = boxes_for.call(cell, v)
				if not boxes.is_empty():
					var r := _ray_boxes(o - Vector3(cell) - Vector3.ONE * 0.5, d, boxes)
					touched = not r.is_empty() and r[0] <= max_distance
					if touched:
						hit_t = r[0]
						hit_normal = r[1]
			if touched:
				var hit := Hit.new()
				hit.cell = cell
				hit.normal = hit_normal
				hit.value = v
				hit.point = origin + direction * hit_t
				hit.distance = hit_t
				return hit

		# Step into whichever neighbouring cell the ray reaches first.
		if t_max.x <= t_max.y and t_max.x <= t_max.z:
			t = t_max.x
			t_max.x += t_delta.x
			cell.x += step.x
			normal = Vector3i(-step.x, 0, 0)
		elif t_max.y <= t_max.z:
			t = t_max.y
			t_max.y += t_delta.y
			cell.y += step.y
			normal = Vector3i(0, -step.y, 0)
		else:
			t = t_max.z
			t_max.z += t_delta.z
			cell.z += step.z
			normal = Vector3i(0, 0, -step.z)

		if t > max_distance:
			return null
	return null


## The nearest of `boxes` (AABBs, relative to the ray's frame) that the ray hits, as [distance, face normal]; [] if none.
## A ray that starts inside a box hits it at distance 0 with a zero normal.
static func _ray_boxes(o: Vector3, d: Vector3, boxes: Array) -> Array:
	var best_t := INF
	var best_n := Vector3i.ZERO
	for box: AABB in boxes:
		var t_min := -INF
		var t_max := INF
		var n := Vector3i.ZERO
		var miss := false
		for axis in 3:
			var lo := box.position[axis]
			var hi := box.end[axis]
			if absf(d[axis]) < 1e-9:
				if o[axis] < lo or o[axis] > hi:
					miss = true
					break
				continue
			var t1 := (lo - o[axis]) / d[axis]
			var t2 := (hi - o[axis]) / d[axis]
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			if t1 > t_min:
				t_min = t1
				n = Vector3i.ZERO
				n[axis] = -1 if d[axis] > 0.0 else 1
			t_max = minf(t_max, t2)
			if t_min > t_max:
				miss = true
				break
		if miss or t_max < 0.0:
			continue
		var t := t_min
		if t < 0.0:
			t = 0.0
			n = Vector3i.ZERO
		if t < best_t:
			best_t = t
			best_n = n
	return [] if best_t == INF else [best_t, best_n]
