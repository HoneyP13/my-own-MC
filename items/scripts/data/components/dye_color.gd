class_name DyeColor
extends RefCounted
## The sixteen dye names. Components store the NAME ("light_blue") instead of a number, so a saved file still
## means the same thing if the list ever changes. Use @export_enum with this exact list on any field that holds one.

const NAMES: Array[String] = ["white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray",
	"light_gray", "cyan", "purple", "blue", "brown", "green", "red", "black"]
