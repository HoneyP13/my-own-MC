@tool
extends EditorScript
## File > Run (Ctrl+Shift+X) with this script open. Imports Java block models into your terrain MeshLibrary.
## Every blockstate in the pack comes in, plus every distinct model its variants use (door halves and hinges, slab
## top/double, stair inner/outer, open trapdoors...). Rotated copies are skipped. Nothing is silently dropped. Blocks it can't model (beds, chests,
## signs...) become a magenta cube, and missing textures are drawn magenta, so you can fix them one at a time.
## It also writes res://java_import_report.txt with one line per block saying what happened to it.

## The folder that CONTAINS "assets/" (an unzipped resource pack or the Minecraft client jar).
const PACK_DIR := "C:/Users/jeans/Downloads/26.4-pre-1"
## Your terrain library.
const LIBRARY_PATH := "res://assets/meshes/terrain.tres"
## true = replace items that already exist (your old meshes with the same name).
const OVERWRITE := true
## true = empty the library first, so ONLY the Java blocks are in it (also clears anything merge_missing_meshes.gd added).
const CLEAR_FIRST := true
## Leave empty for every block, or try a few: ["stone", "oak_stairs", "short_grass"]
const ONLY: Array[String] = []
## Your names for blocks, if they differ from Java's. "java id": ["your name", "another name"].
## The same mesh is filed under each extra name, so the old BlockDefs keep finding it.
const ALIASES := {
	# "short_grass": ["grass"],
}

func _run() -> void:
	var lib := load(LIBRARY_PATH) as MeshLibrary
	if lib == null:
		lib = MeshLibrary.new()
	var imp := JavaBlockImporter.new()
	imp.pack_dir = PACK_DIR
	imp.overwrite = OVERWRITE
	imp.clear_first = CLEAR_FIRST
	imp.only = ONLY
	imp.aliases = ALIASES
	imp.atlas_png_path = "res://assets/block_atlas_preview.png"   # just to look at; delete when you like
	var result := imp.import_into(lib)
	var err := ResourceSaver.save(lib, LIBRARY_PATH)

	var f := FileAccess.open("res://java_import_report.txt", FileAccess.WRITE)
	for line: String in result["report"]:
		f.store_line(line)
	for line in imp.log_lines:
		f.store_line("NOTE         " + line)
	f.close()

	print("Blockstates in pack: %d | library items now: %d | textures in atlas: %d | save: %s" % [
			result["blockstates"], lib.get_item_list().size(), result["textures"], error_string(err)])
	print("Items per kind: %d doors, %d slab tops, %d stair corners (full list in the report)" % [
			_count(result["imported"], "_door_bottom"), _count(result["imported"], "_slab_top"),
			_count(result["imported"], "_stairs_inner") + _count(result["imported"], "_stairs_outer")])
	print("Skipped: %d | textures not found: %d | full details in res://java_import_report.txt" % [
			result["skipped"].size(), result["missing_textures"].size()])
	for name: String in result["skipped"]:
		print("  skipped %s: %s" % [name, result["skipped"][name]])


func _count(names: Array, suffix: String) -> int:
	var n := 0
	for name: String in names:
		if name.ends_with(suffix):
			n += 1
	return n
