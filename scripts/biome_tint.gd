class_name BiomeTint
extends RefCounted
## Minecraft's grass, leaves and plants are drawn in grey and coloured in-game: the colour comes from
## grass.png / foliage.png, looked up by the biome's temperature and rainfall. This file is the
## "which temperature and rainfall is it HERE?" half; the shaders (tinted_grass_block, tinted_transparent
## and tinted_greenery) do the colormap lookup.
##
## How it works: a small texture holds one pixel per block column, red = temperature, green = rainfall
## (both 0..1), from the same noise your TerrainGenerator uses for biomes. Every tint material gets that
## texture, and each block looks up its own pixel.
##
## The world is endless now, so the texture can't cover all of it. Instead it WRAPS: column x lives at
## pixel x mod TEX_SIZE. Each chunk writes its own 16x16 pixels when it loads (bake_chunk), overwriting
## whatever was there from a chunk that is now far away. That is correct as long as everything loaded at
## once fits inside TEX_SIZE columns, which is why TEX_SIZE (512) is well above the load diameter (208).
##
## !! The shaders must let the texture wrap. In each tint shader, change the sampler line to
##        uniform sampler2D climate_map : repeat_enable;     (keep any filter hint you already have)
##    and make sure the shader doesn't clamp the uv to 0..1 before sampling.
##
## Call BiomeTint.setup() once the generator exists (see world.gd). Do it again if you make a new generator.

const TEX_SIZE := 512

static var _image: Image
static var _texture: ImageTexture
static var _gen: TerrainGenerator


## Temperature and rainfall (both 0..1) for a block column.
## If your TerrainGenerator ever gets its own climate_at(x, z) -> Vector2 (say, when you add more biomes), that wins.
static func climate_at(gen: TerrainGenerator, x: int, z: int) -> Vector2:
	if gen.has_method("climate_at"):
		return gen.climate_at(x, z)
	var t: float = gen._temperature.get_noise_2d(x, z)    # -1..1, same noise biome_at() uses
	var m: float = gen._moisture.get_noise_2d(x, z)
	# Chosen so your biomes land on Minecraft's: typical plains (t~0, m~0) = plains green #91BD59,
	# forest = deeper green, below the snow line = cold grey-green, hot and dry = yellow desert grass.
	var temperature := clampf(0.8 + (t * 2.0 if t < 0.0 else t * 0.6), 0.0, 1.0)
	var rainfall := clampf(0.4 + m, 0.0, 1.0)
	return Vector2(temperature, rainfall)


## Write the climate of one chunk's columns into the texture. Called every time a chunk loads.
static func bake_chunk(chunk: Vector2i) -> void:
	if _image == null or _gen == null:
		return
	var x0 := chunk.x * TerrainGenerator.CHUNK_SIZE
	var z0 := chunk.y * TerrainGenerator.CHUNK_SIZE
	for x in range(x0, x0 + TerrainGenerator.CHUNK_SIZE):
		for z in range(z0, z0 + TerrainGenerator.CHUNK_SIZE):
			var c := climate_at(_gen, x, z)
			_image.set_pixel(posmod(x, TEX_SIZE), posmod(z, TEX_SIZE), Color(c.x, c.y, 0.0))
	_texture.update(_image)


## Make an empty climate texture and give it to every tint material found in these MeshLibraries.
## Returns how many materials were set up (0 means no material is using a tint shader yet).
## The texture fills in as chunks load, so call this BEFORE the first chunk is generated.
static func setup(gen: TerrainGenerator, libraries: Array) -> int:
	_gen = gen
	_image = Image.create(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RG8)
	_texture = ImageTexture.create_from_image(_image)
	var done := {}
	for lib: MeshLibrary in libraries:
		for id in lib.get_item_list():
			var mesh := lib.get_item_mesh(id)
			if mesh == null:
				continue
			for s in mesh.get_surface_count():
				var mat := mesh.surface_get_material(s) as ShaderMaterial
				if mat != null and not done.has(mat) and apply(mat):
					done[mat] = true
	if done.is_empty():
		push_warning("BiomeTint: no material uses a tint shader yet (tinted_grass_block / tinted_transparent / tinted_greenery), so nothing is being tinted.")
	return done.size()


## Give one material the climate texture. Does nothing (returns false) if its shader isn't a tint shader.
## Handy for materials made later, like on a mob or a dropped item.
static func apply(mat: ShaderMaterial) -> bool:
	if _texture == null or mat.shader == null:
		return false
	var uses_it := false
	for u: Dictionary in mat.shader.get_shader_uniform_list():
		if u["name"] == "climate_map":
			uses_it = true
	if not uses_it:
		return false
	mat.set_shader_parameter("climate_map", _texture)
	mat.set_shader_parameter("climate_origin", Vector2.ZERO)
	mat.set_shader_parameter("climate_size", Vector2(TEX_SIZE, TEX_SIZE))
	return true
