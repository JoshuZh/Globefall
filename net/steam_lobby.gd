extends Node
## Steam lobbies and invites (M7), behind Net. Child "Steam" of the Net
## autoload. Uses GodotSteam: the host makes a friends-only lobby and
## plays through SteamMultiplayerPeer; friends join through the Steam
## overlay invite or "Join game" (join_requested), or a lobby id on the
## command line (+connect_lobby <id>). App ID 480 (Spacewar) until Globefall
## has its own. Everything is skipped when Steam is missing or not running.

signal lobby_ready(lobby_id: int)  # host: the lobby exists and we are serving
signal failed(reason: String)

const APP_ID: int = 480
const LOBBY_FRIENDS_ONLY: int = 1
const RESULT_OK: int = 1

var steam: Object = null  # the GodotSteam singleton, or null
var ready_ok: bool = false
var lobby_id: int = 0
var status: String = "Steam not started"
var _hosting: bool = false


## Starts Steam. Returns true if it is running and logged in.
func start() -> bool:
	if ready_ok:
		return true
	if not Engine.has_singleton("Steam"):
		status = "GodotSteam is not loaded"
		return false
	steam = Engine.get_singleton("Steam")
	if not steam.isSteamRunning():
		status = "Steam is not running"
		return false
	var r: Dictionary = steam.steamInitEx(APP_ID, true)
	if int(r.get("status", -1)) != 0:
		status = "Steam failed to start: %s" % str(r.get("verbal", r))
		return false
	steam.lobby_created.connect(_on_lobby_created)
	steam.lobby_joined.connect(_on_lobby_joined)
	steam.join_requested.connect(func(id: int, _friend: int) -> void: join_lobby(id))
	ready_ok = true
	status = "Steam ready: %s" % steam.getPersonaName()
	return true


## Host: make a friends-only lobby; lobby_ready fires when serving.
func host_lobby() -> bool:
	if not start():
		return false
	_hosting = true
	steam.createLobby(LOBBY_FRIENDS_ONLY, get_parent().MAX_PLAYERS)
	status = "Making a lobby..."
	return true


func join_lobby(id: int) -> bool:
	if not start() or id == 0:
		return false
	get_parent().close()
	_hosting = false
	steam.joinLobby(id)
	status = "Joining lobby %d..." % id
	return true


## Opens the Steam overlay's invite list for the current lobby.
func invite() -> bool:
	if not ready_ok or lobby_id == 0:
		return false
	steam.activateGameOverlayInviteDialog(lobby_id)
	return true


func leave() -> void:
	if ready_ok and lobby_id != 0:
		steam.leaveLobby(lobby_id)
	lobby_id = 0
	_hosting = false


## "+connect_lobby <id>" (Steam passes it when a friend joins from the list).
func lobby_from_args(args: PackedStringArray) -> int:
	var i: int = args.find("+connect_lobby")
	return int(args[i + 1]) if i >= 0 and i + 1 < args.size() else 0


func _on_lobby_created(result: int, id: int) -> void:
	if result != RESULT_OK:
		status = "Could not make a lobby (Steam result %d)" % result
		failed.emit(status)
		return
	lobby_id = id
	steam.setLobbyData(id, "game", "globefall")
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: Error = peer.host_with_lobby(id)
	if err != OK:
		status = "Could not host on Steam (error %d)" % err
		failed.emit(status)
		return
	get_parent()._set_peer(peer)
	status = "Hosting lobby %d. Invite friends with F6" % id
	lobby_ready.emit(id)


func _on_lobby_joined(id: int, _perms: int, _locked: bool, response: int) -> void:
	if _hosting:
		return  # our own lobby
	if response != RESULT_OK:
		status = "Could not join the lobby (Steam response %d)" % response
		failed.emit(status)
		return
	lobby_id = id
	var peer: MultiplayerPeer = ClassDB.instantiate("SteamMultiplayerPeer")
	var err: Error = peer.connect_to_lobby(id)
	if err != OK:
		status = "Could not connect to the host (error %d)" % err
		failed.emit(status)
		return
	get_parent()._set_peer(peer)
	status = "Connecting to the host over Steam..."


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_F6:
		invite()
