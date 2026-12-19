class_name InteractionBoxes
extends RefCounted
## The boxes you can TARGET (aim at, outline, break, place against), kept separate from the boxes you COLLIDE with.
## Both the targeting raycast and the outline read from here, so what you see outlined is exactly what you can hit.
##
## All boxes are block-local: origin at the cell centre, so a full cube is AABB(-0.5, -0.5, -0.5, size 1).
##
## Where the boxes for a cell come from, first match wins:
##   1. `interaction_boxes` on the BlockDef (optional: add `@export var interaction_boxes: Array[AABB]` to BlockDef,
##      then set it per block in the inspector). Turned by the cell's orientation.
##   2. BLOCK_BOXES below: one block id.                       Turned by the cell's orientation.
##   3. KIND_BOXES / fences: built from the neighbours (see _fence).
##   4. SUFFIX_BOXES below: every id ending in a suffix (walls...). Turned by the cell's orientation.
##   5. The model's collision boxes, else the bounds of its mesh, else a full cube. (the old behaviour)


## Edit these to taste. Fence: the post is 4/16 wide, the whole thing is 1 tall (its collision is 1.5 tall).
const FENCE_POST_HALF := 0.125     # half the post's width
const FENCE_ARM_HALF := 0.0625     # half the arm's width
const FENCE_HEIGHT := 1.0          # how tall you can target a fence (collision stays 1.5)
const FENCE_ARM_Y0 := 0.375        # arm bottom, measured up from the floor of the cell (0..1)
const FENCE_ARM_Y1 := 0.9375       # arm top

## One block id -> boxes. Example: a bottom-half slab you can only target on its lower half.
static var BLOCK_BOXES := {
	# &"oak_slab": [AABB(Vector3(-0.5, -0.5, -0.5), Vector3(1, 0.5, 1))],
}

## Id suffix -> boxes. Walls have no connection logic in this project, so this is a single post;
## 1 tall instead of the 1.5 tall collision.
static var SUFFIX_BOXES := {
	"_wall": [AABB(Vector3(-0.25, -0.5, -0.25), Vector3(0.5, 1.0, 0.5))],
}


## The boxes to target in `cell`, whose packed value is `value`. Never empty for a filled cell.
static func boxes_for(world: Node, cell: Vector3i, value: int) -> Array:
	var rid := value & Cell.ID_MASK
	if rid == 0:
		return []
	var block: BlockDef = BlockLookup.block_of(value, Registry.runtime_blocks)
	var xf := Transform3D(Orient.basis_of(Cell.orientation(value)), Vector3.ZERO)
	if block != null:
		var custom: Array = block.boxes_for(world.states.get_state(cell))      # state-aware; falls back to interaction_boxes
		if not custom.is_empty():
			return _turned(custom, xf)
		if BLOCK_BOXES.has(block.id):
			return _turned(BLOCK_BOXES[block.id], xf)
		if BlockRules.kind_for(block) == &"fence":
			return _fence(world, cell)
		var id := String(block.id)
		for suffix: String in SUFFIX_BOXES:
			if id.ends_with(suffix):
				return _turned(SUFFIX_BOXES[suffix], xf)

	var out: Array = []
	var model: BlockModels.Model = world.chunks.models.model_for(value)
	if model != null:
		out.append_array(model.boxes)
		if out.is_empty():
			var lo := Vector3(INF, INF, INF)
			var hi := Vector3(-INF, -INF, -INF)
			for s: BlockModels.Surface in model.surfaces:
				for v in s.pos:
					lo = lo.min(v)
					hi = hi.max(v)
			if lo.is_finite() and hi.is_finite():
				out.append(AABB(lo, hi - lo))
	if out.is_empty():
		out.append(AABB(Vector3.ONE * -0.5, Vector3.ONE))
	return _turned(out, xf)


static func _turned(boxes: Array, xf: Transform3D) -> Array:
	var out: Array = []
	for b: AABB in boxes:
		out.append(xf * b)
	return out


## A post plus one arm per connected side. The sides come from BlockStates, the same ones the arms are drawn from.
static func _fence(world: Node, cell: Vector3i) -> Array:
	var h := FENCE_POST_HALF
	var out: Array = [AABB(Vector3(-h, -0.5, -h), Vector3(h * 2.0, FENCE_HEIGHT, h * 2.0))]
	var mask: int = world.states.fence_mask(cell)
	for i in BlockStates.SIDES.size():
		if mask & (1 << i) == 0:
			continue
		var d := Vector3(BlockStates.SIDES[i])
		var a := FENCE_ARM_HALF
		# From the edge of the post out to the edge of the cell, as wide as the arm.
		var lo := Vector3(-a, FENCE_ARM_Y0 - 0.5, -a)
		var hi := Vector3(a, FENCE_ARM_Y1 - 0.5, a)
		if d.x != 0.0:
			lo.x = h if d.x > 0.0 else -0.5
			hi.x = 0.5 if d.x > 0.0 else -h
		else:
			lo.z = h if d.z > 0.0 else -0.5
			hi.z = 0.5 if d.z > 0.0 else -h
		out.append(AABB(lo, hi - lo))
	return out
