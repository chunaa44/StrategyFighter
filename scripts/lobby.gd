extends Control

@onready var how_to_button = $Center/Card/Box/HowToButton
@onready var how_to_play = $HowToPlay
@onready var room_edit = $Center/Card/Box/RoomEdit
@onready var play_button = $Center/Card/Box/PlayButton
@onready var local_button = $Center/Card/Box/LocalButton
@onready var status_label = $Center/Card/Box/StatusLabel


func _ready():
	how_to_button.pressed.connect(how_to_play.open)
	play_button.pressed.connect(on_play_pressed)
	local_button.pressed.connect(on_local_pressed)
	Network.connection_failed.connect(on_connection_failed)
	Network.status_changed.connect(on_status_changed)

	status_label.text = Network.status_message
	Network.status_message = ""


func on_play_pressed():
	var code = room_edit.text.strip_edges().to_upper()
	if code == "":
		status_label.text = "Type a room code first"
		return
	var error = Network.join(code)
	if error != OK:
		status_label.text = "Could not reach the server"


func on_local_pressed():
	Network.start_local()


func on_status_changed(message):
	status_label.text = message


func on_connection_failed(message):
	status_label.text = message
