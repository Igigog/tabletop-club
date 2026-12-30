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

extends Sprite3D
class_name PaintPlane

const CIRCLE: Texture2D = preload("uid://c26e1jpu25u78")

var blit_material : BlitMaterial = BlitMaterial.new()

const PAINT_FORMAT: Image.Format = Image.FORMAT_RGBA8

# Clear the paint texture.
func clear_paint() -> void:
	if texture == null:
		return
	var image_size: Vector2 = get_paint_size()
	texture.setup(image_size.x, image_size.y, DrawableTexture2D.DRAWABLE_FORMAT_RGBA8, Color.TRANSPARENT, false)

# Get the current paint texture image.
# Returns: The current image.
func get_paint() -> Image:
	return texture.get_image()

# Get the paint image size.
# Returns: The paint image size.
func get_paint_size() -> Vector2:
	return Vector2(1000, 1000)

# Set the current paint texture from the given image.
# image: The image to set as the new paint texture.
func set_paint(image: Image) -> void:
	var size: Vector2 = get_paint_size()
	texture.blit_rect(Rect2i(0, 0, size.x, size.y), ImageTexture.create_from_image(image))

# Push a paint command to the paint queue.
# pos1: The initial global position to paint from.
# pos2: The final global position to paint to.
# color: The color to paint.
# size: The size of the paint.
@rpc("any_peer", "call_local") func push_paint_queue(pos1: Vector3, pos2: Vector3, color: Color, size: float) -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	var paint_size: Vector2 = get_paint_size()
	var uv1_x: float = (pos1.x / scale.x + 0.5) * paint_size.x
	var uv1_z: float = (pos1.z / scale.z + 0.5) * paint_size.y
	var uv2_x: float = (pos2.x / scale.x + 0.5) * paint_size.x
	var uv2_z: float = (pos2.z / scale.z + 0.5) * paint_size.y
	
	_paint({
		"color": color,
		"pos1": Vector2(uv1_x, uv1_z),
		"pos2": Vector2(uv2_x, uv2_z),
		"size": size
	})

# Request the server to clear the paint.
@rpc("any_peer", "call_local") func request_clear_paint() -> void:
	rpc("clear_paint_rpc")

# Called by the server to clear the paint.
@rpc("any_peer", "call_local") func clear_paint_rpc() -> void:
	if get_tree().get_multiplayer().get_remote_sender_id() != 1:
		return
	
	clear_paint()

# Request the server to add a paint command to the paint queue.
# pos1: The initial global position to paint from.
# pos2: The final global position to paint to.
# color: The color to paint.
# size: The size of the paint.
@rpc("any_peer", "call_local") func request_push_paint_queue(pos1: Vector3, pos2: Vector3, color: Color, size: float) -> void:
	rpc("push_paint_queue", pos1, pos2, color, size)

func _ready() -> void:
	clear_paint()

func _paint(command: Dictionary) -> void:
	if scale.x == 0.0 or scale.z == 0.0:
			return
	var aspect_ratio: float = scale.x / scale.z
		
	var color: Color = command["color"]
	var size: float = command["size"]
	var pos1: Vector2 = command["pos1"] - (Vector2(size, size * aspect_ratio) / 2)	# compensate for circle texture center
	var pos2: Vector2 = command["pos2"] - (Vector2(size, size * aspect_ratio) / 2)
	
	if pos1.x > pos2.x:
		var tmp: Vector2 = pos1
		pos1 = pos2
		pos2 = tmp

	var deriv: float = (pos2.y - pos1.y) / (pos2.x - pos1.x)
	var step: float = size / 4 / (abs(deriv) + 1) # ensure vertical lines get small enough step
	
	var x: float = pos1.x
	var y: float = pos1.y
	
	if color == Color.TRANSPARENT:
		blit_material.blend_mode = BlitMaterial.BLEND_MODE_DISABLED
	else:
		blit_material.blend_mode = BlitMaterial.BLEND_MODE_MIX

	while x < pos2.x:
		texture.blit_rect(Rect2i(x, y, size, size * aspect_ratio), CIRCLE, color, 0, blit_material)
		x = x + step
		y = y + step * deriv

	texture.blit_rect(Rect2i(pos2.x, pos2.y, size, size * aspect_ratio), CIRCLE, color, 0, blit_material)
		
