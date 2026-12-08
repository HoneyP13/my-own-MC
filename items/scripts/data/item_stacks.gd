class_name ItemStacks
extends RefCounted
## Components on a single STACK. A stack in this game is a Dictionary {"id": ..., "count": ...}; this adds an optional
## "components" entry holding only the components that differ from the item's defaults, already turned into plain
## Dictionaries so a stack still saves with store_var.
##
##   var dmg := ItemStacks.get_component(stack, def, DamageComponent) as DamageComponent
##   dmg.damage += 1
##   ItemStacks.set_component(stack, dmg)
##
## get_component() looks at the stack first, then at the ItemDef's defaults. Two stacks only merge when
## ItemStacks.same_kind() says so, which includes having the same components.

static var _ids := {}   # Script -> component id


static func id_of(type: Script) -> StringName:
	if not _ids.has(type):
		_ids[type] = (type.new() as ItemComponent).get_id()
	return _ids[type]


## `def` is the stack's ItemDef (Registry.get_item(stack.id)); it supplies the default when the stack has no copy.
static func get_component(stack: Dictionary, def: ItemDef, type: Script) -> ItemComponent:
	var id := id_of(type)
	var patches: Dictionary = stack.get("components", {})
	if patches.has(id):
		var v: Variant = patches[id]
		return ComponentData.from_dict(v) as ItemComponent if v != null else null   # null = removed on this stack
	return def.get_component(type) if def != null else null


static func set_component(stack: Dictionary, component: ItemComponent) -> void:
	if not stack.has("components"):
		stack["components"] = {}
	stack["components"][component.get_id()] = component.to_dict()


## Remove a component from THIS stack even if the item has it by default.
static func remove_component(stack: Dictionary, type: Script) -> void:
	if not stack.has("components"):
		stack["components"] = {}
	stack["components"][id_of(type)] = null


## Forget this stack's own copy so the item's default applies again.
static func reset_component(stack: Dictionary, type: Script) -> void:
	if stack.has("components"):
		stack["components"].erase(id_of(type))
		if stack["components"].is_empty():
			stack.erase("components")


## Stacks can be merged only if they are the same item with the same component changes.
static func same_kind(a: Dictionary, b: Dictionary) -> bool:
	return a.get("id") == b.get("id") and a.get("components", {}) == b.get("components", {})
