@tool
extends MeshInstance3D


@export_tool_button("build_mesh", "AcceptDialog") var build_action = _build_mesh
@export var uv_offset: Vector2 = Vector2.ZERO
@export var uv_scale: Vector2 = Vector2.ONE



func _ready():
	_build_mesh()

func _build_mesh():
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Top face (y = 1)
	_add_quad(st, Vector2(0.25, 0) / uv_scale, Vector2(0.5, 0.25) / uv_scale, Vector3(-0.5, 1, -0.5), Vector3(-0.5, 1, 0.5), Vector3(0.5, 1, 0.5), Vector3(0.5, 1, -0.5))
	# Bottom face (y = 0)
	_add_quad(st, Vector2(0.5, 0) / uv_scale, Vector2(0.75, 0.25) / uv_scale, Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5))
	# Front face (z = 1)
	_add_quad(st, Vector2(0.25, 0.25) / uv_scale, Vector2(0.5, 0.5) / uv_scale, Vector3(-0.5, 0, 0.5), Vector3(0.5, 0, 0.5), Vector3(0.5, 1, 0.5), Vector3(-0.5, 1, 0.5))
	# Back face (z = 0)
	_add_quad(st, Vector2(0.75, 0.25) / uv_scale, Vector2(1.0, 0.5) / uv_scale, Vector3(0.5, 0, -0.5), Vector3(-0.5, 0, -0.5), Vector3(-0.5, 1, -0.5), Vector3(0.5, 1, -0.5))
	# Left side (x = 0)
	_add_quad(st, Vector2(0.5, 0.25) / uv_scale, Vector2(0.75, 0.5) / uv_scale, Vector3(-0.5, 0, -0.5), Vector3(-0.5, 0, 0.5), Vector3(-0.5, 1, 0.5), Vector3(-0.5, 1, -0.5))	
	# Right side (x = 1)
	_add_quad(st, Vector2(0, 0.25) / uv_scale, Vector2(0.25, 0.5) / uv_scale, Vector3(0.5, 0, 0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 1, -0.5), Vector3(0.5, 1, 0.5))




	# Generate flat normals (must call before index() so edges stay crisp!)
	st.generate_normals()
	st.index()
	mesh = st.commit()

# Helper to draw a 4-corner quad using clockwise winding order
func _add_quad(st: SurfaceTool, uv1: Vector2, uv2: Vector2, bl: Vector3, br: Vector3, tr: Vector3, tl: Vector3):
	# Triangle 1
	st.set_uv(Vector2(uv1.x + uv_offset.x, uv2.y + uv_offset.y)); st.add_vertex(bl)
	st.set_uv(Vector2(uv2.x + uv_offset.x, uv1.y + uv_offset.y)); st.add_vertex(tr)
	st.set_uv(Vector2(uv2.x + uv_offset.x, uv2.y + uv_offset.y)); st.add_vertex(br)
	# Triangle 2
	st.set_uv(Vector2(uv1.x + uv_offset.x, uv2.y + uv_offset.y)); st.add_vertex(bl)
	st.set_uv(Vector2(uv1.x + uv_offset.x, uv1.y + uv_offset.y)); st.add_vertex(tl)
	st.set_uv(Vector2(uv2.x + uv_offset.x, uv1.y + uv_offset.y)); st.add_vertex(tr)
