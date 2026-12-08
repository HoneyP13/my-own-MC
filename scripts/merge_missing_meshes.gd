@tool
extends EditorScript
## One-off fix: copies the door / bed / slab / stairs part meshes that exist in the old library
## but are missing from terrain.tres, so BlockRules.parts() and BlockModels.attach() can find them.
##
## How to run: open this file in the Script editor, then File > Run (Ctrl+Shift+X).
## It makes a backup first: terrain.tres.bak, next to the original.
##
## Stop-gap, not the real fix: the copied meshes keep the old library's plain materials, so they
## won't have the tint / animation shaders of the baked blocks. The proper fix is for the
## BlockBench baker to emit these names. Delete this script once it does.

const SRC := "res://assets/meshes/terrain_mesh_library.tres"   # the old library that has the parts
const DST := "res://assets/meshes/terrain.tres"                # the one world.tscn loads

## Copy only meshes whose name ends with one of these (what BlockRules / BlockModels look for).
const SUFFIXES := [
	"_door_bottom", "_door_top", "_bed_head", "_bed_foot",
	"_slab_top", "_slab_double", "_stairs_inner", "_stairs_outer",
]

## Set true to also copy EVERY other name that's missing from DST (e.g. armor_stand).
const ADD_ALL_MISSING := false


func _run() -> void:
	var src := load(SRC) as MeshLibrary
	var dst := load(DST) as MeshLibrary
	if src == null or dst == null:
		push_error("merge_missing_meshes: couldn't load SRC or DST. Check the paths at the top of the script.")
		return

	var have := {}
	for id in dst.get_item_list():
		have[dst.get_item_name(id)] = true

	var added: Array[String] = []
	for id in src.get_item_list():
		var n := src.get_item_name(id)
		if have.has(n) or not (ADD_ALL_MISSING or _wanted(n)):
			continue
		var new_id := dst.get_last_unused_item_id()
		dst.create_item(new_id)
		dst.set_item_name(new_id, n)
		dst.set_item_mesh(new_id, src.get_item_mesh(id))
		dst.set_item_mesh_transform(new_id, src.get_item_mesh_transform(id))
		dst.set_item_mesh_cast_shadow(new_id, src.get_item_mesh_cast_shadow(id))
		dst.set_item_shapes(new_id, src.get_item_shapes(id))
		dst.set_item_navigation_mesh(new_id, src.get_item_navigation_mesh(id))
		dst.set_item_navigation_mesh_transform(new_id, src.get_item_navigation_mesh_transform(id))
		dst.set_item_navigation_layers(new_id, src.get_item_navigation_layers(id))
		dst.set_item_preview(new_id, src.get_item_preview(id))
		have[n] = true
		added.append(n)

	if added.is_empty():
		print("merge_missing_meshes: nothing to add, DST already has everything.")
		return

	# Backup, then save in place (keeps the uid world.tscn points at).
	var global_dst := ProjectSettings.globalize_path(DST)
	DirAccess.copy_absolute(global_dst, global_dst + ".bak")
	var err := ResourceSaver.save(dst, DST)
	if err != OK:
		push_error("merge_missing_meshes: save failed (error %d). Backup is at %s.bak" % [err, DST])
		return
	print("merge_missing_meshes: added %d items to %s (backup: %s.bak)" % [added.size(), DST, DST])
	print("  first few: ", added.slice(0, 8))
	print("  Reload the project (Project > Reload Current Project) so the editor picks up the change.")


func _wanted(mesh_name: String) -> bool:
	for s in SUFFIXES:
		if mesh_name.ends_with(s):
			return true
	return false
