class_name BannerLayer
extends ComponentData
## One coloured pattern on a banner.

@export_custom(PROPERTY_HINT_ENUM_SUGGESTION, "base,square_bottom_left,square_bottom_right,square_top_left,square_top_right,stripe_bottom,stripe_top,stripe_left,stripe_right,stripe_center,stripe_middle,stripe_downright,stripe_downleft,small_stripes,cross,straight_cross,triangle_bottom,triangle_top,triangles_bottom,triangles_top,diagonal_left,diagonal_right,diagonal_up_left,diagonal_up_right,circle,rhombus,half_vertical,half_horizontal,half_vertical_right,half_horizontal_bottom,border,curly_border,gradient,gradient_up,bricks,globe,creeper,skull,flower,mojang,piglin,flow,guster") var pattern: StringName
@export_enum("white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray", "light_gray", "cyan", "purple", "blue", "brown", "green", "red", "black") var color: String = "white"
