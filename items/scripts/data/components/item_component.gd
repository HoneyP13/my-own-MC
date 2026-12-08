class_name ItemComponent
extends ComponentData
## One piece of behaviour or data on an item, in the style of Java's data components ("tool", "food", "consumable"...).
## An ItemDef holds the DEFAULT components of an item type; a single stack can carry its own copies on top
## (see ItemStacks). To add a component: make a script that extends this, give it @export fields, and override
## get_id(). It then shows up in the inspector's "Components" list by itself.


## The name this component has in a stack's saved data. Override in every component.
func get_id() -> StringName:
	return &""
