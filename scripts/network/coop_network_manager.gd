class_name CoopNetworkManager
extends Node
## Host-Client 2-Player Online Co-op Manager using Godot 4 ENetMultiplayerPeer.
## Host controls Muscle (&"muscle") and owns authoritative world state;
## Client controls Healer (&"healer") and syncs character transforms cleanly.

signal connection_state_changed(status_text: String)
signal peer_role_assigned(role_id: StringName)
signal remote_state_received(role_id: StringName, pos: Vector2, vel: Vector2, facing: int, state_name: StringName)

const DEFAULT_PORT: int = 24567
const MAX_CLIENTS: int = 1
const ROOM_CODE_ALPHABET: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

@export var default_port: int = DEFAULT_PORT

var _peer: ENetMultiplayerPeer = null
var _is_host: bool = false
var _is_online: bool = false
var _local_role: StringName = &"muscle"
var _room_code: String = ""
var _connected_peers: PackedInt32Array = PackedInt32Array()


func _ready() -> void:
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)


func host_game(port: int = DEFAULT_PORT) -> Error:
	disconnect_session()

	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_server(port, MAX_CLIENTS)
	if err != OK:
		connection_state_changed.emit("Host failed (err %d)" % err)
		return err

	_peer = peer
	if is_inside_tree():
		multiplayer.multiplayer_peer = _peer
	_is_host = true
	_is_online = true
	_local_role = &"muscle"
	_room_code = generate_room_code()

	peer_role_assigned.emit(_local_role)
	connection_state_changed.emit("Hosting Muscle | Port %d | Code %s" % [port, _room_code])
	return OK


func join_game(address: String, port: int = DEFAULT_PORT) -> Error:
	disconnect_session()

	var target_address: String = address.strip_edges()
	if target_address.is_empty():
		target_address = "127.0.0.1"

	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(target_address, port)
	if err != OK:
		connection_state_changed.emit("Join failed (err %d)" % err)
		return err

	_peer = peer
	if is_inside_tree():
		multiplayer.multiplayer_peer = _peer
	_is_host = false
	_is_online = false
	_local_role = &"healer"

	connection_state_changed.emit("Connecting to %s:%d..." % [target_address, port])
	return OK


func disconnect_session() -> void:
	if _peer != null:
		_peer.close()
		_peer = null

	if is_inside_tree():
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_is_host = false
	_is_online = false
	_local_role = &"muscle"
	_room_code = ""
	_connected_peers.clear()
	connection_state_changed.emit("Offline (Solo Switch)")


func is_online() -> bool:
	if not _is_online or _peer == null:
		return false
	return _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func is_host_peer() -> bool:
	return _is_host and is_online()


func get_local_role() -> StringName:
	return _local_role


func get_room_code() -> String:
	return _room_code


func generate_room_code() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var code: String = ""
	var max_idx: int = ROOM_CODE_ALPHABET.length() - 1
	for i in range(6):
		code += ROOM_CODE_ALPHABET[rng.randi_range(0, max_idx)]
	return code


func send_local_character_state(
	role_id: StringName,
	pos: Vector2,
	vel: Vector2,
	facing: int,
	state_name: StringName
) -> void:
	if not is_online():
		return
	if _is_host and _connected_peers.is_empty():
		return
	sync_remote_character_state.rpc(role_id, pos, vel, facing, state_name)


@rpc("any_peer", "unreliable_ordered")
func sync_remote_character_state(
	role_id: StringName,
	pos: Vector2,
	vel: Vector2,
	facing: int,
	state_name: StringName
) -> void:
	if role_id == _local_role:
		return

	remote_state_received.emit(role_id, pos, vel, facing, state_name)
	_apply_remote_state_to_character(role_id, pos, vel, facing, state_name)


func _apply_remote_state_to_character(
	role_id: StringName,
	pos: Vector2,
	vel: Vector2,
	facing: int,
	state_name: StringName
) -> void:
	var tree: SceneTree = get_tree()
	if tree == null:
		return

	var target: CharacterController = null
	for node in tree.get_nodes_in_group("players"):
		if node is CharacterController and (node as CharacterController).role_id == role_id:
			target = node as CharacterController
			break

	if target == null and tree.current_scene != null:
		for child in tree.current_scene.get_children():
			if child is CharacterController and (child as CharacterController).role_id == role_id:
				target = child as CharacterController
				break

	if target == null:
		return

	target.global_position = target.global_position.lerp(pos, 0.55)
	target.velocity = vel
	target.facing = 1 if facing >= 0 else -1
	var driver: Node = target.get_node_or_null(target.visual_driver_path)
	if driver != null and driver.has_method("set_facing") and driver.has_method("set_motion_state"):
		driver.call("set_facing", target.facing)
		driver.call("set_motion_state", state_name, clampf(absf(vel.x) / 220.0, 0.0, 1.5), 0.0, vel)


func _on_peer_connected(id: int) -> void:
	if not _connected_peers.has(id):
		_connected_peers.append(id)
	if _is_host:
		connection_state_changed.emit("Co-op Connected! Healer joined (Peer %d)" % id)
	else:
		connection_state_changed.emit("Co-op Connected! Linked to Host (Muscle)")


func _on_peer_disconnected(id: int) -> void:
	var idx: int = _connected_peers.find(id)
	if idx >= 0:
		_connected_peers.remove_at(idx)
	if _is_host:
		connection_state_changed.emit("Partner disconnected | Waiting on Code %s" % _room_code)


func _on_connected_to_server() -> void:
	_is_online = true
	_local_role = &"healer"
	peer_role_assigned.emit(_local_role)
	connection_state_changed.emit("Connected as Healer (Client)")


func _on_connection_failed() -> void:
	disconnect_session()
	connection_state_changed.emit("Connection failed")


func _on_server_disconnected() -> void:
	disconnect_session()
	connection_state_changed.emit("Host closed session")
