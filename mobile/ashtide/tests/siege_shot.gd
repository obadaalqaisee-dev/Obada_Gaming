extends Node
## Pictures of the survival mode: godot --fixed-fps 60 res://tests/siege_shot.tscn -- <out dir> [--lang=ar] [--quality=high] <what>...
## what: menu hall shop fight yard power quay tug down tend result top; with --guard: menu post mend held lostpost; with --errand: menu land lift crack back. Frames in between run undrawn, which needs
## --fixed-fps and no GPU particles.

var main: Node
var dir := ""


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _snap(what: String) -> void:
	var ui: CanvasLayer = main.hud.get_parent()
	ui.visible = true
	RenderingServer.render_loop_enabled = true
	for f in 5:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, what])
	print("SHOT %s draws=%d prims=%d vram=%.0fMB" % [what, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0])
	RenderingServer.render_loop_enabled = false
	ui.visible = false                             # canvas polygons pile up while nothing is drawn


func _place(p: Player, at: Vector3, yaw_deg: float, pitch := -0.08) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.yaw = deg_to_rad(yaw_deg)
	p.pitch = pitch
	p._body_yaw = p.yaw + PI
	p.reset_physics_interpolation()


func _ready() -> void:
	Settings.persist = false
	Settings.adaptive = false
	Settings.auto_quality = false
	Settings.play_intro = false
	Settings.launch_story = false
	Settings.calm_scares = true                  # no lightning by chance
	var a := OS.get_cmdline_user_args()
	dir = a[0]
	for x in a:
		if x.begins_with("--lang="):
			Settings.language = x.get_slice("=", 1)
		if x.begins_with("--quality="):
			Settings.quality = x.get_slice("=", 1)
	Settings.siege_mode = "defense" if "--guard" in a else ("mission" if "--errand" in a else "survival")
	Settings.apply()
	seed(5)
	RenderingServer.render_loop_enabled = false
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await _wait(2.0)
	while main._busy or main.menus.current() != "title":
		await get_tree().process_frame
	main.hud.controls.visible_touch = true
	if "title" in a:
		await _snap("title")
	if "menu" in a:
		main.menus.survival()
		await _wait(0.5)
		await _snap("menu")
	main.menus.survive.emit()
	await _wait(2.5)
	var m: SurvivalMatch = main.game
	var p := m.player
	main.hud.controls.set_meta("bot", true)
	m.rest_left = 9999.0
	for q: Player in m.people:
		q.shield = INF
	for what in a.slice(1):
		if what.begins_with("--") or what in ["menu", "title"]:
			continue
		var bots := what in ["fight", "yard", "tug"]
		for q: Player in m.people:
			if q.has_node("Bot"):
				q.get_node("Bot").set_physics_process(bots)
			q.input = PlayerInput.new()
		main.hud.controls.input = p.input
		if what in ["yard", "power", "quay", "tug", "top", "zombies"] and m.map.open_zones < 2:
			m._open(1)
		if what in ["quay", "tug", "top"] and m.map.open_zones < 3:
			m.map.power_on()
			m._open(2)
		match what:
			"hall":
				_place(p, Vector3(0.5, 0.05, -32.0), 180)
				_place(m.people[1], Vector3(-1.6, 0.05, -29.4), 170)
				_place(m.people[2], Vector3(2.6, 0.05, -28.6), 195)
				await _wait(4.0)
			"gate":
				_place(p, Vector3(0.0, 0.05, -21.4), 180, 0.02)
				await _wait(1.0)
			"shop":
				_place(p, Vector3(9.9, 0.05, -29.4), -75)
				m.wallets[p].earn(2000)
				await _wait(1.0)
			"locker":
				_place(p, Vector3(-9.9, 0.05, -24.6), 75)
				m.use(p)
				p.arsenal.give("shotgun")
				p.arsenal.select(1)
				p.arsenal.current().reserve = 7
				await _wait(1.0)
			"fight":
				_place(p, Vector3(0.5, 0.05, -31.0), 180)
				m.wave = 2
				m._start_wave(3)
				var b := m.add_brain(p, "rifle", true)
				p.arsenal.reset_kit(["pistol", "rifle"])
				await _wait(9.0)
				b.free()
			"yard":
				_place(p, Vector3(0.6, 0.05, -16.6), 200)
				m.rest_left = 9999.0
				var b := m.add_brain(p, "rifle", true)
				p.arsenal.reset_kit(["pistol", "rifle"])
				await _wait(6.0)
				b.free()
			"power":
				_place(p, Terminal.POWER + Vector3(1.4, 0.05, 2.2), 20)
				m.use(p)
				await _wait(6.0)
			"quay":
				_place(p, Vector3(-4.0, 0.05, 3.0), 205)
				_place(m.people[1], Vector3(-1.2, 0.05, 6.4), 190)
				_place(m.people[2], Vector3(-6.4, 0.05, 6.0), 215)
				await _wait(4.0)
			"radio":
				_place(p, Terminal.RADIO + Vector3(-0.8, 0.05, -1.8), 200)
				await _wait(1.0)
			"tug":
				_place(p, Vector3(1.0, 0.05, 7.0), 180)
				m.calling = true
				m.tug_left = 13.5
				m._start_wave(5)
				await _wait(15.0)
			"down", "tend", "downme":
				_place(p, Vector3(1.0, 0.05, -26.6), 120, -0.25)
				var f: Player = m.people[1]
				if what != "downme" and f.alive:
					_place(f, Vector3(-0.7, 0.05, -25.8), 0)
					f.shield = 0.0
					f.hurt(999.0, Vector3.ZERO)
				if what == "tend":
					p.bandages = 2
					_place(p, Vector3(0.5, 0.05, -25.2), 60, -0.25)
					await _wait(1.5)
					p.input.use = true
					await _wait(1.6)
				elif what == "downme":
					p.shield = 0.0
					p.hurt(999.0, Vector3.ZERO)
					await _wait(3.0)
				else:
					await _wait(2.2)
			"street":
				_place(p, Vector3(-22.0, 0.05, -38.6), 205)
				await _wait(1.0)
			"store":
				_place(p, Vector3(-20.0, 0.05, -29.4), 75)
				await _wait(1.0)
			"swim":
				m.map.power_on()
				_place(p, Vector3(-10.0, -2.7, 22.0), 100, -0.16)
				p.input.move = Vector2(0.75, 0.6)
				await _wait(1.9)
			"side":
				m.map.power_on()
				_place(p, Vector3(27.5, 0.05, 1.6), 40)
				await _wait(1.0)
			"land":
				await _wait(1.0)
				m._start_wave(0)
				_place(p, (m as MissionMatch).cans[0].global_position + Vector3(2.4, 0.05, 3.0), 38, -0.12)
				await _wait(4.0)
			"lift":
				var mi := m as MissionMatch
				if mi.stage < 0:
					m._start_wave(0)
				_place(p, Terminal.POWER + Vector3(2.0, 0.05, 1.6), 20, -0.15)
				mi._lift(p, mi.cans[1])
				mi._lift(m.people[1], mi.cans[2])
				_place(m.people[1], Terminal.POWER + Vector3(-1.6, 0.05, -2.6), 230)
				await _wait(1.0)
			"crack", "back":
				var mi := m as MissionMatch
				m.map.power_on()
				m.map.open_zone(0, 0)
				mi._go_to(MissionRules.SAFE)
				_place(p, MissionRules.SAFE_AT + Vector3(0.9, 0.05, 1.35), 30, -0.1)
				_place(m.people[1], MissionRules.SAFE_AT + Vector3(-1.9, 0.05, 3.2), 200)
				await _wait(3.0)
				p.input.use = true
				mi.crack = 0.35
				await _wait(3.0)
				if what == "back":
					mi.crack = 0.99
					await _wait(1.0)
					p.input.use = false
					_place(p, Vector3(-3.0, 0.05, 4.0), 205)
					_place(m.people[1], Vector3(-0.6, 0.05, 6.8), 190)
					mi.tug_left = 10.0
					await _wait(6.0)
			"post":
				p.arsenal.reset_kit(["pistol", "rifle"])
				_place(p, Terminal.POWER + Vector3(3.2, 0.05, 4.6), 38)
				m.wave = 2
				m._start_wave(4)
				for i in 5:
					m._spawn(&"drifter" if i < 3 else &"sprinter", 0.0)
					var e := m.alive[-1]
					e.post = (m as DefenseMatch).post
					e.global_position = Terminal.POWER + Vector3(-2.4 + i * 0.9, 0.05, -3.4 - (i % 2))
				p.input.aim = false
				await _wait(3.2)
			"mend":
				(m as DefenseMatch).post.health = 420.0
				_place(p, Terminal.POWER + Vector3(1.9, 0.05, 1.0), 60, -0.2)
				await _wait(0.5)
				p.input.use = true
				await _wait(2.0)
			"held":
				m.wave = 6
				m.phase = Match.Phase.WAVE
				(m as DefenseMatch)._held()
				await _wait(3.0)
				main.hud.visible = false
			"lostpost":
				(m as DefenseMatch).post.hurt(99999.0)
				await _wait(8.0)
			"result":
				m.phase = Match.Phase.WAVE
				m._leave(m.people.filter(func(q: Player) -> bool: return q.alive))
				await _wait(5.5)
			"top":
				m._cine.current = true
				m.harbor.environment.fog_enabled = false
				m.harbor.environment.ambient_light_energy = 5.0
				m.set_process(false)
				m._cine.projection = Camera3D.PROJECTION_ORTHOGONAL
				m._cine.size = 56.0
				m._cine.look_at_from_position(Vector3(0, 60, -10), Vector3(0, 0, -10), Vector3(0, 0, -1))
		await _snap(what)
		p.input.use = false
		if what not in ["result", "held", "lostpost"]:
			for e in m.alive.duplicate():
				e.queue_free()
			m.alive.clear()
			m.queue.clear()
			if m.phase == Match.Phase.WAVE and not m.calling:
				m.phase = Match.Phase.REST
				m.rest_left = 9999.0
	get_tree().quit()
