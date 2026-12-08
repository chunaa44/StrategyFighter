extends Node

signal connection_failed(message)
signal pick_received
signal restart_received

# ws://localhost:7777 for testing, wss://your-server-address once it is hosted
const SERVER_URL = "ws://localhost:7777"
const SERVER_PORT = 7777
const LOBBY_SCENE = "res://scenes/lobby.tscn"
const MAIN_SCENE = "res://scenes/main.tscn"

# 0 for a local game, 1 or 2 once the server has put this player in a match
var my_player = 0
# shown by the lobby the next time it opens
var status_message = ""

# room this client asked for and the peer id of the opponent
var room_code = ""
var opponent_id = 0

# a pick can arrive before the pick screen is ready for it, so it waits here
var opponent_pick = {}
var opponent_pick_ready = false

# server only
var is_server = false
var rooms = {}
var room_of_peer = {}


func _ready():
	is_server = "--server" in OS.get_cmdline_user_args()
	if is_server:
		multiplayer.peer_disconnected.connect(on_peer_disconnected)
		start_server()
		return
	multiplayer.connected_to_server.connect(on_connected_to_server)
	multiplayer.connection_failed.connect(on_connection_failed)
	multiplayer.server_disconnected.connect(on_server_disconnected)


func is_online():
	return my_player != 0


func start_server():
	var port = SERVER_PORT
	var env_port = OS.get_environment("PORT")
	if env_port != "":
		port = int(env_port)
	var peer = WebSocketMultiplayerPeer.new()
	var error = peer.create_server(port)
	if error != OK:
		print("Could not listen on port ", port)
		get_tree().quit(1)
		return
	multiplayer.multiplayer_peer = peer
	print("Server listening on port ", port)


func join(code):
	close()
	var peer = WebSocketMultiplayerPeer.new()
	var error = peer.create_client(SERVER_URL)
	if error != OK:
		return error
	multiplayer.multiplayer_peer = peer
	room_code = code
	return OK


func start_local():
	close()
	get_tree().change_scene_to_file(MAIN_SCENE)


# room code is cleared first so the disconnect signals of the closing peer are ignored
func close():
	my_player = 0
	room_code = ""
	opponent_id = 0
	opponent_pick = {}
	opponent_pick_ready = false
	var peer = multiplayer.multiplayer_peer
	if peer is WebSocketMultiplayerPeer:
		peer.close()
	multiplayer.multiplayer_peer = null


func leave_match(message):
	if not is_online():
		return
	close()
	status_message = message
	get_tree().change_scene_to_file(LOBBY_SCENE)


# the peer is still polling while these signals fire, so closing it waits for the next frame
func fail_connection(message):
	close()
	connection_failed.emit(message)


func on_connected_to_server():
	join_room.rpc_id(1, room_code)


func on_connection_failed():
	fail_connection.call_deferred("Could not reach the server")


func on_server_disconnected():
	if room_code == "":
		return
	if is_online():
		leave_match.call_deferred("Lost connection to the server")
	else:
		fail_connection.call_deferred("Lost connection to the server")


# server: pairs the first two players that ask for the same room
@rpc("any_peer", "reliable")
func join_room(code):
	if not is_server:
		return
	var id = multiplayer.get_remote_sender_id()
	if room_of_peer.has(id) or code.length() == 0 or code.length() > 20:
		return
	if not rooms.has(code):
		rooms[code] = []
	if rooms[code].size() >= 2:
		room_full.rpc_id(id)
		return
	rooms[code].append(id)
	room_of_peer[id] = code
	if rooms[code].size() == 2:
		var first = rooms[code][0]
		var second = rooms[code][1]
		start_match.rpc_id(first, 1, second)
		start_match.rpc_id(second, 2, first)


# server: tells the player left in the room that the other one is gone
func on_peer_disconnected(id):
	if not room_of_peer.has(id):
		return
	var code = room_of_peer[id]
	room_of_peer.erase(id)
	rooms[code].erase(id)
	for other in rooms[code]:
		room_of_peer.erase(other)
		opponent_left.rpc_id(other)
	rooms.erase(code)


@rpc("authority", "reliable")
func start_match(player, opponent):
	my_player = player
	opponent_id = opponent
	get_tree().change_scene_to_file(MAIN_SCENE)


@rpc("authority", "reliable")
func room_full():
	fail_connection.call_deferred("That room is already full")


@rpc("authority", "reliable")
func opponent_left():
	leave_match.call_deferred("Opponent disconnected")


func send_pick(pick):
	receive_pick.rpc_id(opponent_id, pick)


@rpc("any_peer", "reliable")
func receive_pick(pick):
	opponent_pick = pick
	opponent_pick_ready = true
	pick_received.emit()


func take_opponent_pick():
	var pick = opponent_pick
	opponent_pick = {}
	opponent_pick_ready = false
	return pick


func send_restart():
	receive_restart.rpc_id(opponent_id)


@rpc("any_peer", "reliable")
func receive_restart():
	restart_received.emit()
