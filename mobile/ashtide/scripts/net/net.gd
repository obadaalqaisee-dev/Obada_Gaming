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
const NEWS := 47719                 ## where searchers hear rooms announce themselves
const VERSION := 4                 ## raise when messages change; different versions refuse each other politely
const HELLO := "WRATH?"
const MAX_GUESTS := 7
const FLOOD := 240                 ## messages a second from one guest before it is dropped

var rooms: Array[Dictionary] = []  ## found on this Wi-Fi: {ip, host, mode, map, people, open}
var last_host := ""                ## where this phone last had a room, for going back after a cut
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
var wifi := ""                     ## this phone's Wi-Fi address as Android gives it; empty on a hotspot or a PC
var patience := 30.0               ## how long a guest keeps knocking: the host may be away for a moment, sending the code
var _doors: Array[String] = []     ## addresses being knocked at
var _knock := 0                    ## which one is next
var _dial_t := 0.0                 ## left for this knock
var _dial_all := 0.0               ## left for all of them
var _heard := false                ## the host's phone answered a plain question, whatever the game link does
var _ask_door_t := 0.0
var _sweep := -1
var _near: Array[String] = []      ## own addresses while searching
var _shout_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	(multiplayer as SceneMultiplayer).server_relay = false      # guests talk to the host, never through it to each other
	multiplayer.connected_to_server.connect(func() -> void: connected.emit())
	multiplayer.connection_failed.connect(func() -> void: _dial_t = minf(_dial_t, 0.4))
	multiplayer.server_disconnected.connect(func() -> void: _drop("NET_HOST_LEFT"))
	multiplayer.peer_disconnected.connect(func(id: int) -> void:
		_count.erase(id)
		if _hosting:
			guest_left.emit(id))


# ------------------------------------------------------------ addresses
## Android: finds the Wi-Fi address, and sends everything through Wi-Fi. A phone whose Wi-Fi has no internet
## otherwise uses mobile data, where the friend's phone does not exist. Every step may be missing on some phone.
func use_wifi() -> void:
	if OS.get_name() != "Android" or not Engine.has_singleton("AndroidRuntime"):
		return
	wifi = ""
	var ctx: Variant = Engine.get_singleton("AndroidRuntime").call("getApplicationContext")
	if ctx == null:
		return
	var cm: Variant = ctx.call("getSystemService", "connectivity")
	if cm == null:
		return
	var all: Variant = cm.call("getAllNetworks")
	if all is not Array:
		return
	for n: Variant in all:
		var caps: Variant = cm.call("getNetworkCapabilities", n) if n != null else null
		if caps == null or caps.call("hasTransport", 1) != true or caps.call("hasTransport", 4) == true:     # Wi-Fi, and not a VPN on top of it
			continue
		var props: Variant = cm.call("getLinkProperties", n)
		if props != null:
			wifi = address_in(str(props.call("toString")))
		cm.call("bindProcessToNetwork", n)
		return
	cm.call("bindProcessToNetwork", null)            # no Wi-Fi: perhaps this phone is the hotspot; let it choose its own way


## The first IPv4 address with a prefix in Android's description of a network.
static func address_in(text: String) -> String:
	var m := RegEx.create_from_string("LinkAddresses: \\[[^\\]]*?(\\d+\\.\\d+\\.\\d+\\.\\d+)/\\d+").search(text)
	return m.get_string(1) if m else ""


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
			var n := String(i.name).to_lower()
			var near := ["wl", "ap", "swlan", "softap", "en", "eth"].any(func(x: String) -> bool: return n.begins_with(x))
			if not own and not near:                    # some schools and offices hand out other addresses on Wi-Fi
				continue
			if near or a.begins_with("192.168."):
				good.append(a)
			else:
				rest.append(a)
	var all := good + rest
	if Net.wifi != "":
		all.erase(Net.wifi)
		all.push_front(Net.wifi)
	return all


## Five digits a friend can read out: the half of the address that differs between phones on one Wi-Fi.
static func code() -> String:
	var a := addresses()
	if a.is_empty():
		return ""
	var b := a[0].split(".")
	return "%05d" % (b[2].to_int() * 256 + b[3].to_int())


## Digits as an Arabic or Persian keyboard types them, without spaces.
static func latin(raw: String) -> String:
	var out := ""
	for ch in raw:
		var u := ch.unicode_at(0)
		if u >= 0x660 and u <= 0x669:
			out += str(u - 0x660)
		elif u >= 0x6F0 and u <= 0x6F9:
			out += str(u - 0x6F0)
		elif u > 32 and u < 0x200B:
			out += ch
	return out


## Addresses a code may mean, seen from this phone.
static func decode(raw: String) -> Array[String]:
	var out: Array[String] = []
	var text := latin(raw)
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
	use_wifi()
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
	else:
		_answer.set_broadcast_enabled(true)          # on Android this also asks the phone to let such messages in
	return OK


## Knocks at every address in turn until one opens or patience runs out.
func seek(where: Array[String]) -> Error:
	close()
	if where.is_empty():
		return ERR_CANT_CONNECT
	use_wifi()
	_doors = where
	_knock = 0
	_heard = false
	_dial_all = patience
	_ask = _listener()
	return _join(where[0])


func _join(ip: String) -> Error:
	_hang_up()
	_peer = ENetMultiplayerPeer.new()
	var e := _peer.create_client(ip, dial)
	if e != OK:
		_peer = null
		return e
	multiplayer.multiplayer_peer = _peer
	_dial_t = 5.0
	return OK


## Ends the link later in this frame, unless a new one has taken its place by then.
func close_later() -> void:
	var old := _peer
	(func() -> void:
		if _peer == old:
			close()).call_deferred()


func close() -> void:
	_dial_all = 0.0
	_doors = []
	search(false)
	_answer = null
	_hosting = false
	_count.clear()
	_hang_up()


func _hang_up() -> void:
	if _peer:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func kick(id: int) -> void:
	if _hosting and _peer:
		_peer.disconnect_peer(id)


func _drop(reason: String) -> void:
	if _peer == null or _hosting or _dial_all > 0.0:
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
		use_wifi()
		_ask = _listener()
		_ask_t = 0.0
		_sweep = -1
		_near.clear()


func _listener() -> PacketPeerUDP:
	var u := PacketPeerUDP.new()
	if u.bind(NEWS) != OK:
		u.bind(0)
	u.set_broadcast_enabled(true)
	return u


func _broadcasts() -> Array[String]:
	var out: Array[String] = ["255.255.255.255"]
	for a in addresses().slice(0, 2):
		out.append(a.rsplit(".", true, 1)[0] + ".255")
	return out


func _knocking(delta: float) -> void:
	if online():
		last_host = _doors[_knock % _doors.size()]
		_dial_all = 0.0
		_doors = []
		search(false)
		return
	_dial_all -= delta
	_dial_t -= delta
	_ask_door_t -= delta
	if _ask_door_t <= 0.0 and _ask:                  # a plain question besides, to tell "no answer" from "no game link"
		_ask_door_t = 1.0
		for ip in _doors:
			_ask.set_dest_address(ip, FIND)
			_ask.put_packet(HELLO.to_ascii_buffer())
	if _dial_all <= 0.0:
		var why := "NET_FAILED" if _heard else "NET_SILENT"
		close()
		lost.emit(why)
	elif _dial_t <= 0.0:
		_knock += 1
		if _join(_doors[_knock % _doors.size()]) != OK:
			_dial_t = 1.0


func _process(delta: float) -> void:
	if _dial_all > 0.0:
		_knocking(delta)
	_count_t += delta
	if _count_t >= 1.0:
		_count_t = 0.0
		_count.clear()
	if _answer:
		_shout_t -= delta
		if _shout_t <= 0.0:                          # the room also calls out by itself; some phones only hear one of the two ways
			_shout_t = 1.5
			for b in _broadcasts():
				_answer.set_dest_address(b, NEWS)
				_answer.put_packet(JSON.stringify(_card).to_utf8_buffer())
		var n := 0
		while _answer.get_available_packet_count() > 0 and n < 20:
			n += 1
			var q := _answer.get_packet()
			if q.size() < 16 and q.get_string_from_ascii() == HELLO:
				_answer.set_dest_address(_answer.get_packet_ip(), _answer.get_packet_port())
				_answer.put_packet(JSON.stringify(_card).to_utf8_buffer())
	if _ask:
		_ask_t -= delta
		if _ask_t <= 0.0 and _doors.is_empty():
			_ask_t = 0.1
			_call_out()
		while _ask and _ask.get_available_packet_count() > 0:
			_note(_ask.get_packet(), _ask.get_packet_ip())
		var now := Time.get_ticks_msec()
		var before := rooms.size()
		rooms = rooms.filter(func(r: Dictionary) -> bool: return now - int(_seen.get(r.ip, 0)) < 5000)
		if rooms.size() != before:
			rooms_changed.emit()


## Broadcast, then every neighbour by name, a few at a time: a burst of hundreds is thrown away by many routers.
func _call_out() -> void:
	var q := HELLO.to_ascii_buffer()
	_sweep += 1
	if _sweep % 15 == 0:
		for b in _broadcasts():
			_ask.set_dest_address(b, FIND)
			_ask.put_packet(q)
	var part := _sweep % 15
	for a in addresses().slice(0, 2) if part == 0 or _near.is_empty() else _near:
		var b: PackedStringArray = a.rsplit(".", true, 1)
		if part == 0 and a not in _near:
			_near.append(a)
		for i in range(1 + part * 17, mini(255, 18 + part * 17)):
			_ask.set_dest_address("%s.%d" % [b[0], i], FIND)
			_ask.put_packet(q)


func _note(raw: PackedByteArray, ip: String) -> void:
	if raw.size() > 600:
		return
	var d: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if d is not Dictionary or int(d.get("v", 0)) != VERSION:
		return
	var card := {"ip": ip, "host": clean_name(str(d.get("host", ""))), "mode": str(d.get("mode", "")), "map": str(d.get("map", "")), "people": clampi(int(d.get("people", 1)), 1, 8), "open": bool(d.get("open", false))}
	if card.mode not in RoomConfig.MODES + RoomConfig.SIEGES or card.map not in RoomConfig.MAPS + [RoomConfig.SIEGE_MAP]:
		return
	if ip in _doors:
		_heard = true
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
