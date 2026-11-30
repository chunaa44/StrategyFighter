extends Node2D

signal restart_pressed
signal help_pressed

# opacity of a result that is more than one tick old
const OLD_LOG_ALPHA = 0.7

@onready var p1_hp_label = $P1HpLabel
@onready var p2_hp_label = $P2HpLabel
@onready var p1_status_label = $P1StatusLabel
@onready var p2_status_label = $P2StatusLabel
@onready var advantage_label = $AdvantageLabel
@onready var result_label = $ResultLabel
@onready var restart_button = $RestartButton
@onready var storm_label = $StormLabel
@onready var last_result_label = $LastResultLabel
@onready var help_button = $HelpButton


func _ready():
	var color1 = Actions.PLAYER_COLORS[0]
	var color2 = Actions.PLAYER_COLORS[1]
	p1_hp_label.add_theme_color_override("font_color", color1)
	p2_hp_label.add_theme_color_override("font_color", color2)
	p1_status_label.add_theme_color_override("font_color", color1)
	p2_status_label.add_theme_color_override("font_color", color2)
	restart_button.pressed.connect(on_restart_button_pressed)
	help_button.pressed.connect(on_help_button_pressed)


func on_restart_button_pressed():
	restart_pressed.emit()


func on_help_button_pressed():
	help_pressed.emit()


func refresh(fighter1, fighter2):
	p1_hp_label.text = "P1 HP: " + str(fighter1.hp)
	p2_hp_label.text = "P2 HP: " + str(fighter2.hp)
	p1_status_label.text = status_text("P1", fighter1)
	p2_status_label.text = status_text("P2", fighter2)


func refresh_storm(storm):
	var text = "Storm: final size"
	if not storm.is_final_stage():
		text = "Storm grows in " + str(storm.ticks_until_close())
	storm_label.text = text


# a tick without news keeps the previous result, faded so it reads as old
func show_log(lines):
	if lines.is_empty():
		last_result_label.modulate.a = OLD_LOG_ALPHA
		return
	last_result_label.text = "\n".join(lines)
	last_result_label.modulate.a = 1.0


func clear_log():
	last_result_label.text = ""


# a disguised rush shows no numbers, the length would reveal which of the two it is
# between ticks the phase belongs to the tick that has not played yet and is marked as next
# the ticks left count the ticks still to play, 0 means the fighter is free after the current one
func status_text(title, fighter):
	var text = title + "\n"
	if fighter.is_hurt():
		return text + "Stunned\n" + ready_text(fighter.hitstun_ticks)
	if fighter.current_action == "none":
		return text + "Ready"

	var disguised = fighter.is_disguised()
	if disguised:
		text += "Dash or\nLunge?\n"
	else:
		text += fighter.current_action + "\n"

	if not fighter.playing:
		text += "Next:\n"
	text += phase_word(fighter)

	if not disguised:
		text += "\n" + ready_text(fighter.ticks_until_free())
	return text


func ready_text(ticks_left):
	if ticks_left <= 0:
		return "Ready next"
	return "Ready in " + str(ticks_left)


# plain wording for the phase of the shown tick
func phase_word(fighter):
	var phase = fighter.phase_name()
	if phase == "Startup":
		return "Winding up"
	if phase == "Recovery":
		return "Recovering"

	var action = fighter.current_action
	if action == "Block":
		return "Guarding"
	if action == "Hold":
		return "Holding"
	if action == "Move" or action == "Dash":
		return "Moving"
	return "Attacking"


func ticks_text(count):
	if count == 1:
		return "1 tick"
	return str(count) + " ticks"


# which player can act first, from the point of view of the player choosing
# a disguised rush hides it, the length would reveal which of the two it is
func show_advantage(player_number, fighter1, fighter2):
	advantage_label.add_theme_color_override("font_color", Actions.PLAYER_COLORS[player_number - 1])
	if fighter1.is_disguised() or fighter2.is_disguised():
		advantage_label.text = "Timing unknown"
		return

	var mine = fighter1
	var theirs = fighter2
	if player_number == 2:
		mine = fighter2
		theirs = fighter1

	var advantage = theirs.ticks_until_free() - mine.ticks_until_free()
	if advantage > 0:
		advantage_label.text = "You act " + ticks_text(advantage) + " sooner"
	elif advantage < 0:
		advantage_label.text = "They act " + ticks_text(-advantage) + " sooner"
	else:
		advantage_label.text = "You both act together"


func clear_advantage():
	advantage_label.text = ""


func show_result(text, color):
	result_label.text = text
	result_label.add_theme_color_override("font_color", color)
	restart_button.visible = true


func clear_result():
	result_label.text = ""
	restart_button.visible = false
