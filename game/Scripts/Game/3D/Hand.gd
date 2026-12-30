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

extends Node3D
class_name Hand

@onready var _area: Area3D = $Area3D
@onready var _area_collision_shape: CollisionShape3D = $Area3D/CollisionShape3D
@onready var _effect_player: AudioStreamPlayer3D = $EffectPlayer
@onready var _mesh_instance: MeshInstance3D = $Area3D/CollisionShape3D/MeshInstance3D
@onready var _name_label: RichTextLabel = $SubViewport/MarginContainer/NameLabel
@onready var _name_plate: Sprite3D = $NamePlate
@onready var _viewport: SubViewport = $SubViewport

const CARD_HEIGHT_DIFF: float = 0.01

# TODO: export(RandomAudioSample)
# See: https://github.com/godotengine/godot/pull/44879
@export var hand_sounds: Resource

var _srv_cards: Array = []

# Get the ID of the player who owns this hand. The ID is based of the name of
# the node.
# Returns: The player's ID.
func owner_id() -> int:
	return int(name)

# Play a random hand sound.
@rpc("any_peer", "call_local") func play_hand_sound() -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	if _effect_player.playing:
		return
	
	var hand_sound: AudioStream = hand_sounds.random_stream()
	if hand_sound:
		_effect_player.stream = hand_sound
		_effect_player.play()

# Add a card to the hand. The card must not be hovering, as the operation makes
# the card hover.
# Returns: If the operation was successful.
# card: The card to add to the hand.
func srv_add_card(card: Card) -> bool:
	if _srv_cards.has(card):
		return true
	
	var init_pos: Vector3 = _area.global_transform.origin
	var success: bool = card.srv_start_hovering(owner_id(), init_pos, Vector3.ZERO)
	if success:
		var new_lambda: float = _right_angle_displacement(card)
		var pos: int = 0
		for hand_card: Card in _srv_cards:
			var card_lambda: float = _right_angle_displacement(hand_card)
			if card_lambda > new_lambda:
				break
			pos += 1
		
		_srv_cards.insert(pos, card)
		_srv_set_card_positions()
		
		card.client_set_hover_position.connect(_on_client_set_card_position)
		card.card_exiting_tree.connect(_on_card_exiting_tree)
		
		card.rpc("set_collisions_on", false)
		
		_srv_set_card_rotation(card)
		
		rpc("play_hand_sound")
	
	return success

# Remove all cards from the hand. This does not stop the cards from hovering.
# play_sound: Should the hand play a sound effect when removing the cards?
func srv_clear_cards(play_sound: bool = true) -> void:
	for i: int in range(_srv_cards.size() - 1, -1, -1):
		srv_remove_card(_srv_cards[i], play_sound)

# Remove a card from the hand. This does not stop the card from hovering.
# card: The card to remove from the hand.
# play_sound: Should the hand play a sound effect?
func srv_remove_card(card: Card, play_sound: bool = true) -> void:
	_srv_cards.erase(card)
	_srv_set_card_positions()
	
	card.client_set_hover_position.disconnect(_on_client_set_card_position)
	card.card_exiting_tree.disconnect(_on_card_exiting_tree)
	
	# The card may be removed because the game is exiting!
	if get_tree().get_multiplayer().has_multiplayer_peer():
		card.rpc("set_collisions_on", true)
		if play_sound:
			rpc("play_hand_sound")

# Update the display of the hand to reflect the owner's properties, such as
# their colour.
func update_owner_display() -> void:
	var player: Dictionary = Lobby.get_player(owner_id())
	if player.size() == 0:
		return
	
	var material: Material = _mesh_instance.get_surface_override_material(0)
	if material:
		var a: float = material.albedo_color.a
		material.albedo_color = player["color"]
		material.albedo_color.a = a
	
	_name_label.text = "[center]" + Lobby.get_name_bb_code(owner_id()) + "[/center]"

# Update the hand's transform, along with the card's.
@rpc("any_peer", "call_local") func update_transform(new_transform: Transform3D) -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() > 1:
		return
	
	transform = new_transform
	
	if get_tree().get_multiplayer().is_server():
		_srv_set_card_positions()
		
		for card: Card in _srv_cards:
			_srv_set_card_rotation(card)

func _ready() -> void:
	# Each hand should have a different material since they will probably have
	# different albedo colours because of the players ability to pick different
	# colours.
	var material: Material = _mesh_instance.get_surface_override_material(0)
	if material:
		_mesh_instance.set_surface_override_material(0, material.duplicate())
	
	Lobby.player_modified.connect(_on_Lobby_player_modified)
	_name_plate.texture = _viewport.get_texture()

# Get the displacement along the hand's "line" to the point where it is closest
# to the given card.
# Returns: The displacement.
# card: The card to get as close as possible to.
func _right_angle_displacement(card: Card) -> float:
	var card_dist: Vector3 = card.transform.origin - _area.global_transform.origin
	var hand_right: Vector3 = transform.basis.x
	return card_dist.dot(hand_right)

# Recursively set the front face visibility of a node by scanning the children
# for mesh instances.
# body: The node to start from.
# visible: Whether the front face should be visible or not.
func _set_front_face_visible_recursive(node: Node, visible: bool) -> void:
	if node is MeshInstance3D:
		var material: Material = node.get_surface_override_material(0)
		if material is StandardMaterial3D:
			material.uv1_scale = Vector3.ONE if visible else Vector3.ZERO
	
	for child: Node in node.get_children():
		_set_front_face_visible_recursive(child, visible)

# Set the hover positions of the hand's cards.
func _srv_set_card_positions() -> void:
	if _srv_cards.is_empty() or (not _area.is_inside_tree()):
		return
	
	var total_width: float = 0
	var widths: Array[float] = []
	for card: Card in _srv_cards:
		var card_width: float = card.piece_entry["scale"].x
		total_width += card_width
		widths.append(card_width)
	
	var hand_width: float = _area_collision_shape.shape.size.x
	var offset_begin: float = max((hand_width-total_width) / 2, 0) + (widths[0] / 2)
	var offset_other: float = 0
	if _srv_cards.size() > 1:
		offset_other = min((hand_width-total_width) / (_srv_cards.size()-1), 0)
	
	var dir: Vector3 = _area.global_transform.basis.x
	if total_width > hand_width:
		dir.y += CARD_HEIGHT_DIFF
		dir = dir.normalized()
	var origin: Vector3 = _area.global_transform.origin - dir * (hand_width / 2)
	
	_srv_cards[0].srv_set_hover_position(origin + dir * offset_begin)
	
	var cumulative_width: float = widths[0]
	for i: int in range(1, _srv_cards.size()):
		var k: float = offset_begin + cumulative_width + offset_other
		_srv_cards[i].srv_set_hover_position(origin + dir * k)
		
		cumulative_width += widths[i] + offset_other

# Set the rotation of the given card to be in line with the hand.
# card: The card whose rotation we want to set.
func _srv_set_card_rotation(card: Card) -> void:
	var new_basis: Basis = transform.basis
	if card.transform.basis.y.y < 0:
		new_basis = new_basis.rotated(transform.basis.z, PI)
	card.srv_set_hover_rotation(Quaternion(new_basis))

# Try and set a node's front face visibility.
# body: The node to try and set the front face visibility of.
# visible: Whether the front face should be visible or not.
func _try_set_front_face_visible(body: Node, visible: bool) -> void:
	var valid: bool = false
	if body is Card:
		valid = true
	elif body is Stack:
		valid = body.is_card_stack()
	
	if valid:
		_set_front_face_visible_recursive(body, visible)

func _on_Area_body_entered(body: Node) -> void:
	if body.get("over_hands") == null:
		return
	
	var this_id: int = owner_id()
	if not this_id in body.over_hands:
		body.over_hands.append(this_id)
	
	var player_id: int = get_tree().get_multiplayer().get_unique_id()
	_try_set_front_face_visible(body, player_id in body.over_hands)

func _on_Area_body_exited(body: Node) -> void:
	if body.get("over_hands") == null:
		return
	
	body.over_hands.erase(owner_id())
	
	var show_face: bool = true
	if not body.over_hands.is_empty():
		show_face = get_tree().get_multiplayer().get_unique_id() in body.over_hands
	_try_set_front_face_visible(body, show_face)

func _on_card_exiting_tree(card: Card) -> void:
	srv_remove_card(card)

func _on_client_set_card_position(card: Card) -> void:
	srv_remove_card(card)

func _on_Hand_tree_exiting() -> void:
	if get_tree().get_multiplayer().has_multiplayer_peer():
		if get_tree().get_multiplayer().is_server():
			for card: Card in _srv_cards:
				card.rpc_id(1, "request_stop_hovering")
	
	srv_clear_cards(false)

func _on_Lobby_player_modified(id: int, _old: Dictionary) -> void:
	if id == owner_id():
		update_owner_display()
