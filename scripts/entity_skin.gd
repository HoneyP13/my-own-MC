class_name EntitySkin
extends RefCounted
## Puts a texture on a model using the shared mob material (mob_mat.tres). One material is made per
## texture and reused, so forty cows of the same variant are one material, not forty.

const BASE_MATERIAL := preload("uid://bq7mpc7djgv5")    # mob_mat.tres
const WOOL_MATERIAL := preload("uid://d1mxm05mp43hm")
#const FOX_MATERIAL := preload()
#const SNIFFER_MATERIAL := preload()

static var _cache := {}    # Texture2D -> StandardMaterial3D


static func material_for(tex: Texture2D) -> StandardMaterial3D:
	if not _cache.has(tex):
		var m: StandardMaterial3D
		m = BASE_MATERIAL.duplicate()
		m.albedo_texture = tex
		_cache[tex] = m
	return _cache[tex]


static func apply(root: Node3D, tex: Texture2D, col: Variant = null) -> void: # Node3D -> Mob / sheep
	if tex == null: return
	var m := material_for(tex)
	match root.mob_id:
		&"sheep":
			m.uv1_scale = Vector3(1.0, 2.0, 1.0)
			m.uv1_offset = Vector3(0.0, -1.0, 0.0)
			m.albedo_color = Registry.dyes[str(col)].sheep_tint
			for mi in root.outer_layer:
				(mi as MeshInstance3D).material_override = m
		_:
			for mi in root.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).material_override = m
