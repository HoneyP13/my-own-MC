@tool
extends MeshInstance3D

enum StairShape { STRAIGHT, OUTER_CORNER, INNER_CORNER }

@export var shape: StairShape = StairShape.OUTER_CORNER:
	set(value):
		shape = value
		_build_mesh()


func _ready():
	_build_mesh()

func _build_mesh():
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# --- 1. Bottom Slab (1.0 wide, 0.5 tall, 1.0 deep) ---
	# Bottom face (y = 0)
	_add_quad(st, Vector3(-0.5, -0.5, -0.5), Vector3(0.5, -0.5, -0.5), Vector3(0.5, -0.5, 0.5), Vector3(-0.5, -0.5, 0.5))
	# Front face (z = 1)
	_add_quad(st, Vector3(-0.5, -0.5, 0.5), Vector3(0.5, -0.5, 0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5))
	# Back lower face (z = 0)
	_add_quad(st, Vector3(0.5, -0.5, -0.5), Vector3(-0.5, -0.5, -0.5), Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5))


	match shape:
			StairShape.STRAIGHT:
				# Lower step top (y = 0.5, front half z: 0.5 to 1.0)
				_add_quad(st, Vector3(-0.5, 0, 0.5), Vector3(0.5, 0, 0.5), Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0))
				# --- 2. Top Step (1.0 wide, 0.5 tall, 0.5 deep, back half z: 0.0 to 0.5) ---
				# Top face (y = 1.0)
				_add_quad(st, Vector3(-0.5, 0.5, 0), Vector3(0.5, 0.5, 0), Vector3(0.5, 0.5, -0.5), Vector3(-0.5, 0.5, -0.5))
				# Step riser / inner front face (z = 0.5)
				_add_quad(st, Vector3(-0.5, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 0.5, 0), Vector3(-0.5, 0.5, 0))
				# Back upper face (z = 0)
				_add_quad(st, Vector3(0.5, 0, -0.5), Vector3(-0.5, 0, -0.5), Vector3(-0.5, 0.5, -0.5), Vector3(0.5, 0.5, -0.5))

				# --- 3. Side Faces (Left & Right L-shapes split into two rectangles each) ---
				# Left side (x = 0)
				_add_quad(st, Vector3(-0.5, -0.5, -0.5), Vector3(-0.5, -0.5, 0.5), Vector3(-0.5, 0, 0.5), Vector3(-0.5, 0, -0.5))
				_add_quad(st, Vector3(-0.5, 0, -0.5), Vector3(-0.5, 0, 0), Vector3(-0.5, 0.5, 0), Vector3(-0.5, 0.5, -0.5))
				
				# Right side (x = 1)
				_add_quad(st, Vector3(0.5, -0.5, 0.5), Vector3(0.5, -0.5, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5))
				_add_quad(st, Vector3(0.5, 0, 0), Vector3(0.5, 0, -0.5), Vector3(0.5, 0.5, -0.5), Vector3(0.5, 0.5, 0))

			StairShape.OUTER_CORNER:
				# Lower step top (y = 0.5, front half z: 0.5 to 1.0)
				_add_quad(st, Vector3(-0.5, 0, 0.5), Vector3(0.5, 0, 0.5), Vector3(0.5, 0, 0), Vector3(-0.5, 0, 0))
				# --- 2. Top Step (1.0 wide, 0.5 tall, 0.5 deep, back half z: 0.0 to 0.5) ---
				# Top face (y = 1.0)
				_add_quad(st, Vector3(-0.5, 0.5, 0), Vector3(0, 0.5, 0), Vector3(0, 0.5, -0.5), Vector3(-0.5, 0.5, -0.5))
				# Step riser / inner front face (z = 0.5)
				_add_quad(st, Vector3(-0.5, 0, 0), Vector3(0, 0, 0), Vector3(0, 0.5, 0), Vector3(-0.5, 0.5, 0))
				# Back upper face (z = 0)
				_add_quad(st, Vector3(0, 0, -0.5), Vector3(-0.5, 0, -0.5), Vector3(-0.5, 0.5, -0.5), Vector3(0, 0.5, -0.5))

				# --- 3. Side Faces (Left & Right L-shapes split into two rectangles each) ---
				# Left side (x = 0)
				_add_quad(st, Vector3(-0.5, -0.5, -0.5), Vector3(-0.5, -0.5, 0.5), Vector3(-0.5, 0, 0.5), Vector3(-0.5, 0, -0.5))
				_add_quad(st, Vector3(-0.5, 0, -0.5), Vector3(-0.5, 0, 0), Vector3(-0.5, 0.5, 0), Vector3(-0.5, 0.5, -0.5))
				
				# Right side (x = 1)
				_add_quad(st, Vector3(0.5, -0.5, 0.5), Vector3(0.5, -0.5, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5))
				_add_quad(st, Vector3(0, 0, 0), Vector3(0, 0, -0.5), Vector3(0, 0.5, -0.5), Vector3(0, 0.5, 0))
				_add_quad(st, Vector3(0, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 0, -0.5), Vector3(0, 0, -0.5))


			StairShape.INNER_CORNER:
				# Lower step top (y = 0.5, front half z: 0.5 to 1.0)
				_add_quad(st, Vector3(0, 0, 0.5), Vector3(0.5, 0, 0.5), Vector3(0.5, 0, 0), Vector3(0, 0, 0))
				# --- 2. Top Step (1.0 wide, 0.5 tall, 0.5 deep, back half z: 0.0 to 0.5) ---
				# Top face (y = 1.0)
				_add_quad(st, Vector3(0, 0.5, 0.5), Vector3(0, 0.5, -0.5), Vector3(-0.5, 0.5, -0.5), Vector3(-0.5, 0.5, 0.5))
				_add_quad(st, Vector3(0, 0.5, 0), Vector3(0.5, 0.5, 0), Vector3(0.5, 0.5, -0.5), Vector3(0, 0.5, -0.5))
				# Step riser / inner front face (z = 0.5)
				_add_quad(st, Vector3(0, 0, 0), Vector3(0.5, 0, 0), Vector3(0.5, 0.5, 0), Vector3(0, 0.5, 0))
				# Back upper face (z = 0)
				_add_quad(st, Vector3(0.5, 0, -0.5), Vector3(-0.5, 0, -0.5), Vector3(-0.5, 0.5, -0.5), Vector3(0.5, 0.5, -0.5))
				_add_quad(st, Vector3(-0.5, 0, 0.5), Vector3(0, 0, 0.5), Vector3(0, 0.5, 0.5), Vector3(-0.5, 0.5, 0.5))
				_add_quad(st, Vector3(0, 0, 0.5), Vector3(0, 0, 0), Vector3(0, 0.5, 0), Vector3(0, 0.5, 0.5))
				
				# --- 3. Side Faces (Left & Right L-shapes split into two rectangles each) ---
				# Left side (x = 0)
				_add_quad(st, Vector3(-0.5, -0.5, -0.5), Vector3(-0.5, -0.5, 0.5), Vector3(-0.5, 0, 0.5), Vector3(-0.5, 0, -0.5))
				_add_quad(st, Vector3(-0.5, 0, -0.5), Vector3(-0.5, 0, 0.5), Vector3(-0.5, 0.5, 0.5), Vector3(-0.5, 0.5, -0.5))
				
				# Right side (x = 1)
				_add_quad(st, Vector3(0.5, -0.5, 0.5), Vector3(0.5, -0.5, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5))
				_add_quad(st, Vector3(0.5, 0, 0), Vector3(0.5, 0, -0.5), Vector3(0.5, 0.5, -0.5), Vector3(0.5, 0.5, 0))



	# Generate flat normals (must call before index() so edges stay crisp!)
	st.generate_normals()
	st.index()
	mesh = st.commit()


# Helper to draw a 4-corner quad using clockwise winding order
func _add_quad(st: SurfaceTool, bl: Vector3, br: Vector3, tr: Vector3, tl: Vector3):
	# Triangle 1
	st.set_uv(Vector2(0, 1)); st.add_vertex(bl)
	st.set_uv(Vector2(1, 0)); st.add_vertex(tr)
	st.set_uv(Vector2(1, 1)); st.add_vertex(br)
	# Triangle 2
	st.set_uv(Vector2(0, 1)); st.add_vertex(bl)
	st.set_uv(Vector2(0, 0)); st.add_vertex(tl)
	st.set_uv(Vector2(1, 0)); st.add_vertex(tr)
