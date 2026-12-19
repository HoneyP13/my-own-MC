# scripts/tags.gd
class_name Tags
extends RefCounted
## Block tags, the way vanilla does them. A tag is a list of entries; an entry is a block id ("oak_log")
## or another tag ("#oak_logs"). So your `dependancies` table is exactly "tag -> the tags it INCLUDES":
##     "#all_signs": ["#signs", "#all_hanging_signs"]   means everything in #signs is also in #all_signs.
##
## Tag names keep the leading "#" like in your BlockDef enum. "minecraft:" prefixes are dropped.
##
## Filling it (once, at startup, after the Registry has its BlockDefs):
##     for b: BlockDef in Registry.blocks.values():
##         for t in b.tags: Tags.add_entry(StringName(t), b.id)          # direct membership from the inspector
##     Tags.load_java_folder("res://data/minecraft/tags/block")           # vanilla tag JSON: includes + memberships
##
## Using it:
##     Tags.has(&"oak_door", &"#doors")        # true, via #wooden_doors -> #doors
##     Tags.blocks_in(&"#mineable/axe")        # Dictionary used as a set: {&"oak_log": true, ...}

static var _direct: Dictionary = {}     # tag -> Array[StringName] of entries as written
static var _cache: Dictionary = {}      # tag -> set of block ids, flattened (cleared when anything is added)


static func clear() -> void:
	_direct.clear()
	_cache.clear()


static func add_entry(tag: StringName, entry: StringName) -> void:
	var list: Array = _direct.get(tag, [])
	if not list.has(entry):
		list.append(entry)
	_direct[tag] = list
	_cache.clear()


static func has(block_id: StringName, tag: StringName) -> bool:
	return blocks_in(tag).has(block_id)


## Every block in `tag`, including blocks reached through included tags. Loops (a includes b includes a) are ignored.
static func blocks_in(tag: StringName) -> Dictionary:
	if _cache.has(tag):
		return _cache[tag]
	var out := {}
	_collect(tag, out, {})
	_cache[tag] = out
	return out


static func tags_of(block_id: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for tag: StringName in _direct:
		if blocks_in(tag).has(block_id):
			out.append(tag)
	return out


static func _collect(tag: StringName, out: Dictionary, seen: Dictionary) -> void:
	if seen.has(tag):
		return
	seen[tag] = true
	for entry: StringName in _direct.get(tag, []):
		if String(entry).begins_with("#"):
			_collect(entry, out, seen)
		else:
			out[entry] = true


static func _norm(s: String) -> StringName:
	if s.begins_with("#"):
		return StringName("#" + s.substr(1).trim_prefix("minecraft:"))
	return StringName(s.trim_prefix("minecraft:"))


## Reads a folder of vanilla tag files (data/minecraft/tags/block). The file path is the tag name:
## mineable/axe.json -> "#mineable/axe". Entries can be "id" strings or {"id": ..., "required": ...}.
static func load_java_folder(root: String, sub := "") -> void:
	var path := root if sub == "" else root.path_join(sub)
	var dir := DirAccess.open(path)
	if dir == null:
		push_warning("Tags: can't open %s" % path)
		return
	for d in dir.get_directories():
		load_java_folder(root, d if sub == "" else sub.path_join(d))
	for f in dir.get_files():
		if not f.ends_with(".json"):
			continue
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path.path_join(f)))
		if not parsed is Dictionary:
			push_warning("Tags: %s isn't a tag file" % f)
			continue
		var name := f.get_basename()
		var tag := StringName("#" + (name if sub == "" else sub.path_join(name)))
		for v in parsed.get("values", []):
			var entry: String = v if v is String else str(v.get("id", ""))
			if entry != "":
				add_entry(tag, _norm(entry))
