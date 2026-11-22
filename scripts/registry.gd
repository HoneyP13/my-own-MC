# scripts/registry.gd
extends Node

const RECIPES := [
	{"result": &"oak_planks", "count": 4, "ingredients": {ItemDef.Tag.OAK_LOGS: 1}},
	{"result": &"birch_planks", "count": 4, "ingredients": {ItemDef.Tag.BIRCH_LOGS: 1}},
	{"result": &"spruce_planks", "count": 4, "ingredients": {ItemDef.Tag.SPRUCE_LOGS: 1}},
	{"result": &"acacia_planks", "count": 4, "ingredients": {ItemDef.Tag.ACACIA_LOGS: 1}},
	{"result": &"jungle_planks", "count": 4, "ingredients": {ItemDef.Tag.JUNGLE_LOGS: 1}},
	{"result": &"dark_oak_planks", "count": 4, "ingredients": {ItemDef.Tag.DARK_OAK_LOGS: 1}},
	{"result": &"mangrove_planks", "count": 4, "ingredients": {ItemDef.Tag.MANGROVE_LOGS: 1}},
	{"result": &"cherry_planks", "count": 4, "ingredients": {ItemDef.Tag.CHERRY_LOGS: 1}},
	{"result": &"pale_oak_planks", "count": 4, "ingredients": {ItemDef.Tag.PALE_OAK_LOGS: 1}},
	{"result": &"poplar_planks", "count": 4, "ingredients": {ItemDef.Tag.POPLAR_LOGS: 1}},
	{"result": &"bamboo_planks", "count": 4, "ingredients": {ItemDef.Tag.BAMBOO_BLOCKS: 1}},
	{"result": &"crimson_planks", "count": 4, "ingredients": {ItemDef.Tag.CRIMSON_STEMS: 1}},
	{"result": &"warped_planks", "count": 4, "ingredients": {ItemDef.Tag.WARPED_STEMS: 1}},
	{"result": &"red_wool", "count": 1, "ingredients": {ItemDef.Tag.WOOL: 1, &"red_dye": 1}},
	{"result": &"green_wool", "count": 1, "ingredients": {ItemDef.Tag.WOOL: 1, &"green_dye": 1}},
	{"result": &"blue_wool", "count": 1, "ingredients": {ItemDef.Tag.WOOL: 1, &"blue_dye": 1}},
	{"result": &"cyan_wool", "count": 1, "ingredients": {ItemDef.Tag.WOOL: 1, &"cyan_dye": 1}},
	{"result": &"magenta_wool", "count": 1, "ingredients": {ItemDef.Tag.WOOL: 1, &"magenta_dye": 1}},
	{"result": &"yellow_wool", "count": 1, "ingredients": {ItemDef.Tag.WOOL: 1, &"yellow_dye": 1}},
	{"result": &"black_wool", "count": 1, "ingredients": {ItemDef.Tag.WOOL: 1, &"black_dye": 1}},
	{"result": &"gray_wool", "count": 1, "ingredients": {ItemDef.Tag.WOOL: 1, &"gray_dye": 1}},
	{"result": &"light_gray_wool", "count": 1, "ingredients": {ItemDef.Tag.WOOL: 1, &"light_gray_dye": 1}},
	{"result": &"white_wool", "count": 1, "ingredients": {&"string": 4}},
	{"result": &"orange_wool", "count": 1, "ingredients": {ItemDef.Tag.WOOL: 1, &"orange_dye": 1}},
	{"result": &"pink_wool", "count": 1, "ingredients": {ItemDef.Tag.WOOL: 1, &"pink_dye": 1}},
	{"result": &"light_blue_wool", "count": 1, "ingredients": {ItemDef.Tag.WOOL: 1, &"light_blue_dye": 1}},
	{"result": &"brown_wool", "count": 1, "ingredients": {ItemDef.Tag.WOOL: 1, &"brown_dye": 1}},
	{"result": &"pink_dye", "count": 2, "ingredients": {&"red_dye": 1, &"white_dye": 1}},
	{"result": &"orange_dye", "count": 2, "ingredients": {&"red_dye": 1, &"yellow_dye": 1}},
	{"result": &"light_blue_dye", "count": 2, "ingredients": {&"blue_dye": 1, &"white_dye": 1}},
	{"result": &"light_gray_dye", "count": 2, "ingredients": {&"gray_dye": 1, &"white_dye": 1}},
	{"result": &"gray_dye", "count": 2, "ingredients": {&"black_dye": 1, &"white_dye": 1}},
	{"result": &"lime_dye", "count": 2, "ingredients": {&"green_dye": 1, &"white_dye": 1}},
	{"result": &"light_blue_dye", "count": 2, "ingredients": {&"blue_dye": 1, &"white_dye": 1}},
	{"result": &"cyan_dye", "count": 2, "ingredients": {&"blue_dye": 1, &"green_dye": 1}},
	{"result": &"magenta_dye", "count": 2, "ingredients": {&"pink_dye": 1, &"purple_dye": 1}},
	{"result": &"stick", "count": 4, "ingredients": {ItemDef.Tag.PLANKS: 2}},
	{"result": &"stick", "count": 1, "ingredients": {&"bamboo": 2}},
	{"result": &"torch", "count": 4, "ingredients": {ItemDef.Tag.COALS: 1, &"stick": 1}},
	{"result": &"snow_block", "count": 1, "ingredients": {&"snowball": 4}},
	{"result": &"crafting_table", "count": 1, "ingredients": {ItemDef.Tag.PLANKS: 4}},
	{"result": &"wooden_pickaxe", "count": 1, "ingredients": [{ItemDef.Tag.WOODEN_TOOL_MATERIALS: 1}, {ItemDef.Tag.WOODEN_TOOL_MATERIALS: 1}, {ItemDef.Tag.WOODEN_TOOL_MATERIALS: 1,}, null, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"wooden_axe", "count": 1, "ingredients": [{ItemDef.Tag.WOODEN_TOOL_MATERIALS: 1}, {ItemDef.Tag.WOODEN_TOOL_MATERIALS: 1}, null, {ItemDef.Tag.WOODEN_TOOL_MATERIALS: 1}, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"wooden_shovel", "count": 1, "ingredients": [null, {ItemDef.Tag.WOODEN_TOOL_MATERIALS: 1}, null, null, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"wooden_sword", "count": 1, "ingredients": [null, {ItemDef.Tag.WOODEN_TOOL_MATERIALS: 1}, null, null, {ItemDef.Tag.WOODEN_TOOL_MATERIALS: 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"oak_wood", "count": 3, "ingredients": {ItemDef.Tag.OAK_LOGS: 4}},
	{"result": &"dark_oak_wood", "count": 3, "ingredients": {ItemDef.Tag.DARK_OAK_LOGS: 4}},
	{"result": &"pale_oak_wood", "count": 3, "ingredients": {ItemDef.Tag.PALE_OAK_LOGS: 4}},
	{"result": &"poplar_wood", "count": 3, "ingredients": {ItemDef.Tag.POPLAR_LOGS: 4}},
	{"result": &"cherry_wood", "count": 3, "ingredients": {ItemDef.Tag.CHERRY_LOGS: 4}},
	{"result": &"jungle_wood", "count": 3, "ingredients": {ItemDef.Tag.JUNGLE_LOGS: 4}},
	{"result": &"mangrove_wood", "count": 3, "ingredients": {ItemDef.Tag.MANGROVE_LOGS: 4}},
	{"result": &"spruce_wood", "count": 3, "ingredients": {ItemDef.Tag.SPRUCE_LOGS: 4}},
	{"result": &"acacia_wood", "count": 3, "ingredients": {ItemDef.Tag.ACACIA_LOGS: 4}},
	{"result": &"crimson_hyphae", "count": 3, "ingredients": {ItemDef.Tag.CRIMSON_STEMS: 4}},
	{"result": &"warped_hyphae", "count": 3, "ingredients": {ItemDef.Tag.WARPED_STEMS: 4}},
	{"result": &"wooden_hoe", "count": 1, "ingredients": [null, {ItemDef.Tag.WOODEN_TOOL_MATERIALS: 1}, {ItemDef.Tag.WOODEN_TOOL_MATERIALS: 1}, null, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"redstone_torch", "count": 1, "ingredients": {&"redstone_dust": 1, &"stick": 1}},
	{"result": &"furnace", "count": 1, "ingredients": [{ItemDef.Tag.STONE_CRAFTING_MATERIALS: 1}, {ItemDef.Tag.STONE_CRAFTING_MATERIALS: 1}, {ItemDef.Tag.STONE_CRAFTING_MATERIALS: 1}, {ItemDef.Tag.STONE_CRAFTING_MATERIALS: 1}, null, {ItemDef.Tag.STONE_CRAFTING_MATERIALS: 1}, {ItemDef.Tag.STONE_CRAFTING_MATERIALS: 1}, {ItemDef.Tag.STONE_CRAFTING_MATERIALS: 1}, {ItemDef.Tag.STONE_CRAFTING_MATERIALS: 1}]},
	{"result": &"hay_bale", "count": 1, "ingredients": [{&"wheat": 1}, {&"wheat": 1}, {&"wheat": 1}, {&"wheat": 1}, {&"wheat": 1}, {&"wheat": 1}, {&"wheat": 1}, {&"wheat": 1}, {&"wheat": 1}]},
	{"result": &"redstone_block", "count": 1, "ingredients": [{&"redstone_dust": 1}, {&"redstone_dust": 1}, {&"redstone_dust": 1}, {&"redstone_dust": 1}, {&"redstone_dust": 1}, {&"redstone_dust": 1}, {&"redstone_dust": 1}, {&"redstone_dust": 1}, {&"redstone_dust": 1}]},
	{"result": &"white_bed", "count": 1, "ingredients": [{&"white_wool": 1}, {&"white_wool": 1}, {&"white_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"light_gray_bed", "count": 1, "ingredients": [{&"light_gray_wool": 1}, {&"light_gray_wool": 1}, {&"light_gray_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"gray_bed", "count": 1, "ingredients": [{&"gray_wool": 1}, {&"gray_wool": 1}, {&"gray_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"black_bed", "count": 1, "ingredients": [{&"black_wool": 1}, {&"black_wool": 1}, {&"black_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"brown_bed", "count": 1, "ingredients": [{&"brown_wool": 1}, {&"brown_wool": 1}, {&"brown_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"pink_bed", "count": 1, "ingredients": [{&"pink_wool": 1}, {&"pink_wool": 1}, {&"pink_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"magenta_bed", "count": 1, "ingredients": [{&"magenta_wool": 1}, {&"magenta_wool": 1}, {&"magenta_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"red_bed", "count": 1, "ingredients": [{&"red_wool": 1}, {&"red_wool": 1}, {&"red_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"orange_bed", "count": 1, "ingredients": [{&"orange_wool": 1}, {&"orange_wool": 1}, {&"orange_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"yellow_bed", "count": 1, "ingredients": [{&"yellow_wool": 1}, {&"yellow_wool": 1}, {&"yellow_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"lime_bed", "count": 1, "ingredients": [{&"lime_wool": 1}, {&"lime_wool": 1}, {&"lime_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"green_bed", "count": 1, "ingredients": [{&"green_wool": 1}, {&"green_wool": 1}, {&"green_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"cyan_bed", "count": 1, "ingredients": [{&"cyan_wool": 1}, {&"cyan_wool": 1}, {&"cyan_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"light_blue_bed", "count": 1, "ingredients": [{&"light_blue_wool": 1}, {&"light_blue_wool": 1}, {&"light_blue_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"blue_bed", "count": 1, "ingredients": [{&"blue_wool": 1}, {&"blue_wool": 1}, {&"blue_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"purple_bed", "count": 1, "ingredients": [{&"purple_wool": 1}, {&"purple_wool": 1}, {&"purple_wool": 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}, {ItemDef.Tag.PLANKS: 1}]},
	{"result": &"bread", "count": 1, "ingredients": [{&"wheat": 1}, {&"wheat": 1}, {&"wheat": 1}]},
	{"result": &"diamond_block", "count": 1, "ingredients": [{&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}]},
	{"result": &"coal_block", "count": 1, "ingredients": [{&"coal": 1}, {&"coal": 1}, {&"coal": 1}, {&"coal": 1}, {&"coal": 1}, {&"coal": 1}, {&"coal": 1}, {&"coal": 1}, {&"coal": 1}]},
	{"result": &"oak_fence", "count": 3, "ingredients": [{&"oak_planks": 1}, {&"stick": 1}, {&"oak_planks": 1}, {&"oak_planks": 1}, {&"stick": 1}, {&"oak_planks": 1}]},
	{"result": &"spruce_fence", "count": 3, "ingredients": [{&"spruce_planks": 1}, {&"stick": 1}, {&"spruce_planks": 1}, {&"spruce_planks": 1}, {&"stick": 1}, {&"spruce_planks": 1}]},
	{"result": &"birch_fence", "count": 3, "ingredients": [{&"birch_planks": 1}, {&"stick": 1}, {&"birch_planks": 1}, {&"birch_planks": 1}, {&"stick": 1}, {&"birch_planks": 1}]},
	{"result": &"jungle_fence", "count": 3, "ingredients": [{&"jungle_planks": 1}, {&"stick": 1}, {&"jungle_planks": 1}, {&"jungle_planks": 1}, {&"stick": 1}, {&"jungle_planks": 1}]},
	{"result": &"acacia_fence", "count": 3, "ingredients": [{&"acacia_planks": 1}, {&"stick": 1}, {&"acacia_planks": 1}, {&"acacia_planks": 1}, {&"stick": 1}, {&"acacia_planks": 1}]},
	{"result": &"dark_oak_fence", "count": 3, "ingredients": [{&"dark_oak_planks": 1}, {&"stick": 1}, {&"dark_oak_planks": 1}, {&"dark_oak_planks": 1}, {&"stick": 1}, {&"dark_oak_planks": 1}]},
	{"result": &"mangrove_fence", "count": 3, "ingredients": [{&"mangrove_planks": 1}, {&"stick": 1}, {&"mangrove_planks": 1}, {&"mangrove_planks": 1}, {&"stick": 1}, {&"mangrove_planks": 1}]},
	{"result": &"cherry_fence", "count": 3, "ingredients": [{&"cherry_planks": 1}, {&"stick": 1}, {&"cherry_planks": 1}, {&"cherry_planks": 1}, {&"stick": 1}, {&"cherry_planks": 1}]},
	{"result": &"pale_oak_fence", "count": 3, "ingredients": [{&"pale_oak_planks": 1}, {&"stick": 1}, {&"pale_oak_planks": 1}, {&"pale_oak_planks": 1}, {&"stick": 1}, {&"pale_oak_planks": 1}]},
	{"result": &"poplar_fence", "count": 3, "ingredients": [{&"poplar_planks": 1}, {&"stick": 1}, {&"poplar_planks": 1}, {&"poplar_planks": 1}, {&"stick": 1}, {&"poplar_planks": 1}]},
	{"result": &"bamboo_fence", "count": 3, "ingredients": [{&"bamboo_planks": 1}, {&"stick": 1}, {&"bamboo_planks": 1}, {&"bamboo_planks": 1}, {&"stick": 1}, {&"bamboo_planks": 1}]},
	{"result": &"crimson_fence", "count": 3, "ingredients": [{&"crimson_planks": 1}, {&"stick": 1}, {&"crimson_planks": 1}, {&"crimson_planks": 1}, {&"stick": 1}, {&"crimson_planks": 1}]},
	{"result": &"warped_fence", "count": 3, "ingredients": [{&"warped_planks": 1}, {&"stick": 1}, {&"warped_planks": 1}, {&"warped_planks": 1}, {&"stick": 1}, {&"warped_planks": 1}]},
	{"result": &"oak_fence_gate", "count": 1, "ingredients": [{&"stick": 1}, {&"oak_planks": 1}, {&"stick": 1}, {&"stick": 1}, {&"oak_planks": 1}, {&"stick": 1}]},
	{"result": &"spruce_fence_gate", "count": 1, "ingredients": [{&"stick": 1}, {&"spruce_planks": 1}, {&"stick": 1}, {&"stick": 1}, {&"spruce_planks": 1}, {&"stick": 1}]},
	{"result": &"birch_fence_gate", "count": 1, "ingredients": [{&"stick": 1}, {&"birch_planks": 1}, {&"stick": 1}, {&"stick": 1}, {&"birch_planks": 1}, {&"stick": 1}]},
	{"result": &"jungle_fence_gate", "count": 1, "ingredients": [{&"stick": 1}, {&"jungle_planks": 1}, {&"stick": 1}, {&"stick": 1}, {&"jungle_planks": 1}, {&"stick": 1}]},
	{"result": &"acacia_fence_gate", "count": 1, "ingredients": [{&"stick": 1}, {&"acacia_planks": 1}, {&"stick": 1}, {&"stick": 1}, {&"acacia_planks": 1}, {&"stick": 1}]},
	{"result": &"dark_oak_fence_gate", "count": 1, "ingredients": [{&"stick": 1}, {&"dark_oak_planks": 1}, {&"stick": 1}, {&"stick": 1}, {&"dark_oak_planks": 1}, {&"stick": 1}]},
	{"result": &"mangrove_fence_gate", "count": 1, "ingredients": [ {&"stick": 1}, {&"mangrove_planks": 1}, {&"stick": 1}, {&"stick": 1}, {&"mangrove_planks": 1}, {&"stick": 1}]},
	{"result": &"cherry_fence_gate", "count": 1, "ingredients": [{&"stick": 1}, {&"cherry_planks": 1}, {&"stick": 1}, {&"stick": 1}, {&"cherry_planks": 1}, {&"stick": 1}]},
	{"result": &"pale_oak_fence_gate", "count": 1, "ingredients": [{&"stick": 1}, {&"pale_oak_planks": 1}, {&"stick": 1}, {&"stick": 1}, {&"pale_oak_planks": 1}, {&"stick": 1}]},
	{"result": &"poplar_fence_gate", "count": 1, "ingredients": [{&"stick": 1}, {&"poplar_planks": 1}, {&"stick": 1}, {&"stick": 1}, {&"poplar_planks": 1}, {&"stick": 1}]},
	{"result": &"bamboo_fence_gate", "count": 1, "ingredients": [{&"stick": 1}, {&"bamboo_planks": 1}, {&"stick": 1}, {&"stick": 1}, {&"bamboo_planks": 1}, {&"stick": 1}]},
	{"result": &"crimson_fence_gate", "count": 1, "ingredients": [{&"stick": 1}, {&"crimson_planks": 1}, {&"stick": 1}, {&"stick": 1}, {&"crimson_planks": 1}, {&"stick": 1}]},
	{"result": &"warped_fence_gate", "count": 1, "ingredients": [{&"stick": 1}, {&"warped_planks": 1}, {&"stick": 1}, {&"stick": 1}, {&"warped_planks": 1}, {&"stick": 1}]},
	{"result": &"lever", "count": 1, "ingredients": {&"stick": 1, ItemDef.Tag.STONE_CRAFTING_MATERIALS: 1}},
	{"result": &"stone_pickaxe", "count": 1, "ingredients": [{ItemDef.Tag.STONE_TOOL_MATERIALS: 1}, {ItemDef.Tag.STONE_TOOL_MATERIALS: 1}, {ItemDef.Tag.STONE_TOOL_MATERIALS: 1,}, null, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"stone_shovel", "count": 1, "ingredients": [null, {ItemDef.Tag.STONE_TOOL_MATERIALS: 1}, null, null, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"stone_sword", "count": 1, "ingredients": [null, {ItemDef.Tag.STONE_TOOL_MATERIALS: 1}, null, null, {ItemDef.Tag.STONE_TOOL_MATERIALS: 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"stone_axe", "count": 1, "ingredients": [{ItemDef.Tag.STONE_TOOL_MATERIALS: 1}, {ItemDef.Tag.STONE_TOOL_MATERIALS: 1}, null, {ItemDef.Tag.STONE_TOOL_MATERIALS: 1}, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"stone_hoe", "count": 1, "ingredients": [null, {ItemDef.Tag.STONE_TOOL_MATERIALS: 1}, {ItemDef.Tag.STONE_TOOL_MATERIALS: 1}, null, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"iron_pickaxe", "count": 1, "ingredients": [{ItemDef.Tag.IRON_TOOL_MATERIALS: 1}, {ItemDef.Tag.IRON_TOOL_MATERIALS: 1}, {ItemDef.Tag.IRON_TOOL_MATERIALS: 1,}, null, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"iron_shovel", "count": 1, "ingredients": [null, {ItemDef.Tag.IRON_TOOL_MATERIALS: 1}, null, null, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"iron_sword", "count": 1, "ingredients": [null, {ItemDef.Tag.IRON_TOOL_MATERIALS: 1}, null, null, {ItemDef.Tag.IRON_TOOL_MATERIALS: 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"iron_axe", "count": 1, "ingredients": [{ItemDef.Tag.IRON_TOOL_MATERIALS: 1}, {ItemDef.Tag.IRON_TOOL_MATERIALS: 1}, null, {ItemDef.Tag.IRON_TOOL_MATERIALS: 1}, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"iron_hoe", "count": 1, "ingredients": [null, {ItemDef.Tag.IRON_TOOL_MATERIALS: 1}, {ItemDef.Tag.IRON_TOOL_MATERIALS: 1}, null, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"golden_pickaxe", "count": 1, "ingredients": [{ItemDef.Tag.GOLD_TOOL_MATERIALS: 1}, {ItemDef.Tag.GOLD_TOOL_MATERIALS: 1}, {ItemDef.Tag.GOLD_TOOL_MATERIALS: 1,}, null, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"golden_shovel", "count": 1, "ingredients": [null, {ItemDef.Tag.GOLD_TOOL_MATERIALS: 1}, null, null, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"golden_sword", "count": 1, "ingredients": [null, {ItemDef.Tag.GOLD_TOOL_MATERIALS: 1}, null, null, {ItemDef.Tag.GOLD_TOOL_MATERIALS: 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"golden_axe", "count": 1, "ingredients": [{ItemDef.Tag.GOLD_TOOL_MATERIALS: 1}, {ItemDef.Tag.GOLD_TOOL_MATERIALS: 1}, null, {ItemDef.Tag.GOLD_TOOL_MATERIALS: 1}, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"golden_hoe", "count": 1, "ingredients": [null, {ItemDef.Tag.GOLD_TOOL_MATERIALS: 1}, {ItemDef.Tag.GOLD_TOOL_MATERIALS: 1}, null, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"diamond_pickaxe", "count": 1, "ingredients": [{ItemDef.Tag.DIAMOND_TOOL_MATERIALS: 1}, {ItemDef.Tag.DIAMOND_TOOL_MATERIALS: 1}, {ItemDef.Tag.DIAMOND_TOOL_MATERIALS: 1,}, null, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"diamond_shovel", "count": 1, "ingredients": [null, {ItemDef.Tag.DIAMOND_TOOL_MATERIALS: 1}, null, null, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"diamond_sword", "count": 1, "ingredients": [null, {ItemDef.Tag.DIAMOND_TOOL_MATERIALS: 1}, null, null, {ItemDef.Tag.DIAMOND_TOOL_MATERIALS: 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"diamond_axe", "count": 1, "ingredients": [{ItemDef.Tag.DIAMOND_TOOL_MATERIALS: 1}, {ItemDef.Tag.DIAMOND_TOOL_MATERIALS: 1}, null, {ItemDef.Tag.DIAMOND_TOOL_MATERIALS: 1}, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"diamond_hoe", "count": 1, "ingredients": [null, {ItemDef.Tag.DIAMOND_TOOL_MATERIALS: 1}, {ItemDef.Tag.DIAMOND_TOOL_MATERIALS: 1}, null, {&"stick": 1,}, null, null, {&"stick": 1,}, null]},
	{"result": &"fishing_rod", "count": 1, "ingredients": [{&"stick": 1}, null, null, {&"string": 1}, {&"stick": 1}, null, {&"string": 1}, null, {&"stick": 1}]},
	{"result": &"flint_and_steel", "count": 1, "ingredients": {&"flint": 1, &"iron_ingot": 1}},
	{"result": &"leather_helmet", "count": 1, "ingredients": [{&"leather": 1}, {&"leather": 1}, {&"leather": 1}, {&"leather": 1}, null, {&"leather": 1}]},
	{"result": &"leather_chestplate", "count": 1, "ingredients": [{&"leather": 1}, null, {&"leather": 1}, {&"leather": 1}, {&"leather": 1}, {&"leather": 1}, {&"leather": 1}, {&"leather": 1}, {&"leather": 1}]},
	{"result": &"leather_leggings", "count": 1, "ingredients": [{&"leather": 1}, {&"leather": 1}, {&"leather": 1}, {&"leather": 1}, null, {&"leather": 1}, {&"leather": 1}, null, {&"leather": 1}]},
	{"result": &"leather_boots", "count": 1, "ingredients": [{&"leather": 1}, null, {&"leather": 1}, {&"leather": 1}, null, {&"leather": 1}]},
	{"result": &"iron_helmet", "count": 1, "ingredients": [{&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}, null, {&"iron_ingot": 1}]},
	{"result": &"iron_chestplate", "count": 1, "ingredients": [{&"iron_ingot": 1}, null, {&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}]},
	{"result": &"iron_leggings", "count": 1, "ingredients": [{&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}, null, {&"iron_ingot": 1}, {&"iron_ingot": 1}, null, {&"iron_ingot": 1}]},
	{"result": &"iron_boots", "count": 1, "ingredients": [{&"iron_ingot": 1}, null, {&"iron_ingot": 1}, {&"iron_ingot": 1}, null, {&"iron_ingot": 1}]},
	{"result": &"golden_helmet", "count": 1, "ingredients": [{&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, null, {&"gold_ingot": 1}]},
	{"result": &"golden_chestplate", "count": 1, "ingredients": [{&"gold_ingot": 1}, null, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}]},
	{"result": &"golden_leggings", "count": 1, "ingredients": [{&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, null, {&"gold_ingot": 1}, {&"gold_ingot": 1}, null, {&"gold_ingot": 1}]},
	{"result": &"golden_boots", "count": 1, "ingredients": [{&"gold_ingot": 1}, null, {&"gold_ingot": 1}, {&"gold_ingot": 1}, null, {&"gold_ingot": 1}]},
	{"result": &"diamond_helmet", "count": 1, "ingredients": [{&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}, null, {&"diamond": 1}]},
	{"result": &"diamond_chestplate", "count": 1, "ingredients": [{&"diamond": 1}, null, {&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}]},
	{"result": &"diamond_leggings", "count": 1, "ingredients": [{&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}, {&"diamond": 1}, null, {&"diamond": 1}, {&"diamond": 1}, null, {&"diamond": 1}]},
	{"result": &"diamond_boots", "count": 1, "ingredients": [{&"diamond": 1}, null, {&"diamond": 1}, {&"diamond": 1}, null, {&"diamond": 1}]},
	{"result": &"golden_apple", "count": 1, "ingredients": [{&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"apple": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}]},
	{"result": &"redstone_dust", "count": 9, "ingredients": {&"redstone_block": 1}},
	{"result": &"diamond", "count": 9, "ingredients": {&"diamond_block": 1}},
	{"result": &"gold_ingot", "count": 9, "ingredients": {&"gold_block": 1}},
	{"result": &"iron_ingot", "count": 9, "ingredients": {&"iron_block": 1}},
	{"result": &"gold_block", "count": 1, "ingredients": [{&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}, {&"gold_ingot": 1}]},
	{"result": &"iron_block", "count": 1, "ingredients": [{&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}, {&"iron_ingot": 1}]},
	{"result": &"tnt", "count": 1, "ingredients": [{&"gunpowder": 1}, {ItemDef.Tag.SAND: 1}, {&"gunpowder": 1}, {ItemDef.Tag.SAND: 1}, {&"gunpowder": 1}, {ItemDef.Tag.SAND: 1}, {&"gunpowder": 1}, {ItemDef.Tag.SAND: 1}, {&"gunpowder": 1}]},
	{"result": &"slime_block", "count": 1, "ingredients": [{&"slimeball": 1}, {&"slimeball": 1}, {&"slimeball": 1}, {&"slimeball": 1}, {&"slimeball": 1}, {&"slimeball": 1}, {&"slimeball": 1}, {&"slimeball": 1}, {&"slimeball": 1}]},
	{"result": &"melon", "count": 1, "ingredients": [{&"melon_slice": 1}, {&"melon_slice": 1}, {&"melon_slice": 1}, {&"melon_slice": 1}, {&"melon_slice": 1}, {&"melon_slice": 1}, {&"melon_slice": 1}, {&"melon_slice": 1}, {&"melon_slice": 1}]},
	{"result": &"melon_seeds", "count": 1, "ingredients": {&"melon_slice": 1}},
	{"result": &"pumpkin_seeds", "count": 1, "ingredients": {&"pumpkin": 1}},
	{"result": &"light_gray_dye", "count": 1, "ingredients": {&"white_tulip": 1}},
	{"result": &"light_blue_dye", "count": 1, "ingredients": {&"blue_orchid": 1}},
	{"result": &"red_dye", "count": 1, "ingredients": {&"beetroot": 1}},
	{"result": &"red_dye", "count": 1, "ingredients": {&"poppy": 1}},
	{"result": &"red_dye", "count": 1, "ingredients": {&"red_tulip": 1}},
	{"result": &"red_dye", "count": 2, "ingredients": {&"rose_bush": 1}},
	{"result": &"blue_dye", "count": 1, "ingredients": {&"cornflower": 1}},
	{"result": &"blue_dye", "count": 1, "ingredients": {&"lapis_lazuli": 1}},
	{"result": &"purple_dye", "count": 1, "ingredients": {&"red_dye": 1, &"blue_dye": 1}},
	{"result": &"packed_ice", "count": 1, "ingredients": [{&"ice_block": 1}, {&"ice_block": 1}, {&"ice_block": 1}, {&"ice_block": 1}, {&"ice_block": 1}, {&"ice_block": 1}, {&"ice_block": 1}, {&"ice_block": 1}, {&"ice_block": 1}]},
	{"result": &"blue_ice", "count": 1, "ingredients": [{&"packed_ice": 1}, {&"packed_ice": 1}, {&"packed_ice": 1}, {&"packed_ice": 1}, {&"packed_ice": 1}, {&"packed_ice": 1}, {&"packed_ice": 1}, {&"packed_ice": 1}, {&"packed_ice": 1}]},
	{"result": &"gold_nugget", "count": 9, "ingredients": {&"gold_ingot": 1}},
	{"result": &"gold_ingot", "count": 1, "ingredients": [{&"gold_nugget": 1}, {&"gold_nugget": 1}, {&"gold_nugget": 1}, {&"gold_nugget": 1}, {&"gold_nugget": 1}, {&"gold_nugget": 1}, {&"gold_nugget": 1}, {&"gold_nugget": 1}, {&"gold_nugget": 1}]},
	{"result": &"iron_nugget", "count": 9, "ingredients": {&"iron_ingot": 1}},
	{"result": &"iron_ingot", "count": 1, "ingredients": [{&"iron_nugget": 1}, {&"iron_nugget": 1}, {&"iron_nugget": 1}, {&"iron_nugget": 1}, {&"iron_nugget": 1}, {&"iron_nugget": 1}, {&"iron_nugget": 1}, {&"iron_nugget": 1}, {&"iron_nugget": 1}]},
	{"result": &"emerald_block", "count": 1, "ingredients": [{&"emerald": 1}, {&"emerald": 1}, {&"emerald": 1}, {&"emerald": 1}, {&"emerald": 1}, {&"emerald": 1}, {&"emerald": 1}, {&"emerald": 1}, {&"gold_ingot": 1}]},
	{"result": &"emerald", "count": 9, "ingredients": {&"emerald_block": 1}},
]
# TODO: output an empty bucket if lava bucket was used as fuel source. -> ItemDef.Tag.FURNACE_FUEL_BOTTOM_TAKEABLE
const SMELTING := {&"iron_ore": &"iron_ingot", &"gold_ore": &"gold_ingot", &"beef": &"cooked_beef", 
	&"mutton": &"cooked_mutton", &"rabbit": &"cooked_rabbit", &"salmon": &"cooked_salmon",
	&"porkchop": &"cooked_porkchop", &"chicken": &"cooked_chicken", &"cobblestone": &"stone",
	ItemDef.Tag.SMELTS_TO_GLASS: &"glass_block", &"iron_helmet": &"iron_nugget", &"iron_chestplate": &"iron_nugget",
	&"iron_leggings": &"iron_nugget", &"iron_boots": &"iron_nugget", &"golden_helmet": &"gold_nugget",
	&"golden_chestplate": &"gold_nugget", &"golden_leggings": &"gold_nugget", &"golden_boots": &"gold_nugget",
	ItemDef.Tag.LOGS_THAT_BURN: &"charcoal", &"cactus": &"green_dye", &"stone": &"smooth_stone"}
const FUEL := {&"lava_bucket": 1000.0, &"coal_block": 800.0, ItemDef.Tag.COALS: 80.0,
	ItemDef.Tag.LOGS_THAT_BURN: 15.0, ItemDef.Tag.PLANKS: 15.0, &"wooden_axe": 10.0, &"wooden_sword": 10.0,
	&"wooden_shovel": 10.0, &"wooden_hoe": 10.0, &"wooden_pickaxe": 10.0, &"crafting_table": 15.0,
	&"fishing_rod": 15.0, &"stick": 5.0}  # burn seconds
const ARMOR := {&"head": [&"leather_cap", &"iron_helmet", &"golden_helmet", &"diamond_helmet"],
	&"torso": [&"leather_tunic", &"iron_chestplate", &"golden_chestplate", &"diamond_chestplate"],
	&"legs": [&"leather_pants", &"iron_leggings", &"golden_leggings", &"diamond_leggings"],
	&"feet": [&"leather_boots", &"iron_boots", &"golden_boots", &"diamond_boots"]}
const ARMOR_SLOTS := [&"head", &"torso", &"legs", &"feet"]
## ^ no need for those, there are already tags for HEAD_ARMOR, TORSO_ARMOR, LEG_ARMOR, and FOOT_ARMOR



var items := {}            # StringName -> ItemDef
var blocks := {}           # StringName -> BlockDef
var blocks_by_mesh := {}   # mesh name -> BlockDef (to go from a hit cell back to its def)

var items_by_tag := {}     # ItemDef.Tag -> Array[StringName]: every item that carries that tag

func _ready() -> void:
	_load_dir("res://data/items", items)
	_load_dir("res://data/blocks", blocks)
	_build_indexes()
	_validate_keys()

func _build_indexes() -> void:
	blocks_by_mesh.clear()
	for b in blocks.values():
		blocks_by_mesh[b.mesh_name] = b
	items_by_tag.clear()
	for def: ItemDef in items.values():
		for t in def.tags:
			if not items_by_tag.has(t):
				items_by_tag[t] = []
			items_by_tag[t].append(def.id)

func _load_dir(path: String, into: Dictionary) -> void:
	for f in DirAccess.get_files_at(path):
		f = f.trim_suffix(".remap")          # exported builds rename resources
		if not f.ends_with(".tres"): continue
		var res = load(path + "/" + f)
		into[res.id] = res


func get_item(id: StringName) -> ItemDef:
	return items.get(id)


func get_block(id: StringName) -> BlockDef:
	return blocks.get(id)


func get_block_by_mesh_name(mesh_name: String) -> BlockDef:
	return blocks_by_mesh.get(mesh_name)


# --- Tags ------------------------------------------------------------------------------------------------
# A recipe slot, a SMELTING entry or a FUEL entry is keyed EITHER by an item id (&"stick": exactly that item)
# OR by an ItemDef.Tag (ItemDef.Tag.PLANKS: any item that carries that tag). A tag is an enum, which is an
# int, so both kinds of key can sit in one dictionary: typeof(key) tells them apart.
# Never write `if key:` on a key. The first tag in the enum is 0, and 0 is falsy.

func is_tag(key: Variant) -> bool:
	return typeof(key) == TYPE_INT


func has_tag(item_id: StringName, tag: int) -> bool:
	var def: ItemDef = items.get(item_id)
	return def != null and tag in def.tags


## Does this item satisfy a recipe/table key (an item id or a tag)?
func matches(key: Variant, item_id: StringName) -> bool:
	return has_tag(item_id, key) if is_tag(key) else key == item_id


## Look an item up in a table keyed by ids and/or tags (SMELTING, FUEL). An entry for the exact id wins
## over a tag entry. Returns null when nothing matches.
func lookup(table: Dictionary, item_id: StringName) -> Variant:
	if table.has(item_id):
		return table[item_id]
	var def: ItemDef = items.get(item_id)
	if def != null:
		for t in def.tags:
			if table.has(t):
				return table[t]
	return null


## What this item smelts into (an item id), or null if it can't be smelted.
func smelts_to(item_id: StringName) -> Variant:
	return lookup(SMELTING, item_id)


## How many seconds this item burns, or 0.0 if it isn't fuel.
func fuel_time(item_id: StringName) -> float:
	var t: Variant = lookup(FUEL, item_id)
	return t if t != null else 0.0


## Armor slots in the order of ARMOR_SLOTS: 0 head, 1 torso, 2 legs, 3 feet. Replaces the ARMOR table.
const ARMOR_TAGS := [ItemDef.Tag.HEAD_ARMOR, ItemDef.Tag.CHEST_ARMOR, ItemDef.Tag.LEG_ARMOR, ItemDef.Tag.FOOT_ARMOR]

func can_wear(item_id: StringName, slot: int) -> bool:
	return has_tag(item_id, ARMOR_TAGS[slot])


## Startup check: warns (once per key) about a tag nothing carries, or an id that isn't an item. Both would
## make a recipe, fuel or smelting entry silently never work.
func _validate_keys() -> void:
	for problem in find_key_problems():
		push_warning("Registry: " + problem)


func find_key_problems() -> Array[String]:
	var problems: Array[String] = []
	var warned := {}
	for r in RECIPES:
		var keys: Array = []
		if r.ingredients is Dictionary:
			keys = r.ingredients.keys()
		else:
			for e in r.ingredients:
				if e != null:
					keys.append(e.keys()[0])
		for key in keys:
			_check_key(key, "recipe for '%s'" % r.result, warned, problems)
	for key in SMELTING:
		_check_key(key, "SMELTING", warned, problems)
	for key in FUEL:
		_check_key(key, "FUEL", warned, problems)
	return problems


func _check_key(key: Variant, where: String, warned: Dictionary, problems: Array[String]) -> void:
	if warned.has(key):
		return
	if is_tag(key):
		if not items_by_tag.has(key):
			warned[key] = true
			problems.append("%s uses the tag %s, but no item carries that tag" % [where, ItemDef.Tag.find_key(key)])
	elif not items.has(key):
		warned[key] = true
		problems.append("%s uses '%s', which is not an item" % [where, key])
