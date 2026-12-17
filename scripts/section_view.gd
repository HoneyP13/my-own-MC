class_name SectionView
extends Node3D
## The scene-tree side of one 16x16x16 section: a MeshInstance3D for what you see and a StaticBody3D with a
## trimesh for what you collide with. Create it, position it at the section's lowest corner, then call
## apply() with a ChunkMesher.Result whenever the section is rebuilt.

var mesh_instance := MeshInstance3D.new()
var body := StaticBody3D.new()
var shape_node := CollisionShape3D.new()


func _init() -> void:
	add_child(mesh_instance)
	add_child(body)
	body.add_child(shape_node)
	body.collision_layer = 1   # same layer your GridMap terrain used
	body.collision_mask = 0


func apply(res: ChunkMesher.Result) -> void:
	if res.surfaces.is_empty():
		mesh_instance.mesh = null
	else:
		var mesh := ArrayMesh.new()
		for s: Dictionary in res.surfaces:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s["arrays"], [], {}, s["flags"])
			mesh.surface_set_material(mesh.get_surface_count() - 1, LitMaterials.for_chunk(s["material"]))
		mesh_instance.mesh = mesh
	if res.collision.is_empty():
		shape_node.shape = null
	else:
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(res.collision)
		shape_node.shape = shape
