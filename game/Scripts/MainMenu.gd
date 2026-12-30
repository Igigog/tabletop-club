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

extends Control

@onready var _credits_dialog: Window = $CreditsDialog
@onready var _credits_label: RichTextLabel = $CreditsDialog/CreditsLabel
@onready var _enter_code_dialog: Window = $EnterCodeDialog
@onready var _error_dialog: AcceptDialog = $ErrorDialog
@onready var _import_error_button: Button = $MainView/MainList/HBoxContainer/ImportErrorButton
@onready var _import_error_dialog: Window = $ImportErrorDialog
@onready var _import_error_tree: Tree = $ImportErrorDialog/ErrorTree
@onready var _info_dialog: Window = $InfoDialog
@onready var _license_label: RichTextLabel = $InfoDialog/ScrollContainer/VBoxContainer/LicenseLabel
@onready var _multiplayer_dialog: Window = $MultiplayerDialog
@onready var _options_button: Button = $MainView/MainList/OptionsButton
@onready var _options_menu: Control = $OptionsMenu
@onready var _random_music_player: Node = $RandomMusicPlayer
@onready var _room_code_edit: LineEdit = $EnterCodeDialog/VBoxContainer/RoomCodeContainer/RoomCodeEdit
@onready var _singleplayer_button: Button = $MainView/MainList/SingleplayerButton
@onready var _version_label: Label = $InfoDialog/ScrollContainer/VBoxContainer/VersionLabel
@onready var _tts_import_dialog: Window = $TTSImportDialog

const ALPHABET: String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"

# Display an error.
# error: The error to display.
func display_error(error: String) -> void:
	_error_dialog.dialog_text = error
	_error_dialog.popup_centered()

func _ready() -> void:
	_update_credits_text()
	_update_license_text()
	
	_version_label.text = ProjectSettings.get_setting("application/config/name")
	if ProjectSettings.has_setting("application/config/version"):
		_version_label.text += " " + ProjectSettings.get_setting("application/config/version")
	
	# Start playing the music once every child node is ready.
	_random_music_player.next_track()
	
	# Focus on the singleplayer button so users can navigate the main menu with
	# just the keyboard.
	_singleplayer_button.grab_focus()
	
	# Show any errors and warnings that occured when importing.
	var error_dict: Dictionary = AssetDB.get_error_dict()
	var error_count: int = 0
	
	var tree_root: TreeItem = _import_error_tree.create_item()
	
	for source: String in error_dict:
		var err_source: Array = error_dict[source]
		error_count += err_source.size()
		
		var source_node: TreeItem = _import_error_tree.create_item(tree_root)
		source_node.set_text(0, source)
		
		for err: String in err_source:
			var err_node: TreeItem = _import_error_tree.create_item(source_node)
			err_node.set_text(0, err)
			
			if err.begins_with("E"):
				err_node.set_custom_color(0, Color.RED)
			elif err.begins_with("W"):
				err_node.set_custom_color(0, Color.YELLOW)
	
	_import_error_button.text = str(error_count)
	_import_error_button.visible = (error_count > 0)

# Update the credits dialog text.
func _update_credits_text() -> void:
	var credits_file: ActualTextFile = preload("res://CREDITS.tres")
	
	var credits_text: String = credits_file.text
	credits_text = credits_text.replace("ALPHA TESTERS", tr("Alpha Testers"))
	credits_text = credits_text.replace("CONTRIBUTORS", tr("Contributors"))
	credits_text = credits_text.replace("CURSORS", tr("Cursors"))
	credits_text = credits_text.replace("DEVELOPERS", tr("Developers"))
	credits_text = credits_text.replace("FONTS", tr("Fonts"))
	credits_text = credits_text.replace("IMAGES", tr("Images"))
	credits_text = credits_text.replace("LOGO AND ICON", tr("Logo and Icon"))
	credits_text = credits_text.replace("SOUND EFFECTS", tr("Sound Effects"))
	credits_text = credits_text.replace("TOOL ICONS", tr("Tool Icons"))
	credits_text = credits_text.replace("TRANSLATORS", tr("Translators"))
	
	credits_text = credits_text.replace("BULGARIAN", tr("Bulgarian"))
	credits_text = credits_text.replace("CHINESE", tr("Chinese"))
	credits_text = credits_text.replace("DUTCH", tr("Dutch"))
	credits_text = credits_text.replace("ESPERANTO", tr("Esperanto"))
	credits_text = credits_text.replace("FRENCH", tr("French"))
	credits_text = credits_text.replace("GERMAN", tr("German"))
	credits_text = credits_text.replace("HUNGARIAN", tr("Hungarian"))
	credits_text = credits_text.replace("INDONESIAN", tr("Indonesian"))
	credits_text = credits_text.replace("ITALIAN", tr("Italian"))
	credits_text = credits_text.replace("KOREAN", tr("Korean"))
	credits_text = credits_text.replace("NORWEGIAN", tr("Norwegian"))
	credits_text = credits_text.replace("POLISH", tr("Polish"))
	credits_text = credits_text.replace("PORTUGUESE", tr("Portuguese"))
	credits_text = credits_text.replace("RUSSIAN", tr("Russian"))
	credits_text = credits_text.replace("SPANISH", tr("Spanish"))
	credits_text = credits_text.replace("TAMIL", tr("Tamil"))
	
	var credits_lines: PackedStringArray = credits_text.split("\n")
	
	for i: int in range(credits_lines.size() - 1, -1, -1):
		var line: String = credits_lines[i]
		if line.begins_with("-"):
			credits_lines[i - 1] = "[i]" + credits_lines[i - 1] + "[/i]"
			credits_lines.remove_at(i)
		elif line.begins_with("="):
			credits_lines[i - 1] = "[u]" + credits_lines[i - 1] + "[/u]"
			credits_lines.remove_at(i)
	
	_credits_label.text = "[center]"
	for line: String in credits_lines:
		_credits_label.text += line + "\n"
	_credits_label.text += "[/center]"

# Update the license dialog text.
func _update_license_text() -> void:
	# The label will already contain the copyright and license for the project
	# itself.
	_license_label.text = _license_label.text
	_license_label.bbcode_enabled = true
	if not _license_label.text.ends_with("\n"):
		_license_label.text += "\n"
	
	# Include copyright and license information about the resources that this
	# project uses.
	_license_label.text += "\n[center][u]Resources[/u][/center]\n\n\n"
	_license_label.text += preload("res://LICENSES.tres").text
	if not _license_label.text.ends_with("\n"):
		_license_label.text += "\n"
	
	# Include copyright and license information about Godot, and the third-party
	# libraries it uses.
	_license_label.text += "\n[center][u]Godot Engine & Libraries[/u][/center]"
	var copyright_info: Array[Dictionary] = Engine.get_copyright_info()
	
	for component: Dictionary in copyright_info:
		var component_name: String = component["name"]
		_license_label.text += "\n\n\n- %s" % component_name
		
		for subcomponent: Dictionary in component["parts"]:
			var files: Array = subcomponent["files"]
			var copyright: Array = subcomponent["copyright"]
			var license: String = subcomponent["license"]
			
			_license_label.text += "\n\n\tFiles:\n"
			for file: String in files:
				_license_label.text += "\t\t" + file + "\n"
			for copyright_line: String in copyright:
				_license_label.text += "\t(c) " + copyright_line + "\n"
			_license_label.text += "\tLicense: " + license
	
	# Include all of the license information at the end.
	_license_label.text += "\n\n[center][u]Licenses[/u][/center]"
	var license_info: Dictionary = Engine.get_license_info()
	
	# Include any licenses that are not used by the engine.
	license_info["CC-BY-SA-4.0"] = preload("res://LICENSE_CC_BY-SA_4.0.tres").text
	var license_names_sorted: Array = license_info.keys()
	license_names_sorted.sort()
	
	for license_name: String in license_names_sorted:
		var display_name: String = license_name
		if "Expat" in display_name:
			display_name += " / MIT"
		var license_data: String = license_info[license_name]
		
		if not _license_label.text.ends_with("\n"):
			_license_label.text += "\n"
		
		_license_label.text += "\n\n- %s\n\n[indent]%s[/indent]" % [
				display_name, license_data]

func _on_SingleplayerButton_pressed() -> void:
	Global.start_game_singleplayer()

func _on_MultiplayerButton_pressed() -> void:
	_multiplayer_dialog.popup_centered()

func _on_HostGameButton_pressed() -> void:
	Global.start_game_as_server()

func _on_EnterCodeButton_pressed() -> void:
	_enter_code_dialog.popup_centered()
	_multiplayer_dialog.visible = false

func _on_RoomCodeEdit_text_changed(new_text: String) -> void:
	var caret_column: int = _room_code_edit.caret_column
	_room_code_edit.text = new_text.to_upper()
	_room_code_edit.caret_column = caret_column

func _on_RoomCodeEdit_text_entered(_new_text: String) -> void:
	_on_JoinGameButton_pressed()

func _on_JoinGameButton_pressed() -> void:
	var room_code: String = _room_code_edit.text.to_upper()
	
	if room_code.length() != 4:
		display_error(tr("Room code must be four characters long!"))
		return
	
	for c: String in room_code:
		if not c in ALPHABET:
			display_error(tr("Invalid room code!"))
			return
	
	Global.start_game_as_client(room_code)

func _on_OptionsButton_pressed() -> void:
	_options_menu.visible = true

func _on_OptionsMenu_keep_video_dialog_hide() -> void:
	if not _options_menu.visible:
		_options_button.grab_focus()

func _on_OptionsMenu_locale_changed(_locale: String) -> void:
	_update_credits_text()
	_random_music_player.update_label_text()

func _on_OptionsMenu_visibility_changed() -> void:
	if not _options_menu.visible:
		_options_button.grab_focus()

func _on_CreditsButton_pressed() -> void:
	_credits_dialog.popup_centered()
	_credits_label.grab_focus()

func _on_QuitButton_pressed() -> void:
	get_tree().quit()

func _on_ImportErrorButton_pressed() -> void:
	_import_error_dialog.popup_centered()

func _on_WebsiteButton_pressed() -> void:
	OS.shell_open("https://tabletopclub.net")

func _on_CodeIcon_pressed() -> void:
	OS.shell_open("https://github.com/drwhut/tabletop-club")

func _on_HelpButton_pressed() -> void:
	OS.shell_open("https://docs.tabletopclub.net")

func _on_CommunityButton_pressed() -> void:
	OS.shell_open("https://tabletopclub.net/community")

func _on_DonateButton_pressed() -> void:
	OS.shell_open("https://ko-fi.com/drwhut")

func _on_InfoButton_pressed() -> void:
	_info_dialog.popup_centered()
	_license_label.grab_focus()


func _on_CreditsDialog_close_requested() -> void:
	_credits_dialog.hide()
	_credits_label.grab_focus()


func _on_ErrorDialog_close_requested() -> void:
	_error_dialog.hide()


func _on_import_error_dialog_close_requested() -> void:
	_import_error_dialog.hide()


func _on_info_dialog_close_requested() -> void:
	_info_dialog.hide()


func _on_enter_code_dialog_close_requested() -> void:
	_enter_code_dialog.hide()


func _on_multiplayer_dialog_close_requested() -> void:
	_multiplayer_dialog.hide()

func _on_import_button_pressed() -> void:
	_tts_import_dialog.popup_centered()

func _on_tts_import_dialog_close_requested() -> void:
	_tts_import_dialog.hide()
