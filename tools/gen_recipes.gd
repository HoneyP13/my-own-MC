# tools/gen_recipes.gd
@tool
extends EditorScript
## Converts the Java Minecraft recipe files (data/minecraft/recipe/*.json) into a GDScript file in the
## same format as the RECIPES / SMELTING tables in registry.gd.
##
## HOW TO RUN: open this file in the Godot script editor, set `mc_data_dir` below, then File > Run (Ctrl+Shift+X).
##
## What it does
##  - crafting_shaped / crafting_shapeless / crafting_transmute  ->  RECIPES   (same format as registry.gd)
##  - smelting                                                   ->  SMELTING  (+ SMELTING_INFO with time and xp)
##  - "#minecraft:planks" style tags -> ItemDef.Tag.PLANKS. The Tag enum is read straight from your ItemDef.
##  - A tag that is NOT in your Tag enum is expanded into the individual items it contains instead (one recipe per
##    item), so the recipe still works. The report tells you which tags to add to the enum if you'd rather keep them.
##  - Item ids are renamed with `id_aliases` (vanilla "redstone" -> your "redstone_dust", etc).
##  - Recipes that use an item your game doesn't have are skipped, and listed in the report so you know what to add.
##  - Shaped patterns are width 3, like yours (a row = 3 entries). Narrower vanilla patterns are padded on the right.
##  - Everything is written to `output_file`, and a report to `report_file`. Re-running overwrites both.

## Folder that contains "recipe" and "tags" (the extracted jar's data/minecraft). Pointing at the "recipe"
## folder itself, or at the "data" folder, also works.
var mc_data_dir := "C:/Users/jeans/Downloads/26.3 - Copy/data/minecraft/recipe"

var items_dir := "res://data/items"                    # your ItemDef .tres files (to know which items exist)
var output_file := "res://scripts/data/recipes.gd"
var report_file := "res://tools/recipes_report.txt"
var output_class_name := "RecipeData"                  # class_name of the generated file

## true: skip any recipe that uses an item missing from items_dir. false: keep everything (your validator will
## warn about unknown items at startup instead).
var only_known_items := false

## What to do with vanilla patterns narrower than 3 (doors, sticks, pressure plates...).
## "pad": keep them shaped, left aligned, padded with null to width 3.
## "shapeless": turn them into shapeless recipes (this is what you did for the stick and crafting table by hand,
## but different recipes can end up with the same ingredients, the report lists those clashes).
var narrow_mode := "pad"

## Vanilla lets you flip a shaped recipe left-to-right. Turn this on to also emit the mirrored version of every
## shaped recipe that isn't symmetric (only needed if your crafting code doesn't mirror by itself).
var add_mirrored := true

## A tag (or list of items) that has to be expanded into items can multiply a recipe. Skip it above this.
var max_variants := 2048

## vanilla id -> the id your game uses
var id_aliases := {
	
}


# ------------------------------------------------------------------------------------------------------------
var _game_tags := {}            # lower case tag name -> true (from ItemDef.Tag)
var _game_items := {}           # item id -> true
var _use_item_filter := false
var _vanilla_tags := {}         # tag name -> Array of raw entries from tags/item/*.json
var _member_cache := {}
var _tag_by_signature := {}     # "a,b,c" (sorted members) -> game tag name
var _signature_built := false

var _recipe_entries: Array[String] = []     # finished lines of RECIPES
var _canon := {}                # canonical recipe string -> "result xN" (duplicate / clash detection)
var _canon_src := {}            # canonical recipe string -> source recipe name
var _smelting := {}             # key text -> {"result", "time", "xp", "src"}
var _skipped := {}              # reason -> Array[String] of recipe names
var _missing_items := {}        # item id -> Array[String] of recipe names that need it
var _unknown_tags := {}         # tag name (not in your enum) -> number of recipes that used it
var _unsupported_types := {}    # recipe type -> count
var _clashes: Array[String] = []
var _ambiguous_tags := {}       # tag chosen for a list of items -> every tag that has exactly those items
var _narrow_count := 0
var _expanded_count := 0
var _mirrored_count := 0
var _duplicate_count := 0
var _converted := 0
var _total_files := 0


func _run() -> void:
	_reset()
	var root := _find_mc_root(mc_data_dir)
	if root.is_empty():
		push_error("gen_recipes: can't find a 'recipe' folder under: %s  (set mc_data_dir at the top of the script)" % mc_data_dir)
		return
	var recipe_dir := root + "/recipe" if DirAccess.dir_exists_absolute(root + "/recipe") else root + "/recipes"
	var tags_dir := ""
	for c in [root + "/tags/item", root + "/tags/items"]:
		if DirAccess.dir_exists_absolute(c):
			tags_dir = c
			break

	_load_game_tags()
	_load_game_items()
	if not tags_dir.is_empty():
		_load_vanilla_tags(tags_dir, "")

	var files: Array[String] = []
	for f in DirAccess.get_files_at(recipe_dir):
		if f.ends_with(".json"):
			files.append(f)
	files.sort()
	_total_files = files.size()

	for f in files:
		_convert_file(recipe_dir + "/" + f, f.get_basename())

	if not _write_output(recipe_dir):
		return
	_write_report(root, tags_dir.is_empty())
	print("gen_recipes: %d recipe files -> %d RECIPES entries, %d SMELTING entries.  %s  (report: %s)" % [
		_total_files, _recipe_entries.size(), _smelting.size(), output_file, report_file])
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()


func _reset() -> void:
	_game_tags.clear(); _game_items.clear(); _vanilla_tags.clear(); _member_cache.clear()
	_tag_by_signature.clear(); _signature_built = false; _ambiguous_tags.clear()
	_recipe_entries.clear(); _canon.clear(); _canon_src.clear(); _smelting.clear()
	_skipped.clear(); _missing_items.clear(); _unknown_tags.clear(); _unsupported_types.clear(); _clashes.clear()
	_narrow_count = 0; _expanded_count = 0; _mirrored_count = 0; _duplicate_count = 0
	_converted = 0; _total_files = 0


# --- loading ----------------------------------------------------------------------------------------------

func _find_mc_root(p: String) -> String:
	p = p.replace("\\", "/").rstrip("/")
	for c in [p, p + "/minecraft", p + "/data/minecraft", p.get_base_dir()]:
		if DirAccess.dir_exists_absolute(c + "/recipe") or DirAccess.dir_exists_absolute(c + "/recipes"):
			return c
	return ""


func _load_game_tags() -> void:
	for k in ItemDef.Tag: #TODO: fix the tag system
		_game_tags[String(k).to_lower()] = true


func _load_game_items() -> void:
	_use_item_filter = false
	if not DirAccess.dir_exists_absolute(items_dir):
		push_warning("gen_recipes: items_dir '%s' not found, so no item filtering." % items_dir)
		return
	for f in DirAccess.get_files_at(items_dir):
		var file := f.trim_suffix(".remap")
		if not file.ends_with(".tres"):
			continue
		var res: Resource = load(items_dir + "/" + file)
		if res == null:
			continue
		# .get() because in the editor a non-@tool script is a placeholder: properties are readable, methods aren't
		var id: Variant = res.get("id")
		if id != null and str(id) != "":
			_game_items[str(id)] = true
	_use_item_filter = only_known_items and not _game_items.is_empty()


func _load_vanilla_tags(dir: String, prefix: String) -> void:
	for sub in DirAccess.get_directories_at(dir):
		_load_vanilla_tags(dir + "/" + sub, prefix + sub + "/")
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".json"):
			continue
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir + "/" + f))
		if d is Dictionary and d.has("values"):
			_vanilla_tags[prefix + f.get_basename()] = d["values"]


## All item ids inside a vanilla tag, following nested "#minecraft:other_tag" entries.
func _tag_items(tag_name: String, seen: Dictionary = {}) -> Dictionary:
	if _member_cache.has(tag_name):
		return _member_cache[tag_name]
	var out := {}
	if seen.has(tag_name) or not _vanilla_tags.has(tag_name):
		return out
	seen[tag_name] = true
	for entry in _vanilla_tags[tag_name]:
		var s := str(entry.get("id", "")) if entry is Dictionary else str(entry)
		if s.begins_with("#"):
			out.merge(_tag_items(_strip_ns(s.substr(1)), seen))
		elif not s.is_empty():
			out[_alias(_strip_ns(s))] = true
	_member_cache[tag_name] = out
	return out


# --- ids, keys, ingredients -------------------------------------------------------------------------------

func _strip_ns(s: String) -> String:
	return s.trim_prefix("minecraft:")


func _alias(id: String) -> String:
	return String(id_aliases.get(id, id))


func _item_ok(id: String) -> bool:
	return not _use_item_filter or _game_items.has(id)


func _item_key(id: String) -> String:
	return '&"%s"' % id


func _tag_key(tag_name: String) -> String:
	return "ItemDef.Tag.%s" % tag_name.to_upper()


## An ingredient in any of the formats Mojang has used -> [{"tag": bool, "name": String}, ...]
func _refs(ing: Variant) -> Array:
	var out := []
	if ing is String:
		var s: String = ing
		if s.begins_with("#"):
			out.append({"tag": true, "name": _strip_ns(s.substr(1))})
		else:
			out.append({"tag": false, "name": _alias(_strip_ns(s))})
	elif ing is Array:
		for e in ing:
			out.append_array(_refs(e))
	elif ing is Dictionary:
		if ing.has("item"):
			out.append({"tag": false, "name": _alias(_strip_ns(str(ing["item"])))})
		elif ing.has("tag"):
			out.append({"tag": true, "name": _strip_ns(str(ing["tag"]))})
	return out


## "a,b,c": the sorted item ids of a set, counting only items your game has (when the item filter is on), so a
## tag that also contains an item you don't have still matches.
func _signature(ids: Dictionary, extra: String = "") -> String:
	var list: Array = []
	for id in ids:
		if _item_ok(id):
			list.append(id)
	if not extra.is_empty() and _item_ok(extra) and not ids.has(extra):
		list.append(extra)
	list.sort()
	return ",".join(list)


## A list of items that is exactly one of your tags -> that tag's name ("" if none). Also accepts "the tag minus
## the recipe's own result", which is how dyeing wool is written (every wool except the one being made).
## When several tags hold the same items, the one with the shortest name wins (SAND over SMELTS_TO_GLASS).
func _tag_for_set(ids: Dictionary, result_id: String) -> String:
	if not _signature_built:
		_signature_built = true
		for t in _game_tags:
			if _vanilla_tags.has(t):
				var sig := _signature(_tag_items(t))
				if sig.is_empty():
					continue
				if not _tag_by_signature.has(sig):
					_tag_by_signature[sig] = []
				_tag_by_signature[sig].append(t)
	var found: Array = _tag_by_signature.get(_signature(ids), [])
	if found.is_empty() and not result_id.is_empty():
		found = _tag_by_signature.get(_signature(ids, result_id), [])
	if found.is_empty():
		return ""
	var best := ""
	for t in found:
		if best.is_empty() or t.length() < best.length() or (t.length() == best.length() and t < best):
			best = t
	if found.size() > 1:
		_ambiguous_tags[best] = found
	return best


## One ingredient slot -> {"keys": [key text, ...], "missing": [ids...]}.
## One key = that tag/item. Several keys = the slot has to be expanded into one recipe per key.
func _slot(ing: Variant, result_id: String = "") -> Dictionary:
	var refs := _refs(ing)
	var keys: Array[String] = []
	var missing: Array[String] = []
	if refs.is_empty():
		missing.append("(ingredient format not supported)")
		return {"keys": keys, "missing": missing}

	if refs.size() == 1 and refs[0]["tag"] and _game_tags.has(refs[0]["name"]):
		keys.append(_tag_key(refs[0]["name"]))
		return {"keys": keys, "missing": missing}

	var ids := {}
	for r in refs:
		if r["tag"]:
			if not _game_tags.has(r["name"]):
				_unknown_tags[r["name"]] = _unknown_tags.get(r["name"], 0) + 1
			var members := _tag_items(r["name"])
			if members.is_empty():
				missing.append("#" + r["name"] + " (no tag data found)")
			ids.merge(members)
		else:
			ids[r["name"]] = true

	if refs.size() > 1:     # a list of items that is exactly one of your tags -> use the tag
		var t := _tag_for_set(ids, result_id)
		if not t.is_empty():
			keys.append(_tag_key(t))
			return {"keys": keys, "missing": []}

	var absent: Array[String] = []
	for id in ids:
		if _item_ok(id):
			keys.append(_item_key(id))
		else:
			absent.append(id)
	if keys.is_empty():
		missing.append_array(absent)
	else:
		missing.clear()
	return {"keys": keys, "missing": missing}


func _result(r: Variant) -> Dictionary:
	if r is String:
		return {"id": _alias(_strip_ns(r)), "count": 1}
	if r is Dictionary:
		var id := str(r.get("id", r.get("item", "")))
		return {"id": _alias(_strip_ns(id)), "count": int(r.get("count", 1))}
	return {"id": "", "count": 1}


func _product(lists: Array) -> Array:
	var combos: Array = [[]]
	for l in lists:
		var nxt: Array = []
		for c in combos:
			for k in l:
				var n: Array = c.duplicate()
				n.append(k)
				nxt.append(n)
		combos = nxt
	return combos


func _skip(recipe_name: String, reason: String) -> void:
	if not _skipped.has(reason):
		_skipped[reason] = []
	_skipped[reason].append(recipe_name)


func _note_missing(recipe_name: String, ids: Array[String]) -> void:
	for id in ids:
		if not _missing_items.has(id):
			_missing_items[id] = []
		_missing_items[id].append(recipe_name)


# --- converting -------------------------------------------------------------------------------------------

func _convert_file(path: String, recipe_name: String) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		_skip(recipe_name, "file isn't valid JSON")
		return
	var d: Dictionary = parsed
	var rtype := _strip_ns(str(d.get("type", "")))
	var before := _recipe_entries.size() + _smelting.size()
	match rtype:
		"crafting_shaped":
			_convert_shaped(recipe_name, d)
		"crafting_shapeless":
			_convert_shapeless(recipe_name, d, d.get("ingredients", []))
		"crafting_transmute":
			_convert_shapeless(recipe_name, d, [d.get("input"), d.get("material")])
		"smelting":
			_convert_smelting(recipe_name, d)
		_:
			_unsupported_types[rtype] = _unsupported_types.get(rtype, 0) + 1
			return
	if _recipe_entries.size() + _smelting.size() > before:
		_converted += 1


func _convert_shaped(recipe_name: String, d: Dictionary) -> void:
	var res := _result(d.get("result"))
	if res["id"] == "":
		_skip(recipe_name, "result format not supported")
		return
	if not _item_ok(res["id"]):
		_skip(recipe_name, "result item is not in your game")
		_note_missing(recipe_name, [res["id"]] as Array[String])
		return

	# trim empty rows / columns from the pattern
	var rows: Array[String] = []
	var w := 0
	for r in d.get("pattern", []):
		rows.append(str(r))
		w = maxi(w, str(r).length())
	for i in rows.size():
		rows[i] = rows[i].rpad(w)
	while not rows.is_empty() and rows[0].strip_edges().is_empty():
		rows.remove_at(0)
	while not rows.is_empty() and rows[-1].strip_edges().is_empty():
		rows.pop_back()
	if rows.is_empty():
		_skip(recipe_name, "empty pattern")
		return
	var left := w
	var right := 0
	for r in rows:
		for i in r.length():
			if r[i] != " ":
				left = mini(left, i)
				right = maxi(right, i)
	for i in rows.size():
		rows[i] = rows[i].substr(left, right - left + 1)
	w = right - left + 1
	if w > 3 or rows.size() > 3:
		_skip(recipe_name, "pattern bigger than 3x3")
		return

	# one slot per distinct character
	var chars: Array[String] = []
	for r in rows:
		for i in r.length():
			if r[i] != " " and not chars.has(r[i]):
				chars.append(r[i])
	var slot_keys: Array = []
	var total := 1
	var missing: Array[String] = []
	var key_map: Dictionary = d.get("key", {})
	for ch in chars:
		if not key_map.has(ch):
			_skip(recipe_name, "pattern uses a character that isn't in 'key'")
			return
		var s := _slot(key_map[ch], res["id"])
		missing.append_array(s["missing"])
		slot_keys.append(s["keys"])
		total *= maxi(1, s["keys"].size())
	if not missing.is_empty() or total == 0:
		_skip(recipe_name, "uses an item that is not in your game")
		_note_missing(recipe_name, missing)
		return
	if total > max_variants:
		_skip(recipe_name, "needs more than %d expanded variants" % max_variants)
		return
	if total > 1:
		_expanded_count += 1

	for combo in _product(slot_keys):
		var grid: Array = []          # rows of key text ("" = empty)
		for r in rows:
			var line: Array[String] = []
			for i in r.length():
				line.append("" if r[i] == " " else String(combo[chars.find(r[i])]))
			grid.append(line)
		_add_grid(recipe_name, res, grid, w)
		if add_mirrored:
			var flipped: Array = []
			for line in grid:
				var f: Array = line.duplicate()
				f.reverse()
				flipped.append(f)
			if flipped != grid:
				_mirrored_count += 1
				_add_grid(recipe_name, res, flipped, w)


func _add_grid(recipe_name: String, res: Dictionary, grid: Array, w: int) -> void:
	if w < 3 and narrow_mode == "shapeless":
		_narrow_count += 1
		var counts := {}
		for line in grid:
			for k in line:
				if k != "":
					counts[k] = counts.get(k, 0) + 1
		_add_shapeless(recipe_name, res, counts)
		return
	if w < 3:
		_narrow_count += 1
	var cells: Array[String] = []
	for line in grid:
		for i in 3:
			var k: String = line[i] if i < line.size() else ""
			cells.append("null" if k == "" else "{%s: 1}" % k)
	var canon := "G|" + ",".join(cells)
	var text := '{"result": &"%s", "count": %d, "ingredients": [%s]}' % [res["id"], res["count"], ", ".join(cells)]
	_register(recipe_name, canon, "%s x%d" % [res["id"], res["count"]], text)


func _convert_shapeless(recipe_name: String, d: Dictionary, ings: Array) -> void:
	var res := _result(d.get("result"))
	if res["id"] == "":
		_skip(recipe_name, "result format not supported")
		return
	if not _item_ok(res["id"]):
		_skip(recipe_name, "result item is not in your game")
		_note_missing(recipe_name, [res["id"]] as Array[String])
		return
	var slot_keys: Array = []
	var missing: Array[String] = []
	var total := 1
	for ing in ings:
		var s := _slot(ing, res["id"])
		missing.append_array(s["missing"])
		slot_keys.append(s["keys"])
		total *= maxi(1, s["keys"].size())
	if not missing.is_empty() or slot_keys.is_empty():
		_skip(recipe_name, "uses an item that is not in your game")
		_note_missing(recipe_name, missing)
		return
	if total > max_variants:
		_skip(recipe_name, "needs more than %d expanded variants" % max_variants)
		return
	if total > 1:
		_expanded_count += 1
	for combo in _product(slot_keys):
		var counts := {}
		for k in combo:
			counts[k] = counts.get(k, 0) + 1
		_add_shapeless(recipe_name, res, counts)


func _add_shapeless(recipe_name: String, res: Dictionary, counts: Dictionary) -> void:
	var parts: Array[String] = []
	var sorted_parts: Array[String] = []
	for k in counts:
		parts.append("%s: %d" % [k, counts[k]])
		sorted_parts.append("%s:%d" % [k, counts[k]])
	sorted_parts.sort()
	var canon := "S|" + ",".join(sorted_parts)
	var text := '{"result": &"%s", "count": %d, "ingredients": {%s}}' % [res["id"], res["count"], ", ".join(parts)]
	_register(recipe_name, canon, "%s x%d" % [res["id"], res["count"]], text)


func _register(recipe_name: String, canon: String, what: String, text: String) -> void:
	if _canon.has(canon):
		if _canon[canon] == what:
			_duplicate_count += 1
			return
		_clashes.append("%s (%s) and %s (%s) have identical ingredients" % [
			_canon_src[canon], _canon[canon], recipe_name, what])
	else:
		_canon[canon] = what
		_canon_src[canon] = recipe_name
	_recipe_entries.append("\t%s,  # %s" % [text, recipe_name])


func _convert_smelting(recipe_name: String, d: Dictionary) -> void:
	var res := _result(d.get("result"))
	if res["id"] == "":
		_skip(recipe_name, "result format not supported")
		return
	if not _item_ok(res["id"]):
		_skip(recipe_name, "result item is not in your game")
		_note_missing(recipe_name, [res["id"]] as Array[String])
		return
	var s := _slot(d.get("ingredient"))
	if s["keys"].is_empty():
		_skip(recipe_name, "uses an item that is not in your game")
		_note_missing(recipe_name, s["missing"])
		return
	if s["keys"].size() > 1:
		_expanded_count += 1
	for k in s["keys"]:
		if _smelting.has(k):
			if _smelting[k]["result"] != res["id"]:
				_clashes.append("smelting: %s -> %s (%s) vs %s (%s), kept the first" % [
					k, _smelting[k]["result"], _smelting[k]["src"], res["id"], recipe_name])
			continue
		_smelting[k] = {
			"result": res["id"],
			"time": float(d.get("cookingtime", 200)) / 20.0,    # ticks -> seconds, like FUEL
			"xp": float(d.get("experience", 0.0)),
			"src": recipe_name,
		}


# --- output -----------------------------------------------------------------------------------------------

func _write_output(recipe_dir: String) -> bool:
	var lines: Array[String] = []
	lines.append("# " + output_file.trim_prefix("res://"))
	lines.append("# AUTO-GENERATED by tools/gen_recipes.gd from the Minecraft Java recipe files. Don't edit by hand:")
	lines.append("# change the generator (or the data) and run it again. Format is the same as registry.gd:")
	lines.append("#   shapeless: \"ingredients\" is a Dictionary {item id or ItemDef.Tag: count}")
	lines.append("#   shaped:    \"ingredients\" is an Array, 3 entries per row (null = empty slot)")
	lines.append("class_name " + output_class_name)
	lines.append("extends RefCounted")
	lines.append("")
	lines.append("const RECIPES := [")
	lines.append_array(_recipe_entries)
	lines.append("]")
	lines.append("")
	lines.append("## ingredient (item id or ItemDef.Tag) -> result item id")
	lines.append("const SMELTING := {")
	for k in _smelting:
		lines.append('\t%s: &"%s",  # %s' % [k, _smelting[k]["result"], _smelting[k]["src"]])
	lines.append("}")
	lines.append("")
	lines.append("## same keys as SMELTING: cooking time in seconds (like FUEL) and the xp you get")
	lines.append("const SMELTING_INFO := {")
	for k in _smelting:
		lines.append('\t%s: {"time": %.1f, "xp": %s},' % [k, _smelting[k]["time"], str(snappedf(_smelting[k]["xp"], 0.001))])
	lines.append("}")
	lines.append("")

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output_file.get_base_dir()))
	var f := FileAccess.open(output_file, FileAccess.WRITE)
	if f == null:
		push_error("gen_recipes: can't write %s (error %d)" % [output_file, FileAccess.get_open_error()])
		return false
	f.store_string("\n".join(lines))
	f.close()
	return true


func _write_report(root: String, no_tag_data: bool) -> void:
	var out: Array[String] = []
	out.append("Recipe generator report")
	out.append("source: " + root)
	out.append("")
	out.append("%d recipe files read, %d of them produced something." % [_total_files, _converted])
	out.append("RECIPES: %d entries   SMELTING: %d entries" % [_recipe_entries.size(), _smelting.size()])
	if _use_item_filter:
		out.append("Item filter ON: %d items found in %s." % [_game_items.size(), items_dir])
	else:
		out.append("Item filter OFF (no items found in %s, or only_known_items is false)." % items_dir)
	out.append("%d recipes were expanded into several entries (tag not in your enum / list of items)," % _expanded_count)
	out.append("%d narrow patterns (%s), %d mirrored copies added, %d exact duplicates dropped." % [
		_narrow_count, narrow_mode, _mirrored_count, _duplicate_count])
	if no_tag_data:
		out.append("WARNING: no tags/item folder found next to the recipes, so tags that aren't in your enum couldn't be expanded.")

	out.append("")
	out.append("== Items your game doesn't have (recipes that need them were skipped) ==")
	var ids := _missing_items.keys()
	ids.sort_custom(func(a, b): return _missing_items[a].size() > _missing_items[b].size())
	if ids.is_empty():
		out.append("none")
	for id in ids:
		var names: Array = _missing_items[id]
		out.append("%s  (%d recipes, e.g. %s)" % [id, names.size(), ", ".join(names.slice(0, 3))])

	out.append("")
	out.append("== Tags used by recipes that are NOT in your ItemDef.Tag enum ==")
	out.append("(they were expanded into the items below. To keep them as tags instead, add them at the END of enum Tag,")
	out.append(" never in the middle: your saved .tres files store tags as numbers, so inserting shifts every tag after it.)")
	if _unknown_tags.is_empty():
		out.append("none")
	var tag_names := _unknown_tags.keys()
	tag_names.sort()
	for t in tag_names:
		var present: Array[String] = []
		for id in _tag_items(t):
			if _item_ok(id):
				present.append(id)
		present.sort()
		out.append("%s  (used by %d recipes)  items in your game: %s" % [
			t.to_upper(), _unknown_tags[t], ", ".join(present) if not present.is_empty() else "none"])

	out.append("")
	out.append("== Lists of items that were replaced by a tag, where other tags hold exactly the same items ==")
	out.append("(the one with the shortest name was used. If you meant one of the others, search-and-replace it in the")
	out.append(" generated file, or change the tags your items carry)")
	if _ambiguous_tags.is_empty():
		out.append("none")
	for t in _ambiguous_tags:
		out.append("%s  (same items as: %s)" % [t.to_upper(), ", ".join(_ambiguous_tags[t]).to_upper()])

	out.append("")
	out.append("== Skipped recipes ==")
	for reason in _skipped:
		out.append("%s: %d" % [reason, _skipped[reason].size()])
	if _skipped.is_empty():
		out.append("none")

	out.append("")
	out.append("== Recipe types that aren't converted ==")
	var types := _unsupported_types.keys()
	types.sort()
	for t in types:
		out.append("%s: %d" % [t, _unsupported_types[t]])

	out.append("")
	out.append("== Clashes (same ingredients, different result: only one of them can ever be crafted) ==")
	if _clashes.is_empty():
		out.append("none")
	out.append_array(_clashes)

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_file.get_base_dir()))
	var f := FileAccess.open(report_file, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(out) + "\n")
		f.close()
