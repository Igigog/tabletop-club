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

extends Node

signal finished(order: int, piece: Piece)

# Any orders that come in are stored here.
var _order_list: Array[Dictionary] = []
var _order_list_mutex: Mutex = Mutex.new()
var _next_order_id: int = 0

# The last order that was accepted - if a piece is not accepted when it is
# finished, then it is freed from memory.
var _last_accepted_order: int = -1

# Finished pieces are placed here ready to be emitted.
var _finished_list: Array[Dictionary] = []
var _finished_list_mutex: Mutex = Mutex.new()

# Pieces that were requested, but have not been accepted.
var _neglected_list: Array[Piece] = []
var _neglected_list_mutex: Mutex = Mutex.new()

# The thread that builds the pieces.
var _build_thread: Thread = Thread.new()
var _stop_flag: bool = false
var _stop_flag_mutex: Mutex = Mutex.new()

# Accept a finished piece created by the factory.
# NOTE: If the piece is not accepted, it is immediately freed from memory.
# order: The order to accept.
func accept(order: int) -> void:
	assert(order >= 0)
	assert(order < _next_order_id)
	
	_last_accepted_order = order

# Stop an order from being built by the factory.
# NOTE: This only applies to pieces that are still in the request queue, not
# orders that are currently being built.
# order: The order to cancel.
func cancel(order: int) -> void:
	assert(order >= 0)
	assert(order < _next_order_id)
	
	_order_list_mutex.lock()
	for index: int in range(_order_list.size() - 1, -1, -1):
		var order_item: Dictionary = _order_list[index]
		var current_order: int = order_item["order"]
		if order == current_order:
			_order_list.remove_at(index)
	_order_list_mutex.unlock()

# Make a request to the factory to build a piece.
# Returns: The order number - the same number is given when "finished" is
# emitted. Used to take your order and register it as accepted.
# piece_entry: The AssetDB entry of the piece to build.
func request(piece_entry: Dictionary) -> int:
	var order_id: int = _next_order_id
	_next_order_id += 1
	
	_order_list_mutex.lock()
	_order_list.push_back({
		"order": order_id,
		"piece_entry": piece_entry
	})
	_order_list_mutex.unlock()
	
	if not _build_thread.is_alive():
		if _build_thread.is_started():
			_build_thread.wait_to_finish()
		_build_thread.start(Callable(self, "_build"))
	
	return order_id

func _ready() -> void:
	tree_exiting.connect(_on_tree_exiting)

func _process(_delta: float) -> void:
	_finished_list_mutex.lock()
	while not _finished_list.is_empty():
		var finished_item: Dictionary = _finished_list.pop_front()
		var order: int = finished_item["order"]
		var piece: Piece = finished_item["piece"]
		
		finished.emit(order, piece)
		
		# If the piece has not been accepted by whoever ordered it, then free
		# it from memory when everything else in the queue has been processed.
		if _last_accepted_order != order:
			_neglected_list_mutex.lock()
			_neglected_list.push_back(piece)
			_neglected_list_mutex.unlock()
	_finished_list_mutex.unlock()

# The function the build thread runs.
func _build() -> void:
	# Take the first item out of the list.
	var order_item: Dictionary = {}
	_order_list_mutex.lock()
	if not _order_list.is_empty():
		order_item = _order_list.pop_front()
	_order_list_mutex.unlock()
	
	while not order_item.is_empty():
		_stop_flag_mutex.lock()
		var stop: bool = _stop_flag
		_stop_flag_mutex.unlock()
		
		if stop:
			break
		
		var order: int = order_item["order"]
		var piece_entry: Dictionary = order_item["piece_entry"]
		
		var piece: Piece = null
		
		# This section of code is why this function is running in a thread.
		if piece_entry.has("entry_names"):
			if piece_entry["scene_path"] == "res://Pieces/Card.tscn":
				piece = preload("res://Pieces/StackSandwich.tscn").instantiate()
			else:
				piece = preload("res://Pieces/StackLasagne.tscn").instantiate()
			PieceBuilder.fill_stack(piece, piece_entry)
		elif PieceCache.should_cache(piece_entry):
			var thumbnail_cache: PieceCache = PieceCache.new(piece_entry["entry_path"], true)
			var maybe_piece: RigidBody3D = thumbnail_cache.get_scene()
			if maybe_piece != null and maybe_piece is Piece:
				piece = maybe_piece
			else:
				if maybe_piece != null:
					ResourceManager.free_object(maybe_piece)
				
				piece = PieceBuilder.build_piece(piece_entry, false)
		else:
			piece = PieceBuilder.build_piece(piece_entry, false)
		
		if piece != null:
			_finished_list_mutex.lock()
			_finished_list.push_back({
				"order": order,
				"piece": piece
			})
			_finished_list_mutex.unlock()
		
		# Take the first item out of the list.
		order_item = {}
		_order_list_mutex.lock()
		if not _order_list.is_empty():
			order_item = _order_list.pop_front()
		_order_list_mutex.unlock()
	
	# After the thread is done building everything in the queue, take any items
	# that were neglected (not accepted after they were requested)... and
	# throw them in the nearest available bin.
	_neglected_list_mutex.lock()
	for neglected_item: Piece in _neglected_list:
		ResourceManager.queue_free_object(neglected_item)
	_neglected_list.clear()
	_neglected_list_mutex.unlock()

func _on_tree_exiting() -> void:
	_stop_flag_mutex.lock()
	_stop_flag = true
	_stop_flag_mutex.unlock()
	
	if _build_thread.is_started():
		_build_thread.wait_to_finish()
	
	_finished_list_mutex.lock()
	while not _finished_list.is_empty():
		var finished_item: Dictionary = _finished_list.pop_back()
		var piece: Piece = finished_item["piece"]
		ResourceManager.free_object(piece)
	_finished_list_mutex.unlock()
