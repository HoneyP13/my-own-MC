class_name ToolRule
extends ComponentData
## One line of a tool's rules: "for THESE blocks, mine at THIS speed / count as the right tool for drops".
## It is a record inside ToolComponent.rules, so a tool can have as many lines as it needs (a pickaxe has one for
## stone-like blocks, an axe one for wood, a sword one for cobwebs...). The first line that matches and has the
## value set wins, the same way Java resolves them.

## Block ids (&"cobweb") and/or block tags (&"#mineable/pickaxe").
@export var blocks: Array[StringName]
## Mining speed on these blocks. Negative = not set here, so the tool's default speed is used.
@export var speed: float = -1.0
## Does this tool make these blocks drop their items? "unset" = this line doesn't say.
@export_enum("unset", "yes", "no") var correct_for_drops: String = "unset"


func matches(block_id: StringName, block_tags: Array = []) -> bool:
	for b in blocks:
		if b == block_id:
			return true
		if String(b).begins_with("#") and b in block_tags:
			return true
	return false
