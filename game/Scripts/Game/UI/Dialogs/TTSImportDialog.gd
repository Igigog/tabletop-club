extends Window

@onready var text_edit: TextEdit = $VBoxContainer/HBoxContainer/TextEdit
@onready var scan_button: Button = $VBoxContainer/HBoxContainer/ScanButton
@onready var label: Label = $VBoxContainer/Label


func _scan_dir_for_mods(path: String):
	var dir = DirAccess.open(path)
	var err = DirAccess.get_open_error()
	if err != null:
		label.text = "Directory can't be used! %s" % err
		return
	
	
	
		

func _on_scan_button_pressed() -> void:
	_scan_dir_for_mods(text_edit.text)
