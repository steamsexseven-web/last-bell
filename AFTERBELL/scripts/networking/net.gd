## LAN networking (autoload "Net"): ENet host/join, lobby roster, ready flags,
## UDP broadcast discovery of rooms on the local Wi-Fi, match start.
extends Node

signal roster_changed
signal rooms_found(rooms)
signal connection_failed(reason)
signal joined
signal match_starting

const PORT := 24680
const DISCOVERY_PORT := 24681
const MAX_PLAYERS := 4

var roster := {}            # peer_id -> {name, ready}
var match_config := {}      # seed, seeker, tasks, exit
var _udp_out: PacketPeerUDP
var _udp_in: PacketPeerUDP
var _beacon_t := 0.0
var _found := {}

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(func(): _register.rpc_id(1, _my_name()); joined.emit())
	multiplayer.connection_failed.connect(func(): connection_failed.emit("Не удалось подключиться"); leave())
	multiplayer.server_disconnected.connect(func(): connection_failed.emit("Хост закрыл комнату"); leave())

func _my_name() -> String:
	var n: String = Settings.get_v("player_name")
	return n if n.strip_edges() != "" else "Игрок"

func is_online() -> bool:
	return multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer

func host() -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	roster = {1: {"name": _my_name(), "ready": true}}
	_udp_out = PacketPeerUDP.new()
	_udp_out.set_broadcast_enabled(true)
	_udp_out.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	roster_changed.emit()
	return OK

func join(ip: String) -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip.strip_edges(), PORT)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	return OK

## Solo exploration: offline peer, one hider, no seeker.
func solo() -> void:
	leave()
	roster = {1: {"name": _my_name(), "ready": true}}

func leave() -> void:
	if multiplayer.multiplayer_peer and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	roster = {}
	_udp_out = null
	roster_changed.emit()

func start_discovery() -> void:
	_found.clear()
	_udp_in = PacketPeerUDP.new()
	if _udp_in.bind(DISCOVERY_PORT) != OK:
		_udp_in = null

func stop_discovery() -> void:
	if _udp_in:
		_udp_in.close()
	_udp_in = null

func _process(delta: float) -> void:
	if _udp_out and multiplayer.is_server():
		_beacon_t -= delta
		if _beacon_t <= 0.0:
			_beacon_t = 1.0
			var msg := "AFTERBELL|%s|%d" % [_my_name(), roster.size()]
			_udp_out.put_packet(msg.to_utf8_buffer())
	if _udp_in:
		while _udp_in.get_available_packet_count() > 0:
			var txt := _udp_in.get_packet().get_string_from_utf8()
			var ip := _udp_in.get_packet_ip()
			var parts := txt.split("|")
			if parts.size() == 3 and parts[0] == "AFTERBELL":
				_found[ip] = {"ip": ip, "name": parts[1], "count": int(parts[2]), "t": Time.get_ticks_msec()}
				rooms_found.emit(_found.values())

func _on_peer_connected(_id: int) -> void:
	pass

func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server() and roster.has(id):
		roster.erase(id)
		_sync_roster.rpc(roster)
		var game = get_tree().get_first_node_in_group("game")
		if game:
			game.host_player_left(id)

@rpc("any_peer", "reliable")
func _register(player_name: String) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if roster.size() >= MAX_PLAYERS or get_tree().get_first_node_in_group("game") != null:
		multiplayer.multiplayer_peer.disconnect_peer(id)
		return
	roster[id] = {"name": player_name.left(16), "ready": false}
	_sync_roster.rpc(roster)

@rpc("any_peer", "call_local", "reliable")
func set_ready(value: bool) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if id == 0:
		id = 1
	if roster.has(id):
		roster[id]["ready"] = value
		_sync_roster.rpc(roster)

@rpc("authority", "call_local", "reliable")
func _sync_roster(r: Dictionary) -> void:
	roster = r
	roster_changed.emit()

func all_ready() -> bool:
	for id in roster.keys():
		if not roster[id]["ready"]:
			return false
	return true

## Host only: choose seeker, tasks and exit, then load the match everywhere.
func host_start_match(opts := {}) -> void:
	if not multiplayer.is_server():
		return
	var ids := roster.keys()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var seeker: int = ids[rng.randi() % ids.size()] if ids.size() >= 2 else 0
	var pool := ["power", "server", "radio", "security", "generator"]
	pool.shuffle()
	var cfg := {"seed": rng.randi(), "seeker": seeker, "tasks": pool.slice(0, 3), "exit": ["exit_main", "exit_courtyard", "exit_gym"][rng.randi() % 3]}
	cfg.merge(opts, true)
	_start.rpc(cfg)

@rpc("authority", "call_local", "reliable")
func _start(cfg: Dictionary) -> void:
	match_config = cfg
	stop_discovery()
	match_starting.emit()
	get_tree().change_scene_to_file("res://scenes/main/game.tscn")
