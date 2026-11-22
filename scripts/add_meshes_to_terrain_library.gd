@tool
extends EditorScript
## Adds the two bed halves to your terrain MeshLibrary as "bed_foot" and "bed_head".
##
## HOW: open this file in Godot's script editor and choose  File > Run  (Ctrl+Shift+X).
## It's safe to run again: it replaces the two items instead of adding duplicates.
## Commit to git first if you like; a copy of the library is also saved next to it as .bak.

# Edit these three paths if your files live somewhere else:
const LIBRARY := "res://assets/meshes/terrain_mesh_library.tres"
const BED_SCENE := "res://scenes/bed.tscn"
const BED_FOOT_SCENE := "res://scenes/bed_foot.tscn"
const BED_HEAD_SCENE := "res://scenes/bed_head.tscn"
const CHEST_SCENE := "res://scenes/chest.tscn"
const LEFT_CHEST_SCENE := "res://scenes/chest_left.tscn"
const RIGHT_CHEST_SCENE := "res://scenes/chest_right.tscn"
const ARMOR_STAND_SCENE := "res://scenes/armor_stand.tscn"

var meshes := [
	[BED_SCENE,"red_bed"],
	[BED_FOOT_SCENE,"red_bed_foot"],
	[BED_HEAD_SCENE,"red_bed_head"],
	[BED_SCENE,"orange_bed"],
	[BED_FOOT_SCENE,"orange_bed_foot"],
	[BED_HEAD_SCENE,"orange_bed_head"],
	[BED_SCENE,"yellow_bed"],
	[BED_FOOT_SCENE,"yellow_bed_foot"],
	[BED_HEAD_SCENE,"yellow_bed_head"],
	[BED_SCENE,"lime_bed"],
	[BED_FOOT_SCENE,"lime_bed_foot"],
	[BED_HEAD_SCENE,"lime_bed_head"],
	[BED_SCENE,"green_bed"],
	[BED_FOOT_SCENE,"green_bed_foot"],
	[BED_HEAD_SCENE,"green_bed_head"],
	[BED_SCENE,"cyan_bed"],
	[BED_FOOT_SCENE,"cyan_bed_foot"],
	[BED_HEAD_SCENE,"cyan_bed_head"],
	[BED_SCENE,"light_blue_bed"],
	[BED_FOOT_SCENE,"light_blue_bed_foot"],
	[BED_HEAD_SCENE,"light_blue_bed_head"],
	[BED_SCENE,"blue_bed"],
	[BED_FOOT_SCENE,"blue_bed_foot"],
	[BED_HEAD_SCENE,"blue_bed_head"],
	[BED_SCENE,"purple_bed"],
	[BED_FOOT_SCENE,"purple_bed_foot"],
	[BED_HEAD_SCENE,"purple_bed_head"],
	[BED_SCENE,"magenta_bed"],
	[BED_FOOT_SCENE,"magenta_bed_foot"],
	[BED_HEAD_SCENE,"magenta_bed_head"],
	[BED_SCENE,"pink_bed"],
	[BED_FOOT_SCENE,"pink_bed_foot"],
	[BED_HEAD_SCENE,"pink_bed_head"],
	[BED_SCENE,"brown_bed"],
	[BED_FOOT_SCENE,"brown_bed_foot"],
	[BED_HEAD_SCENE,"brown_bed_head"],
	[BED_SCENE,"black_bed"],
	[BED_FOOT_SCENE,"black_bed_foot"],
	[BED_HEAD_SCENE,"black_bed_head"],
	[BED_SCENE,"gray_bed"],
	[BED_FOOT_SCENE,"gray_bed_foot"],
	[BED_HEAD_SCENE,"gray_bed_head"],
	[BED_SCENE,"light_gray_bed"],
	[BED_FOOT_SCENE,"light_gray_bed_foot"],
	[BED_HEAD_SCENE,"light_gray_bed_head"],
	[BED_SCENE,"white_bed"],
	[BED_FOOT_SCENE,"white_bed_foot"],
	[BED_HEAD_SCENE,"white_bed_head"],
	[CHEST_SCENE,"chest"],
	[LEFT_CHEST_SCENE,"chest_left"],
	[RIGHT_CHEST_SCENE,"chest_right"],
	[CHEST_SCENE,"copper_chest"],
	[LEFT_CHEST_SCENE,"copper_chest_left"],
	[RIGHT_CHEST_SCENE,"copper_chest_right"],
	[CHEST_SCENE,"exposed_copper_chest"],
	[LEFT_CHEST_SCENE,"exposed_copper_chest_left"],
	[RIGHT_CHEST_SCENE,"exposed_copper_chest_right"],
	[CHEST_SCENE,"weathered_copper_chest"],
	[LEFT_CHEST_SCENE,"weathered_copper_chest_left"],
	[RIGHT_CHEST_SCENE,"weathered_copper_chest_right"],
	[CHEST_SCENE,"oxidized_copper_chest"],
	[LEFT_CHEST_SCENE,"oxidized_copper_chest_left"],
	[RIGHT_CHEST_SCENE,"oxidized_copper_chest_right"],
	[CHEST_SCENE,"waxed_copper_chest"],
	[LEFT_CHEST_SCENE,"waxed_copper_chest_left"],
	[RIGHT_CHEST_SCENE,"waxed_copper_chest_right"],
	[CHEST_SCENE,"waxed_exposed_copper_chest"],
	[LEFT_CHEST_SCENE,"waxed_exposed_copper_chest_left"],
	[RIGHT_CHEST_SCENE,"waxed_exposed_copper_chest_right"],
	[CHEST_SCENE,"waxed_weathered_copper_chest"],
	[LEFT_CHEST_SCENE,"waxed_weathered_copper_chest_left"],
	[RIGHT_CHEST_SCENE,"waxed_weathered_copper_chest_right"],
	[CHEST_SCENE,"waxed_oxidized_copper_chest"],
	[LEFT_CHEST_SCENE,"waxed_oxidized_copper_chest_left"],
	[RIGHT_CHEST_SCENE,"waxed_oxidized_copper_chest_right"],
	[CHEST_SCENE,"trapped_chest"],
	[LEFT_CHEST_SCENE,"trapped_chest_left"],
	[RIGHT_CHEST_SCENE,"trapped_chest_right"],
	[CHEST_SCENE,"christmas_chest"],
	[LEFT_CHEST_SCENE,"christmas_chest_left"],
	[RIGHT_CHEST_SCENE,"christmas_chest_right"],
	[ARMOR_STAND_SCENE,"armor_stand"]
]

func _run() -> void:
	print("running...")
	var lib := load(LIBRARY) as MeshLibrary
	if lib == null:
		push_error("Can't load the terrain MeshLibrary at %s" % LIBRARY)
		return
	DirAccess.copy_absolute(ProjectSettings.globalize_path(LIBRARY), ProjectSettings.globalize_path(LIBRARY) + ".bak")
	for pair in meshes:
		var id := MeshLibraryBaker.bake_scene_item(lib, pair[0], pair[1])
		if id < 0:
			push_error("Stopped: couldn't add %s, nothing was saved." % pair[1])
			return
		print("Added '%s' as item %d" % [pair[1], id])
	var err := ResourceSaver.save(lib, LIBRARY)
	print("Saved %s (%s)" % [LIBRARY, "ok" if err == OK else "error %d" % err])
