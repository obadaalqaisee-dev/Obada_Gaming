extends Node
## Captures for the opening, the rooms and matches.
## godot --fixed-fps 60 res://tests/scene_shot.tscn -- <what> [--lang=ar] <seconds> <out.png> ...
## what: opening, opening-calm, room, tdm, domination, result, top, night. Seconds count from the start of the scene.
## Frames between shots run undrawn (needs --fixed-fps; do not add GPU particles to anything captured this way).
func _ready() -> void:
	Settings.persist = false
	Settings.adaptive = false
	var a := OS.get_cmdline_user_args()
	var what := a[0]
	for x in a:
		if x.begins_with("--lang="):
			Settings.language = x.get_slice("=", 1)
		if x.begins_with("--quality="):
			Settings.quality = x.get_slice("=", 1)
	Settings.play_intro = what.begins_with("opening")
	Settings.calm_scares = what == "opening-calm"
	Settings.apply()
	seed(5)
	RenderingServer.render_loop_enabled = false
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	if what.begins_with("opening"):
		while main.opening == null:
			await get_tree().process_frame
	else:
		await get_tree().create_timer(2.0).timeout
	main.hud.controls.visible_touch = true
	(main.hud.get_parent() as CanvasLayer).visible = false
	match what:
		"room": main.menus.rooms.emit()
		"night":
			main._start(true)
			await get_tree().create_timer(1.5).timeout
			var n: Match = main.game
			n.wave = 1                               # straight to the wave that brings the spitters
			n.rest_left = 0.1
			main.hud.controls.set_meta("bot", true)
			var pilot := Autopilot.new()
			pilot.match_ref = n
			pilot.god = true
			n.add_child(pilot)
		"tdm", "domination", "result", "top", "crew":
			var c := RoomConfig.new()
			c.set_mode("domination" if what == "top" else ("tdm" if what in ["result", "crew"] else what))
			main.session.create_room(c)
			main.session.start_match()
			await get_tree().create_timer(1.0).timeout
			main.hud.controls.set_meta("bot", true)
			if what == "crew":                      # line-up of everyone who can fight in a room
				await get_tree().create_timer(0.6).timeout
				var g: ArenaMatch = main.game
				g.set_physics_process(false)
				main.hud.visible = false
				var line := [g.people[1], g.people[2], g.people[0], g.people[4], g.people[5]]
				for i in 5:
					line[i].global_position = Vector3(-1.4 + i * 0.9, 0.05, 11.6)
					line[i]._body_yaw = 0.2 - i * 0.1
					line[i].reset_physics_interpolation()
				var x := -3.4
				for k: String in ["ashen_stray", "ashen_spitter"]:
					var d := (load("res://data/enemies/drifter.tres") as EnemyData).duplicate() as EnemyData
					d.models = [load("res://assets/characters/%s.glb" % k)] as Array[PackedScene]
					var z := Ashen.create(d)
					g.add_child(z)
					z.set_physics_process(false)
					z.global_position = Vector3(x, 0, 11.6)
					z.reset_physics_interpolation()
					z._anim.play(&"idle")
					x += 0.85
				g._focus = null
				g._cine.current = true
				g._cine.look_at_from_position(Vector3(-0.6, 1.45, 14.9), Vector3(-0.6, 1.0, 11.6))
			else:
				main.game.add_brain(main.game.player)
			if what == "result":
				await get_tree().create_timer(30.0).timeout
				main.game.rules._finish(false)
			if what == "top":
				main.game._cine.current = true
				main.hud.visible = false
				main.game.harbor.environment.fog_enabled = false
				main.game.harbor.environment.ambient_light_energy = 4.0
				main.game.set_process(false)
				main.game._cine.projection = Camera3D.PROJECTION_ORTHOGONAL
				main.game._cine.size = 46.0
				main.game._cine.look_at_from_position(Vector3(0, 30, -3.5), Vector3(0, 0, -3.5), Vector3(0, 0, -1))
	(main.hud.get_parent() as CanvasLayer).visible = true
	var t := 0.0
	for i in range(1, a.size() - 1):
		if not a[i].is_valid_float():
			continue
		var wait := a[i].to_float() - t
		t = a[i].to_float()
		if wait > 0.0:
			var ui: CanvasLayer = main.hud.get_parent()
			ui.visible = false                     # canvas polygons pile up on the GPU side while nothing is drawn
			await get_tree().create_timer(wait).timeout
			ui.visible = true
		RenderingServer.render_loop_enabled = true
		for f in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(a[i + 1])
		print("SHOT %s draws=%d prims=%d vram=%.0fMB" % [a[i + 1].get_file(), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0])
		RenderingServer.render_loop_enabled = false
	get_tree().quit()
