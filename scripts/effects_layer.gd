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

const POPUP_FONT = preload("res://assets/fonts/PressStart2P-Regular.ttf")
const POPUP_SIZE = 16
const POPUP_PAD_X = 4.0
const POPUP_PAD_Y = 2.0
const POPUP_BORDER = 2.0
const POPUP_NOTCH = 4.0
# space between stacked badges, and the height of the pointer touching the tile
const POPUP_GAP = 2.0
const POPUP_POINTER = 4.0
const POPUP_POINTER_HALF_WIDTH = 4.0
# how much darker than its border the fill of a badge is
const POPUP_FILL_DARKEN = 0.75
# seconds the storm number stays hidden at the start of every tick, so each tick reads as a new hit
const STORM_BLINK_TIME = 0.15
# the stun and recovery badges blink this many times per second
const STATE_BLINK_RATE = 1.2

const HIT_WORD_COLOR = Color(1.0, 0.35, 0.3)
const BLOCK_WORD_COLOR = Color(0.3, 0.8, 1.0)
const BREAK_WORD_COLOR = Color(1.0, 0.65, 0.1)
const MISS_WORD_COLOR = Color(0.75, 0.75, 0.82)
const STUN_WORD_COLOR = Color(1.0, 0.55, 0.85)
const RECOVERY_WORD_COLOR = Color(0.85, 0.7, 0.45)
const DAMAGE_COLOR = Color(1.0, 0.85, 0.25)
const STORM_DAMAGE_COLOR = Color(1.0, 0.25, 0.2)

# order of the badges above a tile, nearest to the tile first
const LAYER_WORD = 0
const LAYER_HIT = 1
const LAYER_STATE = 2
const LAYER_STORM = 3
const LAYER_COUNT = 4

# marks live for one tick
var marks = []
# true when the current tick had a strike or grab result worth lingering on
var result_shown = false
# the ghost of the pick being decided, kept apart from the combat marks
var preview = []
var preview_time = 0.0
# the fighter whose current action the preview would replace
var replaced_fighter = null
# badges stay until the next tick starts, so the last result is still readable while picking
var popups = []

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
	popups.clear()


func _process(delta):
	preview_time += delta
	for popup in popups:
		popup["age"] += delta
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


# plate, pointer and layout are filled in by layout_popups every frame
# a badge with a hidden time is not drawn until that many seconds have passed
func make_popup(tile, text, color, layer, hidden_time = 0.0, blink = false):
	return {"tile": tile, "text": text, "color": color, "layer": layer, "hidden_time": hidden_time, "blink": blink, "age": 0.0, "plate": Rect2(), "pointer": false}


func add_popup(tile, text, color, layer, hidden_time = 0.0):
	popups.append(make_popup(tile, text, color, layer, hidden_time))


func show_hit_damage(tile, amount):
	add_popup(tile, "-" + str(amount), DAMAGE_COLOR, LAYER_HIT)


# blinks at the start of every tick to show the damage keeps coming while the fighter stays in the storm
func show_storm_damage(tile, amount):
	add_popup(tile, "-" + str(amount), STORM_DAMAGE_COLOR, LAYER_STORM, STORM_BLINK_TIME)


# a short word, kept to 5 letters so the badge is never wider than a tile
func show_word(tile, word, color):
	add_popup(tile, word, color, LAYER_WORD)


# a blinking badge on every fighter that is stunned or finishing an action, for as long as it lasts
# a plain step is left out, it would blink after every move
func state_popups():
	var list = []
	for fighter in [fighter1, fighter2]:
		if fighter.is_hurt():
			list.append(make_popup(fighter.grid_position, "Stun", STUN_WORD_COLOR, LAYER_STATE, 0.0, true))
		elif fighter.in_recovery() and fighter.current_action != "Move":
			list.append(make_popup(fighter.grid_position, "Recov", RECOVERY_WORD_COLOR, LAYER_STATE, 0.0, true))
	return list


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
	var badges = popups + state_popups()
	layout_popups(badges)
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
	draw_popups(badges)


# between ticks a block that will be up on the next tick stays outlined
# during playback the tick marks cover it
func draw_standing_guard(fighter):
	if fighter.playing or fighter == replaced_fighter:
		return
	if fighter.current_action == "Block" and fighter.phase_name() == "Active":
		draw_guard_sides(fighter.grid_position, fighter.aim, BLUE_COLOR)


# badges of one tile stack upward from its top edge, the nearest layer sits closest to the tile
# only the lowest badge of a stack gets the pointer
func layout_popups(badges):
	var cursors = {}
	var height = POPUP_SIZE + (POPUP_PAD_Y + POPUP_BORDER) * 2.0

	for layer in range(LAYER_COUNT):
		for popup in badges:
			if popup["layer"] != layer:
				continue

			var tile = popup["tile"]
			var tile_origin = board.tile_to_pixel(tile)
			var first = not cursors.has(tile)
			if first:
				cursors[tile] = tile_origin.y - POPUP_POINTER

			var text_width = POPUP_FONT.get_string_size(popup["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, POPUP_SIZE).x
			var width = text_width + (POPUP_PAD_X + POPUP_BORDER) * 2.0
			var left = tile_origin.x + (board.TILE_SIZE - width) / 2.0
			var top = cursors[tile] - height

			popup["plate"] = Rect2(left, top, width, height)
			popup["pointer"] = first
			cursors[tile] = top - POPUP_GAP


func draw_popups(badges):
	var blink_on = fmod(preview_time * STATE_BLINK_RATE, 1.0) < 0.5
	for popup in badges:
		if popup["age"] < popup["hidden_time"]:
			continue
		if popup["blink"] and not blink_on:
			continue
		draw_popup(popup)


# badge with a coloured border and text on a darker fill of the same colour, notched corners
func draw_popup(popup):
	var color = popup["color"]
	var outer = popup["plate"]
	var inner = outer.grow(-POPUP_BORDER)

	draw_notched(outer, color, POPUP_NOTCH + POPUP_BORDER)
	draw_notched(inner, color.darkened(POPUP_FILL_DARKEN), POPUP_NOTCH)

	if popup["pointer"]:
		var center_x = outer.position.x + outer.size.x / 2.0
		draw_colored_polygon(PackedVector2Array([
			Vector2(center_x - POPUP_POINTER_HALF_WIDTH, outer.end.y),
			Vector2(center_x + POPUP_POINTER_HALF_WIDTH, outer.end.y),
			Vector2(center_x, outer.end.y + POPUP_POINTER),
		]), color)

	var origin = Vector2(outer.position.x, outer.position.y + POPUP_BORDER + POPUP_PAD_Y + POPUP_SIZE)
	draw_string(POPUP_FONT, origin, popup["text"], HORIZONTAL_ALIGNMENT_CENTER, outer.size.x, POPUP_SIZE, color)


# a rectangle with the four corners cut off, drawn as two overlapping rectangles
func draw_notched(rect, color, notch):
	draw_rect(Rect2(rect.position.x + notch, rect.position.y, rect.size.x - notch * 2.0, rect.size.y), color, true)
	draw_rect(Rect2(rect.position.x, rect.position.y + notch, rect.size.x, rect.size.y - notch * 2.0), color, true)


# the pointer is hidden while a dash or lunge is still in startup, like the status text
func aim_visible(fighter):
	if fighter.current_action == "none" or fighter.is_disguised():
		return false
	return fighter.aim != Vector2i(0, 0)


func aim_points(fighter):
	var direction = Vector2(fighter.aim).normalized()
	var side = Vector2(-direction.y, direction.x)
	var center = board.tile_to_pixel(fighter.grid_position) + Vector2(board.TILE_SIZE, board.TILE_SIZE) / 2.0
	var tip = center + direction * AIM_TIP
	var base = center + direction * AIM_BASE
	return PackedVector2Array([tip, base + side * AIM_HALF_WIDTH, base - side * AIM_HALF_WIDTH])


# a pointer on the fighter showing where its action is aimed
func draw_aim(fighter):
	if not aim_visible(fighter):
		return
	draw_colored_polygon(aim_points(fighter), AIM_COLOR)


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


# a white flash on whoever was hit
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
