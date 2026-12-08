class_name ComponentData
extends Resource
## The base of every item component and of the little records inside them (ToolRule, BannerLayer, EffectInstance...).
##
## It does one job: turn the whole thing into a plain Dictionary and back, by reflection. That is what lets a single
## item STACK carry its own copy of a component (a damaged sword, a banner with patterns) inside the save file
## without any per-component save code. Adding a field to a component is just adding an @export line.
##
## Rules for what a field may hold: numbers, strings, StringNames, bools, Colors, Vectors, Arrays and Dictionaries of
## those, other ComponentData (nested records), and references to saved .tres files such as MobEffectDef (stored by path).

static var _path_by_class := {}


static func _paths() -> Dictionary:
	if _path_by_class.is_empty():
		for c in ProjectSettings.get_global_class_list():
			_path_by_class[c["class"]] = c["path"]
	return _path_by_class


func type_name() -> String:
	return get_script().get_global_name()


func to_dict() -> Dictionary:
	var out := {"type": type_name()}
	for p in get_property_list():
		# Only variables declared in the script that are stored (@export), never Resource's own properties.
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE == 0 or p["usage"] & PROPERTY_USAGE_STORAGE == 0:
			continue
		out[p["name"]] = _encode(get(p["name"]))
	return out


## Returns null (and warns) if the dictionary names a class that doesn't exist any more.
static func from_dict(d: Dictionary) -> ComponentData:
	var type: String = d.get("type", "")
	var path: Variant = _paths().get(type)
	if path == null:
		push_warning("ComponentData: unknown type '%s' in saved data; skipped" % type)
		return null
	var obj: ComponentData = load(path).new()
	var known := {}
	for p in obj.get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE != 0 and p["usage"] & PROPERTY_USAGE_STORAGE != 0:
			known[p["name"]] = true
	for key in d:
		if key == "type" or not known.has(key):
			continue
		var current: Variant = obj.get(key)
		var value: Variant = _decode(d[key])
		if current is Array:
			(current as Array).assign(value)     # keeps the typed array's type
		else:
			obj.set(key, value)
	return obj


static func _encode(v: Variant) -> Variant:
	if v is ComponentData:
		return (v as ComponentData).to_dict()
	if v is Resource:
		var path := (v as Resource).resource_path
		if path == "":
			push_warning("ComponentData: a Resource with no file path can't be saved inside a stack; dropped")
			return null
		return {"ref": path}
	if v is Array:
		var out := []
		for e in v:
			out.append(_encode(e))
		return out
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _encode(v[k])
		return out
	return v


static func _decode(v: Variant) -> Variant:
	if v is Dictionary:
		var d: Dictionary = v
		if d.has("type") and _paths().has(d["type"]):
			return from_dict(d)
		if d.size() == 1 and d.has("ref"):
			return load(d["ref"])
		var out := {}
		for k in d:
			out[k] = _decode(d[k])
		return out
	if v is Array:
		var out := []
		for e in v:
			out.append(_decode(e))
		return out
	return v
