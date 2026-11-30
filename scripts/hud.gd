extends Node2D

signal restart_pressed
signal help_pressed

@onready var p1_hp_label = $P1HpLabel
@onready var p2_hp_label = $P2HpLabel
@onready var p1_status_label = $P1StatusLabel
@onready var p2_status_label = $P2StatusLabel
@onready var advantage_label = $AdvantageLabel
@onready var result_label = $ResultLabel
@onready var restart_button = $RestartButton
@onready var storm_label = $StormLabel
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


# a disguised rush shows no numbers, the length would reveal which of the two it is
# between ticks the phase belongs to the tick that has not played yet and is marked as next
# stun shows the ticks still to play, so the last stun tick reads 0
func status_text(title, fighter):
	var text = title + "\n"
	if fighter.hitstun_ticks > 0:
		return text + "Stunned " + str(fighter.hitstun_ticks)
	if fighter.stunned:
		return text + "Stunned 0"
	if fighter.current_action == "none":
		return text + "Free"

	if fighter.is_disguised():
		text += "Rush ?/?\n"
	else:
		text += fighter.current_action + " " + str(fighter.action_tick) + "/" + str(Actions.total_ticks(fighter.current_action)) + "\n"

	if not fighter.playing:
		text += "Next:\n"
	return text + fighter.phase_name()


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
