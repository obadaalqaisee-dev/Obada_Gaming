extends Node
## Autoload "Stock": reads the game's files on other threads while something is already on screen, and keeps
## them, so neither the launch nor a match start freezes the phone and nothing is read twice.

signal ready_all

const AT_ONCE := 4
## What the first scene shows comes first; the rest arrives while it plays.
const FIRST: Array[String] = ["res://assets/characters/", "res://assets/models/", "res://assets/textures/"]
const LATER: Array[String] = ["res://assets/audio/", "res://data/enemies/", "res://data/weapons/", "res://data/maps/", "res://shaders/"]

var _held := {}
var _todo: Array[String] = []
var _open: Array[String] = []
var _first := 0
var _done := 0
var _started := false


func start() -> void:
	if _started:
		return
	_started = true
	for d in FIRST:
		_list(d, [".glb"] if d != FIRST[2] else [".jpg", ".png"])
	_first = _todo.size()
	for d in LATER:
		_list(d, [".ogg", ".tres", ".gdshader"])


func _list(dir: String, ends: Array) -> void:
	for f in ResourceLoader.list_directory(dir):
		if ends.any(func(e: String) -> bool: return f.ends_with(e)):
			_todo.append(dir + f)


## 0..1 of what the first scene needs.
func progress() -> float:
	return 1.0 if _first == 0 else minf(1.0, float(_done) / _first)


func busy() -> bool:
	return not _todo.is_empty() or not _open.is_empty()


## Holds on to the materials of a map after it is gone. Their shaders go with the last material that uses them,
## and the next match would have to prepare every one again.
func keep(world: Node) -> void:
	for n: GeometryInstance3D in world.find_children("*", "GeometryInstance3D", true, false):
		_hold(n.material_override)
		_hold(n.material_overlay)
		var mesh: Mesh = null
		if n is MeshInstance3D:
			mesh = (n as MeshInstance3D).mesh
			for i in (n as MeshInstance3D).get_surface_override_material_count():
				_hold((n as MeshInstance3D).get_surface_override_material(i))
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh:
			mesh = (n as MultiMeshInstance3D).multimesh.mesh
		elif n is GPUParticles3D:
			_hold((n as GPUParticles3D).process_material)
			mesh = (n as GPUParticles3D).draw_pass_1
		if mesh:
			for i in mesh.get_surface_count():
				_hold(mesh.surface_get_material(i))


func _hold(m: Material) -> void:
	if m:
		_held[m] = true


func _process(_delta: float) -> void:
	if not _started:
		return
	for i in range(_open.size() - 1, -1, -1):
		var p := _open[i]
		var s := ResourceLoader.load_threaded_get_status(p)
		if s == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		if s == ResourceLoader.THREAD_LOAD_LOADED:
			_held[p] = ResourceLoader.load_threaded_get(p)
		_open.remove_at(i)
		_done += 1
	while _open.size() < AT_ONCE and not _todo.is_empty():
		var p: String = _todo.pop_front()
		if ResourceLoader.load_threaded_request(p) == OK:
			_open.append(p)
		else:
			_done += 1
	if not busy():
		set_process(false)
		ready_all.emit()
