@tool
extends MeshInstance3D

@export var uv_scale: Vector2 = Vector2.ONE:
	set(value):
		uv_scale = value
		_apply_uv_changes()

@export var uv_offset: Vector2 = Vector2.ZERO:
	set(value):
		uv_offset = value
		_apply_uv_changes()

# Store the original mesh so edits don't compound destructively
@export var source_mesh: Mesh:
	set(value):
		source_mesh = value
		_apply_uv_changes()

func _apply_uv_changes() -> void:
	if not is_inside_tree() or source_mesh == null:
		return

	var array_mesh := ArrayMesh.new()
	var mdt := MeshDataTool.new()

	for surface_idx in range(source_mesh.get_surface_count()):
		var arrays := source_mesh.surface_get_arrays(surface_idx)
		var mat := source_mesh.surface_get_material(surface_idx)

		# Load surface into a temporary ArrayMesh so MeshDataTool can read it
		var temp_mesh := ArrayMesh.new()
		temp_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mdt.create_from_surface(temp_mesh, 0)

		# Modify each vertex's UV
		for i in range(mdt.get_vertex_count()):
			var uv := mdt.get_vertex_uv(i)
			uv = (uv * uv_scale) + uv_offset
			mdt.set_vertex_uv(i, uv)

		# Commit modified surface to the new ArrayMesh
		mdt.commit_to_surface(array_mesh)
		array_mesh.surface_set_material(surface_idx, mat)

	mesh = array_mesh
