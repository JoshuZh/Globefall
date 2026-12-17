extends Node
## Network abstraction. Autoloaded as `Net`. Gameplay code talks only to this,
## never to ENet or Steam directly. ENet for local play and tests; Steam
## lobbies (M7) live in the child node "Steam" (net/steam_lobby.gd).
## The host is always peer 1 and is authoritative.

signal peer_joined(id: int)
signal peer_left(id: int)
signal connected
signal connection_failed
signal disconnected

enum Backend { ENET, STEAM }

const DEFAULT_PORT: int = 24565
const MAX_PLAYERS: int = 4

var backend: Backend = Backend.ENET
var api: SceneMultiplayer = SceneMultiplayer.new()
var _peer: MultiplayerPeer = null
var steam: Node  # net/steam_lobby.gd


func _init() -> void:
	api.peer_connected.connect(func(id: int) -> void: peer_joined.emit(id))
	api.peer_disconnected.connect(func(id: int) -> void: peer_left.emit(id))
	api.connected_to_server.connect(func() -> void: connected.emit())
	api.connection_failed.connect(_on_connection_failed)
	api.server_disconnected.connect(_on_server_disconnected)


func _ready() -> void:
	# In the game, RPCs on every node route through this API.
	get_tree().set_multiplayer(api)
	steam = preload("res://net/steam_lobby.gd").new()
	steam.name = "Steam"
	add_child(steam)


## Starts hosting. The host counts as one of MAX_PLAYERS.
func host(port: int = DEFAULT_PORT) -> Error:
	close()
	if backend == Backend.STEAM:
		return ERR_UNAVAILABLE
	var enet := ENetMultiplayerPeer.new()
	var err: Error = enet.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		return err
	_set_peer(enet)
	return OK


func join(address: String, port: int = DEFAULT_PORT) -> Error:
	close()
	if backend == Backend.STEAM:
		return ERR_UNAVAILABLE
	var enet := ENetMultiplayerPeer.new()
	var err: Error = enet.create_client(address, port)
	if err != OK:
		return err
	_set_peer(enet)
	return OK


func close() -> void:
	if steam != null and _peer != null:
		steam.leave()
	if _peer != null:
		_peer.close()
	_peer = null
	api.multiplayer_peer = OfflineMultiplayerPeer.new()


## Pumps network events. The SceneTree does this when Net is in the tree;
## headless tests call it by hand.
func poll() -> void:
	api.poll()


func is_online() -> bool:
	return _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func is_host() -> bool:
	return _peer != null and api.is_server()


func my_id() -> int:
	return api.get_unique_id() if _peer != null else 1


func peer_ids() -> PackedInt32Array:
	return api.get_peers() if _peer != null else PackedInt32Array()


func _set_peer(peer: MultiplayerPeer) -> void:
	_peer = peer
	api.multiplayer_peer = peer


func _on_connection_failed() -> void:
	close()
	connection_failed.emit()


func _on_server_disconnected() -> void:
	close()
	disconnected.emit()
