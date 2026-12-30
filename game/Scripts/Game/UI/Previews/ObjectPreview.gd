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

extends Preview

class_name ObjectPreview

@onready var _camera: Camera3D = $PreviewContainer/SubViewportContainer/SubViewport/Camera3D
@onready var _label: Label = $LabelContainer/Label
@onready var _label_container: ScrollContainer = $LabelContainer
@onready var _stack_icon: TextureRect = $PreviewContainer/StackIcon
@onready var _viewport: SubViewport = $PreviewContainer/SubViewportContainer/SubViewport

const LABEL_WAIT_TIME: float = 3.0
const LABEL_MOVE_DELAY: float = 0.0625
const REVOLUTIONS_PER_SECOND: float = 0.25
const TOOLTIP_MAX_LENGTH: int = 80
const TOOLTIP_MAX_LINES: int = 4
const X_ROTATION: float = PI / 4

var _piece: Piece = null

var _label_direction_moving: int = 1
var _label_time_since_move: float = 0.0
var _label_time_waiting: float = 0.0
var _piece_factory_order: int = -1
var _piece_to_add: Piece = null

# Get the name of the piece node this preview is displaying.
# Returns: The name of the piece node, an empty string if displaying nothing.
func get_piece_name() -> String:
	if _piece != null:
		return _piece.name
	
	return ""

# Set the preview to display a given piece.
# piece: The piece to display. Note that it must be an orphan node!
func set_piece(piece: Piece) -> void:
	set_piece_details(piece.piece_entry)
	set_piece_display(piece)

# Set the preview's details with a piece entry.
# piece_entry: The entry used to populate the details.
func set_piece_details(piece_entry: Dictionary) -> void:
	_entry = piece_entry
	var locale: String = TranslationServer.get_locale()
	
	var display_name: String = ""
	var name_locale: String = "name_%s" % locale
	if piece_entry.has(name_locale):
		display_name = piece_entry[name_locale]
	else:
		display_name = piece_entry["name"]
	
	var tooltip_text: String = display_name
	
	var desc_locale: String = "desc_%s" % locale
	if piece_entry.has(desc_locale):
		tooltip_text += "\n" + _truncate_string(piece_entry[desc_locale])
	elif not piece_entry["desc"].is_empty():
		tooltip_text += "\n" + _truncate_string(piece_entry["desc"])
	
	if piece_entry.has("author"):
		if not piece_entry["author"].is_empty():
			tooltip_text += "\n" + tr("Author: %s") % _truncate_string(piece_entry["author"])
	
	if piece_entry.has("license"):
		if not piece_entry["license"].is_empty():
			tooltip_text += "\n" + tr("License: %s") % _truncate_string(piece_entry["license"])
	
	if piece_entry.has("modified_by"):
		if not piece_entry["modified_by"].is_empty():
			tooltip_text += "\n" + tr("Modified by: %s") % _truncate_string(piece_entry["modified_by"])
	
	if piece_entry.has("url"):
		if not piece_entry["url"].is_empty():
			tooltip_text += "\n" + tr("URL: %s") % _truncate_string(piece_entry["url"])
	
	tooltip_text = tooltip_text
	
	_label.text = display_name
	#_label_container.scroll_horizontal_enabled = true
	_label_direction_moving = 1
	_label_time_since_move = 0.0
	_label_time_waiting = LABEL_WAIT_TIME
	
	_stack_icon.visible = piece_entry.has("entry_names")

# Set the piece to be displayed in the viewport.
# piece: The piece to display. Note that it must be an orphan node!
func set_piece_display(piece: Piece) -> void:
	if _piece_to_add != null:
		ResourceManager.queue_free_object(_piece_to_add)
	_piece_to_add = piece

func _ready() -> void:
	# We connect the signal here because we don't want the editor to connect
	# the signal when this is inside an ObjectPreviewGrid (which is an editor
	# script).
	tree_exiting.connect(_on_tree_exiting)
	gui_input.connect(_on_gui_input)
	
	PieceFactory.finished.connect(_on_PieceFactory_finished)

func _process(delta: float) -> void:
	# Only add a piece to the display if we're not waiting to remove a piece.
	if _piece_to_add and not RenderingServer.frame_post_draw.is_connected(_on_frame_post_draw):
		# If the previous piece has been fully removed, we're safe to add the
		# next one in!
		if _piece == null:
			_piece = _piece_to_add
			_piece_to_add = null
			
			# Disable physics-related properties, there won't be any physicsing here!
			_piece.contact_monitor = false
			_piece.freeze = true
			_piece.show()
			
			# Make sure the piece is orientated upwards.
			_piece.transform = _piece.transform.looking_at(Vector3.FORWARD, Vector3.UP)
			# Adjust the angle so we can see the top face.
			_piece.rotate_object_local(Vector3.RIGHT, X_ROTATION)
			_piece.transform.origin = -1 * _piece.get_center()
			
			_viewport.add_child(_piece)
			
			# Adjust the camera's position so it can see the entire piece.
			var scale: Vector3 = _piece.get_size()
			var piece_height: float = scale.y
			
			if _piece is Card:
				piece_height = 0
			elif _piece is Stack:
				if _piece.is_card_stack():
					piece_height = 0
			
			var piece_radius: float = max(scale.x, scale.z) / 2
			
			var x_cos: float = cos(X_ROTATION)
			var x_sin: float = sin(X_ROTATION)
			var display_height: float = 2 * piece_radius * x_sin + piece_height * x_cos
			var display_radius: float = piece_radius * x_cos + 0.5 * piece_height * x_sin
			
			var theta: float = deg_to_rad(_camera.fov)
			var dist: float = 1 + display_radius + (display_height / (2 * tan(theta / 2)))
			_camera.position.z = dist
			
			_viewport.disable_3d = false
		
		else:
			# If there is still a piece in the viewport, start the process of
			# removing it from the viewport - this may take some time, since we
			# need to wait for a render pass before it is removed.
			_clear_gui(false)

	if _piece:
		var delta_theta: float = 2 * PI * REVOLUTIONS_PER_SECOND * delta
		_piece.rotate_object_local(Vector3.UP, delta_theta)
	
	if not _label.text.is_empty() and _label_container.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		if _label_time_waiting > 0.0:
			_label_time_waiting = max(_label_time_waiting - delta, 0.0)
		else:
			_label_time_since_move += delta
			while _label_time_since_move > LABEL_MOVE_DELAY:
				_label_time_since_move -= LABEL_MOVE_DELAY
				
				var old_scroll: int = _label_container.scroll_horizontal
				_label_container.scroll_horizontal += _label_direction_moving
				if _label_container.scroll_horizontal == old_scroll:
					# The scroll has reached an endpoint.
					#TODO
					#if _label_direction_moving == 1 and old_scroll == 0:
					#	_label_container.scroll_horizontal_enabled = false
					_label_direction_moving = -_label_direction_moving
					_label_time_since_move = 0.0
					_label_time_waiting = LABEL_WAIT_TIME
					break

# Called when the preview is cleared.
# details: Should the details (like the name) be cleared too?
func _clear_gui(details: bool = true) -> void:
	_viewport.disable_3d = true
	
	if details:
		tooltip_text = ""
		_label.text = ""
		_stack_icon.visible = false
	
	# If the PieceFactory is still building a piece for this preview, we don't
	# want it to appear after we've cleared the preview, so cancel the request.
	if _piece_factory_order >= 0:
		PieceFactory.cancel(_piece_factory_order)
	_piece_factory_order = -1
	
	# We've set the viewport to disable 3D, but it won't actually take effect
	# until the end of the next render pass.
	if _piece:
		if not RenderingServer.frame_post_draw.is_connected(_on_frame_post_draw):
			RenderingServer.frame_post_draw.connect(_on_frame_post_draw)

# Remove the piece from the scene tree.
func _remove_piece() -> void:
	# There should only ever be at most one child piece, but since we only
	# use a reference to one piece, _piece, remove all child pieces just in
	# case one escapes the _piece reference.
	for child: Node in _viewport.get_children():
		if child is RigidBody3D:
			# Removing the piece from the scene tree early sometimes causes
			# errors when the _physics_process notification fires, and it is
			# still expecting the piece to be in the scene tree.
			# TODO: Maybe stop removing children from the scene tree before
			# calling queue_free() on them?
			#_viewport.remove_child(child)
			
			ResourceManager.queue_free_object(child)
	
	_piece = null

# Called when the preview entry is changed.
# piece_entry: The new entry to display. It is guaranteed to not be empty.
func _set_entry_gui(piece_entry: Dictionary) -> void:
	set_piece_details(piece_entry)
	
	# Ask the PieceFactory to build the piece for us to display in another
	# thread.
	_clear_gui(false)
	_piece_factory_order = PieceFactory.request(piece_entry)

# Called when the selected flag has been changed.
# selected: If the preview is now selected.
func _set_selected_gui(selected: bool) -> void:
	_viewport.transparent_bg = not selected

# Truncate the length of a string that is displayed to the screen.
# Returns: The truncated string.
# string: The string to truncate to a reasonable length.
func _truncate_string(string: String) -> String:
	var num_lines: int = 1
	var index: int = 0
	
	while index < string.length():
		if index >= TOOLTIP_MAX_LENGTH:
			break
		
		if string[index] == "\n":
			num_lines += 1
			if num_lines > TOOLTIP_MAX_LINES:
				break
		
		index += 1
	
	if index >= string.length():
		return string
	else:
		return string.substr(0, index) + "…"

func _on_frame_post_draw() -> void:
	_remove_piece()
	RenderingServer.frame_post_draw.disconnect(_on_frame_post_draw)

func _on_PieceFactory_finished(order: int, piece: Piece) -> void:
	if order == _piece_factory_order:
		set_piece_display(piece)
		PieceFactory.accept(order)
		
		_piece_factory_order = -1

func _on_tree_exiting() -> void:
	PieceFactory.finished.disconnect(_on_PieceFactory_finished)
	
	if _piece_to_add != null:
		ResourceManager.free_object(_piece_to_add)
