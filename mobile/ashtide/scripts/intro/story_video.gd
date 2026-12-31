class_name StoryVideo
extends Node
## Plays the owner's story film when it is present. Same contract as Opening and Quarrel.

signal finished

const PATH := "res://assets/video/story.ogv"      ## Ogg Theora, the format the engine plays

var done := false
var _t := 0.0
var _p: VideoStreamPlayer


static func present() -> bool:
	return ResourceLoader.exists(PATH)


static func create(_w: GameWorld) -> StoryVideo:
	return StoryVideo.new()


func _ready() -> void:
	Sfx.score({}, 0.1)
	var layer := CanvasLayer.new()
	add_child(layer)
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(back)
	var fit := AspectRatioContainer.new()
	fit.ratio = 16.0 / 9.0
	fit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fit)
	_p = VideoStreamPlayer.new()
	_p.stream = load(PATH)
	_p.expand = true
	_p.bus = &"Effects"
	_p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_p.finished.connect(finish)
	fit.add_child(_p)
	_p.play()


func _process(delta: float) -> void:
	_t += delta


func skip() -> void:
	if _t > 0.35:
		finish()


func finish() -> void:
	if done:
		return
	done = true
	_p.stop()
	Settings.seen_story = true
	Settings.save_file()
	finished.emit()
