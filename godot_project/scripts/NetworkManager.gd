extends Node

const PORT = 1234
const DEFAULT_SERVER_IP = "127.0.0.1"

@onready var menu = $CanvasLayer/MainMenu
@onready var pause_menu = $CanvasLayer/PauseMenu
@onready var terrain = $"../TerrainGenerator"
@onready var menu_cam = $"../MenuCamera"

var player_scene = load("res://scenes/Player.tscn")

@warning_ignore("unused_signal")
signal upnp_completed(ip)

func _ready():
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_ok)
	multiplayer.connection_failed.connect(_on_connected_fail)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	
	terrain.terrain_ready.connect(_on_terrain_ready)

func _on_terrain_ready():
	var my_id = multiplayer.get_unique_id()
	var p = get_node_or_null(str(my_id))
	# Player already spawned in host_game, so just teleport
	if p:
		# Teleport to PRECISE spawn (from initial guess)
		_teleport_player_to_spawn(p, my_id)
		p.is_frozen = false
		p.visible = true
	
	# Teleport Raft
	var raft = get_node_or_null("/root/Main/Raft")
	if raft:
		raft.global_position = terrain.raft_spawn_pos
		raft.visible = true

func host_game():
	var peer = ENetMultiplayerPeer.new()
	var error = peer.create_server(PORT)
	if error != OK:
		print("NetworkManager: Failed to host: ", error)
		return
	
	multiplayer.multiplayer_peer = peer
	multiplayer.multiplayer_peer = peer
	
	# Start generation (Async, no await)
	if menu_cam: menu_cam.current = false
	
	# Hide raft during generation to avoid weird visuals
	var raft = get_node_or_null("/root/Main/Raft")
	if raft: raft.visible = false
	
	terrain.start_game_generation(terrain._load_seed())
	menu.hide()
	
	# Host is player 1
	_spawn_player(1)
	print("NetworkManager: Hosting on port ", PORT)
	
	_setup_upnp()

func _setup_upnp():
	# Offload blocking UPNP calls to a background thread
	WorkerThreadPool.add_task(_upnp_thread_task)

func _upnp_thread_task():
	var upnp = UPNP.new()
	var err = upnp.discover()
	
	if err != OK:
		print("NetworkManager: UPNP discovery failed: ", err)
		return

	if upnp.get_gateway() and upnp.get_gateway().is_valid_gateway():
		var map_result = upnp.add_port_mapping(PORT, PORT, "Pirates_Godot_UDP", "UDP")
		if map_result != OK:
			map_result = upnp.add_port_mapping(PORT, PORT, "Pirates_Godot_TCP", "TCP")
		
		if map_result == OK:
			var ip = upnp.query_external_address()
			print("NetworkManager: UPNP Success! External IP: ", ip)
			# Signal must be emitted on main thread
			call_deferred("emit_signal", "upnp_completed", ip)
	else:
		print("NetworkManager: UPNP No valid gateway")

func join_game(address = ""):
	if address == "":
		address = DEFAULT_SERVER_IP
		
	var peer = ENetMultiplayerPeer.new()
	var error = peer.create_remote_client(address, PORT)
	if error != OK:
		print("NetworkManager: Failed to join: ", error)
		return
		
	multiplayer.multiplayer_peer = peer
	multiplayer.multiplayer_peer = peer
	
	if menu_cam: menu_cam.current = false

	menu.main_page.visible = false
	menu.join_page.visible = false
	
	# Hide raft during generation
	var raft = get_node_or_null("/root/Main/Raft")
	if raft: raft.visible = false
	
	# Don't show loading overlay, user wants to see generation
	menu.show_loading(false)
	menu.hide()
	
	print("NetworkManager: Joining ", address)

func _on_peer_connected(id):
	print("NetworkManager: Peer connected: ", id)
	if multiplayer.is_server():
		_spawn_player(id)
		# Sync seed to new player
		terrain.sync_seed.rpc_id(id, terrain.noise.seed)

	# If we are client and just connected (id==1 means server connected to us?)
	# No, connection_ok handles us connecting.

func _on_peer_disconnected(id):
	print("NetworkManager: Peer disconnected: ", id)
	var p = get_node_or_null(str(id))
	if p: p.queue_free()

func _on_connected_ok():
	print("NetworkManager: Connected to server!")
	# We are connected, wait for seed sync...

func _on_connected_fail():
	print("NetworkManager: Connection failed!")
	multiplayer.multiplayer_peer = null
	menu.show()

func _on_server_disconnected():
	print("NetworkManager: Server disconnected!")
	multiplayer.multiplayer_peer = null
	# Reload scene or show menu
	get_tree().reload_current_scene()

func _spawn_player(id):
	# Don't wait for terrain_ready, just spawn
	# if terrain.beach_spawn_pos == Vector3(0, 5, -40): ...
	var p = player_scene.instantiate()
	p.name = str(id)
	
	# Initial spawn - High Sky View for "God Mode" generation watching
	# Using approximate center of archipelago to minimize horizontal jump
	var initial_pos = Vector3(0, 150, -45)
	p.position = initial_pos
	
	# Freeze to hover while world builds
	p.is_frozen = true
	p.visible = true
	
	add_child(p)
	
	# Unfreeze/Teleport if terrain is ALREADY ready (rare case)
	if terrain.beach_spawn_pos.y > 1.0 and terrain.beach_spawn_pos.z > -30:
		_teleport_player_to_spawn(p, id)
		p.is_frozen = false
	
	print("NetworkManager: Spawned player ", id, " at ", p.position)

func _teleport_player_to_spawn(p_node, id):
	var rng = RandomNumberGenerator.new()
	rng.seed = id
	# No more "cut"! Teleport to the exact X/Z of the beach but KEEP the 150m height.
	# Then unfreeze so they fall naturally from the sky.
	var drop_height = 150.0
	
	# Small random horizontal offset for multiple players
	var offset = Vector3(rng.randf_range(-2, 2), 0, rng.randf_range(-2, 2))
	
	var target_pos = terrain.beach_spawn_pos + offset
	target_pos.y = drop_height
	
	# Smoothly fly to target instead of teleporting (cinematic effect)
	var tween = create_tween()
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(p_node, "global_position", target_pos, 1.5)
	
	# Unfreeze only after arriving
	tween.tween_callback(func():
		p_node.is_frozen = false
		print("NetworkManager: Player drop initiated!")
	)

func _input(_event):
	# Input handled by PauseMenu.gd now for the most part, 
	# but we can keep a failsafe or remove this.
	pass

func _disconnect_game():
	multiplayer.multiplayer_peer = null
	# Remove all players
	for child in get_children():
		if child is CharacterBody3D:
			child.queue_free()
	
	if pause_menu: pause_menu.visible = false
	menu.visible = true
	if menu_cam: menu_cam.current = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	
	# Show cameras if any (reset state)
	var raft = get_node_or_null("/root/Main/Raft")
	if raft: raft.set_pilot(null)
