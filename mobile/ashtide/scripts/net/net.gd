extends Node
## Autoload "Net": the wire between phones on one Wi-Fi. It moves messages and finds rooms; it knows nothing
## about rules. One phone hosts and decides; the others send what their player does.
## Nothing here leaves the local network, and nothing runs until a room is opened or searched for.

signal connected                                   ## this phone reached the host
signal lost(reason: String)                        ## the link to the host ended
signal guest_left(peer: int)
signal told(from: int, kind: String, data: Array)   ## reliable, in order
signal streamed(from: int, data: PackedFloat32Array) ## newest wins
signal news(state: Array)
signal rooms_changed

const PORT := 47717
const FIND := 47718
const VERSION := 1                 ## raise when messages change; different versions refuse each other politely
const HELLO := "WRATH?"
const MAX_GUESTS := 7
const FLOOD := 240                 ## messages a second from one guest before it is dropped

var rooms: Array[Dictionary] = []  ## found on this Wi-Fi: {ip, host, mode, map, people, open}
var dial := PORT                   ## tests route guests through a bad line on another port
var _peer: ENetMultiplayerPeer
var _hosting := false
var _answer: PacketPeerUDP         ## host side of the search
var _ask: PacketPeerUDP            ## guest side
var _ask_t := 0.0
var _seen := {}                    ## ip -> last answer, ms
var _card := {}                    ## what the host tells searchers
var _count := {}
var _count_t := 0.0
var _dialing := 0.0                ## seconds left for the host to answer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	(multiplayer as SceneMultiplayer).server_relay = false      # guests talk to the host, never through it to each other
	multiplayer.connected_to_server.connect(func() -> void: connected.emit())
	multiplayer.connection_failed.connect(func() -> void: _drop("NET_FAILED"))
	multiplayer.server_disconnected.connect(func() -> void: _drop("NET_HOST_LEFT"))
	multiplayer.peer_disconnected.connect(func(id: int) -> void:
		_count.erase(id)
		if _hosting:
			guest_left.emit(id))


# ------------------------------------------------------------ addresses
## Private IPv4 addresses of this phone, the Wi-Fi or hotspot one first.
static func addresses() -> Array[String]:
	var good: Array[String] = []
	var rest: Array[String] = []
	for i: Dictionary in IP.get_local_interfaces():
		for a: String in i.addresses:
			if not a.is_valid_ip_address() or ":" in a or a.begins_with("127.") or a.begins_with("169.254."):
				continue
			var b := a.split(".")
			var own := a.begins_with("192.168.") or a.begins_with("10.") or (b[0] == "172" and b[1].to_int() >= 16 and b[1].to_int() < 32)
			if not own:
				continue
			var n := String(i.name).to_lower()
			if n.begins_with("wl") or n.begins_with("ap") or n.begins_with("swlan") or n.begins_with("en") or n.begins_with("eth") or a.begins_with("192.168."):
				good.append(a)
			else:
				rest.append(a)
	return good + rest


## Five digits a friend can read out: the half of the address that differs between phones on one Wi-Fi.
static func code() -> String:
	var a := addresses()
	if a.is_empty():
		return ""
	var b := a[0].split(".")
	return "%05d" % (b[2].to_int() * 256 + b[3].to_int())


## Addresses a code may mean, seen from this phone.
static func decode(text: String) -> Array[String]:
	var out: Array[String] = []
	if text.length() != 5 or not text.is_valid_int() or text.to_int() < 0 or text.to_int() > 65535:
		return out
	var n := text.to_int()
	for a in addresses():
		var b := a.split(".")
		var ip := "%s.%s.%d.%d" % [b[0], b[1], n / 256, n % 256]
		if ip not in out:
			out.append(ip)
	return out


# ------------------------------------------------------------ link
func host() -> Error:
	close()
	_peer = ENetMultiplayerPeer.new()
	var e := _peer.create_server(PORT, MAX_GUESTS)
	if e != OK:
		_peer = null
		return e
	multiplayer.multiplayer_peer = _peer
	_hosting = true
	_answer = PacketPeerUDP.new()
	if _answer.bind(FIND) != OK:                     # searching will not find us, but the code still works
		_answer = null
	return OK


func join(ip: String) -> Error:
	close()
	_peer = ENetMultiplayerPeer.new()
	var e := _peer.create_client(ip, dial)
	if e != OK:
		_peer = null
		return e
	multiplayer.multiplayer_peer = _peer
	_dialing = 6.0
	return OK


func close() -> void:
	_dialing = 0.0
	search(false)
	_answer = null
	_hosting = false
	_count.clear()
	if _peer:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func kick(id: int) -> void:
	if _hosting and _peer:
		_peer.disconnect_peer(id)


func _drop(reason: String) -> void:
	if _peer == null or _hosting:
		return
	close()
	lost.emit(reason)


func me() -> int:
	return multiplayer.get_unique_id() if _peer else 1


## Round trip to a guest (or to the host) in seconds.
func delay(id := 1) -> float:
	if _peer == null or not multiplayer.get_peers().has(id):
		return 0.0
	return _peer.get_peer(id).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) / 1000.0


func online() -> bool:
	return _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


# ------------------------------------------------------------ messages
## to 0 is everyone. Guests can only reach the host.
func tell(to: int, kind: String, data: Array = []) -> void:
	if not online():
		return
	if to == 0:
		_tell.rpc(kind, data)
	elif to != me():
		_tell.rpc_id(to, kind, data)


func stream(to: int, data: PackedFloat32Array) -> void:
	if not online():
		return
	if to == 0:
		_stream.rpc(data)
	else:
		_stream.rpc_id(to, data)


func spread(state: Array) -> void:
	if online() and _hosting:
		_news.rpc(state)


@rpc("any_peer", "call_remote", "reliable")
func _tell(kind: String, data: Array) -> void:
	var from := multiplayer.get_remote_sender_id()
	if _trusted(from):
		told.emit(from, kind, data)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _stream(data: PackedFloat32Array) -> void:
	var from := multiplayer.get_remote_sender_id()
	if _trusted(from):
		streamed.emit(from, data)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _news(state: Array) -> void:
	news.emit(state)


## Guests listen to the host only; the host listens to everyone, but not without limit.
func _trusted(from: int) -> bool:
	if not _hosting:
		return from == 1
	_count[from] = int(_count.get(from, 0)) + 1
	if _count[from] > FLOOD:
		kick(from)
		return false
	return true


# ------------------------------------------------------------ finding rooms
## The host keeps its card up to date; searchers get it as an answer.
func show_card(card: Dictionary) -> void:
	_card = card


func search(on: bool) -> void:
	if on == (_ask != null):
		return
	rooms.clear()
	_seen.clear()
	_ask = null
	if on:
		_ask = PacketPeerUDP.new()
		_ask.bind(0)
		_ask.set_broadcast_enabled(true)
		_ask_t = 0.0


func _process(delta: float) -> void:
	if _dialing > 0.0:
		_dialing = 0.0 if online() else _dialing - delta
		if _dialing < 0.0:
			_drop("NET_FAILED")
	_count_t += delta
	if _count_t >= 1.0:
		_count_t = 0.0
		_count.clear()
	if _answer:
		var n := 0
		while _answer.get_available_packet_count() > 0 and n < 20:
			n += 1
			var q := _answer.get_packet()
			if q.size() < 16 and q.get_string_from_ascii() == HELLO:
				_answer.set_dest_address(_answer.get_packet_ip(), _answer.get_packet_port())
				_answer.put_packet(JSON.stringify(_card).to_utf8_buffer())
	if _ask:
		_ask_t -= delta
		if _ask_t <= 0.0:
			_ask_t = 1.5
			_call_out()
		while _ask and _ask.get_available_packet_count() > 0:
			_note(_ask.get_packet(), _ask.get_packet_ip())
		var now := Time.get_ticks_msec()
		var before := rooms.size()
		rooms = rooms.filter(func(r: Dictionary) -> bool: return now - int(_seen.get(r.ip, 0)) < 5000)
		if rooms.size() != before:
			rooms_changed.emit()


## Broadcast first, then every neighbour by name: many phones ignore broadcasts to save power.
func _call_out() -> void:
	var q := HELLO.to_ascii_buffer()
	_ask.set_dest_address("255.255.255.255", FIND)
	_ask.put_packet(q)
	for a in addresses().slice(0, 2):
		var b: PackedStringArray = a.rsplit(".", true, 1)
		for i in range(1, 255):
			_ask.set_dest_address("%s.%d" % [b[0], i], FIND)
			_ask.put_packet(q)


func _note(raw: PackedByteArray, ip: String) -> void:
	if raw.size() > 600:
		return
	var d: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if d is not Dictionary or int(d.get("v", 0)) != VERSION:
		return
	var card := {"ip": ip, "host": clean_name(str(d.get("host", ""))), "mode": str(d.get("mode", "")), "map": str(d.get("map", "")), "people": clampi(int(d.get("people", 1)), 1, 8), "open": bool(d.get("open", false))}
	if card.mode not in RoomConfig.MODES or card.map not in RoomConfig.MAPS:
		return
	_seen[ip] = Time.get_ticks_msec()
	for i in rooms.size():
		if rooms[i].ip == ip:
			if rooms[i] != card:
				rooms[i] = card
				rooms_changed.emit()
			return
	if rooms.size() < 12:
		rooms.append(card)
		rooms_changed.emit()


## Names come from other phones: short, one line, plain letters.
static func clean_name(s: String) -> String:
	var out := ""
	for ch in s.strip_edges():
		if ch.unicode_at(0) >= 32 and ch not in ["[", "]", "{", "}", "<", ">", "%"]:
			out += ch
		if out.length() >= 14:
			break
	return out if out.strip_edges() != "" else "?"
