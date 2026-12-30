extends PanelContainer
class_name ModPreview

@onready var label: Label = $HBoxContainer/Label
@onready var _id_label: Label = $HBoxContainer/TextureRect/PanelContainer/Label
@onready var texture_rect: TextureRect = $HBoxContainer/TextureRect
@onready var mod_preview: PanelContainer = $"."

var selected: bool = false
signal preview_toggled(selected: bool)

func set_text(text: String, id: String) -> void:
	label.text = text
	_id_label.text = id

func set_image(image: Image) -> void:
	texture_rect.texture = ImageTexture.create_from_image(image)

func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed():
		selected = !selected
		var stylebox: StyleBox = mod_preview.get_theme_stylebox("panel").duplicate()
		stylebox.set("border_color", Color.DARK_GOLDENROD if selected else Color.TRANSPARENT)
		add_theme_stylebox_override("panel", stylebox)
		preview_toggled.emit(selected)
