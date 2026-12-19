class_name Crafting
extends RefCounted
## Which recipe does this crafting grid make?
##
## Recipe slots are keyed by an item id (that exact item) or by an ItemDef.Tag (any item carrying the tag),
## see the Tags section of Registry. `grid` is an array of stacks ({"id", "count"}) or null, row by row;
## `width` is 2 for the inventory grid and 3 for a crafting table.


## Returns the matching recipe from Registry.RECIPES, or {} if there isn't one.
static func find_recipe(grid: Array, width: int) -> Dictionary:
	var ids: Array = []
	for stack in grid:
		ids.append(stack.id if stack != null else &"")
	var shape := _trimmed(ids, width)
	if shape.is_empty():
		return {}
	for r in RecipeData.RECIPES:
		if r.ingredients is Dictionary:
			if _shapeless_matches(r.ingredients, ids):
				return r
		else:
			var pattern: Array = []
			for e in r.ingredients:
				pattern.append(e.keys()[0] if e != null else &"")
			var pat := _trimmed(pattern, 3)
			if _shaped_matches(pat, shape) or _shaped_matches(_mirrored(pat), shape):    # axes, stairs... work flipped too
				return r
	return {}


## Shapeless: every item in the grid must be used for exactly one required slot, in any arrangement.
static func _shapeless_matches(need: Dictionary, ids: Array) -> bool:
	var slots: Array = []                       # one entry per required item: {OAK_LOGS: 4} -> four OAK_LOGS
	for key in need:
		for i in int(need[key]):
			slots.append(key)
	var items: Array = ids.filter(func(id): return id != &"")
	if items.size() != slots.size():
		return false
	# One item can satisfy several keys (an oak log is an OAK_LOGS and a LOGS_THAT_BURN), so this has to be a
	# real assignment problem, not "take the first slot that fits".
	var owner: Array = []                       # slot index -> the item index placed in it, or -1
	owner.resize(slots.size())
	owner.fill(-1)
	for i in items.size():
		if not _place(i, items, slots, owner, {}):
			return false
	return true


static func _place(item: int, items: Array, slots: Array, owner: Array, seen: Dictionary) -> bool:
	for s in slots.size():
		if seen.has(s) or not Registry.matches(slots[s], items[item]):
			continue
		seen[s] = true
		if owner[s] == -1 or _place(owner[s], items, slots, owner, seen):
			owner[s] = item
			return true
	return false


## Shaped: same size and same layout, wherever it sits in the grid. Each pattern cell is an id, a tag, or &"" (empty).
static func _shaped_matches(pattern: Dictionary, shape: Dictionary) -> bool:
	if pattern.is_empty() or pattern.w != shape.w or pattern.h != shape.h:
		return false
	for i in pattern.ids.size():
		var key: Variant = pattern.ids[i]
		var id: StringName = shape.ids[i]
		var key_is_empty: bool = typeof(key) == TYPE_STRING_NAME and key == &""
		if key_is_empty != (id == &""):
			return false
		if not key_is_empty and not Registry.matches(key, id):
			return false
	return true


## The same pattern flipped left-to-right.
static func _mirrored(p: Dictionary) -> Dictionary:
	if p.is_empty():
		return p
	var out: Array = []
	for y in p.h:
		for x in range(p.w - 1, -1, -1):
			out.append(p.ids[y * p.w + x])
	return {"w": p.w, "h": p.h, "ids": out}


## Crops a row-by-row array to its filled area, so shapes match wherever they sit in the grid.
@warning_ignore("integer_division")
static func _trimmed(cells: Array, width: int) -> Dictionary:
	var height := cells.size() / width
	var min_x := width
	var max_x := -1
	var min_y := height
	var max_y := -1
	for i in cells.size():
		if typeof(cells[i]) == TYPE_STRING_NAME and cells[i] == &"":
			continue
		min_x = mini(min_x, i % width)
		max_x = maxi(max_x, i % width)
		min_y = mini(min_y, i / width)
		max_y = maxi(max_y, i / width)
	if max_x < 0:
		return {}
	var out: Array = []
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			out.append(cells[y * width + x])
	return {"w": max_x - min_x + 1, "h": max_y - min_y + 1, "ids": out}
