# scripts/data/block_def.gd
class_name BlockDef
extends Resource

@export var id: StringName
@export var mesh_name: String       # the item name inside terrain_mesh_library
@export var drop_min: int = 1
@export var drop_max: int = 1
@export var drop_id: StringName     # an ItemDef id; empty = drops nothing
@export var drop_chance: int = 100
@export var drop_id_2: StringName
@export var drop_chance_2: int
@export var min_exp: int = 0
@export var max_exp: int = 0
@export var hardness: float = 1.0      # seconds to break bare-handed; -1 = unbreakable
@export var tool_kind: StringName      # &"pickaxe", &"axe", &"shovel", or empty
@export var req_tier: StringName
@export var blast_resistance: float = 0
@export var luminous: int = 0
@export var transparent: bool = false
@export var flammable: bool = false
@export var ignite_odds: int = 0
@export var burn_odds: int = 0
@export var waterloggable: bool = false
@export var needs_silk_touch: bool = false # to drop itself
@export var kind: StringName                      # &"door", &"slab", &"fence"... resolved once, not parsed from the id
@export var full_cube: bool = true                # occludes neighbours, fences connect to it
@export var collides: bool = true                 # false: cobweb, flowers, powder snow
@export var move_factor: Vector3 = Vector3.ONE    # cobweb ~(0.25, 0.05, 0.25), powder snow ~(0.9, 1.5, 0.9); tune by feel
@export var damage_on_touch: float = 0.0          # cactus, magma, sweet berries
@export var climbable: bool = false
@export var sound: StringName = &"stone"   # &"stone", &"wood", &"grass", &"gravel", &"sand", &"glass"...
