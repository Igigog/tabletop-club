# tabletop-club
# Copyright (c) 2020-2026 Benjamin 'drwhut' Beddows.
# Copyright (c) 2021-2026 Tabletop Club contributors (see game/CREDITS.tres).
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.

extends Window

signal entry_requested(pack: String, type: String, entry: Dictionary)

@onready var _load_button: Button = $VBoxContainer/HBoxContainer/LoadButton
@onready var _spin_box: SpinBox = $VBoxContainer/HBoxContainer/SpinBox
@onready var _preview_filter: VBoxContainer = $VBoxContainer/PreviewFilter
@onready var _status: Label = $VBoxContainer/HBoxContainer/StatusLabel

@export var db_types: Dictionary = {}
@export var load_button_text: String = "Load"
@export var status_text_one: String = "Loaded %s."
@export var status_text_multiple: String = "Loaded %d assets."

# Re-configure the preview filter, forcing it to read the AssetDB again.
# Use this if you know the AssetDB contents have changed.
func reconfigure() -> void:
	_preview_filter.setup()

func _ready() -> void:
	_preview_filter.db_types = db_types
	_load_button.text = load_button_text
	
func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.double_click and event.button_index == MOUSE_BUTTON_LEFT:
		_on_LoadButton_pressed()

func _on_LoadButton_pressed() -> void:
	var previews_selected: Array[Node] = get_tree().get_nodes_in_group("preview_selected")
	
	var num_pieces: int = 0
	var entry_name: String = ""
	for preview: Node in previews_selected:
		if preview is Preview:
			var entry: Dictionary = preview.get_entry()
			
			num_pieces += _spin_box.value
			if entry_name.is_empty():
				entry_name = entry["name"]
			
			var pack: String = _preview_filter.get_pack()
			var type: String = _preview_filter.get_type()
			for ix: int in range(_spin_box.value):
				emit_signal("entry_requested", pack, type, entry)
	
	if num_pieces == 0:
		pass
	elif num_pieces == 1:
		_status.text = status_text_one % entry_name
	else:
		_status.text = status_text_multiple % num_pieces

func _on_PreviewDialog_about_to_show() -> void:
	_preview_filter.display_previews()

func _on_PreviewDialog_popup_hide() -> void:
	_preview_filter.clear_previews()
	hide()

func _on_PreviewFilter_preview_clicked(_preview: Preview, _event: InputEventMouseButton) -> void:
	var none_selected: bool = get_tree().get_nodes_in_group("preview_selected").is_empty()
	_load_button.disabled = none_selected
