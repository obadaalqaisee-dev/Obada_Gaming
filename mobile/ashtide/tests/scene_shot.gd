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
	Settings.launch_story = false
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
	while main._busy or (main.menus.current() != "title" and main.opening == null):
		await get_tree().process_frame
	match what:
		"title": pass
		"loading":
			main.menus.close()
			main._fade.modulate.a = 1.0
			main._wait.visible = true
			main._wait.value = 0.6
		"chapters":
			Settings.chapter = 2
			main.menus.chapters()
		"choice": main.menus.choice()
		"ch3", "ch4":
			Settings.chapter = 3
			main._play_chapter(2 if what == "ch3" else 3, true)
			await get_tree().create_timer(1.5).timeout
			main.hud.controls.set_meta("bot", true)
			var pal := Autopilot.new()
			pal.match_ref = main.game
			pal.god = true
			main.game.wave = 1 if what == "ch4" else 0
			main.game.rest_left = 0.1
			main.game.add_child(pal)
		"story", "eruption", "secret", "gate", "close", "enter":
			main._opening({"story": Quarrel.create, "eruption": Eruption.create, "secret": Secret.create, "gate": LastGate.create,
				"close": LastGate.create.bind("close"), "enter": LastGate.create.bind("enter")}[what])
			while main.opening == null:
				await get_tree().process_frame
		"room": main.menus.rooms.emit()
		"friends": main.menus.friends()
		"keypad": main.menus.keypad()
		"silent": main.menus.notice("NET_SILENT", main.menus.friends)
		"shared", "duel":
			var rc := RoomConfig.new()
			rc.set_mode("duel" if a[0] == "duel" else "tdm")
			Settings.room = rc.to_dict()
			main.menus.open_shared.emit()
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
		"tdm", "domination", "result", "top", "crew", "thumb":
			var c := RoomConfig.new()
			for x in a:
				if x.begins_with("--map="):
					c.map = x.get_slice("=", 1)
				if x.begins_with("--gun="):
					c.gun = x.get_slice("=", 1)
			c.set_mode("domination" if what == "top" else ("tdm" if what in ["result", "crew", "thumb"] else what))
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
				var x := -4.6
				for k: String in ["ashen_stray", "ashen_docker", "ashen_drifter", "ashen_clerk"]:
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
				g._cine.look_at_from_position(Vector3(-1.3, 1.45, 15.6), Vector3(-1.3, 1.0, 11.6))
			else:
				main.game.add_brain(main.game.player)
			if what == "result":
				await get_tree().create_timer(30.0).timeout
				main.game.rules._finish(false)
			if what == "thumb":                     # a picture of the map for the room screen
				main.hud.visible = false
				for p in main.game.people:
					p.visible = false
				main.game.set_process(false)
				main.game._cine.current = true
				main.game._cine.fov = 70.0
				var eye: Array = {"quay7": [Vector3(9, 4.2, 13), Vector3(-4, 1.2, -6)], "souk": [Vector3(3.5, 2.0, 9.5), Vector3(-1.5, 1.4, -4)], "tunnels": [Vector3(2.0, 2.2, 8), Vector3(-2, 1.2, -6)]}[c.map]
				main.game._cine.look_at_from_position(eye[0], eye[1])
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
	if "--heroes" in a:                                # the two playable survivors, posed like their concept art
		var g: ArenaMatch = main.game
		for p in g.people:
			p.visible = false
		for z in g.get_children():
			if z is Ashen:
				z.visible = false
		var i := 0
		for k: String in ["faris", "ziad"]:
			var p := Player.new()
			p.look = k
			p.local = false
			p.fx = g.fx
			p.match_ref = g
			p.control = false
			p.position = Vector3(-0.42 + i * 0.84, 0.0, 13.2)
			g.add_child(p)
			p.yaw = PI + (0.35 if i == 0 else -0.2) + (PI if "--back" in a else 0.0)
			p._body_yaw = p.yaw + PI
			i += 1
		await get_tree().create_timer(0.5).timeout
		var c := g._cine
		if "--face" in a:
			c.look_at_from_position(Vector3(0.0, 1.66, 14.35), Vector3(0.0, 1.62, 13.2))
		else:
			c.look_at_from_position(Vector3(0.0, 1.15, 15.9), Vector3(0.0, 0.98, 13.2))
	if "--dead" in a:                                  # portrait of the Ashen
		main.game._cine.look_at_from_position(Vector3(-3.4, 1.5, 13.0), Vector3(-3.4, 1.4, 11.6))
	if "--close" in a:                                 # portrait of the middle of the line-up
		main.game._cine.look_at_from_position(Vector3(-0.15, 1.62, 12.75), Vector3(-0.15, 1.5, 11.6))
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
