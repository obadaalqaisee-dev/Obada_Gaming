extends Node
## Close-up line-up of characters and weapons for art checks: godot res://tests/showcase.tscn -- <out prefix>
func _ready() -> void:
	var out := OS.get_cmdline_user_args()[0]
	Settings.persist = false
	for x in OS.get_cmdline_user_args():
		if x.begins_with("--quality="):
			Settings.quality = x.get_slice("=", 1)
	Settings.apply()
	var m := Match.new()
	add_child(m)
	m.set_physics_process(false)
	m.player.control = false
	m.player.position = Vector3(12, 0, 12)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var cam := m._cine
	cam.current = true
	m.set_process(false)
	var i := 0
	for k: String in ["ashen_drifter", "ashen_docker", "ashen_stray", "ashen_clerk", "ashen_hulk"]:
		var a := Ashen.new()
		a.data = (load("res://data/enemies/%s.tres" % ("hulk" if k == "ashen_hulk" else "drifter")) as EnemyData).duplicate()
		a.data.models = [load("res://assets/characters/%s.glb" % k)] as Array[PackedScene]
		a.target = m.player
		a.fx = m.fx
		m.add_child(a)
		a.global_position = Vector3(-1.9 + i * 1.05, 0, 11.6 - (0.5 if i == 4 else 0.0))
		a.reset_physics_interpolation()
		a._model.rotation.y = 0.15
		a._anim.play([&"idle", &"walk_a", &"walk_b", &"attack_a", &"roar"][i])
		a._anim.seek([0.4, 0.3, 0.4, 0.33, 0.8][i], true)
		a._anim.pause()
		a.set_physics_process(false)
		i += 1
	await _snap(cam, Vector3(0.3, 1.5, 15.2), Vector3(0.3, 1.0, 11), out + "_a.png")
	await _snap(cam, Vector3(-1.75, 1.62, 12.75), Vector3(-1.9, 1.52, 11.6), out + "_b.png")
	var p := m.player
	p.position = Vector3(-14.5, 0, 12.5)
	p._combat = 99.0
	for w in 2:
		p.arsenal.select([1, 0][w])
		for f in 40:
			p._combat = 5.0
			await get_tree().physics_frame
		var o := p.global_position
		await _snap(cam, o + ([Vector3(1.7, 1.5, -1.2), Vector3(-1.2, 1.55, -1.5)][w] as Vector3), o + Vector3(0, 1.25, -0.3), out + "_p%d.png" % w)
	get_tree().quit()

func _snap(cam: Camera3D, pos: Vector3, at: Vector3, path: String) -> void:
	cam.look_at_from_position(pos, at)
	for f in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", path)
