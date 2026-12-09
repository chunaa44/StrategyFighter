extends Node

signal connection_failed(message)
signal status_changed(message)
signal pick_received
signal restart_received

const SERVER_URL = "wss://strategyfighter.onrender.com"
const SERVER_PORT = 7777
const LOBBY_SCENE = "res://scenes/lobby.tscn"
const MAIN_SCENE = "res://scenes/main.tscn"
# a sleeping host needs a minute or two to come back
const CONNECT_LIMIT_MS = 120000
const RETRY_DELAY = 3.0
const HANDSHAKE_TIMEOUT = 10.0

# 0 for a local game, 1 or 2 once the server has put this player in a match
var my_player = 0
# shown by the lobby the next time it opens
var status_message = ""

# room this client asked for and the peer id of the opponent
var room_code = ""
var opponent_id = 0

# retries stop at the deadline, or when the session number moves on
var connect_deadline = 0
var session = 0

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
	wake_server()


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


# any request wakes the host, so the reply is ignored
func wake_server():
	var request = HTTPRequest.new()
	add_child(request)
	request.timeout = CONNECT_LIMIT_MS / 1000.0
	request.request_completed.connect(func(_result, _status, _headers, _body): request.queue_free())
	var url = SERVER_URL.replace("wss://", "https://").replace("ws://", "http://")
	if request.request(url) != OK:
		request.queue_free()


func join(code):
	close()
	room_code = code
	connect_deadline = Time.get_ticks_msec() + CONNECT_LIMIT_MS
	status_changed.emit("Connecting...")
	var error = open_connection()
	if error != OK:
		close()
	return error


func open_connection():
	var peer = WebSocketMultiplayerPeer.new()
	peer.handshake_timeout = HANDSHAKE_TIMEOUT
	var error = peer.create_client(SERVER_URL)
	if error == OK:
		multiplayer.multiplayer_peer = peer
	return error


func drop_peer():
	var peer = multiplayer.multiplayer_peer
	if peer is WebSocketMultiplayerPeer:
		peer.close()
	multiplayer.multiplayer_peer = null


func retry_connection():
	drop_peer()
	status_changed.emit("Waking server, please wait...")
	var current = session
	await get_tree().create_timer(RETRY_DELAY).timeout
	if current != session:
		return
	if open_connection() != OK:
		fail_connection("Could not reach the server")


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
	session += 1
	drop_peer()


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
	status_changed.emit("Waiting for opponent in room " + room_code + "...")
	join_room.rpc_id(1, room_code)


func on_connection_failed():
	if Time.get_ticks_msec() < connect_deadline:
		retry_connection.call_deferred()
	else:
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
