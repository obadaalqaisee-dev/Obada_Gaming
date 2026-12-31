class_name Branding
extends Resource
## The single place for the name shown in the opening. Edit data/branding.tres, nothing else.

@export var presenter := ""
## A small line above the name, as a translation key. Leave empty for none.
@export var line_key := ""


static func current() -> Branding:
	return load("res://data/branding.tres")
