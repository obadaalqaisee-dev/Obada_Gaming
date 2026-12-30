extends Node
## Dev capture helper: godot --fixed-fps 60 res://tests/shot.tscn -- [game args] [--open=settings] [--lang=ar] <game seconds> <out.png> ...
## Frames between shots are simulated but not drawn, which keeps software rendering usable.
func _ready() -> void:
	Settings.persist = false
	var a := OS.get_cmdline_user_args()
	for x in a:
		if x.begins_with("--lang="):
			Settings.language = x.get_slice("=", 1)
		if x.begins_with("--quality="):
			Settings.quality = x.get_slice("=", 1)
	Settings.adaptive = false
	Settings.apply()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	if "--boarding" in a:
		await get_tree().create_timer(3.0).timeout
		main.game.wave = 4
		main.game._boarding()
	for i in a.size() - 1:
		if not a[i].is_valid_float():
			continue
		RenderingServer.render_loop_enabled = false
		await get_tree().create_timer(a[i].to_float(), true, false, false).timeout
		for x in a:
			match x:
				"--open=settings": main.menus.settings(main.menus.title)
				"--open=perk": main.menus.perk(["DAMAGE", "LEECH", "BLAST"] as Array[String])
				"--open=win": main.menus.result(true, {"score": 28450, "kills": 104, "headshots": 61, "time": 353.0, "wave": 5, "best": true, "accuracy": 0.52})
		if a[i + 1] != "x" and "--open" in " ".join(a):
			await get_tree().create_timer(1.6, true, false, true).timeout
		RenderingServer.render_loop_enabled = true
		for f in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(a[i + 1])
		print("SHOT %s draws=%d prims=%d objects=%d vram=%.0fMB tex=%.0fMB" % [a[i + 1], RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0])
	get_tree().quit()
