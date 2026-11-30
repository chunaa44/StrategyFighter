extends Node2D

const ATTACK_COLOR = Color(1.0, 0.25, 0.2)
const GRAB_COLOR = Color(1.0, 0.65, 0.1)
const BLUE_COLOR = Color(0.3, 0.8, 1.0)
const IMPACT_COLOR = Color(1.0, 1.0, 1.0)
const WHIFF_COLOR = Color(0.65, 0.65, 0.72)

# a strike that connects is solid, one that misses is only a faint outline
const ATTACK_FILL = 0.3
const WHIFF_FILL = 0.06
const WHIFF_LINE = 0.5
const BLOCK_FILL = 0.5

const BURST_FILL = 0.35

const GUARD_INSET = 4.0
const GUARD_WIDTH = 8.0
const SPOT_INSET = 14.0

const AIM_COLOR = Color(0.08, 0.08, 0.12)
const AIM_TIP = 34.0
const AIM_BASE = 16.0
const AIM_HALF_WIDTH = 10.0

const PREVIEW_FILL = 0.18
const PREVIEW_LINE = 0.55
const PREVIEW_PULSE_SPEED = 6.0

const DAMAGE_FONT = preload("res://assets/fonts/PressStart2P-Regular.ttf")
const HIT_TEXT_COLOR = Color(1.0, 1.0, 1.0)
const HIT_TEXT_SIZE = 24
const HIT_TEXT_HEIGHT = 60.0
const STORM_TEXT_COLOR = Color(1.0, 0.7, 0.65)
const STORM_TEXT_SIZE = 16
const STORM_TEXT_HEIGHT = 84.0
const WORD_SIZE = 16
const WORD_HEIGHT = 28.0
const WORD_RISE = 50.0
const WORD_LIFETIME = 1
const HIT_WORD_COLOR = Color(1.0, 1.0, 1.0)
const BLOCK_WORD_COLOR = Color(0.3, 0.8, 1.0)
const BREAK_WORD_COLOR = Color(1.0, 0.65, 0.1)
const MISS_WORD_COLOR = Color(0.75, 0.75, 0.82)
const TEXT_OUTLINE_COLOR = Color(0.05, 0.05, 0.08)
const TEXT_OUTLINE = 8
const TEXT_RISE = 16.0
const TEXT_RISE_TIME = 0.25

# marks live for one tick
var marks = []
# true when the current tick had a strike or grab result worth lingering on
var result_shown = false
# the ghost of the pick being decided, kept apart from the combat marks
var preview = []
var preview_time = 0.0
# the fighter whose current action the preview would replace
var replaced_fighter = null
# damage numbers stay until the next tick, so they are still there while picking, result words fade on their own
var damage_texts = []

@onready var board = $"../Board"
@onready var fighter1 = $"../Fighter1"
@onready var fighter2 = $"../Fighter2"


func clear():
	marks.clear()
	clear_preview()
	clear_damage()
	result_shown = false


func clear_tick():
	marks.clear()
	result_shown = false


func clear_preview():
	preview.clear()
	replaced_fighter = null


func clear_damage():
	damage_texts.clear()


func _process(delta):
	preview_time += delta
	for text in damage_texts:
		text["age"] += delta
	queue_redraw()


func tile_rect(tile):
	return Rect2(board.tile_to_pixel(tile), Vector2(board.TILE_SIZE, board.TILE_SIZE))


func action_color(action_name):
	if action_name == "Grab":
		return GRAB_COLOR
	return ATTACK_COLOR


# tiles in a straight line from origin, limited to the board
func line_tiles(origin, aim, reach):
	var tiles = []
	for step in range(1, reach + 1):
		var tile = origin + aim * step
		if board.is_inside_board(tile):
			tiles.append(tile)
	return tiles


func add_tiles(tiles, color, fill_alpha = 0.4, line_alpha = 1.0):
	marks.append({"kind": "tiles", "tiles": tiles, "color": color, "fill": fill_alpha, "line": line_alpha})


func add_guard_mark(tile, aim, color):
	marks.append({"kind": "guard", "tile": tile, "aim": aim, "color": color})


# called every tick for each fighter, only draws while the block is active
func show_guard(fighter):
	if fighter.is_guarding():
		add_guard_mark(fighter.grid_position, fighter.aim, BLUE_COLOR)


func add_floating_text(tile, text, color, font_size, height, drifts = false):
	damage_texts.append({"tile": tile, "text": text, "color": color, "size": font_size, "height": height, "drifts": drifts, "age": 0.0})


func show_hit_damage(tile, amount):
	add_floating_text(tile, "-" + str(amount), HIT_TEXT_COLOR, HIT_TEXT_SIZE, HIT_TEXT_HEIGHT)


# smaller and lower than a hit, both can happen on one tile in the same tick
func show_storm_damage(tile, amount):
	add_floating_text(tile, "-" + str(amount), STORM_TEXT_COLOR, STORM_TEXT_SIZE, STORM_TEXT_HEIGHT)


# a short word that rises off the tile and fades out, kept to 6 letters so it fits the tile width
func show_word(tile, word, color):
	add_floating_text(tile, word, color, WORD_SIZE, WORD_HEIGHT, true)


# the tiles a dash or lunge travelled over on its active tick
func show_slide(from_tile, to_tile, action_name):
	if from_tile == to_tile:
		return
	var color = BLUE_COLOR
	if action_name == "Lunge":
		color = ATTACK_COLOR
	add_tiles(Actions.path_tiles(from_tile, to_tile), color)


# two slides that touched the same tile and cancelled each other
func show_clash(tile1, tile2):
	add_tiles([tile1, tile2], IMPACT_COLOR)
	show_word(tile1, "Clash", IMPACT_COLOR)
	show_word(tile2, "Clash", IMPACT_COLOR)


# what a strike or grab did, called before hits clear the action
# hit: solid tiles and a white flash on the victim, blocked: solid tiles and a blue flash with the guard outlined
# whiff: only a faint grey outline, nothing connected
# the word sits on the victim for hit, block and break, on the attacker for miss and lost
func show_result(attacker, defender, action_name, result):
	if result == "none":
		return
	result_shown = true

	var reach = Actions.DATA[action_name]["range"]
	var tiles = line_tiles(attacker.grid_position, attacker.aim, reach)

	if result == "whiff" or result == "beaten":
		add_tiles(tiles, WHIFF_COLOR, WHIFF_FILL, WHIFF_LINE)
		if result == "whiff":
			show_word(attacker.grid_position, "Miss", MISS_WORD_COLOR)
		else:
			show_word(attacker.grid_position, "Lost", MISS_WORD_COLOR)
		return

	add_tiles(tiles, action_color(action_name), ATTACK_FILL)
	if result == "hit":
		marks.append({"kind": "burst", "tile": defender.grid_position})
		if action_name == "Grab" and defender.is_guarding():
			show_word(defender.grid_position, "Break", BREAK_WORD_COLOR)
		else:
			show_word(defender.grid_position, "Hit", HIT_WORD_COLOR)
	elif result == "blocked":
		add_tiles([defender.grid_position], BLUE_COLOR, BLOCK_FILL)
		add_guard_mark(defender.grid_position, defender.aim, IMPACT_COLOR)
		show_word(defender.grid_position, "Block", BLOCK_WORD_COLOR)


# ghost of a pick that has not been confirmed yet, drawn from where the fighter stands
# a rush looks the same whether it is a dash or a lunge, only the strike tile tells them apart
func show_preview(fighter, other, action_name, aim):
	clear_preview()
	var start = fighter.grid_position

	if action_name == "Hold":
		return
	replaced_fighter = fighter

	if action_name == "Block":
		preview.append({"kind": "guard", "tile": start, "aim": aim, "color": BLUE_COLOR})
		return

	var data = Actions.DATA[action_name]
	var end = board.slide_end(start, aim, data["slide"], other.grid_position)

	if end != start:
		preview.append({"kind": "tiles", "tiles": Actions.path_tiles(start, end), "color": BLUE_COLOR})
		preview.append({"kind": "spot", "tile": end})

	if data["range"] > 0:
		preview.append({"kind": "tiles", "tiles": line_tiles(end, aim, data["range"]), "color": action_color(action_name)})


func _draw():
	draw_preview()

	for mark in marks:
		if mark["kind"] == "tiles":
			draw_tiles(mark["tiles"], mark["color"], mark["fill"], mark["line"])
		elif mark["kind"] == "burst":
			draw_burst(mark["tile"])
		else:
			draw_guard_sides(mark["tile"], mark["aim"], mark["color"])

	draw_standing_guard(fighter1)
	draw_standing_guard(fighter2)
	draw_aim(fighter1)
	draw_aim(fighter2)
	draw_damage_texts()


# between ticks a block that will be up on the next tick stays outlined
# during playback the tick marks cover it
func draw_standing_guard(fighter):
	if fighter.playing or fighter == replaced_fighter:
		return
	if fighter.current_action == "Block" and fighter.phase_name() == "Active":
		draw_guard_sides(fighter.grid_position, fighter.aim, BLUE_COLOR)


# numbers pop up into place and hold still, words rise and fade away
func draw_damage_texts():
	for text in damage_texts:
		var color = text["color"]
		var outline_color = TEXT_OUTLINE_COLOR
		var offset = 0.0
		if text["drifts"]:
			var progress = minf(text["age"] / WORD_LIFETIME, 1.0)
			offset = -WORD_RISE * progress
			color = Color(color, 1.0 - progress)
			outline_color = Color(outline_color, 1.0 - progress)
		else:
			var progress = minf(text["age"] / TEXT_RISE_TIME, 1.0)
			offset = TEXT_RISE * (1.0 - progress)
		var origin = board.tile_to_pixel(text["tile"]) + Vector2(0, text["height"] + offset)
		draw_string_outline(DAMAGE_FONT, origin, text["text"], HORIZONTAL_ALIGNMENT_CENTER, board.TILE_SIZE, text["size"], TEXT_OUTLINE, outline_color)
		draw_string(DAMAGE_FONT, origin, text["text"], HORIZONTAL_ALIGNMENT_CENTER, board.TILE_SIZE, text["size"], color)


# a pointer on the fighter showing where its action is aimed
# hidden while a dash or lunge is still in startup, like the status text
func draw_aim(fighter):
	if fighter.current_action == "none" or fighter.is_disguised():
		return
	if fighter.aim == Vector2i(0, 0):
		return

	var direction = Vector2(fighter.aim).normalized()
	var side = Vector2(-direction.y, direction.x)
	var center = board.tile_to_pixel(fighter.grid_position) + Vector2(board.TILE_SIZE, board.TILE_SIZE) / 2.0
	var tip = center + direction * AIM_TIP
	var base = center + direction * AIM_BASE
	draw_colored_polygon(PackedVector2Array([tip, base + side * AIM_HALF_WIDTH, base - side * AIM_HALF_WIDTH]), AIM_COLOR)


# faint and pulsing so it never reads as something that is happening
func draw_preview():
	var pulse = 0.7 + 0.3 * sin(preview_time * PREVIEW_PULSE_SPEED)
	for mark in preview:
		if mark["kind"] == "tiles":
			draw_tiles(mark["tiles"], mark["color"], PREVIEW_FILL * pulse, PREVIEW_LINE * pulse)
		elif mark["kind"] == "guard":
			draw_guard_sides(mark["tile"], mark["aim"], Color(mark["color"], 0.8 * pulse))
		else:
			draw_spot(mark["tile"], 0.9 * pulse)


func draw_tiles(tiles, color, fill_alpha = 0.4, line_alpha = 1.0):
	var fill = Color(color, fill_alpha)
	var line = Color(color, line_alpha)
	for tile in tiles:
		var rect = tile_rect(tile)
		draw_rect(rect, fill, true)
		draw_rect(rect.grow(-3), line, false, 3.0)


# a white flash on whoever was hit, the damage number sits on top of it
func draw_burst(tile):
	draw_rect(tile_rect(tile), Color(1.0, 1.0, 1.0, BURST_FILL), true)


# outline of where the fighter would stand
func draw_spot(tile, alpha):
	var rect = tile_rect(tile).grow(-SPOT_INSET)
	draw_rect(rect, Color(1.0, 1.0, 1.0, alpha), false, 2.0)


# the three guarded directions are drawn as one unbroken run along the tile border
func draw_guard_sides(tile, aim, color):
	var rect = tile_rect(tile).grow(-GUARD_INSET)
	var index = Actions.direction_index(aim)
	for offset in [-1, 0, 1]:
		var direction = Actions.DIRECTION_VECTORS[posmod(index + offset, 8)]
		draw_polyline(guard_points(rect, direction), color, GUARD_WIDTH)


# a side is the middle third of an edge, a corner is the two thirds that meet there
func guard_points(rect, direction):
	var left = rect.position.x
	var right = rect.end.x
	var top = rect.position.y
	var bottom = rect.end.y
	var arm = rect.size.x / 3.0

	if direction.x != 0 and direction.y != 0:
		var corner_x = left
		if direction.x > 0:
			corner_x = right
		var corner_y = top
		if direction.y > 0:
			corner_y = bottom
		return PackedVector2Array([
			Vector2(corner_x - direction.x * arm, corner_y),
			Vector2(corner_x, corner_y),
			Vector2(corner_x, corner_y - direction.y * arm),
		])

	if direction.y < 0:
		return PackedVector2Array([Vector2(left + arm, top), Vector2(right - arm, top)])
	if direction.y > 0:
		return PackedVector2Array([Vector2(left + arm, bottom), Vector2(right - arm, bottom)])
	if direction.x < 0:
		return PackedVector2Array([Vector2(left, top + arm), Vector2(left, bottom - arm)])
	return PackedVector2Array([Vector2(right, top + arm), Vector2(right, bottom - arm)])
