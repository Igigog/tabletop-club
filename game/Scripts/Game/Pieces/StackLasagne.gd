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

extends Stack

class_name StackLasagne

@export var pieces_path: NodePath

# Get the number of pieces in the stack.
# Returns: The number of pieces in the stack.
func get_piece_count() -> int:
	return _get_pieces_node().get_child_count()

# Get the current list of pieces in the stack.
# Returns: An array of dictionaries for every piece, containing "piece_entry"
# and "flip_y" elements.
func get_pieces() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for piece: Piece in _get_pieces_node().get_children():
		out.append({
			"piece_entry": piece.get_meta("piece_entry"),
			"flip_y": is_piece_flipped(piece.transform)
		})
	return out

# Called by the server to orient all of the pieces in the stack in a particular
# direction.
# up: Should all of the pieces be facing up?
@rpc("any_peer", "call_local") func orient_pieces(up: bool) -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	# Play sound effects.
	super.orient_pieces(up)
	
	for piece: Piece in _get_pieces_node().get_children():
		var current_basis: Basis = piece.transform.basis
		
		if up and current_basis.y.y < 0:
			piece.transform.basis = current_basis.rotated(Vector3.BACK, PI)
		
		elif not up and current_basis.y.y > 0:
			piece.transform.basis = current_basis.rotated(Vector3.BACK, PI)

# Called by the server to set the order of pieces in the stack.
# order: The piece indicies in their new order.
@rpc("any_peer", "call_local") func set_piece_order(order: Array) -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	# Play sound effects.
	super.set_piece_order(order)
	
	var pieces_node: Node = _get_pieces_node()
	
	var old_piece_list: Array[Node] = pieces_node.get_children()
	var new_piece_list: Array[Node] = []
	for index: int in order:
		new_piece_list.append(old_piece_list[index])
	
	while pieces_node.get_child_count() > 0:
		var piece: Node = pieces_node.get_child(0)
		pieces_node.remove_child(piece)
	
	for piece: Node in new_piece_list:
		pieces_node.add_child(piece)
	
	_set_piece_heights()

# Add a piece to the stack at a given position.
# piece_entry: The piece entry of the piece to add.
# pos: The position of the new piece in the stack.
# flip_y: If the piece should be flipped when entering the stack.
func _add_piece_at_pos(piece_entry: Dictionary, pos: int, flip_y: bool) -> void:
	# TODO: Figure out a way to skip building the piece and directly get the
	# mesh instance.
	var piece: Piece = PieceBuilder.build_piece(piece_entry, false)
	var meshes: Array[MeshInstance3D] = PieceBuilder.get_piece_meshes(piece)
	
	if meshes.size() != 1:
		push_error("Piece must have one and only one mesh instance!")
		return
	
	var collision_shapes: Array[CollisionShape3D] = piece.get_collision_shapes()
	if collision_shapes.size() != 1:
		push_error("Piece must have one and only one collision shape!")
		return
	var collision_shape: CollisionShape3D = collision_shapes[0]
	var collision_shape_scale: Vector3 = collision_shape.scale
	
	piece.free()
	
	var mesh_instance: MeshInstance3D = meshes[0]
	_get_pieces_node().add_child(mesh_instance)
	_get_pieces_node().move_child(mesh_instance, pos)
	
	# The collision shape's y-scale is set to 1.0 so we can easily set the
	# height of the collision shape, but this means we need to put the y-scale
	# somewhere else, so to the pieces node it goes!
	_get_pieces_node().scale.y = collision_shape_scale.y
	
	var basis: Basis = mesh_instance.transform.basis
	if flip_y:
		basis = basis.rotated(Vector3.BACK, PI)
	
	var piece_scale: Vector3 = mesh_instance.scale
	mesh_instance.transform = Transform3D(basis, Vector3.ZERO)
	mesh_instance.scale = piece_scale
	
	_set_piece_heights()

# Get the pieces node that is the parent of all of the pieces.
# Returns: The pieces node.
func _get_pieces_node() -> Node:
	var node: Node = get_node(NodePath(pieces_path))
	if node is Node:
		return node
	
	return null

# Remove the piece at the given position from the stack.
# Returns: A dictionary containing "piece_entry" and "transform" elements,
# an empty dictionary if the stack is empty.
# pos: The position to remove the piece from.
func _remove_piece_at_pos(pos: int) -> Dictionary:
	var piece: Node3D = _get_pieces_node().get_child(pos)
	_get_pieces_node().remove_child(piece)
	
	_set_piece_heights()
	
	var piece_transform: Transform3D = Transform3D.IDENTITY
	if piece.transform.basis.y.y < 0.0: # Was the piece flipped?
		piece_transform = piece_transform.rotated(Vector3.BACK, PI)
	
	var out: Dictionary = {
		"piece_entry": piece.get_meta("piece_entry"),
		"transform": piece_transform
	}
	
	ResourceManager.queue_free_object(piece)
	return out

# Set the y-position of the pieces in the stack.
func _set_piece_heights() -> void:
	var height: float = _mesh_unit_height * get_piece_count()
	var i: int = 0
	for piece: Node3D in _get_pieces_node().get_children():
		piece.transform.origin.y = (_mesh_unit_height * (i + 0.5)) - (height / 2)
		
		# The Pieces node's scale will scale the translation here, so "undo"
		# the scale.
		if _get_pieces_node().scale.y != 0:
			piece.transform.origin.y /= _get_pieces_node().scale.y
		i += 1
