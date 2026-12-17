@tool
class_name JavaBlockImporter
extends RefCounted
## Reads Java Edition block models (assets/minecraft/models/block/*.json + blockstates/*.json + textures)
## and puts them into a MeshLibrary, in the exact shape BlockModels.from_library() / ChunkMesher expect:
##   * one library item per block, named after the block id ("oak_stairs"), plus "<id>_lit" when the
##     blockstate has a lit=true variant
##   * mesh in block-local space, origin at the cell CENTRE (-0.5..0.5), real UVs
##   * one surface per material (the mesher groups by material), BoxShape3D collision boxes
##
## Textures: every static texture is stitched into ONE atlas, so the whole world can use a handful of
## materials. Animated textures (.mcmeta) stay as strips and get block_animated.gdshader. Anything with a
## tintindex (grass top, leaves, short grass) gets block_tinted.gdshader with the right colormap.
##
## Variants: besides the default model, every DISTINCT model a blockstate points to becomes its own item
## (rotated copies of the same model are skipped, the cell's orientation does rotation). Item names:
##   doors   <id>_bottom, <id>_top (left hinge, closed), plus the others under their model name (oak_door_bottom_right...)
##   slabs   <id>_top, <id>_double
##   stairs  <id>_inner, <id>_outer
##   beds    <id>_head, <id>_foot (simple stand-in: wool block on a plank base, the real bed is an entity model)
##   others  the model's own name (oak_trapdoor_open, wheat_stage3, ...)
## Multipart blocks (fences, walls, panes, redstone) only get their default parts: the game builds arms at runtime.
##
## What it does NOT do: builtin entity models (chests, signs, banners, skulls, shulker boxes) have no
## geometry in the pack, so they stay magenta cubes (beds get the stand-in above).
##
## Usage:  see tools/import_java_blocks.gd

# Direction order matches BlockModels.DIRS: +X -X +Y -Y +Z -Z  (east west up down south north)
const FACE_NAMES: Array[String] = ["east", "west", "up", "down", "south", "north"]
const NORMALS: Array[Vector3] = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]

## Overlay faces (grass_block_side_overlay) sit on top of the base face. Lifting them a hair stops
## z-fighting. Must stay under BlockModels' 0.001 "on the cell boundary" tolerance.
const OVERLAY_LIFT := 0.0009

## The texture name given to anything that can't be found.
const MISSING := "__missing__"

## Multipart blocks where EVERY part has a "when" (mushroom blocks draw one part per face). For these the
## default model is all of their parts. Any other all-conditional multipart (vines, redstone) uses its first part.
const MULTIPART_ALL_IDS: Array[String] = ["brown_mushroom_block", "red_mushroom_block", "mushroom_stem"]

## Substrings of a blockstate key that mark the "plain" default state (see _pick_variant).
const PREFERRED_STATE: Array[String] = ["shape=straight", "half=bottom", "half=lower", "type=bottom",
		"open=false", "hinge=left"]

## Models whose parent chain contains one of these get NO collision boxes (plants, rails...).
const NO_COLLISION_PARENTS: Array[String] = ["block/cross", "block/tinted_cross", "block/crop", "block/flower_pot_cross",
		"block/tinted_flower_pot_cross", "block/rail_flat", "block/rail_curved", "block/template_rail_flat", "block/template_rail_curved"]

## Blocks that are tinted in Minecraft. {"map": colormap name} or {"fixed": Color}.
const TINT_RULES := {
	&"grass_block": {"map": "grass"}, &"short_grass": {"map": "grass"}, &"grass": {"map": "grass"},
	&"tall_grass": {"map": "grass"}, &"fern": {"map": "grass"}, &"large_fern": {"map": "grass"},
	&"sugar_cane": {"map": "grass"}, &"bush": {"map": "grass"},
	&"oak_leaves": {"map": "foliage"}, &"jungle_leaves": {"map": "foliage"}, &"acacia_leaves": {"map": "foliage"},
	&"dark_oak_leaves": {"map": "foliage"}, &"mangrove_leaves": {"map": "foliage"}, &"vine": {"map": "foliage"},
	&"leaf_litter": {"map": "dry_foliage"},
	&"spruce_leaves": {"fixed": Color(0.380, 0.600, 0.380)}, &"birch_leaves": {"fixed": Color(0.502, 0.655, 0.333)},
	&"lily_pad": {"fixed": Color(0.125, 0.502, 0.188)},
	&"melon_stem": {"fixed": Color(0.0, 1.0, 0.0, 1.0)},
	&"pumpkin_stem": {"fixed": Color(0.0, 1.0, 0.0, 1.0)},
	&"melon_stem_stage1": {"fixed": Color(0.125, 0.969, 0.016, 1.0)},
	&"pumpkin_stem_stage1": {"fixed": Color(0.125, 0.969, 0.016, 1.0)},
	&"melon_stem_stage2": {"fixed": Color(0.251, 0.937, 0.031, 1.0)},
	&"pumpkin_stem_stage2": {"fixed": Color(0.251, 0.937, 0.031, 1.0)},
	&"melon_stem_stage3": {"fixed": Color(0.376, 0.906, 0.047, 1.0)},
	&"pumpkin_stem_stage3": {"fixed": Color(0.376, 0.906, 0.047, 1.0)},
	&"melon_stem_stage4": {"fixed": Color(0.502, 0.875, 0.063, 1.0)},
	&"pumpkin_stem_stage4": {"fixed": Color(0.502, 0.875, 0.063, 1.0)},
	&"melon_stem_stage5": {"fixed": Color(0.627, 0.843, 0.078, 1.0)},
	&"pumpkin_stem_stage5": {"fixed": Color(0.627, 0.843, 0.078, 1.0)},
	&"melon_stem_stage6": {"fixed": Color(0.753, 0.812, 0.094, 1.0)},
	&"pumpkin_stem_stage6": {"fixed": Color(0.753, 0.812, 0.094, 1.0)},
	&"melon_stem_stage7": {"fixed": Color(0.878, 0.78, 0.11, 1.0)},
	&"pumpkin_stem_stage7": {"fixed": Color(0.878, 0.78, 0.11, 1.0)},
	&"attached_melon_stem": {"fixed": Color(0.878, 0.78, 0.11, 1.0)},
	&"attached_pumpkin_stem": {"fixed": Color(0.878, 0.78, 0.11, 1.0)},
}

# ---- settings: set these before calling import_into() ----
var pack_dir := ""                      # the folder that CONTAINS "assets/" (an unzipped resource pack / client jar)
var shader_dir := "res://assets/shaders/"
var only: Array[String] = []            # block ids to import; empty = every blockstate in the pack
var overwrite := true                  # false = leave library items that already exist untouched
var rename := {}                        # block id -> library item name, if your mesh_name differs from the id
var atlas_width := 2048
var atlas_png_path := ""                # optional: also save the atlas here, to look at it

# ---- atlas seam tuning: the knobs for see-through outlines around blocks and items ----
## Pixels of gutter around EVERY texture in the atlas, filled by repeating that texture's own edge pixels.
## Whatever the GPU samples just past a face's edge is then the face's own colour, never a neighbouring tile.
## 0 = old behaviour (tiles touch). Raise to 4 or 8 if outlines survive at a distance or with MSAA on.
var atlas_padding := 8
## Pulls every UV that sits on a texture's own border this many texels inward. 0 = off, 0.01 to 0.1 is plenty.
var uv_inset_px := 0.1
## Fully transparent texels take the colour of the nearest visible ones instead of black (alpha stays 0).
## Stops dark fringes when anything filters or mip-maps the atlas.
var bleed_transparent_rgb := true
## Generate mipmaps for the atlas (distant blocks stop shimmering). Needs atlas_padding >= 8, otherwise
## neighbouring tiles blend into each other at distance. Also switch texture_filter to ..._WITH_MIPMAPS.
var atlas_mipmaps := true
var texture_filter: BaseMaterial3D.TextureFilter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
var alpha_scissor := 0.05
var placeholder_for_unmodelled := true  # blocks with no usable model (beds, chests...) get a magenta cube instead of being left out
var aliases := {}                       # item name -> Array of extra names the same mesh should also be filed under
var clear_first := true                # true = empty the library before importing

var log_lines: Array[String] = []
var report: Array[String] = []          # one line per block: what happened to it
var missing_textures := {}              # texture path -> true (drawn as the magenta placeholder)

var _force_translucent := {}            # texture path -> true (model said "force_translucent")
var _id_set := {}                       # every blockstate id being imported (extra items must not steal these names)
var _model_cache := {}
var _tex := {}                          # "block/stone" -> {image, cls, animated, fps, interpolate}
var _materials := {}                    # material key -> Material
var _colormaps := {}                    # "grass" -> ImageTexture
var atlas: ImageTexture
var _atlas_rects := {}                  # texture path -> Rect2i
var _atlas_size := Vector2.ONE


class Face:
	var pos: Array[Vector3] = []        # 4 corners, 0..16 space, vanilla vertex order
	var uv: Array[Vector2] = []         # 4 corners, 0..16 (Java UV space)
	var normal := Vector3.UP
	var tex := ""                       # "block/stone"
	var tint := -1


class SurfaceAcc:
	var material: Material
	var pos := PackedVector3Array()
	var nrm := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()


class BlockData:
	var name := ""
	var faces: Array[Face] = []
	var boxes: Array[AABB] = []          # block-local, centred
	var tint_rule := {}


## Runs the import. Returns {"imported": [...], "skipped": {id: reason}, "textures": n}.
func import_into(lib: MeshLibrary) -> Dictionary:
	if clear_first:
		lib.clear()
	var imported: Array[String] = []
	var skipped := {}
	var blocks: Array[BlockData] = []
	var ids := _block_ids()
	_id_set.clear()
	for bid in ids:
		_id_set[bid] = true
	for id in ids:
		var variants := _default_variants(id)
		if variants.is_empty():
			skipped[id] = "no usable blockstate (file missing, or no model inside it)"
			report.append("SKIPPED      %s: %s" % [id, skipped[id]])
			continue
		for v: Dictionary in variants:       # {"name": item name, "models": [model names]}
			var item_name: String = v["name"]
			if not overwrite and lib.find_item_by_name(item_name) != -1:
				skipped[item_name] = "already in the library (overwrite = false)"
				report.append("SKIPPED      %s: %s" % [item_name, skipped[item_name]])
				continue
			var bd := _build_block(id, item_name, v["models"])
			if bd == null or bd.faces.is_empty():
				if placeholder_for_unmodelled:
					bd = _placeholder(item_name)
					report.append("PLACEHOLDER  %s: no geometry in its model (%s), magenta cube" % [item_name, ", ".join(v["models"])])
				else:
					skipped[item_name] = "no geometry (builtin/entity model or missing parent)"
					report.append("SKIPPED      %s: %s" % [item_name, skipped[item_name]])
					continue
			else:
				report.append("OK           %s  <- %s" % [item_name, ", ".join(v["models"])])
			blocks.append(bd)

	_build_atlas(blocks)
	for bd in blocks:
		var mesh := _build_mesh(bd)
		if mesh == null:
			skipped[bd.name] = "no drawable faces"
			report.append("SKIPPED      %s: no drawable faces" % bd.name)
			continue
		var shapes: Array = []
		for box: AABB in bd.boxes:
			var shape := BoxShape3D.new()
			shape.size = box.size
			shapes.append(shape)
			shapes.append(Transform3D(Basis.IDENTITY, box.get_center()))
		var names: Array[String] = [bd.name]
		for extra: String in aliases.get(bd.name, []):
			names.append(extra)
		for n in names:
			var id := lib.find_item_by_name(n)
			if id == -1:
				id = lib.get_last_unused_item_id()
				lib.create_item(id)
			lib.set_item_name(id, n)
			lib.set_item_mesh(id, mesh)
			lib.set_item_mesh_transform(id, Transform3D.IDENTITY)
			lib.set_item_shapes(id, shapes)
			imported.append(n)
	if atlas_png_path != "" and atlas != null:
		atlas.get_image().save_png(atlas_png_path)
	for t: String in missing_textures:
		report.append("MISSING TEXTURE %s (drawn magenta)" % t)
	return {"imported": imported, "skipped": skipped, "textures": _atlas_rects.size(), "report": report,
			"blockstates": ids.size(), "missing_textures": missing_textures.keys()}


## A full cube in the "missing texture" pattern, so a block with nothing importable still exists by name.
func _placeholder(item_name: String) -> BlockData:
	var bd := BlockData.new()
	bd.name = item_name
	var faces := {}
	for n in FACE_NAMES:
		faces[n] = {"texture": "#all"}
	_add_element(bd, {"from": [0, 0, 0], "to": [16, 16, 16], "faces": faces}, {"all": MISSING}, true)
	return bd


# --------------------------------------------------------------------------------------------------------
# Blockstates -> which model(s) to use
# --------------------------------------------------------------------------------------------------------

func _block_ids() -> Array[String]:
	var out: Array[String] = []
	if not only.is_empty():
		return only
	for f in DirAccess.get_files_at("%s/assets/minecraft/blockstates" % pack_dir):
		if f.ends_with(".json"):
			out.append(f.trim_suffix(".json"))
	out.sort()
	return out


## Default model(s) for a block, plus a "_lit" variant when the blockstate has one.
func _default_variants(id: String) -> Array[Dictionary]:
	var path := "%s/assets/minecraft/blockstates/%s.json" % [pack_dir, id]
	if not FileAccess.file_exists(path):
		return []
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return []
	var out: Array[Dictionary] = []
	var base_name: String = rename.get(id, id)
	if data.has("variants"):
		var vs: Dictionary = data["variants"]
		var seen := {}                       # model name -> true: already an item, don't file it twice
		var m := _pick_variant(vs, "")
		if m != "":
			out.append({"name": base_name, "models": [m]})
			seen[_strip_ns(m)] = true
		var lit := _pick_variant(vs, "lit=true")
		if lit != "":
			out.append({"name": base_name + "_lit", "models": [lit]})
			seen[_strip_ns(lit)] = true
		out.append_array(_extra_variants(id, base_name, vs, seen))
		if id.ends_with("_bed"):
			var colour := id.trim_suffix("_bed")
			out.append({"name": base_name + "_head", "models": ["!bed:" + colour]})
			out.append({"name": base_name + "_foot", "models": ["!bed:" + colour]})
	elif data.has("multipart"):
		# Default state = the parts that always apply (a fence's post, not its arms).
		var models: Array = []
		var conditional: Array = []
		var fence_arm := ""
		for part: Dictionary in data["multipart"]:
			var apply: Variant = part.get("apply")
			if apply is Array:
				apply = apply[0] if not (apply as Array).is_empty() else null
			if not (apply is Dictionary and apply.has("model")):
				continue
			if part.has("when"):
				conditional.append(apply["model"])
				var w: Variant = part["when"]
				if id.ends_with("_fence") and w is Dictionary and w.has("north") and String(w["north"]) == "true":
					fence_arm = String(apply["model"])
			else:
				models.append(apply["model"])
		if models.is_empty() and not conditional.is_empty():
			models = conditional if id in MULTIPART_ALL_IDS else [conditional[0]]
		if not models.is_empty():
			out.append({"name": base_name, "models": models})
		if fence_arm != "":
			# One arm, facing north. block_states.gd rotates copies of it for each connected side.
			out.append({"name": base_name + "_side", "models": [fence_arm]})
	return out


## "facing=east,half=lower" -> {"facing": "east", "half": "lower"}
func _kv(key: String) -> Dictionary:
	var out := {}
	for part: String in key.split(",", false):
		var eq := part.find("=")
		if eq > 0:
			out[part.substr(0, eq)] = part.substr(eq + 1)
	return out


## The name your BlockRules / BlockModels look for, for the variants that matter to them. "" = no special name.
func _special_name(id: String, k: Dictionary, base_name: String) -> String:
	if id.ends_with("_door"):
		if String(k.get("hinge", "left")) == "left" and String(k.get("open", "false")) == "false":
			if k.get("half", "") == "lower":
				return base_name + "_bottom"
			if k.get("half", "") == "upper":
				return base_name + "_top"
	elif id.ends_with("_slab"):
		if k.get("type", "") == "top":
			return base_name + "_top"
		if k.get("type", "") == "double":
			return base_name + "_double"
	elif id.ends_with("_stairs"):
		var shape := String(k.get("shape", ""))
		if shape.begins_with("inner"):
			return base_name + "_inner"
		if shape.begins_with("outer"):
			return base_name + "_outer"
	return ""


## "block/oak_trapdoor_open" -> "oak_trapdoor_open"
func _model_item_name(model: String) -> String:
	return _strip_ns(model).trim_prefix("block/").replace("/", "_")


## One item per distinct model in a "variants" blockstate (besides the default and lit ones in `seen`).
func _extra_variants(id: String, base_name: String, vs: Dictionary, seen: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var names := {}
	for key: String in vs:
		var entry: Variant = vs[key]
		if entry is Array:
			entry = entry[0] if not (entry as Array).is_empty() else null     # random variants: first one only
		if not (entry is Dictionary) or not entry.has("model"):
			continue
		var model := _strip_ns(String(entry["model"]))
		var special := _special_name(id, _kv(key), base_name)
		if special != "":
			if not names.has(special):
				names[special] = true
				out.append({"name": special, "models": [model]})
			continue
		if seen.has(model):
			continue
		seen[model] = true
		var n := _model_item_name(model)
		if n == base_name or n in _id_set or names.has(n):
			continue
		names[n] = true
		out.append({"name": n, "models": [model]})
	return out


## A simple stand-in for a bed half: a wool-topped box on a plank base. Real beds are entity models.
func _add_bed(bd: BlockData, colour: String) -> void:
	var wool := "block/%s_wool" % colour
	if not _texture(wool)["ok"]:
		wool = "block/white_wool"
	var textures := {"wool": wool, "wood": "block/oak_planks"}
	var f_wool := {}
	var f_wood := {}
	for n in FACE_NAMES:
		f_wool[n] = {"texture": "#wool"}
		f_wood[n] = {"texture": "#wood"}
	_add_element(bd, {"from": [0, 3, 0], "to": [16, 9, 16], "faces": f_wool}, textures, true)
	_add_element(bd, {"from": [0, 0, 0], "to": [16, 3, 16], "faces": f_wood}, textures, true)


## Pick one entry of a "variants" dictionary. `want` = "" for the plain default state, or e.g. "lit=true".
## Prefers an entry that needs no rotation (rotation is the cell's orientation job, not the mesh's).
func _pick_variant(vs: Dictionary, want: String) -> String:
	var best := ""
	var best_score := -999
	for key: String in vs:
		var has_want := want != "" and (key == want or (",%s" % want) in key or key.begins_with(want + ","))
		if want != "" and not has_want:
			continue
		var entry: Variant = vs[key]
		if entry is Array:
			entry = entry[0] if not (entry as Array).is_empty() else null
		if not (entry is Dictionary) or not entry.has("model"):
			continue
		var score := 0
		if int(entry.get("x", 0)) == 0 and int(entry.get("y", 0)) == 0:
			score += 2
		if want == "" and "=true" in key:
			score -= 1       # default states are lit=false, open=false, powered=false...
		if want == "":
			# Prefer the "plain" state: straight stairs, bottom slab / bottom half, closed left-hinged doors.
			# Without this the first y=0 entry wins, and for stairs that is an INNER corner.
			for pref in PREFERRED_STATE:
				if pref in key:
					score += 1
		if score > best_score:
			best_score = score
			best = entry["model"]
	return best


# --------------------------------------------------------------------------------------------------------
# Models -> faces
# --------------------------------------------------------------------------------------------------------

func _strip_ns(name: String) -> String:
	return name.trim_prefix("minecraft:")


## {"elements": [...], "textures": {...}, "parents": [...], "builtin": bool}
func _resolve_model(name: String) -> Dictionary:
	name = _strip_ns(name)
	if _model_cache.has(name):
		return _model_cache[name]
	var out := {"elements": [], "textures": {}, "parents": [], "builtin": false}
	_model_cache[name] = out        # guards against parent loops
	var path := "%s/assets/minecraft/models/%s.json" % [pack_dir, name]
	if not FileAccess.file_exists(path):
		return out
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return out
	var parent := _strip_ns(String(data.get("parent", "")))
	if parent.begins_with("builtin/"):
		out["builtin"] = true
	elif parent != "":
		var p := _resolve_model(parent)
		out["elements"] = p["elements"]
		out["textures"] = (p["textures"] as Dictionary).duplicate()
		out["parents"] = [parent] + p["parents"]
		out["builtin"] = p["builtin"]
	if data.has("textures"):
		for k: String in data["textures"]:
			var v: Variant = data["textures"][k]
			if v is Dictionary:
				# Newer packs write a slot as {"sprite": "minecraft:block/glass", "force_translucent": true}.
				var sprite := String((v as Dictionary).get("sprite", ""))
				if bool((v as Dictionary).get("force_translucent", false)) and sprite != "" and not sprite.begins_with("#"):
					_force_translucent[_strip_ns(sprite)] = true
					_tex.erase(_strip_ns(sprite))      # re-classify it if it was already read
				v = sprite
			out["textures"][k] = v
	if data.has("elements"):
		out["elements"] = data["elements"]
	return out


func _build_block(block_id: String, item_name: String, model_names: Array) -> BlockData:
	var bd := BlockData.new()
	bd.name = item_name
	bd.tint_rule = TINT_RULES.get(StringName(block_id), {})
	var no_collision := false
	for mn: String in model_names:
		if mn.begins_with("!bed:"):
			_add_bed(bd, mn.substr(5))
			continue
		var m := _resolve_model(mn)
		for p: String in m["parents"]:
			if p in NO_COLLISION_PARENTS:
				no_collision = true
		if (m["elements"] as Array).is_empty():
			continue
		for el: Dictionary in m["elements"]:
			_add_element(bd, el, m["textures"], not no_collision)
	return bd


func _v3(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _add_element(bd: BlockData, el: Dictionary, textures: Dictionary, collide: bool) -> void:
	if not (el.get("from") is Array and el.get("to") is Array):
		log_lines.append("%s: an element has no from/to, skipped" % bd.name)
		return
	var lo := _v3(el["from"])
	var hi := _v3(el["to"])
	var rot: Variant = el.get("rotation")
	if collide and rot == null:
		var size := (hi - lo) / 16.0
		if size.x > 0.0001 and size.y > 0.0001 and size.z > 0.0001:
			bd.boxes.append(AABB(lo / 16.0 - Vector3(0.5, 0.5, 0.5), size))
	var faces: Dictionary = el.get("faces", {})
	for face_name: String in faces:
		var d := FACE_NAMES.find(face_name)
		if d < 0:
			continue
		var fd: Dictionary = faces[face_name]
		var tex := _resolve_texture(String(fd.get("texture", "")), textures)
		if tex == "" or not _texture(tex)["ok"]:
			missing_textures[tex if tex != "" else "(unresolved %s in %s)" % [String(fd.get("texture", "")), bd.name]] = true
			tex = MISSING
		var f := Face.new()
		f.tex = tex
		f.tint = int(fd.get("tintindex", -1))
		f.normal = NORMALS[d]
		var corners := _corners(d, lo, hi)
		var rect: Array = fd.get("uv", _default_uv(d, lo, hi))
		var u1 := float(rect[0]); var v1 := float(rect[1]); var u2 := float(rect[2]); var v2 := float(rect[3])
		var base_uv: Array[Vector2] = [Vector2(u1, v1), Vector2(u1, v2), Vector2(u2, v2), Vector2(u2, v1)]
		var shift := (int(fd.get("rotation", 0)) / 90) % 4
		for i in 4:
			f.uv.append(base_uv[(i + shift) % 4])
		var lift := tex.ends_with("_overlay")
		for c in corners:
			var p := c
			if rot is Dictionary:
				p = _rotate(p, rot)
			if lift:
				p += f.normal * (OVERLAY_LIFT * 16.0)
			f.pos.append(p)
		if rot is Dictionary:
			f.normal = Basis(_axis_of(rot), deg_to_rad(float(rot.get("angle", 0)))) * f.normal
		bd.faces.append(f)


static func _axis_of(rot: Dictionary) -> Vector3:
	match String(rot.get("axis", "y")):
		"x": return Vector3(1, 0, 0)
		"z": return Vector3(0, 0, 1)
	return Vector3(0, 1, 0)


## Element rotation, in 0..16 space: rotate around `origin`, then (rescale) stretch the two other axes.
static func _rotate(p: Vector3, rot: Dictionary) -> Vector3:
	var origin := Vector3(float(rot["origin"][0]), float(rot["origin"][1]), float(rot["origin"][2]))
	var axis := _axis_of(rot)
	var angle := deg_to_rad(float(rot.get("angle", 0)))
	var v := Basis(axis, angle) * (p - origin)
	if rot.get("rescale", false):
		var s := 1.0 / cos(angle)
		var k := Vector3.ONE - axis.abs()
		v *= Vector3.ONE + k * (s - 1.0)
	return v + origin


## The four corners of face d in Java's own vertex order: top-left, bottom-left, bottom-right, top-right as
## seen from OUTSIDE the block. UV corners are assigned in the same order (see _add_element).
static func _corners(d: int, lo: Vector3, hi: Vector3) -> Array[Vector3]:
	match d:
		0: return [Vector3(hi.x, hi.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z)]
		1: return [Vector3(lo.x, hi.y, lo.z), Vector3(lo.x, lo.y, lo.z), Vector3(lo.x, lo.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
		2: return [Vector3(lo.x, hi.y, lo.z), Vector3(lo.x, hi.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(hi.x, hi.y, lo.z)]
		3: return [Vector3(lo.x, lo.y, hi.z), Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z)]
		4: return [Vector3(lo.x, hi.y, hi.z), Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z)]
	return [Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(lo.x, lo.y, lo.z), Vector3(lo.x, hi.y, lo.z)]


## Java's default UV when a face has none: the face's own footprint, in 0..16.
static func _default_uv(d: int, lo: Vector3, hi: Vector3) -> Array:
	match d:
		0: return [16.0 - hi.z, 16.0 - hi.y, 16.0 - lo.z, 16.0 - lo.y]
		1: return [lo.z, 16.0 - hi.y, hi.z, 16.0 - lo.y]
		2: return [lo.x, lo.z, hi.x, hi.z]
		3: return [lo.x, 16.0 - hi.z, hi.x, 16.0 - lo.z]
		4: return [lo.x, 16.0 - hi.y, hi.x, 16.0 - lo.y]
	return [16.0 - hi.x, 16.0 - hi.y, 16.0 - lo.x, 16.0 - lo.y]


## "#side" -> follow the chain -> "block/oak_log". "" if it can't be resolved.
func _resolve_texture(ref: String, textures: Dictionary) -> String:
	var guard := 0
	while ref.begins_with("#") and guard < 16:
		ref = String(textures.get(ref.substr(1), ""))
		guard += 1
	if ref == "" or ref.begins_with("#"):
		return ""
	return _strip_ns(ref)


# --------------------------------------------------------------------------------------------------------
# Textures and the atlas
# --------------------------------------------------------------------------------------------------------

## {"ok": bool, "image": Image, "cls": "opaque"|"cutout"|"translucent", "animated": bool, "fps", "interpolate"}
func _texture(path: String) -> Dictionary:
	if _tex.has(path):
		return _tex[path]
	var info := {"ok": false}
	_tex[path] = info
	if path == MISSING:
		var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
		for y in 16:
			for x in 16:
				img.set_pixel(x, y, Color(1, 0, 1) if ((x / 8) + (y / 8)) % 2 == 0 else Color(0, 0, 0))
		info["ok"] = true
		info["image"] = img
		info["cls"] = "opaque"
		info["animated"] = false
		return info
	var file := "%s/assets/minecraft/textures/%s.png" % [pack_dir, path]
	if not FileAccess.file_exists(file):
		return info
	var img := Image.load_from_file(file)
	if img == null or img.is_empty():
		return info
	img.convert(Image.FORMAT_RGBA8)
	var data := img.get_data()
	var has_clear := false
	var has_partial := false
	for i in range(3, data.size(), 4):
		var a := data[i]
		if a < 10:
			has_clear = true
		elif a < 245:
			has_partial = true
	info["ok"] = true
	info["image"] = img
	info["cls"] = "translucent" if (has_partial or _force_translucent.has(path)) else ("cutout" if has_clear else "opaque")
	info["animated"] = false
	var meta := file + ".mcmeta"
	if FileAccess.file_exists(meta):
		var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta))
		if m is Dictionary and m.has("animation"):
			var anim: Dictionary = m["animation"] if m["animation"] is Dictionary else {}
			info["animated"] = img.get_height() > img.get_width()
			info["fps"] = 20.0 / maxf(float(anim.get("frametime", 1)), 1.0)
			info["interpolate"] = bool(anim.get("interpolate", false))
	return info


func _build_atlas(blocks: Array[BlockData]) -> void:
	var paths := {}
	for bd in blocks:
		for f in bd.faces:
			var t := _texture(f.tex)
			if t["ok"] and not t["animated"]:
				paths[f.tex] = true
	var list: Array = paths.keys()
	list.sort_custom(func(a, b):
		var ia: Image = _tex[a]["image"]
		var ib: Image = _tex[b]["image"]
		if ia.get_height() != ib.get_height():
			return ia.get_height() > ib.get_height()
		return a < b)
	var pad := maxi(atlas_padding, 0)
	var x := 0
	var y := 0
	var row_h := 0
	for p: String in list:
		var img: Image = _tex[p]["image"]
		var cell_w := img.get_width() + pad * 2
		var cell_h := img.get_height() + pad * 2
		if x + cell_w > atlas_width:
			x = 0
			y += row_h
			row_h = 0
		# The rect that UVs map into is the texture itself; its gutter lies OUTSIDE this rect.
		_atlas_rects[p] = Rect2i(x + pad, y + pad, img.get_width(), img.get_height())
		x += cell_w
		row_h = maxi(row_h, cell_h)
	var h := nearest_po2(maxi(y + row_h, 16))
	var atlas_img := Image.create(atlas_width, h, false, Image.FORMAT_RGBA8)
	for p: String in list:
		var r: Rect2i = _atlas_rects[p]
		var img: Image = _tex[p]["image"]
		if bleed_transparent_rgb and _tex[p]["cls"] != "opaque":
			img = _bleed_rgb(img)
		var padded := _with_gutter(img, pad)
		atlas_img.blit_rect(padded, Rect2i(Vector2i.ZERO, padded.get_size()), r.position - Vector2i(pad, pad))
	_atlas_size = Vector2(atlas_width, h)
	if atlas_mipmaps:
		atlas_img.generate_mipmaps()
	atlas = ImageTexture.create_from_image(atlas_img)


## `img` with `pad` pixels around it, filled by repeating the image's own edge pixels (clamp-to-edge).
static func _with_gutter(img: Image, pad: int) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var out := Image.create(w + pad * 2, h + pad * 2, false, Image.FORMAT_RGBA8)
	out.blit_rect(img, Rect2i(0, 0, w, h), Vector2i(pad, pad))
	for i in pad:
		out.blit_rect(img, Rect2i(0, 0, w, 1), Vector2i(pad, i))
		out.blit_rect(img, Rect2i(0, h - 1, w, 1), Vector2i(pad, pad + h + i))
		out.blit_rect(img, Rect2i(0, 0, 1, h), Vector2i(i, pad))
		out.blit_rect(img, Rect2i(w - 1, 0, 1, h), Vector2i(pad + w + i, pad))
	for yy in pad:
		for xx in pad:
			out.set_pixel(xx, yy, img.get_pixel(0, 0))
			out.set_pixel(pad + w + xx, yy, img.get_pixel(w - 1, 0))
			out.set_pixel(xx, pad + h + yy, img.get_pixel(0, h - 1))
			out.set_pixel(pad + w + xx, pad + h + yy, img.get_pixel(w - 1, h - 1))
	return out


## Copy of `img` where fully transparent texels take the average colour of nearby visible ones
## (alpha stays 0). Texels farther than `passes` pixels from any visible one stay as they were.
static func _bleed_rgb(img: Image, passes := 4) -> Image:
	var out := img.duplicate() as Image
	var w := out.get_width()
	var h := out.get_height()
	var solid := PackedByteArray()
	solid.resize(w * h)
	for yy in h:
		for xx in w:
			if out.get_pixel(xx, yy).a > 0.0:
				solid[yy * w + xx] = 1
	var dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for _pass in passes:
		var newly: Array = []
		for yy in h:
			for xx in w:
				if solid[yy * w + xx] == 1:
					continue
				var sum := Vector3.ZERO
				var n := 0
				for d: Vector2i in dirs:
					var nx := xx + d.x
					var ny := yy + d.y
					if nx < 0 or ny < 0 or nx >= w or ny >= h:
						continue
					if solid[ny * w + nx] == 1:
						var c := out.get_pixel(nx, ny)
						sum += Vector3(c.r, c.g, c.b)
						n += 1
				if n > 0:
					newly.append([xx, yy, sum / float(n)])
		if newly.is_empty():
			break
		for e in newly:
			var rgb: Vector3 = e[2]
			out.set_pixel(e[0], e[1], Color(rgb.x, rgb.y, rgb.z, 0.0))
			solid[e[1] * w + e[0]] = 1
	return out


# --------------------------------------------------------------------------------------------------------
# Faces -> ArrayMesh (one surface per material)
# --------------------------------------------------------------------------------------------------------

func _build_mesh(bd: BlockData) -> ArrayMesh:
	var groups := {}     # material key -> SurfaceAcc
	for f in bd.faces:
		var t := _texture(f.tex)
		if not t["ok"]:
			log_lines.append("%s: missing texture %s" % [bd.name, f.tex])
			continue
		var key: String
		if t["animated"]:
			key = "anim:" + f.tex
		elif f.tint >= 0 and not bd.tint_rule.is_empty():
			key = "tint:%s:%s" % [JSON.stringify(bd.tint_rule), "opaque" if t["cls"] == "opaque" else "cutout"]
		else:
			key = "atlas:" + String(t["cls"])
		var g: SurfaceAcc = groups.get(key)
		if g == null:
			g = SurfaceAcc.new()
			g.material = _material_for(key, bd, f.tex, t)
			groups[key] = g
		var q: Array[Vector3] = []
		for p in f.pos:
			q.append(p / 16.0 - Vector3(0.5, 0.5, 0.5))
		var n := f.normal
		# Godot front faces are clockwise seen from outside; Java's vertex order is the other way round.
		var order := [0, 1, 2, 3]
		var cross := (q[1] - q[0]).cross(q[2] - q[0])
		if cross.length_squared() < 1e-12:
			continue
		if cross.dot(n) > 0.0:
			order = [0, 3, 2, 1]
		var base := g.pos.size()
		for i: int in order:
			g.pos.append(q[i])
			g.nrm.append(n)
			var uv := f.uv[i]
			if t["animated"]:
				uv = uv / 16.0
			else:
				var r: Rect2i = _atlas_rects[f.tex]
				var px := uv / 16.0 * Vector2(r.size)
				var ins := Vector2(uv_inset_px, uv_inset_px)
				px = px.clamp(ins, Vector2(r.size) - ins)
				uv = (Vector2(r.position) + px) / _atlas_size
			g.uv.append(uv)
		g.idx.append(base); g.idx.append(base + 1); g.idx.append(base + 2)
		g.idx.append(base); g.idx.append(base + 2); g.idx.append(base + 3)
	if groups.is_empty():
		return null
	var mesh := ArrayMesh.new()
	for key: String in groups:
		var g: SurfaceAcc = groups[key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g.pos
		arrays[Mesh.ARRAY_NORMAL] = g.nrm
		arrays[Mesh.ARRAY_TEX_UV] = g.uv
		arrays[Mesh.ARRAY_INDEX] = g.idx
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, g.material)
	return mesh


func _material_for(key: String, bd: BlockData, tex_path: String, t: Dictionary) -> Material:
	if _materials.has(key):
		return _materials[key]
	var mat: Material
	if key.begins_with("anim:"):
		var sm := ShaderMaterial.new()
		sm.shader = load(shader_dir.path_join("block_animated.gdshader"))
		sm.set_shader_parameter("strip", ImageTexture.create_from_image(t["image"]))
		sm.set_shader_parameter("fps", t.get("fps", 10.0))
		sm.set_shader_parameter("interpolate", t.get("interpolate", false))
		mat = sm
	elif key.begins_with("tint:"):
		var sm := ShaderMaterial.new()
		sm.shader = load(shader_dir.path_join("block_tinted.gdshader"))
		sm.set_shader_parameter("albedo_texture", atlas)
		sm.set_shader_parameter("cutout", not key.ends_with(":opaque"))
		if bd.tint_rule.has("fixed"):
			var c: Color = bd.tint_rule["fixed"]
			sm.set_shader_parameter("tint_mode", 1)
			sm.set_shader_parameter("fixed_tint", Vector3(c.r, c.g, c.b))
		else:
			sm.set_shader_parameter("tint_mode", 0)
			sm.set_shader_parameter("colormap", _colormap(String(bd.tint_rule["map"])))
		mat = sm
	else:
		var sb := StandardMaterial3D.new()
		sb.albedo_texture = atlas
		sb.texture_filter = texture_filter
		sb.cull_mode = BaseMaterial3D.CULL_BACK
		sb.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		sb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sb.specular_mode = BaseMaterial3D.SPECULAR_TOON
		sb.disable_ambient_light = true
		sb.disable_receive_shadows = true
		match String(t["cls"]):
			"cutout":
				sb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				sb.alpha_scissor_threshold = alpha_scissor
			"translucent":
				sb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat = sb
	_materials[key] = mat
	return mat


func _colormap(name: String) -> ImageTexture:
	if _colormaps.has(name):
		return _colormaps[name]
	var file := "%s/assets/minecraft/textures/colormap/%s.png" % [pack_dir, name]
	var img := Image.load_from_file(file)
	var tex: ImageTexture = null
	if img != null and not img.is_empty():
		tex = ImageTexture.create_from_image(img)
	else:
		log_lines.append("missing colormap %s" % file)
	_colormaps[name] = tex
	return tex
