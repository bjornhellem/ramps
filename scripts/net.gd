extends Node
## Connections, finding LAN games, and every RPC. The host decides everything that happens; the others send
## key presses and get the state of the world back. The host is a player, or the dedicated server.
signal joined(info: Dictionary)
signal failed(why: String)
signal lost(why: String)
signal lobby_changed

const PORT := 27980
const DISCOVERY := 27981
const MAGIC := "RAMPS?"

var world: World = null
## {mode, map, time, size, skill, stock, playing, players = [[peer, name, car, paint, upgrades]]}. Empty outside a LAN game.
var lobby := {}
var online := false
var dedicated := false
var port := PORT
var beacon: PacketPeerUDP = null
var nonce := str(randi())

func _ready() -> void:
	port = int(Cfg.args.get("port", PORT))
	multiplayer.peer_disconnected.connect(gone)
	multiplayer.peer_connected.connect(patient)
	multiplayer.connected_to_server.connect(func(): hello.rpc_id(1, Defs.PROTOCOL, Cfg.me()))
	multiplayer.connection_failed.connect(func(): close(); failed.emit("No answer from that game. Check the address, that the host has opened a game, and that the host's firewall allows it."))
	multiplayer.server_disconnected.connect(func(): close(); lost.emit("The host closed the game."))

## Building a mountain can keep a slow computer busy for many seconds. Silence is only taken for a lost player after
## twenty, not five, or a slow guest would be thrown out just as the match starts.
func patient(id: int) -> void:
	if id != 1 and not multiplayer.is_server(): return      # guests have no line to each other
	var e := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var p := e.get_peer(id) if e else null
	if p: p.set_timeout(0, 20000, 30000)

func is_server() -> bool:
	return not online or multiplayer.is_server()

func my_id() -> int:
	return multiplayer.get_unique_id() if online else 1

func host(server_only := false) -> Error:
	var p := ENetMultiplayerPeer.new()
	var err := p.create_server(port, Defs.MAX_CARS + 2)
	if err != OK: return err
	multiplayer.multiplayer_peer = p
	online = true
	dedicated = server_only
	lobby = {mode=Cfg.mode, map=Cfg.map, time=Cfg.time, size=Cfg.size, skill=Cfg.skill, stock=Cfg.stock, playing=false, players=[] if server_only else [[1] + Cfg.me()]}
	beacon = PacketPeerUDP.new()
	if beacon.bind(DISCOVERY) != OK:
		push_warning("The port for finding games, %d, is busy; others must join by address." % DISCOVERY)
		beacon = null
	return OK

func join(address: String) -> Error:
	var ip := address.strip_edges()
	var pt := port
	if ip.count(":") == 1:
		pt = int(ip.get_slice(":", 1))
		ip = ip.get_slice(":", 0)
	if ip == "" or pt < 1 or pt > 65535: return ERR_INVALID_PARAMETER
	var p := ENetMultiplayerPeer.new()
	var err := p.create_client(ip, pt)
	if err != OK: return err
	multiplayer.multiplayer_peer = p
	online = true
	return OK

func close() -> void:
	if multiplayer.multiplayer_peer: multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	online = false
	lobby = {}
	if beacon: beacon.close()
	beacon = null

## The addresses that reach everyone on our networks. The size of a network is not known here, so the common ones
## are all tried: 256 addresses, as most homes have, up to 4096.
static func everyone(mine: PackedStringArray) -> Array:
	var out := {}
	for ip in mine:
		if ip.count(".") != 3 or ip.begins_with("127.") or ip.begins_with("169.254."): continue
		var p := ip.split(".")
		for more in [0, 1, 3, 7, 15]: out["%s.%s.%d.255" % [p[0], p[1], int(p[2]) | more]] = 1
	return out.keys()

## Whether macOS keeps the game off the local network: then every send there fails at once. Trying also makes macOS
## ask the player, the first time.
func blocked(address := "") -> bool:
	if OS.get_name() != "macOS" or everyone(IP.get_local_addresses()).is_empty(): return false
	var probe := PacketPeerUDP.new()
	probe.set_broadcast_enabled(true)
	probe.bind(0)
	var tries := ["255.255.255.255", "224.0.0.251"]
	var there := address.strip_edges().get_slice(":", 0)
	if there.is_valid_ip_address(): tries.append(there)
	var sent := false
	for t in tries:
		probe.set_dest_address(t, DISCOVERY)
		if probe.put_packet(MAGIC.to_ascii_buffer()) == OK: sent = true
	probe.close()
	return not sent

func find_games(seconds := 1.2) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var probe := PacketPeerUDP.new()
	probe.set_broadcast_enabled(true)
	probe.bind(0)
	var targets := ["255.255.255.255", "127.0.0.1"] + everyone(IP.get_local_addresses())
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	var next := 0
	while Time.get_ticks_msec() < end:
		if Time.get_ticks_msec() >= next:
			next = Time.get_ticks_msec() + 300
			for t in targets:
				probe.set_dest_address(t, DISCOVERY)
				probe.put_packet(MAGIC.to_ascii_buffer())
		await get_tree().process_frame
		while probe.get_available_packet_count() > 0:
			var data = JSON.parse_string(probe.get_packet().get_string_from_utf8())
			var ip := probe.get_packet_ip()
			if not data is Dictionary or data.get("game") != "Ramps": continue
			if found.any(func(g): return g.nonce == str(data.get("nonce"))): continue       # one host, several network cards
			found.append({address="%s:%d" % [ip, clampi(int(data.get("port", PORT)), 1, 65535)], name=Cfg.clean(str(data.get("name", "?")), 24), players=clampi(int(data.get("players", 0)), 0, 99),
				mode=clampi(int(data.get("mode", 0)), 0, Defs.MODES.size() - 1), playing=data.get("playing") == true, nonce=str(data.get("nonce")).left(20), same=int(data.get("proto", 0)) == Defs.PROTOCOL})
	probe.close()
	return found

func _process(_d: float) -> void:
	while beacon and beacon.get_available_packet_count() > 0:
		if beacon.get_packet().get_string_from_ascii() != MAGIC or lobby.is_empty(): continue
		beacon.set_dest_address(beacon.get_packet_ip(), beacon.get_packet_port())
		beacon.put_packet(JSON.stringify({game="Ramps", proto=Defs.PROTOCOL, port=port, nonce=nonce, name=Cfg.player_name if dedicated else Cfg.player_name + "'s game",
			players=lobby.players.size(), mode=lobby.mode, playing=lobby.playing}).to_utf8_buffer())

# --- the lobby ---
func seat_of(id: int) -> Array:
	for p in lobby.get("players", []):
		if p[0] == id: return p
	return []

func tell() -> void:
	for p in lobby.players:
		if p[0] > 1 and p[0] in multiplayer.get_peers(): lobby_is.rpc_id(p[0], lobby)
	lobby_changed.emit()

func tell_all(type: String, a: Array) -> void:
	for p in lobby.get("players", []):
		if p[0] > 1 and p[0] in multiplayer.get_peers(): ev.rpc_id(p[0], type, a)

## Our car, paint or upgrades changed while in a lobby.
func choose() -> void:
	if not online or lobby.is_empty(): return
	if multiplayer.is_server(): picked(1, Cfg.me())
	else: pick.rpc_id(1, Cfg.me())

## What another computer says about its player, made safe.
static func tidy(m: Variant) -> Array:
	if not m is Array or m.size() != 4: return ["Player", 0, 0, [0, 0, 0, 0, 0]]
	return [Cfg.clean(str(m[0]), 16), clampi(int(m[1]) if m[1] is int else 0, 0, Defs.CARS.size() - 1), clampi(int(m[2]) if m[2] is int else 0, 0, Defs.PAINTS.size() - 1), Defs.levels(m[3])]

func picked(id: int, m: Variant) -> void:
	var p := seat_of(id)
	if p.is_empty(): return
	var t := tidy(m)
	for i in 4: p[i + 1] = t[i]
	tell()

func gone(id: int) -> void:
	if lobby.is_empty() or not multiplayer.is_server(): return
	var p := seat_of(id)
	if dedicated and p: print("%s left" % p[1])
	lobby.players = lobby.players.filter(func(q): return q[0] != id)
	if world: world.leave(id)
	tell()

# --- to the host ---
@rpc("any_peer", "call_remote", "reliable")
func hello(proto: int, m: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if lobby.is_empty() or not multiplayer.is_server(): return
	if proto != Defs.PROTOCOL: refuse(id, "Different game version. Update both computers.")
	elif lobby.players.size() >= int(Cfg.args.get("max-players", Defs.MAX_CARS)): refuse(id, "That game is full.")
	elif seat_of(id).is_empty():
		var p: Array = [id] + tidy(m)
		lobby.players.append(p)
		if dedicated: print("%s joined" % p[1])
		if world and lobby.playing and not world.ended and world.join(p): welcome.rpc_id(id, world.now())
		tell()

func refuse(id: int, why: String) -> void:
	refused.rpc_id(id, why)
	await get_tree().create_timer(0.5).timeout
	if online and multiplayer.is_server() and id in multiplayer.get_peers(): multiplayer.multiplayer_peer.disconnect_peer(id)

@rpc("any_peer", "call_remote", "unreliable")
func commands(list: PackedFloat32Array) -> void:
	if world and multiplayer.is_server() and seat_of(multiplayer.get_remote_sender_id()): world.receive(multiplayer.get_remote_sender_id(), list)

@rpc("any_peer", "call_remote", "reliable")
func pick(m: Array) -> void:
	if multiplayer.is_server(): picked(multiplayer.get_remote_sender_id(), m)

# --- from the host ---
@rpc("authority", "call_remote", "reliable")
func refused(why: String) -> void:
	close()
	failed.emit(why)

@rpc("authority", "call_remote", "reliable")
func lobby_is(l: Dictionary) -> void:
	lobby = l
	lobby_changed.emit()

@rpc("authority", "call_remote", "reliable")
func welcome(info: Dictionary) -> void:
	joined.emit(info)

@rpc("authority", "call_remote", "unreliable_ordered")
func snap(data: PackedFloat32Array) -> void:
	if world: world.on_snap(data)

@rpc("authority", "call_remote", "reliable")
func ev(type: String, a: Array) -> void:
	if world: world.on_event(type, a)
