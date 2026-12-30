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

extends RigidBody3D

class_name Piece

signal client_set_hover_position(piece: Piece)
signal scale_changed()

const HARMONIC_DAMPENING: float = 0.5
const HELL_HEIGHT: float = -50.0
const HOVER_INACTIVE_DURATION: float = 5.0
const LINEAR_FORCE_SCALAR: float = 50.0
const ROTATION_LOCK_AT: float = 0.001
const ROTATION_SLERP_ALPHA: float = 0.5
const SHAKING_THRESHOLD: float = 1000.0
const SHAKE_WAIT_DURATION: float = 500
const TRANSFORM_LERP_ALPHA: float = 0.9

@export var effect_player_path: NodePath

# Set if you know where the mesh instance is, and if there is only one mesh
# instance. Otherwise, the game will try and find it automatically when it
# needs it (e.g. when using a custom piece).
@export var mesh_instance_path: NodePath

# TODO: export(RandomAudioSample)
# See: https://github.com/godotengine/godot/pull/44879
# NOTE: Contact reporting needs to be enabled for these sounds to be played.
@export var table_collide_fast_sounds: Resource
@export var table_collide_slow_sounds: Resource

# Exported so cached pieces save the piece entry, it is not expected to fill
# this manually.
@export var piece_entry: Dictionary = {}

# When setting these vectors, make sure you call set_angular_lock(false),
# otherwise the piece won't rotate towards the orientation!
var hover_offset: Vector3 = Vector3.ZERO
var hover_player: int = 0 # 0 = Not hovering, > 0 is the player ID.
var hover_position: Vector3 = Vector3.ZERO
var hover_quat: Quaternion = Quaternion.IDENTITY
var hover_start_time: int = 0

var srv_retrieve_from_hell: bool = true

# The physics state sent by the server is sent as a Basis and a Quat: The basis
# contains the angular velocity, linear velocity, and the origin - the Quat
# contains the rotation. This format reduces the size of the packets that are
# sent to the clients.
var _last_server_state_vecs: Basis
var _last_server_state_quat: Quaternion
var _last_server_state_invalid: bool = true
var _last_server_state_time: int = 0
var _last_slow_table_collision: float = 0.0

var _last_velocity: Vector3 = Vector3()
var _new_velocity: Vector3 = Vector3()

# For optimisation purposes, we rarely check if a Basis is orthonormalized
# before converting it into a Quat. Since the game uses frame interpolation,
# the "main thread" transform is not 100% reliable.
var _last_physics_state_transform: Transform3D = Transform3D.IDENTITY
var _last_physics_state_transform_set: bool = false

var _outline_material: ShaderMaterial = null

var _expose_albedo_color: bool = true

var _original_shape_scales: Array = []
var _original_shape_scales_saved: bool = false

# Apply a texture to the piece.
# texture: The texture to apply.
# surface: The index of the surface to apply the texture to.
func apply_texture(texture: Texture2D, surface: int = 0) -> void:
	for mesh_instance: MeshInstance3D in get_mesh_instances():
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_texture = texture
		
		mesh_instance.set_surface_override_material(surface, material)

# Get the current albedo colour in the piece's material.
# Returns: The current albedo colour.
func get_albedo_color() -> Color:
	if not _expose_albedo_color:
		push_error("Albedo color is not exposed!")
		return Color.WHITE
	
	var current_color: Color = Color.WHITE
	var original_color: Color = Color.WHITE
	for mesh_instance: MeshInstance3D in get_mesh_instances():
		if mesh_instance.get_surface_override_material_count() > 0:
			var material: Material = mesh_instance.get_surface_override_material(0)
			
			# Skip if the first surface does not have a material.
			if material == null:
				push_warning("Mesh instance %s has no material for surface 0, ignoring." % mesh_instance.name)
				continue
			
			current_color = material.albedo_color
			original_color = _get_original_albedo(material)
			break
	
	# When we set the albedo colour, it is always relative to the original
	# colour - so we need this to be relative to the original colour as well.
	var r: float = 1.0 if original_color.r == 0.0 else current_color.r / original_color.r
	var g: float = 1.0 if original_color.g == 0.0 else current_color.g / original_color.g
	var b: float = 1.0 if original_color.b == 0.0 else current_color.b / original_color.b
	
	r = min(max(0.0, r), 1.0)
	g = min(max(0.0, g), 1.0)
	b = min(max(0.0, b), 1.0)
	
	return Color(r, g, b)

# Get the piece's collision shapes.
# Returns: An array of the piece's collision shapes.
func get_collision_shapes() -> Array[CollisionShape3D]:
	var out: Array[CollisionShape3D] = []
	for child: Node in get_children():
		if child is CollisionShape3D:
			out.append(child)
	return out

# Get the current scale of the piece relative to it's original size.
# Returns: A Vector3 representing the scale in all three axes.
func get_current_scale() -> Vector3:
	if _original_shape_scales_saved:
		var collision_shapes: Array[CollisionShape3D] = get_collision_shapes()
		if not collision_shapes.is_empty():
			# The scale should be consistent across all of the collision shapes,
			# so just compare it against the first one.
			var shape: CollisionShape3D = collision_shapes[0]
			# We want the local scale, ignoring any rotation from the parent.
			var true_scale: Vector3 = shape.transform.basis.get_scale()
			var x: float = true_scale.x / _original_shape_scales[0].x
			var y: float = true_scale.y / _original_shape_scales[0].y
			var z: float = true_scale.z / _original_shape_scales[0].z
			return Vector3(x, y, z)
		else:
			return Vector3.ZERO
	else:
		return Vector3.ONE

# Get the piece's effect player.
# Returns: The piece's effect player if it exists, null if it doesn't.
func get_effect_player() -> AudioStreamPlayer3D:
	if effect_player_path:
		var effect_player: Node = get_node(NodePath(effect_player_path))
		if effect_player is AudioStreamPlayer3D:
			return effect_player
	
	return null

# Get the piece's mesh instances.
# Returns: An array of the piece's mesh instances.
func get_mesh_instances() -> Array[MeshInstance3D]:
	if mesh_instance_path:
		var mesh_instance: Node = get_node(NodePath(mesh_instance_path))
		if mesh_instance is MeshInstance3D:
			return [mesh_instance as MeshInstance3D]
	
	var out: Array[MeshInstance3D] = []
	for collision_shape: CollisionShape3D in get_collision_shapes():
		for child: Node in collision_shape.get_children():
			if child is MeshInstance3D:
				out.append(child)
	return out

# Get the radius of the bounding sphere of the piece.
# Returns: The radius of the bounding sphere.
func get_radius() -> float:
	var size: Vector3 = get_size()
	var diameter: float = max(size.x, max(size.y, size.z))
	
	return diameter / 2.0

## Return the [AABB] of the node.
static func get_node_aabb(node : Node, exclude_top_level_transform: bool = true) -> AABB:
	var bounds : AABB = AABB()

	# Do not include children that is queued for deletion
	if node.is_queued_for_deletion() or node is not Node3D or !node.visible:
		return bounds

	# Get the aabb of the visual instance
	if node is VisualInstance3D:
		bounds = node.get_aabb();

	# Recurse through all children
	for child: Node in node.get_children():
		var child_bounds : AABB = get_node_aabb(child, false)
		if bounds.size == Vector3.ZERO:
			bounds = child_bounds
		else:
			bounds = bounds.merge(child_bounds)

	if !exclude_top_level_transform:
		bounds = node.transform * bounds

	return bounds
	
func get_center() -> Vector3:
	var aabb: AABB = get_node_aabb(self)
	return aabb.position + (aabb.size / 2)

# Get the size of the piece.
# Returns: A Vector3 representing the size of the piece in all three axes.
func get_size() -> Vector3:
	return get_node_aabb(self).size

# Is the albedo colour of the piece able to be changed?
# Returns: If the albedo colour can be changed.
func is_albedo_color_exposed() -> bool:
	return _expose_albedo_color

# Determines if the piece is being shaked.
# Returns: If the piece is being shaked.
func is_being_shaked() -> bool:
	if not is_hovering(): return false
	if hovering_duration() < SHAKE_WAIT_DURATION: return false
	if _last_velocity.length_squared() <= 1.0: return false
	if _new_velocity.dot(_last_velocity) >= 0: return false
	
	return (_new_velocity - _last_velocity).length_squared() > SHAKING_THRESHOLD

# Duration the piece is being hovered
# Returns: Time the piece is being hovered for in msec
func hovering_duration() -> int:
	if hover_player == 0: return 0
	return Time.get_ticks_msec() - hover_start_time

# Is the piece being hovered?
# Returns: If the piece is being hovered.
func is_hovering() -> bool:
	return hover_player > 0

# Is the piece locked, i.e. unable to move?
# Returns: If the piece is locked.
func is_locked() -> bool:
	return freeze

# Called by the server to lock the piece on all clients, with the given
# transform.
@rpc func lock_client(locked_transform: Transform3D) -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	freeze = true
	transform = locked_transform

# Play a sound effect from the effect player, if it exists.
# sound: The sound effect to play.
func play_effect(sound: AudioStream) -> void:
	if sound == null:
		return
	
	var effect_player: AudioStreamPlayer3D = get_effect_player()
	if effect_player == null:
		return
	
	if effect_player.playing:
		return
	
	effect_player.stream = sound
	effect_player.play()

# If you are not hovering this piece, ask the server to flip the piece vertically.
@rpc("any_peer", "call_local") func request_flip_vertically_on_ground() -> void:
	var current_quat: Quaternion = transform.basis.get_rotation_quaternion()
	var modify_quat: Quaternion = Quaternion(transform.basis.z, PI)
	request_set_rotation_quat(modify_quat * current_quat)

# If you are hovering this piece, ask the server to flip the piece vertically.
@rpc("any_peer", "call_local") func request_flip_vertically() -> void:
	var back_basis: Vector3 = hover_quat * Vector3.BACK
	var modify_quat: Quaternion = Quaternion(back_basis, PI)
	request_set_hover_rotation(modify_quat * hover_quat)

# Request the server to apply an impulse to the piece.
# position: The position to apply the impulse, relative to the piece's origin.
# impulse: The impulse to apply, using the global rotation.
@rpc("any_peer", "call_local") func request_impulse(position: Vector3, impulse: Vector3) -> void:
	if not (is_hovering() or is_locked()):
		apply_impulse(impulse, position)

# Request the server to lock the piece.
@rpc("any_peer", "call_local") func request_lock() -> void:
	srv_lock()

# If you are not hovering the piece, ask the server to reset the 
# orientation of the piece.
@rpc("any_peer", "call_local") func request_reset_orientation_on_ground() -> void:
	request_set_rotation_quat(Quaternion.IDENTITY)

# If you are hovering the piece, ask the server to reset the orientation of the
# piece.
@rpc("any_peer", "call_local") func request_reset_orientation() -> void:
	request_set_hover_rotation(Quaternion.IDENTITY)

# If you are hovering the piece, request the server to rotate it
# around the y-axis by the given rotation.
# rot: The amount to rotate it by in radians.
@rpc("any_peer", "call_local") func request_rotate_y(rot: float) -> void:
	if is_zero_approx(rot):
		return

	var current_euler: Vector3 = hover_quat.get_euler()
	var current_y_scale: float = current_euler.y / abs(rot)
	# The .001 is to avoid floating point errors.
	var offset: float = 1.001
	var target_y_scale: float = current_y_scale
	if rot > 0.0:
		target_y_scale = floor(current_y_scale + offset)
	else:
		target_y_scale = ceil(current_y_scale - offset)
	var target_y_euler: Vector3 = current_euler
	target_y_euler.y = wrapf(target_y_scale * abs(rot), -PI, PI)
	
	request_set_hover_rotation(Quaternion.from_euler(target_y_euler))

# If you are not hovering the piece, request the server to
# rotate it around the y-axis by the given rotation.
# rot: The amount to rotate it by in radians.
@rpc("any_peer", "call_local") func request_rotate_y_on_ground(rot: float) -> void:
	var current_quat: Quaternion = transform.basis.get_rotation_quaternion()
	var modify_quat: Quaternion = Quaternion(transform.basis.y, rot)
	request_set_rotation_quat(modify_quat * current_quat)

# Request the server to set the material's albedo color.
# color: The new albedo color.
# unreliable: Should the server send the RPC unreliably?
@rpc("any_peer", "call_local") func request_set_albedo_color(color: Color, unreliable: bool = false) -> void:
	if not _expose_albedo_color:
		push_error("Albedo color is not exposed!")
		return
	
	if unreliable:
		rpc("set_albedo_color", color)
	else:
		rpc("set_albedo_color", color)

# Request the server to set the hover rotation if you are the client hovering
# the piece.
# new_hover_quat: The quaternion the hovering piece will go towards.
@rpc("any_peer", "call_local") func request_set_hover_rotation(new_hover_quat: Quaternion) -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() == hover_player:
		srv_set_hover_rotation(new_hover_quat)

# Request the server to set the hover position if you are the client hovering
# the piece.
# new_hover_position: The position the hovering piece will go towards.
@rpc("any_peer", "call_local") func request_set_hover_position(new_hover_position: Vector3) -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() == hover_player:
		srv_set_hover_position(new_hover_position)
		emit_signal("client_set_hover_position", self)

# Request the server to set the rotation of this piece.
# new_rotation: The piece's new rotation.
@rpc("any_peer", "call_local") func request_set_rotation_quat(new_rotation: Quaternion) -> void:
	if not is_hovering():
		rpc("set_rotation_quat", new_rotation)

# Request the server to set the transform of this piece.
# new_transform: The piece's new transform.
@rpc("any_peer", "call_local") func request_set_transform(new_transform: Transform3D) -> void:
	if not is_hovering():
		rpc("set_piece_transform", new_transform)

# Request the server to set the translation of this piece.
# new_translation: The piece's new translation.
@rpc("any_peer", "call_local") func request_set_translation(new_translation: Vector3) -> void:
	if not is_hovering():
		rpc("set_piece_position", new_translation)

# Request the server to start hovering the piece.
@rpc("any_peer", "call_local") func request_start_hovering(init_pos: Vector3, offset_pos: Vector3) -> void:
	srv_start_hovering(get_tree().get_multiplayer().get_remote_sender_id(), init_pos, offset_pos)

# If you are hovering the piece, request the server to stop hovering it.
@rpc("any_peer", "call_local") func request_stop_hovering() -> void:
	var player_id: int = get_tree().get_multiplayer().get_remote_sender_id()
	if player_id == hover_player or player_id == 1:
		rpc("stop_hovering")

# Request the server to unlock the piece.
@rpc("any_peer", "call_local") func request_unlock() -> void:
	rpc("unlock")

# Called by the server to set the material's albedo color.
# color: The new albedo color.
@rpc("any_peer", "call_local") func set_albedo_color(color: Color) -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	set_albedo_color_client(color)

# Set the material's albedo color.
# color: The new albedo color.
func set_albedo_color_client(color: Color) -> void:
	if not _expose_albedo_color:
		push_error("Albedo color is not exposed!")
		return
	
	for mesh_instance: MeshInstance3D in get_mesh_instances():
		for surface: int in range(mesh_instance.get_surface_override_material_count()):
			var material: Material = mesh_instance.get_surface_override_material(surface)
			
			# There's a chance the surface does not have a material - if this is
			# the case, then skip this surface.
			if material == null:
				push_warning("Mesh instance %s has no material for surface %d, ignoring." % [
						mesh_instance.name, surface])
				continue
			
			# Some materials will already have an albedo colour set, so keep
			# this colour saved so that we don't overwrite and lose it.
			var original_color: Color = _get_original_albedo(material)
			material.albedo_color = original_color * color

# Set the current scale of the piece.
# new_scale: The scale of the piece in all three axes.
func set_current_scale(new_scale: Vector3) -> void:
	var collision_shapes: Array[CollisionShape3D] = get_collision_shapes()
	if not _original_shape_scales_saved:
		var original_scales: Array[Vector3] = []
		for collision_shape: CollisionShape3D in collision_shapes:
			var this_scale: Vector3 = collision_shape.scale
			# Avoid divide-by-zero errors.
			if is_zero_approx(this_scale.x):
				this_scale.x = 1.0
			if is_zero_approx(this_scale.y):
				this_scale.y = 1.0
			if is_zero_approx(this_scale.z):
				this_scale.z = 1.0
			original_scales.append(collision_shape.scale)
		_original_shape_scales = original_scales
		_original_shape_scales_saved = true
	
	var modified_scale: Vector3 = new_scale
	var current_scale: Vector3 = get_current_scale()
	if not is_zero_approx(current_scale.x):
		modified_scale.x /= current_scale.x
	if not is_zero_approx(current_scale.y):
		modified_scale.y /= current_scale.y
	if not is_zero_approx(current_scale.z):
		modified_scale.z /= current_scale.z
	
	for i: int in range(collision_shapes.size()):
		# Like in get_current_scale, we want to modify the scale locally.
		var old_basis: Basis = collision_shapes[i].transform.basis
		if not (old_basis.get_scale().is_equal_approx(new_scale)):
			collision_shapes[i].transform.basis = old_basis.scaled(modified_scale)
	
	emit_signal("scale_changed")

# Set the hover rotation of the piece.
# new_hover_quat: The quaternion the hovering piece will go towards.
@rpc("any_peer", "call_local") func set_hover_rotation(new_hover_quat: Quaternion) -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	var quat_length_sq: float = new_hover_quat.length_squared()
	if is_zero_approx(quat_length_sq):
		return
	elif not is_equal_approx(quat_length_sq, 1.0): # is_normalized()
		new_hover_quat = new_hover_quat.normalized()
	
	hover_quat = new_hover_quat
	sleeping = false

# Set the hover position of the piece.
# new_hover_position: The position the hovering piece will go towards.
@rpc("any_peer", "call_local") func set_hover_position(new_hover_position: Vector3) -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	hover_position = new_hover_position
	sleeping = false

# Called by the server to store the server's physics state locally.
# NOTE: "ss" stands for "set state", the reason for the short name is to reduce
# the size of the packet that is sent to the clients.
# vecs: The angular velocity, the linear velocity, and the transform origin.
# quat: The rotation.
@rpc func ss(vecs: Basis, quat: Quaternion) -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	var quat_length_sq: float = quat.length_squared()
	if is_zero_approx(quat_length_sq):
		return
	elif not is_equal_approx(quat_length_sq, 1.0): # is_normalized()
		quat = quat.normalized()
	
	_last_server_state_vecs = vecs
	_last_server_state_quat = quat
	_last_server_state_invalid = false
	_last_server_state_time = Time.get_ticks_msec()
	sleeping = false

# Set the color of the piece's outline.
# NOTE: This requires setup_outline_material() to be called first.
# color: The color of the outline.
func set_outline_color(color: Color) -> void:
	if _outline_material:
		_outline_material.set_shader_parameter("OutlineColor", color)
	else:
		push_error("Outline material has not been created!")

# Called by the server to set the rotation of the piece.
# new_rotation: The piece's new rotation.
@rpc("any_peer", "call_local") func set_rotation_quat(new_rotation: Quaternion) -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	var quat_length_sq: float = new_rotation.length_squared()
	if is_zero_approx(quat_length_sq):
		return
	elif not is_equal_approx(quat_length_sq, 1.0): # is_normalized()
		new_rotation = new_rotation.normalized()
	
	transform.basis = Basis(new_rotation)
	sleeping = false

# Called by the server to set the transform of the piece.
# new_transform: The piece's new transform.
@rpc("any_peer", "call_local") func set_piece_transform(new_transform: Transform3D) -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	set_position(new_transform.origin)
	set_rotation_quat(new_transform.basis.get_rotation_quaternion())
	set_current_scale(new_transform.basis.get_scale())

# Called by the server to set the translation of the piece.
# new_translation: The new translation.
@rpc("any_peer", "call_local") func set_piece_position(new_translation: Vector3) -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	position = new_translation
	sleeping = false

# Add the outline material to all mesh instances in this piece.
func setup_outline_material() -> void:
	var outline_shader: Shader = preload("res://Shaders/OutlineShader.gdshader")
	
	_outline_material = ShaderMaterial.new()
	_outline_material.shader = outline_shader
	_outline_material.set_shader_parameter("OutlineColor", Color.TRANSPARENT)
	
	for mesh_instance: MeshInstance3D in get_mesh_instances():
		if mesh_instance is MeshInstance3D:
			for surface: int in range(mesh_instance.get_surface_override_material_count()):
				var material: Material = mesh_instance.get_surface_override_material(surface)
				if material:
					material.next_pass = _outline_material

# Called by the server to start hovering the piece.
# player_id: The ID of the player hovering the piece.
# init_pos: The initial hover position.
# offset_pos: The hover position offset.
@rpc("any_peer", "call_local") func start_hovering(player_id: int, init_pos: Vector3, offset_pos: Vector3) -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	# There is a chance this function could be called immediately after the
	# piece was added to the scene, before a physics pass could be completed.
	# If that is the case, we need to manually orthonormalize the current
	# transform.
	if not _last_physics_state_transform_set:
		_last_physics_state_transform = transform.orthonormalized()
	
	hover_quat = Quaternion(_last_physics_state_transform.basis)
	hover_position = init_pos
	
	hover_offset = offset_pos
	if player_id == 0:
		push_error("Hovering with 0 player id?")
	hover_player = player_id
	
	hover_start_time = Time.get_ticks_msec()
	
	sleeping = false
	collision_layer = 2

# Called by the server to stop hovering the piece.
@rpc("any_peer", "call_local") func stop_hovering() -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	hover_player = 0
	collision_layer = 1
	sleeping = false
	
	# If the piece is still in the process to reach its hover position, the
	# velocity in Y would let it fly away. Tossing pieces are not using the Y
	# axis either, so we reset it to 0
	linear_velocity.y = 0
	
	# The last server state will be out of date, so reset it here.
	_last_server_state_invalid = true

# Lock the piece server-side.
func srv_lock() -> void:
	freeze = true
	rpc("lock_client", transform)

# As the server, set the hover rotation of the piece.
# new_hover_quat: The quaternion the hovering piece will go towards.
func srv_set_hover_rotation(new_hover_quat: Quaternion) -> void:
	rpc("set_hover_rotation", new_hover_quat)

# As the server, set the hover position of the piece.
# new_hover_position: The position the hovering piece will go towards.
func srv_set_hover_position(new_hover_position: Vector3) -> void:
	rpc("set_hover_position", new_hover_position)

# As the server, start hovering the piece.
# Returns: If the piece started hovering.
# player_id: The ID of the player hovering the piece.
# init_pos: The initial hover position.
# offset_pos: The hover position offset.
func srv_start_hovering(player_id: int, init_pos: Vector3, offset_pos: Vector3) -> bool:
	if (not is_hovering() or hover_player == player_id) and (not is_locked()):
		rpc("start_hovering", player_id, init_pos, offset_pos)
		return true
	
	return false

# Called by the server to unlock the piece.
@rpc("any_peer", "call_local") func unlock() -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	freeze = false
	sleeping = false

func _ready() -> void:
	if not get_tree().get_multiplayer().is_server():
		# The clients are at the mercy of the server.
		custom_integrator = true
	
	body_entered.connect(_on_body_entered)
	tree_entered.connect(_on_tree_entered)

func _process(delta: float) -> void:
	_last_slow_table_collision += delta

func _physics_process(_delta: float) -> void:
	_last_velocity = _new_velocity
	_new_velocity  = linear_velocity
	
	if get_tree().get_multiplayer().is_server():
		if Engine.get_physics_frames() % Global.srv_num_physics_frames_per_state_update == 0:
			if not _last_server_state_invalid:
				if not (sleeping or is_hovering() or is_locked()):
					for id: int in Lobby.get_player_list():
						if id != 1 and (not id in Global.srv_state_update_blacklist):
							rpc_id(id, "ss", _last_server_state_vecs,
									_last_server_state_quat)

# Apply forces to the piece to get it to the desired hover position and
# orientation.
# state: The direct physics state of the piece.
func _apply_hover_to_state(state: PhysicsDirectBodyState3D) -> void:
	# Force the piece to the given location.
	var pos: Vector3 = state.transform.origin
	var linear_dir: Vector3 = hover_position + hover_offset - pos
	state.linear_velocity = LINEAR_FORCE_SCALAR * linear_dir
	
	# Force the piece to the given quaternion.
	var current_quat: Quaternion = Quaternion(state.transform.basis)
	var new_quat: Quaternion = hover_quat
	if not current_quat.is_equal_approx(hover_quat):
		new_quat = current_quat.slerp(hover_quat, ROTATION_SLERP_ALPHA).normalized()
	state.transform.basis = Basis(new_quat)
	
	state.angular_velocity = Vector3.ZERO

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	# Overwrite the physics forces if the piece is hovering, so we can control
	# where the piece goes.
	if is_hovering():
		_apply_hover_to_state(state)
	else:
		if get_tree().get_multiplayer().is_server():
			# If the piece has fallen off the table and decended into hell, recover
			# it so the devil doesn't tickle it to death.
			if srv_retrieve_from_hell and state.transform.origin.y < HELL_HEIGHT:
				state.transform = Transform3D.IDENTITY
				state.transform.origin.y = get_size().y / 2.0
				
				state.angular_velocity = Vector3.ZERO
				state.linear_velocity = Vector3.ZERO
			
			# The server piece needs to keep track of its physics properties in
			# order to send it to the client.
			_last_server_state_vecs = Basis(state.angular_velocity,
				state.linear_velocity, state.transform.origin)
			_last_server_state_quat = Quaternion(state.transform.basis)
			_last_server_state_invalid = false
			_last_server_state_time = Time.get_ticks_msec()
		
		else:
			# The client, if it has received a new physics state from the
			# server, needs to update it here.
			if not _last_server_state_invalid:
				state.angular_velocity = _last_server_state_vecs.x
				state.linear_velocity = _last_server_state_vecs.y
				
				# For the transform, we want to lerp into the new state to make
				# it as smooth as possible, even if the server fails to send
				# the state.
				var server_origin: Vector3 = _last_server_state_vecs.z
				var lerp_origin: Vector3 = state.transform.origin.lerp(
						server_origin, TRANSFORM_LERP_ALPHA)
				
				var client_quat: Quaternion = Quaternion(state.transform.basis)
				var lerp_quat: Quaternion = client_quat.slerp(_last_server_state_quat,
						TRANSFORM_LERP_ALPHA).normalized()
				
				var new_transform: Transform3D = Transform3D(lerp_quat)
				new_transform.origin = lerp_origin
				state.transform = new_transform
				
				_last_server_state_invalid = true
	
	_last_physics_state_transform = state.transform
	_last_physics_state_transform_set = true

# Get the starting albedo colour of a given material.
# Returns: The starting albedo of the material.
# material: The material to get the albedo from.
func _get_original_albedo(material: StandardMaterial3D) -> Color:
	var original_color: Color = material.albedo_color
	
	if material.has_meta("original_color"):
		original_color = material.get_meta("original_color")
	else:
		material.set_meta("original_color", original_color)
	
	return original_color

func _on_body_entered(body: Node) -> void:
	# If we collided with another object...
	if body is RigidBody3D:
		# ... play a sound effect depending on our angular velocity.
		if angular_velocity.length_squared() > 100.0:
			if table_collide_fast_sounds != null:
				play_effect(table_collide_fast_sounds.random_stream())
		
		# Workaround for slow collisions being set off multiple times if the
		# piece "floats" down to the table.
		elif _last_slow_table_collision > 1.0:
			_last_slow_table_collision = 0.0
			if table_collide_slow_sounds != null:
				play_effect(table_collide_slow_sounds.random_stream())

func _on_tree_entered() -> void:
	# If the piece just entered the tree, then reset the last server state,
	# because it's very likely that it's wrong now.
	_last_server_state_invalid = true
