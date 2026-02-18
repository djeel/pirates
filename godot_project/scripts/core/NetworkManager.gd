extends Node

const PORT = 1234
const DEFAULT_SERVER_IP = "127.0.0.1"

@onready var menu = $CanvasLayer/MainMenu
@onready var pause_menu = $CanvasLayer/PauseMenu
@onready var terrain = $"../TerrainGenerator"
@onready var menu_cam = $"../MenuCamera"

var cinematic_rect: ColorRect
var cinematic_mat: ShaderMaterial

var public_ip: String = ""
var player_scene = load("res://scenes/Player.tscn")

@warning_ignore("unused_signal")
signal upnp_completed(ip)
signal network_status_changed(message)

var splash_scene = load("res://scenes/WaterSplash.tscn")

func _ready():
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_ok)
	multiplayer.connection_failed.connect(_on_connected_fail)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	
	terrain.terrain_ready.connect(_on_terrain_ready)
	
	_setup_cinematic_effect()
	_setup_http_request()

func _setup_http_request():
	var http = HTTPRequest.new()
	http.name = "PublicIPRequest"
	add_child(http)
	http.request_completed.connect(_on_ip_request_completed)

func fetch_public_ip():
	var http = get_node_or_null("PublicIPRequest")
	if http:
		print("NetworkManager: Fetching public IP...")
		http.request("https://api.ipify.org")

func _on_ip_request_completed(_result, response_code, _headers, body):
	if response_code == 200:
		public_ip = body.get_string_from_utf8()
		print("NetworkManager: Public IP fetched: ", public_ip)
		upnp_completed.emit(public_ip)
	else:
		print("NetworkManager: Failed to fetch public IP, code: ", response_code)

func _setup_cinematic_effect():
	cinematic_rect = ColorRect.new()
	cinematic_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cinematic_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	var shader = Shader.new()
	shader.code = """
	shader_type canvas_item;
	
	uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
	uniform float saturation : hint_range(0.0, 1.0) = 1.0;
	
	void fragment() {
		vec4 tex = texture(screen_texture, SCREEN_UV);
		float grey = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
		COLOR.rgb = mix(vec3(grey), tex.rgb, saturation);
		COLOR.a = tex.a;
	}
	"""
	cinematic_mat = ShaderMaterial.new()
	cinematic_mat.shader = shader
	cinematic_mat.set_shader_parameter("saturation", 1.0)
	
	cinematic_rect.material = cinematic_mat
	cinematic_rect.visible = false
	
	$CanvasLayer.add_child(cinematic_rect)

func _on_terrain_ready():
	var my_id = multiplayer.get_unique_id()
	var p = get_node_or_null(str(my_id))
	if p:
		_teleport_player_to_spawn(p, my_id)
		p.is_frozen = false
		p.visible = true
	
	# Raft visibility initially (stays hidden in sky until triggered by arrival sequence)
	var raft = get_node("/root/Main/Raft") if has_node("/root/Main/Raft") else get_node_or_null("../Raft")
	if raft:
		# Initial safety hide
		raft.visible = false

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
	
	_setup_cinematic_effect_start()
	var seed_text = menu.get_seed_input()
	var final_seed: int
	
	if seed_text.strip_edges().is_empty():
		final_seed = randi()
		print("NetworkManager: No seed provided, using RANDOM seed: ", final_seed)
	else:
		final_seed = seed_text.hash()
		print("NetworkManager: Using Custom Seed '", seed_text, "' -> ", final_seed)
		
	# Day/Night Cycle is now fixed to 2 minutes in DayNightCycle.gd
	
	terrain.start_game_generation(final_seed)
	menu.hide()
	
	# Host is player 1
	_spawn_player(1)
	print("NetworkManager: Hosting on port ", PORT)
	
	fetch_public_ip()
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
		var map_result = upnp.add_port_mapping(PORT, PORT, "Pirates_UDP", "UDP")
		if map_result != OK:
			map_result = upnp.add_port_mapping(PORT, PORT, "Pirates_TCP", "TCP")
		
		if map_result == OK:
			var ip = upnp.query_external_address()
			print("NetworkManager: UPNP Success! External IP: ", ip)
			network_status_changed.emit("UPNP OK: Port 1234 open.")
			call_deferred("emit_signal", "upnp_completed", ip)
		else:
			print("NetworkManager: UPNP Port Mapping failed: ", map_result)
			network_status_changed.emit("UPNP Failed. Check your router.")
	else:
		print("NetworkManager: UPNP No valid gateway")
		network_status_changed.emit("UPNP Failed: No router detected.")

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
	
	_setup_cinematic_effect_start()
	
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
	var initial_pos = Vector3(0, 100, -45)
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
	# No more "cut"! Teleport to the exact X/Z of the beach but KEEP the 100m height.
	# Then unfreeze so they fall naturally from the sky.
	var drop_height = 100.0
	
	# Small random horizontal offset for multiple players
	var offset = Vector3(rng.randf_range(-2, 2), 0, rng.randf_range(-2, 2))
	
	var target_pos = terrain.beach_spawn_pos + offset
	target_pos.y = drop_height
	
	# Smoothly fly to target instead of teleporting (cinematic effect)
	var tween = create_tween()
	tween.set_trans(Tween.TRANS_CUBIC)
	tween.set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(p_node, "global_position", target_pos, 1.5)
	
	# Parallel tween for cinematic color fade (B&W -> Color)
	if cinematic_mat:
		var color_tween = create_tween()
		color_tween.tween_property(cinematic_mat, "shader_parameter/saturation", 1.0, 1.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		color_tween.tween_callback(func(): cinematic_rect.visible = false)
	
	# Trigger Raft drop half-way through arrival
	var raft = get_node("/root/Main/Raft") if has_node("/root/Main/Raft") else get_node_or_null("../Raft")
	if raft:
		var raft_timer = get_tree().create_timer(0.5)
		raft_timer.timeout.connect(func(): _teleport_raft_to_spawn(raft))

	# Unfreeze only after arriving
	tween.tween_callback(func():
		p_node.is_frozen = false
		print("NetworkManager: Player drop initiated!")
	)

func _teleport_raft_to_spawn(raft_node):
	# Position high in the sky directly above the calculated raft spawn
	var target_pos = terrain.raft_spawn_pos
	target_pos.y = 120.0
	
	print("NetworkManager: Dropping raft near beach at ", target_pos)
	
	if multiplayer.is_server():
		raft_node.global_position = target_pos
		raft_node.rotation = Vector3.ZERO
		
		if raft_node is RigidBody3D:
			raft_node.linear_velocity = Vector3.ZERO
			raft_node.angular_velocity = Vector3.ZERO
			raft_node.freeze = true
			
		raft_node.visible = true
		
		# Short delay before it actually falls
		var fall_timer = get_tree().create_timer(1.0)
		fall_timer.timeout.connect(func():
			if is_instance_valid(raft_node) and raft_node is RigidBody3D:
				raft_node.freeze = false
				print("NetworkManager: Raft fall started!")
		)
	else:
		raft_node.visible = true

@rpc("any_peer", "call_local", "reliable")
func rpc_spawn_splash(pos: Vector3, splash_scale: float = 1.1):
	var s = splash_scene.instantiate()
	add_child(s)
	s.global_position = pos
	s.scale = Vector3(splash_scale, splash_scale, splash_scale)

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

func _setup_cinematic_effect_start():
	if cinematic_rect and cinematic_mat:
		cinematic_rect.visible = true
		cinematic_mat.set_shader_parameter("saturation", 0.0) # Start Black & White
