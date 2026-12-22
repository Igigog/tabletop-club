extends PopupMenu

class_name UnresizedPopupMenu

@export var forced_size: Vector2i

func _get_contents_minimum_size() -> Vector2:
	return forced_size
