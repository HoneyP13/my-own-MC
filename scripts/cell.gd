class_name Cell
extends RefCounted
## One voxel, packed into a single int32, so a chunk section is just a PackedInt32Array.
##
##   bits  0-15  block runtime id   0 = air. Registry.runtime_of maps a block's StringName id to this.
##   bits 16-20  orientation        0..23, the same numbering GridMap uses (see Orient)
##   bits 21-23  part               which half of a multi-cell block this is (bed foot/head, door bottom/top)
##   bits 24-27  fluid level        0 = no fluid, 1..8 (8 = a full / source block)
##   bit  28     fluid is lava      (clear = water)
##   bit  29     lit                furnace burning, lamp on, ...
##   bit  30     open               door, trapdoor, fence gate
##   bit  31     unused             kept clear so the value never turns negative
##
## Fluid lives in the same int as the block, so "waterlogged" is just a block id AND a fluid level in one
## cell, and plain water is "air with fluid level 8". Anything that doesn't fit in these bits (a chest's
## items, a furnace's progress) is a block entity and lives outside the chunk arrays.
##
## Runtime ids are NOT stable between versions of your game (adding a block can shift them), so saves
## store a name table next to the chunks and remap on load. See ChunkData.make_remap().

const AIR := 0

const ID_MASK := 0xFFFF
const ORIENT_SHIFT := 16
const ORIENT_MASK := 0x1F
const PART_SHIFT := 21
const PART_MASK := 0x7
const FLUID_SHIFT := 24
const FLUID_MASK := 0xF
const LAVA_BIT := 1 << 28
const LIT_BIT := 1 << 29
const OPEN_BIT := 1 << 30

const FLUID_FULL := 8


static func make(block_rid: int, orientation := 0, part := 0) -> int:
	return (block_rid & ID_MASK) | ((orientation & ORIENT_MASK) << ORIENT_SHIFT) | ((part & PART_MASK) << PART_SHIFT)


static func block_rid(c: int) -> int:
	return c & ID_MASK


static func is_air(c: int) -> bool:
	return c & ID_MASK == 0


static func orientation(c: int) -> int:
	return (c >> ORIENT_SHIFT) & ORIENT_MASK


static func part(c: int) -> int:
	return (c >> PART_SHIFT) & PART_MASK


static func fluid_level(c: int) -> int:
	return (c >> FLUID_SHIFT) & FLUID_MASK


static func has_fluid(c: int) -> bool:
	return (c >> FLUID_SHIFT) & FLUID_MASK != 0


static func fluid_is_lava(c: int) -> bool:
	return c & LAVA_BIT != 0


static func is_lit(c: int) -> bool:
	return c & LIT_BIT != 0


static func is_open(c: int) -> bool:
	return c & OPEN_BIT != 0


static func with_block(c: int, rid: int) -> int:
	return (c & ~ID_MASK) | (rid & ID_MASK)


static func with_orientation(c: int, o: int) -> int:
	return (c & ~(ORIENT_MASK << ORIENT_SHIFT)) | ((o & ORIENT_MASK) << ORIENT_SHIFT)


static func with_part(c: int, p: int) -> int:
	return (c & ~(PART_MASK << PART_SHIFT)) | ((p & PART_MASK) << PART_SHIFT)


## level 0 removes the fluid (and forgets whether it was lava).
static func with_fluid(c: int, level: int, lava := false) -> int:
	c &= ~((FLUID_MASK << FLUID_SHIFT) | LAVA_BIT)
	if level <= 0:
		return c
	return c | ((mini(level, FLUID_MASK) & FLUID_MASK) << FLUID_SHIFT) | (LAVA_BIT if lava else 0)


## Only the fluid of a cell: what is left when the block in it is removed (a waterlogged fence breaks, the water stays).
static func fluid_only(c: int) -> int:
	return c & ((FLUID_MASK << FLUID_SHIFT) | LAVA_BIT)


static func with_lit(c: int, on: bool) -> int:
	return (c | LIT_BIT) if on else (c & ~LIT_BIT)


static func with_open(c: int, on: bool) -> int:
	return (c | OPEN_BIT) if on else (c & ~OPEN_BIT)
