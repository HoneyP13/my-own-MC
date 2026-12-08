# tools/generate_block_defs.gd
@tool
extends EditorScript
## Builds one BlockDef .tres per row of the blocks spreadsheet.
##
## 1. Sheets: File > Download > Comma Separated Values (.csv), save it as CSV_PATH.
## 2. Godot: open this script, then File > Run (Ctrl+Shift+X).
##
## Which BlockDef fields exist, and their types, is read from block_def.gd itself,
## so a new @export there only needs a matching column in the sheet.

const CSV_PATH := "res://data/blocks - Sheet1.csv"
const OUT_DIR := "res://data/blocks/"   # owned by this script: edits made here get overwritten

## Sheet column -> BlockDef property, where the names differ.
const COLUMN_ALIASES := {
	"drop_id_1": "drop_id",
	"drop_chance_1": "drop_chance",
}

## Sheet-only columns (no BlockDef field). They are skipped without a warning.
const IGNORED_COLUMNS := ["blocks"]

## A cell with one of these (case-insensitive) is left at the BlockDef default.
const EMPTY_WORDS := ["", "none", "null", "n/a", "-"]

## The sheet stores drop chance as 0..1 (1.0 = always); BlockDef stores a percent (100).
## Set PERCENT_SCALE to 1.0 if the sheet already uses 0..100.
const PERCENT_COLUMNS := ["drop_chance", "drop_chance_2"]
const PERCENT_SCALE := 100.0

## Zero-width characters that sneak in when you copy names from a wiki.
const INVISIBLE := ["\u200b", "\u200c", "\u200d", "\u2060", "\ufeff"]


func _run() -> void:
	var rows := _read_csv(CSV_PATH)
	if rows.size() < 2:
		push_error("No data rows in %s" % CSV_PATH)
		return

	var props := _block_def_properties()
	var cols := _map_columns(rows[0], props)
	if not "id" in cols.values():
		push_error("The sheet has no 'id' column.")
		return

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))

	var written := {}
	var skipped := PackedStringArray()
	var warnings := 0

	for r in range(1, rows.size()):
		var row := rows[r]
		var block := BlockDef.new()
		var bad_cells := PackedStringArray()

		for i in cols:
			if i >= row.size():
				continue
			var raw := _clean(row[i])
			if raw.to_lower() in EMPTY_WORDS:
				continue
			var prop: String = cols[i]
			var value: Variant = _convert(raw, props[prop], prop)
			if value == null:
				bad_cells.append("%s='%s'" % [prop, raw])
			else:
				block.set(prop, value)

		var label := String(block.id) if block.id != &"" else "row %d" % (r + 1)
		if block.id == &"":
			skipped.append("%s (%s): no id" % [label, _clean(row[0])])
			continue
		if written.has(block.id):
			skipped.append("%s: duplicate id" % label)
			continue
		for cell in bad_cells:
			push_warning("%s: couldn't read %s, left at default" % [label, cell])
			warnings += 1

		var path := OUT_DIR.path_join(String(block.id).validate_filename() + ".tres")
		block.take_over_path(path)  # so already-open copies of this resource refresh
		var err := ResourceSaver.save(block, path)
		if err != OK:
			push_error("%s: save failed (%s)" % [label, error_string(err)])
			continue
		written[block.id] = path

	var stale := PackedStringArray()
	for f in DirAccess.get_files_at(OUT_DIR):
		if f.ends_with(".tres") and not OUT_DIR.path_join(f) in written.values():
			stale.append(f)

	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().scan()

	print("Wrote %d BlockDefs to %s (%d unreadable cells)" % [written.size(), OUT_DIR, warnings])
	for s in skipped:
		print("  skipped ", s)
	if not stale.is_empty():
		print("  %d .tres in %s are no longer in the sheet (not deleted): %s" % [stale.size(), OUT_DIR, ", ".join(stale)])


## Column index -> BlockDef property name.
func _map_columns(header: PackedStringArray, props: Dictionary) -> Dictionary:
	var cols := {}
	var unmatched := PackedStringArray()
	for i in header.size():
		var sheet_name := _clean(header[i])
		var prop: String = COLUMN_ALIASES.get(sheet_name, sheet_name)
		if props.has(prop):
			cols[i] = prop
		elif sheet_name != "" and not sheet_name in IGNORED_COLUMNS:
			unmatched.append(sheet_name)
	if not unmatched.is_empty():
		print("Ignoring columns with no BlockDef property: ", ", ".join(unmatched))
	return cols


## Exported property name -> Variant.Type, straight from block_def.gd.
func _block_def_properties() -> Dictionary:
	var out := {}
	for p in BlockDef.new().get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.usage & PROPERTY_USAGE_STORAGE:
			out[p.name] = p.type
	return out


## Returns null when the text can't be read as that type.
func _convert(raw: String, type: int, prop: String) -> Variant:
	match type:
		TYPE_BOOL:
			var t := raw.to_lower()
			if t in ["true", "1", "yes", "y"]:
				return true
			if t in ["false", "0", "no", "n"]:
				return false
		TYPE_INT, TYPE_FLOAT:
			if raw.is_valid_float():
				var n := raw.to_float()
				if prop in PERCENT_COLUMNS:
					n *= PERCENT_SCALE
				return roundi(n) if type == TYPE_INT else n
		TYPE_STRING_NAME:
			return StringName(raw)
		TYPE_STRING:
			return raw
		TYPE_VECTOR3:  # "0.25 0.05 0.25", "0.25, 0.05, 0.25" or "(0.25, 0.05, 0.25)"
			var p := raw.replace("(", "").replace(")", "").replace(",", " ").split_floats(" ", false)
			if p.size() == 3:
				return Vector3(p[0], p[1], p[2])
	return null


func _read_csv(path: String) -> Array[PackedStringArray]:
	var rows: Array[PackedStringArray] = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Can't open %s (%s)" % [path, error_string(FileAccess.get_open_error())])
		return rows
	while not f.eof_reached():
		var line := f.get_csv_line()
		if line.size() == 1 and line[0].strip_edges() == "":
			continue
		rows.append(line)
	return rows


func _clean(s: String) -> String:
	for ch in INVISIBLE:
		s = s.replace(ch, "")
	return s.replace("\u00a0", " ").strip_edges()
