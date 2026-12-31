class_name PlayerInput
extends RefCounted
## One frame of intent. Touch, keyboard, gamepad and the autopilot all write here.

var move := Vector2.ZERO        ## x right, y forward, length 0..1
var look := Vector2.ZERO        ## radians this frame, consumed by the player
var fire := false
var aim := false
var reload := false             ## edge flags are cleared after use
var swap := false
var dodge := false
var grab := false               ## take the gun at your feet
var select := -1


## look is left alone: it is consumed per rendered frame, not per physics tick.
func clear_edges() -> void:
	reload = false
	swap = false
	dodge = false
	grab = false
	select = -1
