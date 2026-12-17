class_name HeldItem
extends RefCounted
## Builds the model for an item in somebody's hand, and knows where to put it.
##
## Uses ItemDisplay.resolve() (so the hand agrees with the inventory icon and the dropped item):
##   MODEL  -> the block / item mesh from a MeshLibrary, drawn like a held block
##   SPRITE -> the extruded sprite from ItemMesh.for_icon()
##
## The display transforms (rotation in degrees, translation in 1/16ths of a block, scale) are
## Minecraft's own "display" values for item/generated, item/handheld, blocks, the bow and the crossbow,
## written from memory. Change a row in THIRD / FIRST if something sits wrong in the hand.

enum Kind { SPRITE, TOOL, BLOCK, BOW, CROSSBOW }

## Items that are held like a tool (long, angled in the hand). Tags are checked first, then ids.
const TOOL_TAGS: Array[StringName] = [&"#swords", &"#pickaxes", &"#axes", &"#shovels", &"#hoes", &"#spears"]
const TOOL_IDS: Array[StringName] = [&"stick", &"blaze_rod", &"breeze_rod", &"bone", &"trident", &"mace"]

# kind -> [rotation (deg), translation (px), scale]
const THIRD := {
	Kind.SPRITE:   [Vector3(0, 0, 0),       Vector3(0, 3, 1),       0.55],
	Kind.TOOL:     [Vector3(0, -90, 55),    Vector3(0, 4, 0.5),     0.85],
	Kind.BLOCK:    [Vector3(75, 45, 0),     Vector3(0, 2.5, 0),     0.375],
	Kind.BOW:      [Vector3(-80, 260, -40), Vector3(-1, -2, 2.5),   0.9],
	Kind.CROSSBOW: [Vector3(-90, 0, -60),   Vector3(2, 0.1, -3),    0.9],
}
const FIRST := {
	Kind.SPRITE:   [Vector3(0, -90, 25),    Vector3(1.13, 3.2, 1.13), 0.68],
	Kind.TOOL:     [Vector3(0, -90, 25),    Vector3(1.13, 3.2, 1.13), 0.68],
	Kind.BLOCK:    [Vector3(0, 45, 0),      Vector3(0, 0, 0),       0.4],
	Kind.BOW:      [Vector3(-80, -280, 40), Vector3(-1, -2, 2.5),   0.9],
	Kind.CROSSBOW: [Vector3(-90, 0, -60),   Vector3(2, 0.1, -3),    0.9],
}


static func display_transform(kind: Kind, first_person: bool) -> Transform3D:
	var row: Array = (FIRST if first_person else THIRD)[kind]
	var rot: Vector3 = row[0]
	var basis := Basis.from_euler(Vector3(deg_to_rad(rot.x), deg_to_rad(rot.y), deg_to_rad(rot.z)), EULER_ORDER_XYZ)
	basis = basis.scaled(Vector3.ONE * float(row[2]))
	return Transform3D(basis, (row[1] as Vector3) / 16.0)


## Returns {"node": Node3D, "kind": Kind}, or {} when there is nothing to draw.
## `libs` are the MeshLibraries to look for block / item meshes in; `world` is only used to read NEEDS_SUPPORT.
static func build(id: StringName, libs: Array, world: Node) -> Dictionary:
	var def: ItemDef = Registry.get_item(id)
	if def == null:
		return {}
	var block: BlockDef = null
	if def is BlockItemDef:
		block = Registry.get_block(def.block_id)

	var needs_support := false
	if block != null and world != null and world.get_script() != null:
		var consts: Dictionary = (world.get_script() as Script).get_script_constant_map()
		needs_support = block.id in consts.get("NEEDS_SUPPORT", [])

	var mi := MeshInstance3D.new()
	if ItemDisplay.resolve(def, block, needs_support) == ItemDisplay.Mode.MODEL:
		var mesh := ItemDisplay.find_mesh(def, block, libs)
		if mesh != null:
			mi.mesh = mesh
			mi.set_instance_shader_parameter(&"as_item", 1.0)
			return {"node": mi, "kind": Kind.BLOCK}

	# Flat sprite (also the fallback when a 3D mesh can't be found).
	mi.mesh = ItemMesh.for_icon(def.icon)
	var tint := BlockIcons.tint_for(id)
	if tint != Color.WHITE and mi.mesh.surface_get_material(0) is StandardMaterial3D:
		var mat := (mi.mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
		mat.albedo_color = tint
		mi.material_override = mat
	return {"node": mi, "kind": _sprite_kind(id, def)}


static func _sprite_kind(id: StringName, def: ItemDef) -> Kind:
	if id == &"bow":
		return Kind.BOW
	if id == &"crossbow":
		return Kind.CROSSBOW
	if id in TOOL_IDS:
		return Kind.TOOL
	for tag in TOOL_TAGS:
		if def.has_tag(tag):
			return Kind.TOOL
	return Kind.SPRITE


## Puts a node (and everything under it) on the given render layer bit. `shadows_off` is for the
## first-person hand, which should not throw a shadow onto the ground.
static func set_layers(node: Node, bit: int, shadows_off := false) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = bit
	if shadows_off and node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		set_layers(child, bit, shadows_off)
