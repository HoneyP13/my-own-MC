class_name BlockState

## Tracks the age of plants to handle growth and of fire to handle spread.
@export var age: int
## Whether the tripwire hook is connected to a valid tripwire circuit or not.
## For hanging signs, whether the sign is hanging from a single point or not.
@export var attached: bool
## How this block is attached to the block it is on.
@export_flags("floor", "ceiling", "single_wall", "double_wall") var attachment
## What axis the block is oriented to.
@export_enum("X","Y","Z") var axis = "Y"
## Whether this block contains any berries.
@export var berries: bool
## The number of bites taken from the cake.
@export_range(0, 6, 1) var bites: int
## Whether a sculk catalyst is currently blooming.
@export var bloom: bool
## Whether this scaffolding is floating, or whether a pale moss carpet is only showing the upper vines.
## On a piece of scaffolding, if bottom is set to true, the model changes to show an otherwise-unseen bottom face.
## On an instance of pale moss carpet, if bottom is set to true, the model changes to show only the "vines" creeping up adjacent blocks.
@export var bottom: bool
## Whether this shrieker can summon a warden if triggered.
## Shriekers placed by the player are set to false, whereas shriekers generated naturally are set to true.
@export var can_summon: bool
## How many candles are contained within this block.
@export_range(1, 4, 1) var candles: int
## Tracks the remaining uses of respawn anchors.
@export_range(0, 4, 1) var state_value: int
## Whether or not the command block is conditional.
@export var conditional: bool
## The pose of a copper golem statue.
@export_flags("standing", "sitting", "running", "star") var copper_golem_pose
## Whether or not a decorated pot produces shattering sound when broken.
@export var cracked: bool
## 
## 
## 
## 




@export_category("face")
@export_flags("ceiling", "floor", "wall") var allowed_face_values
@export_enum("ceiling", "floor", "wall") var default_face_value
@export_category("facing")
@export_flags("east", "north", "south", "west") var allowed_facing_values
@export_enum("east", "north", "south", "west") var default_facing_value
@export_category("half")
@export_flags("lower", "upper") var allowed_half_values
@export_enum("lower", "upper") var default_half_value
@export_category("hinge")
@export_flags("left", "right") var allowed_hinge_values
@export_enum("left", "right") var default_hinge_value
@export_category("open")
@export_flags("true", "false") var allowed_open_values
@export_enum("true", "false") var default_open_value
@export_category("powered")
@export_flags("true", "false") var allowed_powered_values
@export_enum("true", "false") var default_powered_value
