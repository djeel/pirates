extends Node3D
## Pirates : capture the flag naval, open world, bots. Tout est construit en code.

const Logic := preload("res://scripts/ctf/logic.gd")
const Butin := preload("res://scripts/ctf/butin.gd")
const Renommee := preload("res://scripts/ctf/renommee.gd")
const DS := preload("res://scripts/ui/design.gd")
const WORLD := 520.0
const TEAM_COLORS := [Color(0.49, 0.23, 0.93), Color(0.85, 0.22, 0.16)]
const TEAM_NAMES := ["Violets", "Rouges"]
# Vagues de Gerstner, constantes partagees avec shaders/water.gdshader.
# Toute modification doit etre reportee des deux cotes, sinon le tangage
# des navires (wave_height ci-dessous) ne suit plus la surface visible.
const WAVE_DIRS := [Vector2(0.943, 0.330), Vector2(-0.482, 0.876), Vector2(0.800, -0.600), Vector2(-0.970, -0.243)]
const WAVE_LENGTHS := [62.0, 31.0, 17.0, 9.5]
const WAVE_AMPS := [0.34, 0.22, 0.13, 0.07]
const WAVE_STEEPNESS := [0.55, 0.50, 0.45, 0.40]
const WAVE_SPEEDS := [9.8, 6.95, 5.15, 3.85]
# Subdivision du plan d'eau : 256 = pas de 4.8 m, 131k triangles.
# Qualite basse web : 160 (pas de 7.6 m), la vague de 9.5 m devient
# alors surtout un detail de normale dans le fragment shader.
const WATER_SUBDIV := 256

var bases := [Vector2(-190, 0), Vector2(190, 0)]
var islands: Array = []  # {pos:Vector2, r:float}
var bush_points: Array = []  # {pos:Vector2, r:float} buissons, pour degager les recoins de secrets
var colliders: Array = []  # cercles {pos,r,top,bottom} et murs {a,b,r,top,bottom}
var collider_grid := {}  # Vector2i cellule 16 m > indices dans colliders
var collider_grid_count := -1
var collider_query_stamp := 0
var ship_obstacles: Array = []  # {a,b,r} quais et bouees, pour les coques
var wave_emitters: Array = []  # AudioStreamPlayer3D vagues spatialisees
var shore_emitters: Array = []  # {node, pos:Vector2, r} rivage le plus proche
var wind_player: AudioStreamPlayer
var underwater_audio := false
var underwater_factor := 0.0  # 0 air libre, 1 camera immergee
var surface_fog_color := Color(0.62, 0.80, 0.94)
var surface_ambient_color := Color(0.6, 0.7, 0.9)
var surface_ambient_energy := 0.84
var ambience_timer := 0.0
var ships: Array = []
var balls: Array = []
var logic: RefCounted
var renommee: RefCounted  # or, renommée, titres, temps de manche
var fps: Node3D  # module première personne (fps.gd)
var butin: Node3D  # coffres physiques (butin.gd)
var mer: Node3D  # module mer vivante et secrets (mer_vivante.gd)
var cam: Camera3D
var cam_yaw := 0.0
var cam_pitch := 0.42
var msg_label: Label
var score_label: Label
var top_panel: PanelContainer
var minimap: Control
# HUD epure : score et objectif en banniere contextuelle (debut,
# vol, retour, capture), message monde bref, marqueurs discrets.
# Rien de permanent a l'ecran, l'info vit dans le monde.
var hud_banner_t := 0.0
var msg_t := 0.0
var marker_flash_t := 0.0
var last_objective_key := ""
var minimap_enabled := false  # option reglages, masquee par defaut
var minimap_buttons := {}
var end_panel: PanelContainer
var end_label: Label
var end_title_label: Label  # titre pirate gagné, écran de fin
var context_label: Label  # or et renommée, bannière seulement
var map_overlay: Control  # carte en main lisible, croix du coffre
var rng := RandomNumberGenerator.new()
var flag_nodes: Array = []
var sounds := {}
var time := 0.0
var water_mat: ShaderMaterial
var sun_dir := Vector3(0.55, 0.62, -0.45)

# --- Passe 5 : ciel dynamique, lumiere, etalonnage ---
# Cycle lent sans nuit noire (palette dans logic.gd, fonction pure).
# Qualite reglable preparee pour la passe 9 : ces variables sont les
# seuls points d'entree a brancher sur un menu d'options.
var quality_cloud_coverage := 0.34
var quality_cloud_scale := 1.35
var quality_shadow_distance := 380.0
var quality_shadow_blur := 2.2
var quality_glow_intensity := 0.22
var quality_vignette := 0.16
var quality_fog_end := 1100.0
# Cycle 270 s (retour Jules 2026-12-19 : 600 s = quasi figé).
# Départ phase 0,08 matin clair, midi vers 60 s, coucher vers 200 s,
# nuit étoilée pleine vers 227-248 s, aube puis matin à 270 s.
const DAY_START_PHASE := 0.08
var day_cycle_seconds := 270.0
var day_phase := DAY_START_PHASE
var night_factor := 0.0  # 0 jour, 1 nuit pleine, calculé dans _update_sky
var quality_particle_ratio := 0.75
var quality_wake_interval := 0.11
var quality_dyn_floor := 0.55
var sky_timer := 0.0
var water_ship_data: Array = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO,
	Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
var collider_grid_ready := true
var detail_meshes: Array = []
var sky_mat: ShaderMaterial
var env_ref: Environment
var sun_light: DirectionalLight3D
var fill_light: DirectionalLight3D
var vignette_mat: ShaderMaterial
var dusk_lamps: Array = []

# --- Passe 6 : vent, gite, sillage, camera ---
# Vent global lentement variable. wind_to : direction vers laquelle il
# souffle (convention heading, PI/2 = vers l'est au depart, vent
# arriere pour le joueur qui part vers le centre).
var wind_to := PI / 2.0
var wind_strength := 1.0
var cam_dist := 46.0
var cam_dist_target := 46.0
var cam_shake := 0.0
var soft_texture: Texture2D
var wake_mat: ShaderMaterial

# --- Passe 7 : combat ---
# Bordees independantes, arcs de visee au sol. Pas de jauges HUD :
# le rechargement se lit sur les canons et le prompt de station.

# --- Passe 8 : bots coordonnes, difficulte ---
# difficulty est le point d'entree du futur menu (passe 9) :
# set_difficulty("facile" / "normal" / "difficile").
var difficulty := "normal"
# Simulation bots contre bots (tests/sim_bots.gd) : le navire 0 est
# pilote par l'IA, la camera et le HUD suivent quand meme.
var player_is_bot := false
# Decalage de phase du vent, randomise par la simulation pour ne pas
# favoriser une equipe d'une manche a l'autre.
var wind_phase := 0.0

# --- Passe 9 : menus, HUD, reglages ---
# Etats : menu, tutoriel, playing, paused, ended. La simulation
# (player_is_bot) demarre directement en playing, sans menu.
var game_state := "menu"
var quality_name := "normale"
var water_subdiv := WATER_SUBDIV
var ocean_mi: MeshInstance3D
var music_vol := 0.8
var sfx_vol := 0.9
var tutorial_seen := false
var tutorial_step := 0
var settings_from := "menu"
var hud_layer: CanvasLayer
var hud_root: Control
var menu_root: Control
var pause_root: Control
var settings_root: Control
var tutorial_root: Control
var tutorial_label: Label
var tutorial_title: Label
var objective_label: Label
var end_stats_label: Label
var flag_markers: Array = []
var difficulty_buttons := {}
var quality_buttons := {}
var music_slider: HSlider
var sfx_slider: HSlider
var master_slider: HSlider
var fov_slider: HSlider
var sens_slider: HSlider
var settings_panels := {}
var join_msg: Label
var nav_groups := {}  # groupe > {nom > Button}, onglet actif
# Refonte UI : registres responsive, marges et panneaux bornes a l'ecran.
var ui_margins: Array = []
var ui_titles: Array = []
var ui_panels: Array = []  # [PanelContainer, taille souhaitee]
var ui_controls_grids: Array = []
var ui_footers: Array = []
var menu_cards_box: BoxContainer
var pause_controls_grid: GridContainer
var pause_info_label: Label
var tutorial_progress: ProgressBar
var tutorial_next_btn: Button
var tutorial_skip_btn: Button
var slider_values := {}  # nom > Label valeur affichee
var touch_buttons := {}
var match_time := 0.0
var minimap_timer := 0.0
var stat_shots := 0
var stat_hits := 0
var stat_sunk := 0
const SETTINGS_PATH := "user://pirates_settings.cfg"
# --- Passe web : tactile, qualite adaptative, musique en streaming ---
var touch_mode := false
var touch_layer: CanvasLayer
var touch_root: Control
var joy_base: Control
var joy_knob: Control
var joy_touch_id := -1
var joy_value := Vector2.ZERO
var cam_touch_id := -1
var cam_touch_last := Vector2.ZERO
var pinch_dist := 0.0
var touch_full_sail := false
var touch_fire := { -1.0: false, 1.0: false }
var settings_loaded := false
var dyn_scale := 1.0
var dyn_timer := 0.0
var dyn_frames := 0
var dyn_good_windows := 0
var music_player: AudioStreamPlayer
var music_tracks: Array = []
var music_idx := 0
var music_cache := {}
const TUTORIAL_STEPS := [
	["Le but", "Vole le drapeau rouge dans le fort ennemi, à l'est, puis ramène-le à ton fort violet, à l'ouest. Premier équipage à 3 captures.\n\nAttention : tu ne marques que si ton propre drapeau est à la maison. La manche dure 8 minutes : au temps écoulé, les points décident, captures et or livré."],
	["Naviguer", "Tu vis sur le pont : ZQSD marcher, souris regarder, Maj courir, Espace sauter.\n\nF interagit : barre, treuil des voiles, cabestan d'ancre, canons, trappe de reparation, echelles. Releve l'ancre au cabestan, hisse les voiles au treuil, puis gouverne. Le vent compte : de face tu avances mal, au grand largue tu files."],
	["Combattre", "Sers un canon a la main : F pres d'un canon, vise a la souris, clic pour tirer, G pour te propulser en canon humain. Echelle du grand mat vers la vigie, escaliers vers le toit du chateau arriere.\n\n1 pistolet, 2 Eye of Reach, 3 sabre, clic droit viser, Tab roue d'objets : longue-vue, boussole, lanterne, carte, seau, banane. B mange une banane, X range l'objet."],
	["Butin et renommée", "Des coffres au trésor brillent sur les îles neutres, les rochers et l'épave. Sors ta carte avec la roue Tab, lève-la au clic droit : la croix rouge marque le coffre actif le plus proche. F pour prendre : mains pleines, pas de sprint ni d'arme, X pour lâcher.\n\nRapporte le coffre à ton fort : l'or compte dans les points, la renommée fait ton titre, de Mousse à Légende. Le coffre maudit vaut cher, mais il murmure et te ralentit. Lâché en mer, un coffre flotte puis coule lentement : récupère-le avant qu'il disparaisse."],
	["Reparer et gagner", "Débarque au fort ennemi, prends le drapeau rouge à pied et rapporte-le chez toi.\n\nRepare a la trappe tribord, ecope l'eau de cale au seau, remonte de la mer par les echelles de coque a mi-navire. Nage : Espace surface, Ctrl plonger. Echap pause. Bonne chasse, capitaine."],
]

func set_difficulty(name: String) -> void:
	if Logic.DIFFICULTIES.has(name):
		difficulty = name

func difficulty_params() -> Dictionary:
	return Logic.difficulty_params(difficulty)

# Difficulte par equipe : allies du joueur toujours en normal.
func difficulty_params_for_team(team: int) -> Dictionary:
	return Logic.difficulty_params_for_team(difficulty, team)

func ship_params(ship: Dictionary) -> Dictionary:
	return difficulty_params_for_team(int(ship.team))

# Hook butin : le systeme de butin remplit ce tableau avec des
# entrees {pos:Vector2, value:float, taken:bool}. Les bots le
# prennent en objectif secondaire via Logic.assign_roles, role
# "butin", seulement drapeaux a la maison et equipe au complet.
var loot_points: Array = []

func mat(c: Color, rough := 0.85, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	# Reponse au soleil : roughness legerement baissee et speculaire
	# releve, les surfaces accrochent la lumiere doree au lieu de
	# rester mates et froides (retour Jules 2026-12-19).
	m.roughness = clampf(rough * 0.92, 0.08, 1.0)
	m.metallic = metal
	m.metallic_specular = 0.45
	return m

func box(parent: Node3D, size: Vector3, pos: Vector3, material: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	b.material = material
	mi.mesh = b
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, material: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = 10
	c.material = material
	mi.mesh = c
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi

func _ready() -> void:
	rng.seed = 20261217
	if not player_is_bot:
		_load_settings()
		_detect_touch_and_quality()
	_apply_quality()
	logic = Logic.new(bases)
	renommee = Renommee.new()
	if not player_is_bot:
		renommee.load_persistence()
	_build_environment()
	_build_ocean()
	_build_islands()
	_build_bases()
	_build_navigation()
	_build_collider_grid()
	_update_water_shore()
	for team in 2:
		for i in 3:
			_spawn_ship(team, team == 0 and i == 0 and not player_is_bot)
	_build_hud()
	_build_menus()
	_build_touch_ui()
	fps = preload("res://scripts/ctf/fps.gd").new()
	add_child(fps)
	fps.setup(self)
	mer = preload("res://scripts/ctf/mer_vivante.gd").new()
	add_child(mer)
	mer.setup(self)
	mer.secret_delivered.connect(_on_secret_delivered)
	_optimize_static_scene()
	_report_mesh_counts()
	# Butin apres l'optimisation statique : coffres et epave bougent
	# ou restent hors fusion. Voir docs/BUTIN.md pour les hooks.
	butin = Butin.new()
	add_child(butin)
	butin.setup(self, fps)
	_setup_audio()
	_apply_audio_volumes()
	_apply_quality_runtime()
	if player_is_bot:
		game_state = "playing"
	else:
		_show_menu()

func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env_ref = env
	var sky := Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("cloud_coverage", quality_cloud_coverage)
	sky_mat.set_shader_parameter("cloud_scale", quality_cloud_scale)
	sky.sky_material = sky_mat
	# Temps reel : nuages qui derivent et soleil qui bouge. Radiance
	# basse, l'ambient n'a pas besoin de plus et le web respire.
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# Ambient couleur pilote par la palette : melange ciel, rebond
	# sable et rebond eau (logic.gd). Avant, bleu pur qui refroidissait
	# toutes les ombres. Le ciel reste source des reflets.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.74, 0.80)
	env.ambient_light_energy = 0.52
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	# Etalonnage : ACES, glow dose (seuil haut, seuls lanternes, reflets
	# d'eau et disque solaire depassent), contraste doux.
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.04
	env.tonemap_white = 1.25
	env.glow_enabled = true
	env.glow_intensity = quality_glow_intensity
	env.glow_strength = 0.55
	env.glow_bloom = 0.05
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	# Brouillard approche : fondu de profondeur vers la couleur d'horizon
	# du moment, ciel partiellement affecte pour souder mer et ciel.
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 260.0
	env.fog_depth_end = quality_fog_end
	env.fog_depth_curve = 1.15
	env.fog_sky_affect = 0.12
	env.fog_light_color = Color(0.72, 0.82, 0.92)
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.04
	env.adjustment_brightness = 1.01
	we.environment = env
	add_child(we)
	sun_light = DirectionalLight3D.new()
	sun_light.light_color = Color(1.0, 0.88, 0.66)
	sun_light.light_energy = 1.30
	sun_light.shadow_enabled = true
	# Ombres GL Compatibility : 4 splits paralleles, distance couvrant le
	# champ de jeu utile, biais regles pour eviter acne et peter-panning
	# sur coques et terrain fusionne, flou doux.
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun_light.directional_shadow_max_distance = quality_shadow_distance
	sun_light.directional_shadow_split_1 = 0.10
	sun_light.directional_shadow_split_2 = 0.28
	sun_light.directional_shadow_split_3 = 0.55
	sun_light.directional_shadow_blend_splits = true
	sun_light.shadow_bias = 0.06
	sun_light.shadow_normal_bias = 1.4
	sun_light.shadow_blur = quality_shadow_blur
	sun_light.shadow_opacity = 0.74
	add_child(sun_light)
	# Fill light basse opposee au soleil, sans ombre : rebond sable
	# et eau sur les faces a l'ombre. Avant, teinte ciel froide qui
	# bleutait coques et rochers cote oppose au soleil.
	fill_light = DirectionalLight3D.new()
	fill_light.light_color = Color(0.92, 0.80, 0.62)
	fill_light.light_energy = 0.18
	fill_light.shadow_enabled = false
	add_child(fill_light)
	_build_vignette()
	_update_sky(0.0)
	cam = Camera3D.new()
	cam.fov = 62.0
	cam.far = 1600.0
	add_child(cam)

func _build_vignette() -> void:
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nuniform float strength = 0.16;\nvoid fragment() {\n\tvec2 d = UV - vec2(0.5);\n\td.x *= 1.25;\n\tfloat v = smoothstep(0.42, 0.92, length(d));\n\tCOLOR = vec4(vec3(0.02, 0.02, 0.05), v * strength);\n}"
	vignette_mat.shader = sh
	vignette_mat.set_shader_parameter("strength", quality_vignette)
	rect.material = vignette_mat
	layer.add_child(rect)

# Applique la palette du cycle : soleil, fill, ciel, fog, eau, lanternes.
# Appelee chaque frame, cout faible (lerps de couleurs et uniforms).
# 0 le jour, 1 en nuit pleine : monte au coucher (phase 0,84 > 0,92),
# pleine jusqu'au bouclage, redescend à l'aube (0,005 > 0,07) pour
# retrouver le matin clair de départ à 0,08 sans saut.
func _night_factor(p: float) -> float:
	if p >= 0.84 and p < 0.92:
		return smoothstep(0.84, 0.92, p)
	if p >= 0.92 or p < 0.005:
		return 1.0
	if p < 0.07:
		return 1.0 - smoothstep(0.005, 0.07, p)
	return 0.0

func _update_sky(dt: float) -> void:
	day_phase = fposmod(day_phase + dt / day_cycle_seconds, 1.0)
	var pal: Dictionary = Logic.day_palette(day_phase)
	# La palette d'origine ne descend qu'à un crépuscule doux
	# (étoiles 0,45 max) : on creuse la nuit ici, avec planchers
	# pour ne jamais tomber en nuit noire. Lanterne utile, pas vitale.
	night_factor = _night_factor(day_phase)
	var night := night_factor
	var stars := maxf(float(pal.star_strength), night * 0.7)
	var sky_top: Color = (pal.sky_top as Color).lerp(Color(0.03, 0.07, 0.22), night * 0.78)
	var sky_horizon: Color = (pal.sky_horizon as Color).lerp(Color(0.09, 0.15, 0.33), night * 0.68)
	var sun_color: Color = (pal.sun_color as Color).lerp(Color(0.78, 0.85, 1.0), night * 0.75)
	var sun_energy := maxf(float(pal.sun_energy) * (1.0 - 0.62 * night), 0.38)
	var ambient_energy := maxf(float(pal.ambient_energy) * (1.0 - 0.28 * night), 0.34)
	var ambient_color: Color = (pal.ambient_color as Color).lerp(Color(0.42, 0.52, 0.78), night * 0.6)
	var fog_color: Color = (pal.fog_color as Color).lerp(Color(0.10, 0.16, 0.32), night * 0.65)
	var cloud_lit: Color = (pal.cloud_lit as Color).lerp(Color(0.22, 0.28, 0.48), night * 0.8)
	var cloud_shadow: Color = (pal.cloud_shadow as Color).lerp(Color(0.08, 0.11, 0.24), night * 0.75)
	var water_deep: Color = (pal.water_deep as Color).lerp(Color(0.01, 0.05, 0.16), night * 0.55)
	var water_shallow: Color = (pal.water_shallow as Color).lerp(Color(0.02, 0.14, 0.30), night * 0.55)
	var elev := deg_to_rad(float(pal.elevation_deg))
	# Azimut continu sur le cycle complet, pas de saut au bouclage.
	# Matin : soleil nord-est, faces visibles en cap a l'est.
	# Midi sud-est haut, soir ouest : course complete sans saut.
	var azim := 0.15 + day_phase * TAU
	sun_dir = Vector3(cos(elev) * sin(azim), sin(elev), cos(elev) * cos(azim)).normalized()
	if sun_light:
		sun_light.basis = Basis.looking_at(-sun_dir, Vector3.UP)
		sun_light.light_color = sun_color
		sun_light.light_energy = sun_energy
	if fill_light:
		# Rebond bas, comme la lumiere renvoyee par le sable et l'eau :
		# direction opposee au soleil, elevation faible.
		var fill_dir := Vector3(-sun_dir.x, 0.22, -sun_dir.z).normalized()
		fill_light.basis = Basis.looking_at(-fill_dir, Vector3.UP)
		# Plus de rebond quand le soleil est bas : faces opposees lisibles.
		fill_light.light_energy = lerpf(0.24, 0.14, clampf(float(pal.elevation_deg) / 57.0, 0.0, 1.0)) + night * 0.04
		var bounce: Color = pal.get("bounce_color", Color(0.92, 0.80, 0.62))
		fill_light.light_color = bounce.lerp(Color(0.45, 0.52, 0.75), night * 0.7)
	if sky_mat:
		sky_mat.set_shader_parameter("sky_time", time)
		sky_mat.set_shader_parameter("sun_dir", sun_dir)
		sky_mat.set_shader_parameter("sun_color", sun_color)
		sky_mat.set_shader_parameter("sky_top", sky_top)
		sky_mat.set_shader_parameter("sky_horizon", sky_horizon)
		sky_mat.set_shader_parameter("cloud_lit", cloud_lit)
		sky_mat.set_shader_parameter("cloud_shadow", cloud_shadow)
		sky_mat.set_shader_parameter("star_strength", stars)
		sky_mat.set_shader_parameter("moon_dir", Vector3(-sun_dir.x, lerpf(0.62, 0.85, night), -sun_dir.z).normalized())
		sky_mat.set_shader_parameter("sun_height", sun_dir.y)
		sky_mat.set_shader_parameter("ground_color", water_deep.lerp(fog_color, 0.35))
	surface_fog_color = fog_color
	surface_ambient_color = ambient_color
	surface_ambient_energy = ambient_energy
	if env_ref:
		env_ref.ambient_light_energy = ambient_energy
		env_ref.ambient_light_color = ambient_color
		env_ref.fog_light_color = fog_color
		if underwater_factor > 0.01:
			_apply_underwater_env()
		env_ref.adjustment_saturation = float(pal.saturation)
		env_ref.adjustment_contrast = float(pal.contrast)
		env_ref.tonemap_exposure = float(pal.exposure) + night * 0.03
	if vignette_mat:
		vignette_mat.set_shader_parameter("strength",
			quality_vignette + stars * 0.06)
	# Eau de la passe 4 : memes teintes que le ciel du moment.
	if water_mat:
		water_mat.set_shader_parameter("sun_dir", sun_dir)
		water_mat.set_shader_parameter("sun_color", sun_color)
		water_mat.set_shader_parameter("sky_horizon", sky_horizon)
		water_mat.set_shader_parameter("sky_zenith", sky_top)
		water_mat.set_shader_parameter("deep_color", water_deep)
		water_mat.set_shader_parameter("shallow_color", water_shallow)
	# Lanternes et phares montent avec la nuit : repères lisibles.
	var lamp_energy := lerpf(0.85, 2.6, stars)
	for lamp in dusk_lamps:
		(lamp as OmniLight3D).light_energy = lamp_energy

# Brouillard sous-marin : la couleur se resserre avec la profondeur
# de camera, absorption rouge d'abord, donc turquoise pres de la
# surface puis bleu-vert sombre. Meme Environment que le cycle,
# valeurs de surface restaurees exactement a la sortie de l'eau.
func _apply_underwater_env() -> void:
	if not env_ref:
		return
	var f := underwater_factor
	var depth := 0.0
	if cam:
		depth = clampf(wave_height(Vector2(cam.position.x,
			cam.position.z), time) - cam.position.y, 0.0, 9.0)
	var shallow := Color(0.06, 0.46, 0.54)
	var deep := Color(0.012, 0.15, 0.30)
	var under := shallow.lerp(deep, clampf(depth / 7.0, 0.0, 1.0))
	under = under.lerp(Color(0.01, 0.04, 0.10), night_factor * 0.6)
	env_ref.fog_light_color = surface_fog_color.lerp(under, f)
	env_ref.fog_depth_begin = lerpf(320.0, 1.5, f)
	env_ref.fog_depth_end = lerpf(quality_fog_end,
		lerpf(68.0, 42.0, clampf(depth / 7.0, 0.0, 1.0)), f)
	env_ref.fog_sky_affect = lerpf(0.25, 1.0, f)
	env_ref.ambient_light_color = surface_ambient_color.lerp(
		under.lightened(0.25), f)
	env_ref.ambient_light_energy = surface_ambient_energy 		* lerpf(1.0, 0.72, f)

func _update_underwater(dt: float) -> void:
	if not cam or not env_ref:
		return
	var water_y := wave_height(Vector2(cam.position.x,
		cam.position.z), time)
	var target := clampf((water_y - cam.position.y + 0.25) / 1.5,
		0.0, 1.0)
	var prev := underwater_factor
	underwater_factor = move_toward(underwater_factor, target,
		maxf(dt, 0.001) * 2.6)
	if underwater_factor > 0.001 or prev > 0.001:
		_apply_underwater_env()

func _build_ocean() -> void:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(WORLD * 2.35, WORLD * 2.35)
	plane.subdivide_width = water_subdiv
	plane.subdivide_depth = water_subdiv
	water_mat = ShaderMaterial.new()
	water_mat.shader = load("res://shaders/water.gdshader")
	water_mat.set_shader_parameter("sun_dir", sun_dir)
	plane.material = water_mat
	mi.mesh = plane
	# Passe 10 : l'ocean ne projette pas d'ombre, le sortir des
	# 4 splits d'ombre economise ses 131k triangles fois 4.
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ocean_mi = mi
	add_child(mi)

# Hauteur de houle miroir du vertex shader (memes constantes, meme temps).
# La passe 6 (physique) doit utiliser cette fonction, pas une copie.
func wave_height(pos: Vector2, t: float) -> float:
	var h := 0.0
	for i in 4:
		var k: float = TAU / float(WAVE_LENGTHS[i])
		h += float(WAVE_AMPS[i]) * sin(k * ((WAVE_DIRS[i] as Vector2).dot(pos) - WAVE_SPEEDS[i] * t))
	return h

# Pente de la surface (gradient), pour tangage et roulis des navires.
func wave_slope(pos: Vector2, t: float) -> Vector2:
	var grad := Vector2.ZERO
	for i in 4:
		var k: float = TAU / float(WAVE_LENGTHS[i])
		grad += (WAVE_DIRS[i] as Vector2) * (float(WAVE_AMPS[i]) * k * cos(k * ((WAVE_DIRS[i] as Vector2).dot(pos) - WAVE_SPEEDS[i] * t)))
	return grad

# Rivages pour l'ecume analytique du shader : memes cercles que la
# collision gameplay (tableau islands), 18 max.
func _update_water_shore() -> void:
	var shore: Array = []
	for isl in islands:
		if shore.size() >= 18:
			break
		shore.append(Vector4(isl.pos.x, isl.pos.y,
			float(isl.cfg.shore_r) if isl.has("cfg") else float(isl.r), 0.0))
	while shore.size() < 18:
		shore.append(Vector4(0, 0, -1000.0, 0))
	water_mat.set_shader_parameter("shore", shore)
	water_mat.set_shader_parameter("shore_count", mini(islands.size(), 18))

# ---------------------------------------------------------------------------
# Passe 3 : iles, vegetation, forts, reperes de navigation.
# Principe performance : la geometrie statique est fusionnee par materiau
# dans des ArrayMesh construits en code (SurfaceTool). Une ile tient en
# 2 MeshInstance (terrain + vegetation/rochers), un fort en une dizaine,
# malgre des centaines de palmiers, touffes et merlons. Aucun asset binaire.
# Collision gameplay inchangee : les iles restent des obstacles circulaires
# (pos, r) dans le tableau islands, les bases restent aux memes positions.
# ---------------------------------------------------------------------------

var _world_cache := {}

func _world_mats() -> Dictionary:
	if _world_cache.has("mats"):
		return _world_cache["mats"]
	var terrain_m := ShaderMaterial.new()
	terrain_m.shader = load("res://shaders/terrain.gdshader")
	var stone_m := ShaderMaterial.new()
	stone_m.shader = load("res://shaders/stone.gdshader")
	var wood_m := ShaderMaterial.new()
	wood_m.shader = load("res://shaders/wood.gdshader")
	wood_m.set_shader_parameter("base_color", Color(0.44, 0.31, 0.19))
	wood_m.set_shader_parameter("dark_color", Color(0.26, 0.17, 0.10))
	wood_m.set_shader_parameter("plank_scale", Vector2(1.4, 2.0))
	var veg_m := StandardMaterial3D.new()
	veg_m.vertex_color_use_as_albedo = true
	veg_m.roughness = 0.85
	veg_m.metallic_specular = 0.35
	veg_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var emissive_m := StandardMaterial3D.new()
	emissive_m.albedo_color = Color(1.0, 0.76, 0.36)
	emissive_m.emission_enabled = true
	emissive_m.emission = Color(1.0, 0.64, 0.24)
	emissive_m.emission_energy_multiplier = 2.6
	emissive_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var foam_m := StandardMaterial3D.new()
	foam_m.albedo_color = Color(0.93, 0.98, 0.97, 0.50)
	foam_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	foam_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mats := {
		"terrain": terrain_m, "stone": stone_m, "wood": wood_m,
		"veg": veg_m, "emissive": emissive_m, "foam": foam_m,
		"dark": mat(Color(0.11, 0.11, 0.13), 0.45, 0.6),
		"white": mat(Color(0.93, 0.90, 0.83), 0.85),
		"gold": mat(Color(0.85, 0.62, 0.20), 0.35, 0.8),
	}
	for key in ["dark", "white", "gold"]:
		(mats[key] as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	_world_cache["mats"] = mats
	return mats

func _team_mats(team: int) -> Dictionary:
	var mats := _world_mats().duplicate()
	var team_m := mat(TEAM_COLORS[team], 0.7)
	team_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var team_dark_m := mat(TEAM_COLORS[team].darkened(0.38), 0.8)
	team_dark_m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats["team"] = team_m
	mats["team_dark"] = team_dark_m
	return mats

# --- Constructeur de geometrie fusionnee, un SurfaceTool par materiau ---

func _bld_new() -> Dictionary:
	return {}

func _bst(b: Dictionary, key: String) -> Array:
	if not b.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		b[key] = [st, 0]
	return b[key]

func _btri(b: Dictionary, key: String, a: Vector3, bv: Vector3, c: Vector3, col: Color, uva := Vector2.ZERO, uvb := Vector2.ZERO, uvc := Vector2.ZERO, n_override := Vector3.ZERO) -> void:
	var entry := _bst(b, key)
	var st: SurfaceTool = entry[0]
	var n := n_override
	if n == Vector3.ZERO:
		n = (bv - a).cross(c - a)
		n = n.normalized() if n.length() > 0.0001 else Vector3.UP
	for pair in [[a, uva], [bv, uvb], [c, uvc]]:
		st.set_normal(n)
		st.set_color(col)
		st.set_uv(pair[1])
		st.add_vertex(pair[0])
	entry[1] += 1

func _bquad(b: Dictionary, key: String, a: Vector3, bv: Vector3, c: Vector3, d: Vector3, col: Color, uv_scale := 0.45) -> void:
	var w := a.distance_to(bv) * uv_scale
	var h := bv.distance_to(c) * uv_scale
	_btri(b, key, a, bv, c, col, Vector2.ZERO, Vector2(w, 0), Vector2(w, h))
	_btri(b, key, a, c, d, col, Vector2.ZERO, Vector2(w, h), Vector2(0, h))

func _bld_finish(b: Dictionary, parent: Node3D, mats: Dictionary) -> int:
	var made := 0
	for key in b:
		var entry: Array = b[key]
		if int(entry[1]) == 0:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = (entry[0] as SurfaceTool).commit()
		mi.material_override = mats[key]
		# Ecume plate sur l'eau et pieces emissives (lanternes,
		# fenetres, pointes de bouees) : leur ombre est invisible,
		# les sortir des splits d'ombre ne change pas le rendu.
		if key in ["foam", "emissive"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		made += 1
	return made

func _add_box(b: Dictionary, key: String, center: Vector3, size: Vector3, col: Color, rot := Vector3.ZERO) -> void:
	var basis := Basis.from_euler(rot)
	var h := size * 0.5
	var faces := [
		[Vector3.RIGHT, Vector3(0, 0, -1), Vector3.UP, h.x, h.z, h.y],
		[-Vector3.RIGHT, Vector3(0, 0, 1), Vector3.UP, h.x, h.z, h.y],
		[Vector3.UP, Vector3.RIGHT, Vector3(0, 0, -1), h.y, h.x, h.z],
		[-Vector3.UP, Vector3.RIGHT, Vector3(0, 0, 1), h.y, h.x, h.z],
		[Vector3(0, 0, 1), Vector3.RIGHT, Vector3.UP, h.z, h.x, h.y],
		[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3.UP, h.z, h.x, h.y],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var t1: Vector3 = f[1]
		var t2: Vector3 = f[2]
		var fc: Vector3 = n * float(f[3])
		var s1: float = f[4]
		var s2: float = f[5]
		var pts: Array = []
		for sgn in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
			pts.append(center + basis * (fc + t1 * (s1 * sgn[0]) + t2 * (s2 * sgn[1])))
		_bquad(b, key, pts[0], pts[1], pts[2], pts[3], col)

func _add_cyl(b: Dictionary, key: String, center: Vector3, r_top: float, r_bot: float, height: float, col: Color, seg := 12, rot := Vector3.ZERO, caps := true) -> void:
	var basis := Basis.from_euler(rot)
	var top_pts: Array = []
	var bot_pts: Array = []
	for i in seg + 1:
		var a := TAU * float(i) / float(seg)
		var dir := Vector3(cos(a), 0, sin(a))
		top_pts.append(center + basis * (dir * r_top + Vector3(0, height * 0.5, 0)))
		bot_pts.append(center + basis * (dir * r_bot - Vector3(0, height * 0.5, 0)))
	for i in seg:
		_bquad(b, key, bot_pts[i], top_pts[i], top_pts[i + 1], bot_pts[i + 1], col)
	if caps:
		var top_c := center + basis * Vector3(0, height * 0.5, 0)
		var bot_c := center - basis * Vector3(0, height * 0.5, 0)
		for i in seg:
			_btri(b, key, top_c, top_pts[i + 1], top_pts[i], col)
			_btri(b, key, bot_c, bot_pts[i], bot_pts[i + 1], col)

func _add_sphere(b: Dictionary, key: String, center: Vector3, radii: Vector3, col: Color, seg := 8, rings := 5, jitter := 0.0, jrng: RandomNumberGenerator = null, yaw := 0.0) -> void:
	var basis := Basis.from_euler(Vector3(0, yaw, 0))
	var grid: Array = []
	for ri in rings + 1:
		var phi := PI * float(ri) / float(rings)
		var row: Array = []
		for si in seg + 1:
			var theta := TAU * float(si % seg) / float(seg)
			var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
			var jf := 1.0
			if jitter > 0.0 and jrng != null and ri > 0 and ri < rings:
				jf = 1.0 + jrng.randf_range(-jitter, jitter)
			row.append(center + basis * (dir * radii * jf))
		grid.append(row)
	for ri in rings:
		for si in seg:
			var shade := 0.92 + 0.08 * float(ri) / float(maxi(1, rings))
			if ri == 0:
				# Pole haut : un seul triangle, l'autre serait degenere
				# (normale de repli vers le haut, fausse au pole bas).
				_btri(b, key, grid[1][si], grid[0][si], grid[1][si + 1], col * shade)
			elif ri == rings - 1:
				_btri(b, key, grid[rings][si], grid[ri][si], grid[ri][si + 1], col * shade)
			else:
				_bquad(b, key, grid[ri + 1][si], grid[ri][si], grid[ri][si + 1], grid[ri + 1][si + 1], col * shade)

func _add_tube(b: Dictionary, key: String, a: Vector3, bv: Vector3, r1: float, r2: float, col: Color, seg := 7, cap_a := false, cap_b := false) -> void:
	var dir := (bv - a).normalized()
	var side1 := dir.cross(Vector3.UP)
	if side1.length() < 0.1:
		side1 = dir.cross(Vector3.RIGHT)
	side1 = side1.normalized()
	var side2 := dir.cross(side1).normalized()
	var ring_a: Array = []
	var ring_b: Array = []
	for i in seg + 1:
		var t := TAU * float(i % seg) / float(seg)
		var off := side1 * cos(t) + side2 * sin(t)
		ring_a.append(a + off * r1)
		ring_b.append(bv + off * r2)
	for i in seg:
		# Ordre inverse par rapport a l'intuition : _btri calcule la
		# normale par produit vectoriel, cet ordre la met vers
		# l'exterieur du tube (avant : rentrante, eclairage inverse
		# sur troncs, pilotis, mats de drapeau, futs decoratifs).
		_bquad(b, key, ring_a[i], ring_a[i + 1], ring_b[i + 1], ring_b[i], col)
		if cap_a:
			_btri(b, key, a, ring_a[i + 1], ring_a[i], col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, -dir)
		if cap_b:
			_btri(b, key, bv, ring_b[i], ring_b[i + 1], col, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, dir)

func _add_prism(b: Dictionary, key: String, center: Vector3, size: Vector3, col: Color, yaw := 0.0) -> void:
	# Toit a deux pans, faitage le long de x local.
	var basis := Basis.from_euler(Vector3(0, yaw, 0))
	var hx := size.x * 0.5
	var hy := size.y * 0.5
	var hz := size.z * 0.5
	var p := func(v: Vector3) -> Vector3: return center + basis * v
	_bquad(b, key, p.call(Vector3(-hx, -hy, hz)), p.call(Vector3(hx, -hy, hz)), p.call(Vector3(hx, hy, 0)), p.call(Vector3(-hx, hy, 0)), col)
	_bquad(b, key, p.call(Vector3(hx, -hy, -hz)), p.call(Vector3(-hx, -hy, -hz)), p.call(Vector3(-hx, hy, 0)), p.call(Vector3(hx, hy, 0)), col)
	_btri(b, key, p.call(Vector3(hx, -hy, hz)), p.call(Vector3(hx, -hy, -hz)), p.call(Vector3(hx, hy, 0)), col)
	_btri(b, key, p.call(Vector3(-hx, -hy, -hz)), p.call(Vector3(-hx, -hy, hz)), p.call(Vector3(-hx, hy, 0)), col)

func _hash2(a: float, bv: float) -> float:
	var s := sin(a * 127.1 + bv * 311.7) * 43758.5453
	return s - floor(s)

# --- Iles tropicales et fond marin -------------------------------------
# Une seule hauteur analytique fait foi partout : _island_height pour
# une ile, seabed_height pour le fond global, ground_height_world pour
# le monde. Le mesh de terrain, la vegetation, les colliders, le sol du
# joueur, les coffres, les secrets et les cartes lisent ces fonctions,
# jamais une copie. Voir docs/ILES-ET-FOND-MARIN.md.
#
# Generation : bruit fractal multi-octaves (FastNoiseLite FBM) sous un
# masque de chute radial deforme par un bruit de cote basse frequence,
# elongation par archetype, baies creusees en gaussiennes angulaires,
# secteur de falaise a profil raide, secteur de plage a profil doux,
# crete et pics gaussiens, lagon interieur avec passe, tablier
# sous-marin qui descend en pente douce puis rejoint le fond marin
# global. La terre emergee reste dans le cercle gameplay (pos, r) :
# le rayon terrain vaut 0,94 r, la deformation de cote au plus 0,05,
# donc les coques (bloquees a r + 5) ne traversent jamais la plage.
# Les hauts-fonds hors cercle restent sous -1,4 m, quille a -0,5 m.

const SEABED_DEPTH := -13.5
var _seabed_noise: FastNoiseLite
var island_pois: Array = []  # {pos:Vector3 monde, kind, nom, ile:Vector2}

func _make_noise(nseed: int, freq: float, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = nseed
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	n.fractal_lacunarity = 2.0
	n.fractal_gain = 0.5
	return n

# Fond marin global : plaine de sable a dunes douces, jamais plate,
# jamais au-dessus de -11 m hors tablier d'ile.
func seabed_height(p: Vector2) -> float:
	if _seabed_noise == null:
		_seabed_noise = _make_noise(20261219, 0.008, 4)
	var dune := _seabed_noise.get_noise_2d(p.x, p.y)
	var ripple := _seabed_noise.get_noise_2d(p.x * 3.1 + 400.0, p.y * 3.1)
	return SEABED_DEPTH + dune * 1.7 + ripple * 0.45

func _ang_diff(a: float, b: float) -> float:
	return wrapf(a - b, -PI, PI)

func _sector_mask(ang: float, center: float, width: float) -> float:
	var d := _ang_diff(ang, center)
	return exp(-d * d / (2.0 * width * width))

# Archetypes : cretes (mogotes de Cuba), lagon (atoll a passe), baie,
# falaise, caye (long banc de sable type Nassau), crique, jungle,
# rocheuse, fort. La plage d'abordage regarde le centre de la carte,
# la falaise lui tourne le dos : on debarque doux, on explore raide.
func _island_cfg(pos: Vector2, r_game: float, h: float, flat_r: float,
		archetype: String) -> Dictionary:
	var lrng := RandomNumberGenerator.new()
	lrng.seed = 20261217 + int((pos.x + 600.0) * 31.0 + (pos.y + 600.0) * 17.0)
	var r := r_game * 0.94
	var beach_dir := -pos.normalized() if pos.length() > 1.0 else Vector2(1, 0)
	var beach_angle := beach_dir.angle()
	var cfg := {
		"pos": pos, "r": r, "r_game": r_game, "h": h,
		"flat_r": flat_r, "archetype": archetype, "seed": lrng.seed,
		"rot": lrng.randf_range(-0.5, 0.5),
		"elong": Vector2(1.0, 0.88),
		"beach_angle": beach_angle,
		"cliff_angle": beach_angle + PI + lrng.randf_range(-0.5, 0.5),
		"cliff_strength": 0.45,
		"bays": [],
		"lagoon": {},
		"peaks": [],
		"ridge": {},
		"reef": 0.0,
		"profile_scale": 0.60,
		"dry": 0.25,
		"poi_kind": "camp",
		"poi_name": "campement",
		"noise_main": _make_noise(lrng.seed, 1.45 / r, 5),
		"noise_detail": _make_noise(lrng.seed + 101, 2.6 / r, 4),
		"noise_coast": _make_noise(lrng.seed + 202, 0.95 / r, 3),
	}
	match archetype:
		"cretes":
			cfg.elong = Vector2(1.0, 0.80)
			cfg.cliff_strength = 0.75
			cfg.dry = 0.35
			cfg.poi_kind = "vigie"
			cfg.poi_name = "vigie des cretes"
			var ra := beach_angle + PI * 0.5 + lrng.randf_range(-0.3, 0.3)
			var rd := Vector2(cos(ra), sin(ra))
			cfg.ridge = {"a": -rd * r * 0.52, "b": rd * r * 0.52,
				"height": h * 0.34, "width": r * 0.20}
			for i in 3:
				var pa := lrng.randf() * TAU
				cfg.peaks.append([Vector2(cos(pa), sin(pa)) * r * lrng.randf_range(0.1, 0.42),
					r * lrng.randf_range(0.16, 0.24), h * lrng.randf_range(0.22, 0.38)])
			cfg.bays = [[beach_angle + 0.55, 0.42, 0.30],
				[beach_angle - 1.5, 0.34, 0.22]]
		"lagon":
			cfg.profile_scale = 0.52
			cfg.elong = Vector2(1.0, 0.86)
			cfg.cliff_strength = 0.25
			cfg.reef = 1.0
			cfg.dry = 0.15
			cfg.poi_kind = "camp"
			cfg.poi_name = "camp du lagon"
			cfg.lagoon = {"center": beach_dir * r * 0.30,
				"rad": r * 0.42, "depth": -1.15,
				"channel_angle": beach_angle}
			cfg.bays = [[beach_angle, 0.36, 0.34],
				[beach_angle + 2.4, 0.30, 0.18]]
		"baie":
			cfg.cliff_strength = 0.55
			cfg.poi_kind = "ruine"
			cfg.poi_name = "ruine de la baie"
			cfg.bays = [[beach_angle, 0.52, 0.42],
				[beach_angle + 2.8, 0.30, 0.20]]
			cfg.peaks.append([Vector2(cos(beach_angle + 2.2),
				sin(beach_angle + 2.2)) * r * 0.3, r * 0.3, h * 0.3])
		"falaise":
			cfg.elong = Vector2(1.0, 0.84)
			cfg.cliff_strength = 1.0
			cfg.reef = 0.7
			cfg.dry = 0.45
			cfg.poi_kind = "vigie"
			cfg.poi_name = "vigie de la falaise"
			cfg.bays = [[beach_angle, 0.40, 0.32]]
			cfg.peaks.append([-beach_dir * r * 0.28, r * 0.34, h * 0.32])
		"caye":
			cfg.profile_scale = 0.48
			cfg.elong = Vector2(1.0, 0.68)
			cfg.rot = beach_angle + PI * 0.5 + lrng.randf_range(-0.35, 0.35)
			cfg.cliff_strength = 0.0
			cfg.reef = 0.8
			cfg.dry = 0.55
			cfg.poi_kind = "camp"
			cfg.poi_name = "camp de la caye"
			cfg.bays = [[beach_angle + 0.8, 0.36, 0.20]]
		"crique":
			cfg.cliff_strength = 0.6
			cfg.poi_kind = "ruine"
			cfg.poi_name = "ruine de la crique"
			cfg.bays = [[beach_angle, 0.44, 0.36],
				[beach_angle + PI, 0.36, 0.24]]
			cfg.peaks.append([Vector2.ZERO, r * 0.36, h * 0.30])
		"jungle":
			cfg.cliff_strength = 0.4
			cfg.dry = 0.05
			cfg.poi_kind = "ruine"
			cfg.poi_name = "ruine de la jungle"
			cfg.bays = [[beach_angle - 0.4, 0.40, 0.28]]
			for i in 2:
				var pa2 := lrng.randf() * TAU
				cfg.peaks.append([Vector2(cos(pa2), sin(pa2)) * r * 0.3,
					r * 0.32, h * 0.26])
		"rocheuse":
			cfg.elong = Vector2(1.0, 0.82)
			cfg.cliff_strength = 0.85
			cfg.dry = 0.6
			cfg.poi_kind = "vigie"
			cfg.poi_name = "vigie rocheuse"
			cfg.bays = [[beach_angle + 0.3, 0.36, 0.26]]
			cfg.peaks.append([-beach_dir * r * 0.2, r * 0.3, h * 0.4])
		"fort":
			cfg.elong = Vector2(1.0, 0.92)
			cfg.cliff_strength = 0.65
			cfg.dry = 0.3
			cfg.poi_kind = ""
			cfg.poi_name = ""
			cfg.bays = [[beach_angle + 0.9, 0.38, 0.20]]
	# Chemin : de la plage d'abordage au point d'interet, lacets doux.
	# Le masque de chemin aplanit le relief et peint la terre battue.
	var perp := Vector2(-beach_dir.y, beach_dir.x)
	var path_points: Array = []
	var fracs := [1.02, 0.82, 0.62, 0.42, 0.24, 0.10]
	for i in fracs.size():
		var sway := sin(float(i) * 1.35 + float(lrng.seed % 17)) * r * 0.10 \
			* clampf(1.0 - float(fracs[i]), 0.0, 1.0)
		path_points.append(beach_dir * (r * float(fracs[i])) + perp * sway)
	if archetype == "lagon":
		for i in range(1, path_points.size()):
			path_points[i] += perp * r * 0.40
	cfg["path_points"] = path_points
	cfg["path_dir"] = beach_dir
	cfg["path_phase"] = lrng.randf() * TAU
	return cfg

func _path_distance(cfg: Dictionary, p: Vector2) -> float:
	var pts: Array = cfg.path_points
	var best := 1.0e9
	for i in pts.size() - 1:
		var a: Vector2 = pts[i]
		var ab: Vector2 = pts[i + 1] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.01),
			0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best

func _path_mask(cfg: Dictionary, p: Vector2) -> float:
	return 1.0 - smoothstep(1.8, 5.0, _path_distance(cfg, p))

# Hauteur analytique d'une ile, definie partout : terre, plage,
# tablier sous-marin, puis fondu vers le fond marin global. Aucune
# coupe au bord du mesh, le mesh suit cette fonction jusqu'a 2,3 r
# ou elle vaut deja le fond global.
func _island_height(cfg: Dictionary, p: Vector2) -> float:
	var r: float = cfg.r
	var h: float = cfg.h
	var dist := p.length()
	var ang := p.angle() if dist > 0.01 else 0.0
	var q := p.rotated(-float(cfg.rot))
	var elong: Vector2 = cfg.elong
	q = Vector2(q.x / elong.x, q.y / elong.y)
	var de := q.length() / r
	# Cote irreguliere : le masque radial est deforme par un bruit
	# basse frequence, surtout pres du rivage.
	var coast_n: float = (cfg.noise_coast as FastNoiseLite).get_noise_2d(
		p.x, p.y)
	de -= coast_n * 0.05 * smoothstep(0.25, 0.9, de)
	# Tablier irregulier : le bord du haut-fond n'est pas un cercle.
	var shelf_n: float = (cfg.noise_coast as FastNoiseLite) \
		.get_noise_2d(p.x + 300.0, p.y - 300.0)
	de -= shelf_n * 0.11 * smoothstep(1.0, 1.8, de)
	# Baies et criques : la cote rentre dans le secteur vise.
	for bay in cfg.bays:
		de += float(bay[2]) * _sector_mask(ang, float(bay[0]),
			float(bay[1])) * smoothstep(0.30, 0.95, de)
	var beach_mask := _sector_mask(ang, float(cfg.beach_angle), 0.75)
	var cliff_mask := float(cfg.cliff_strength) \
		* _sector_mask(ang, float(cfg.cliff_angle), 0.60)
	# Profil de base : plage douce cote abordage, dôme interieur.
	var s := clampf((1.0 - de) / 0.95, 0.0, 1.0)
	s = pow(s, lerpf(1.0, 1.35, beach_mask))
	var e := h * 0.98 * float(cfg.profile_scale) \
		* pow(smoothstep(0.02, 0.98, s), 1.12)
	var e_smooth := e
	# Falaise : profil raide sur une bande de cote, epaule interieure.
	if cliff_mask > 0.01:
		var sc := clampf((1.0 - de) / 0.40, 0.0, 1.0)
		var e_cliff := h * 0.84 * pow(sc, 0.72)
		var band := smoothstep(0.42, 0.72, de) \
			* (1.0 - smoothstep(1.0, 1.10, de))
		e = lerpf(e, maxf(e, e_cliff), cliff_mask * band)
		e_smooth = e
	# Relief fractal : FBM multi-octaves plus cretes (1 - |bruit|)^3,
	# seulement a l'interieur, jamais sur la plage ni sous l'eau.
	var relief := 1.0 - smoothstep(0.55, 1.0, de)
	if relief > 0.001 and de < 1.05:
		var n: float = (cfg.noise_main as FastNoiseLite).get_noise_2d(
			p.x, p.y)
		var n2: float = (cfg.noise_detail as FastNoiseLite).get_noise_2d(
			p.x, p.y)
		var ridged := pow(clampf(1.0 - absf(n2), 0.0, 1.0), 3.0)
		e += (n * 0.12 * h + ridged * 0.14 * h - 0.045 * h) * relief \
			* (1.0 - cliff_mask * 0.45)
		for peak in cfg.peaks:
			var off: Vector2 = peak[0]
			var prad: float = peak[1]
			e += float(peak[2]) \
				* exp(-p.distance_squared_to(off) / (prad * prad)) * relief
		if not (cfg.ridge as Dictionary).is_empty():
			var ra: Vector2 = cfg.ridge.a
			var rb: Vector2 = cfg.ridge.b
			var ab := rb - ra
			var t := clampf((p - ra).dot(ab) \
				/ maxf(ab.length_squared(), 0.01), 0.0, 1.0)
			var dseg := p.distance_to(ra + ab * t)
			var width: float = cfg.ridge.width
			e += float(cfg.ridge.height) \
				* exp(-dseg * dseg / (width * width)) \
				* sin(PI * clampf(t, 0.02, 0.98)) * relief
	# Chemin : on rabat le relief vers le profil doux, pente lisible.
	# Aplanissement a transition large : pas de talus brutal au
	# bord du chemin, la peinture reste plus etroite que le banc.
	var pm := 1.0 - smoothstep(2.0, 7.5, _path_distance(cfg, p))
	if pm > 0.01 and de < 1.05:
		e = lerpf(e, e_smooth, pm * 0.85)
	# Lagon : cuvette peu profonde, bourrelet de recif, passe ouverte
	# vers la plage d'abordage.
	if not (cfg.lagoon as Dictionary).is_empty():
		var lc: Vector2 = cfg.lagoon.center
		var lrad: float = cfg.lagoon.rad
		var dl := p.distance_to(lc) / lrad
		var n3: float = (cfg.noise_detail as FastNoiseLite).get_noise_2d(
			p.x * 1.7, p.y * 1.7)
		var w := 1.0 - smoothstep(0.55, 1.05, dl)
		e = lerpf(e, float(cfg.lagoon.depth) + n3 * 0.22, w * 0.94)
		var dir_l := (p - lc).angle() if p.distance_to(lc) > 0.01 else 0.0
		var channel := _sector_mask(dir_l,
			float(cfg.lagoon.channel_angle), 0.34)
		var rim := exp(-pow((dl - 1.06) / 0.22, 2.0))
		e += 1.15 * rim * (1.0 - channel * 0.92) \
			* (1.0 - smoothstep(1.0, 1.12, de))
	# Tablier sous-marin : pente douce de plage, puis descente vers
	# le fond. Recif annulaire bas, jamais au-dessus de -1,4 m.
	e -= smoothstep(0.94, 1.65, de) * 3.6 \
		+ smoothstep(1.45, 2.35, de) * 8.0
	if float(cfg.reef) > 0.01:
		var bay_open := 0.0
		for bay in cfg.bays:
			bay_open = maxf(bay_open, _sector_mask(ang, float(bay[0]),
				float(bay[1]) * 0.8))
		e += float(cfg.reef) * 0.55 \
			* exp(-pow((de - 1.32) / 0.11, 2.0)) * (1.0 - bay_open * 0.9)
	# Plateau de fort : plat au centre, raccord doux, hauteur exacte
	# historique h * 0,60 pour ne rien deplacer dans l'enceinte.
	var flat_r: float = cfg.flat_r
	if flat_r > 0.0:
		var w2 := 1.0 - smoothstep(flat_r, flat_r * 1.75, dist)
		e = lerpf(e, h * 0.60, w2)
	# Fondu final vers le fond marin global : le bord du mesh et le
	# sol analytique valent le fond, aucune marche, aucune coupe.
	if de > 1.9:
		var seabed := seabed_height((cfg.pos as Vector2) + p)
		e = lerpf(e, seabed, smoothstep(1.9, 2.3, de))
	return e

func _island_slope(cfg: Dictionary, p: Vector2) -> float:
	var e := 1.6
	var dx := _island_height(cfg, p + Vector2(e, 0)) \
		- _island_height(cfg, p - Vector2(e, 0))
	var dz := _island_height(cfg, p + Vector2(0, e)) \
		- _island_height(cfg, p - Vector2(0, e))
	return Vector2(dx, dz).length() / (2.0 * e)

# Sol du monde entier, source unique : fond marin, tabliers et iles.
# Les surcharges construites (terrasse de fort, quai, rochers) sont
# ajoutees par les appelants qui les connaissent.
func ground_height_world(p: Vector2) -> float:
	var best := seabed_height(p)
	for isl in islands:
		if isl.has("cfg") and p.distance_to(isl.pos) < float(isl.r) * 2.35:
			best = maxf(best, _island_height(isl.cfg, p - isl.pos))
	return best

# Contour de cote reel (hauteur 0) par rayon, pour les cartes et les
# emetteurs de rivage. 40 directions, bissection courte.
func _island_outline(cfg: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 40:
		var a := TAU * float(i) / 40.0
		var dir := Vector2(cos(a), sin(a))
		# Depuis le large vers le centre : le premier croisement est
		# la cote exterieure, meme avec lagon ou baie derriere.
		var found := -1.0
		var t := 1.25
		var prev_y := _island_height(cfg, dir * float(cfg.r) * t)
		var best_t := t
		var best_y := prev_y
		while t > 0.06:
			var nt := t - 0.025
			var ny := _island_height(cfg, dir * float(cfg.r) * nt)
			if prev_y <= 0.0 and ny > 0.0:
				var lo := nt
				var hi := t
				for k in 10:
					var mid := (lo + hi) * 0.5
					if _island_height(cfg,
							dir * float(cfg.r) * mid) > 0.0:
						lo = mid
					else:
						hi = mid
				found = (lo + hi) * 0.5
				break
			t = nt
			prev_y = ny
			if ny > best_y:
				best_y = ny
				best_t = nt
		# Passe de lagon : pas de croisement, on prend le haut-fond
		# le moins profond du rayon pour fermer le polygone de carte.
		if found < 0.0:
			found = best_t
		out.append(dir * float(cfg.r) * found)
	return out

# Biome au point : pilote vegetation et teinte du shader.
# Rend [nom, facteur sec 0..1].
func _island_biome(cfg: Dictionary, p: Vector2, y: float,
		slope: float) -> Array:
	if y < -1.6:
		return ["fond", 0.0]
	if y < 0.15:
		return ["plage", 0.0]
	if slope > 0.85:
		return ["roche", 1.0]
	if y < 0.9:
		return ["plage", 0.2]
	var n: float = (cfg.noise_main as FastNoiseLite).get_noise_2d(
		p.x * 0.7 + 90.0, p.y * 0.7)
	var dry := clampf(float(cfg.dry) + n * 0.35 \
		+ smoothstep(5.0, 11.0, y) * 0.3, 0.0, 1.0)
	if dry > 0.62:
		return ["sec", dry]
	if y < 2.2 and slope < 0.35:
		return ["palmeraie", dry]
	return ["jungle", dry]

func _island_terrain_mesh(cfg: Dictionary) -> ArrayMesh:
	var r: float = cfg.r
	var sectors := 56 if r >= 25.0 else (48 if r >= 18.0 else 40)
	# Anneaux resserres sur la cote et la falaise, larges au large :
	# le tablier descend jusqu'au fond sans bord coupe.
	var ring_t := [0.0, 0.09, 0.18, 0.27, 0.36, 0.45, 0.53, 0.61,
		0.68, 0.74, 0.79, 0.84, 0.88, 0.92, 0.96, 1.0, 1.05, 1.11,
		1.18, 1.27, 1.38, 1.52, 1.70, 1.92, 2.12, 2.30]
	var clear_r: float = cfg.flat_r if float(cfg.flat_r) > 0.0 else r * 0.26
	var grid: Array = []
	for t in ring_t:
		var row: Array = []
		for si in sectors + 1:
			var a := TAU * float(si % sectors) / float(sectors)
			var p := Vector2(cos(a), sin(a)) * (r * float(t))
			var y := _island_height(cfg, p)
			var e := 1.3
			var dhdx := (_island_height(cfg, p + Vector2(e, 0))
				- _island_height(cfg, p - Vector2(e, 0))) / (2.0 * e)
			var dhdz := (_island_height(cfg, p + Vector2(0, e))
				- _island_height(cfg, p - Vector2(0, e))) / (2.0 * e)
			var n := Vector3(-dhdx, 1.0, -dhdz).normalized()
			var slope := Vector2(dhdx, dhdz).length()
			var biome := _island_biome(cfg, p, y, slope)
			# COLOR : r chemin, g clairiere, b variation, a sechresse.
			var col := Color(
				_path_mask(cfg, p),
				1.0 - smoothstep(clear_r * 0.65, clear_r, p.length()),
				_hash2(p.x * 0.35 + float(cfg.seed % 97), p.y * 0.35),
				float(biome[1]))
			row.append([Vector3(p.x, y, p.y), n, col,
				p / r * 0.5 + Vector2(0.5, 0.5)])
		grid.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ri in ring_t.size() - 1:
		for si in sectors:
			var quad := [grid[ri][si], grid[ri][si + 1],
				grid[ri + 1][si + 1], grid[ri + 1][si]]
			for idx in [0, 2, 1, 0, 3, 2]:
				var v: Array = quad[idx]
				st.set_normal(v[1])
				st.set_color(v[2])
				st.set_uv(v[3])
				st.add_vertex(v[0])
	return st.commit()

# Fond marin global : une grille, un MeshInstance, aucun caster.
# Il passe sous les tabliers d'iles, qui le rejoignent en hauteur.
func _build_seabed() -> void:
	var extent := WORLD * 1.08
	var cells := 72
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grid: Array = []
	for iz in cells + 1:
		var row: Array = []
		for ix in cells + 1:
			var p := Vector2(
				-extent + 2.0 * extent * float(ix) / float(cells),
				-extent + 2.0 * extent * float(iz) / float(cells))
			var y := seabed_height(p)
			var e := 6.0
			var dhdx := (seabed_height(p + Vector2(e, 0))
				- seabed_height(p - Vector2(e, 0))) / (2.0 * e)
			var dhdz := (seabed_height(p + Vector2(0, e))
				- seabed_height(p - Vector2(e, 0))) / (2.0 * e)
			row.append([Vector3(p.x, y, p.y),
				Vector3(-dhdx, 1.0, -dhdz).normalized(),
				Color(0.0, 0.0, _hash2(p.x * 0.05, p.y * 0.05), 0.0)])
		grid.append(row)
	for iz in cells:
		for ix in cells:
			var quad := [grid[iz][ix], grid[iz][ix + 1],
				grid[iz + 1][ix + 1], grid[iz + 1][ix]]
			for idx in [0, 2, 1, 0, 3, 2]:
				var v: Array = quad[idx]
				st.set_normal(v[1])
				st.set_color(v[2])
				st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.name = "FondMarin"
	mi.mesh = st.commit()
	mi.material_override = _world_mats()["terrain"]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _palm_into(b: Dictionary, base: Vector3, lrng: RandomNumberGenerator, scale_f := 1.0) -> void:
	# Palmier ameliore, fusionne dans le builder de l'ile : tronc courbe en
	# segments, anneaux, noix de coco, 9 palmes arquees en V avec degrade.
	var lean_a := lrng.randf() * TAU
	var lean := Vector3(cos(lean_a), 0, sin(lean_a)) * lrng.randf_range(0.10, 0.30)
	var height := lrng.randf_range(6.2, 8.6) * scale_f
	var trunk_col := Color(0.42, 0.30, 0.19).lerp(Color(0.55, 0.42, 0.27), lrng.randf())
	var prev := base - Vector3(0, 0.4, 0)
	var top := base
	for i in 4:
		var t := float(i + 1) / 4.0
		top = base + lean * (height * t * t) + Vector3(0, height * t, 0)
		_add_tube(b, "veg", prev, top, lerpf(0.36, 0.20, t - 0.25) * scale_f, lerpf(0.36, 0.20, t) * scale_f, trunk_col * (0.9 + 0.1 * float(i % 2)), 7)
		prev = top
	for i in 3:
		var a := lrng.randf() * TAU
		_add_sphere(b, "veg", top + Vector3(cos(a) * 0.34, -0.30, sin(a) * 0.34) * scale_f, Vector3.ONE * 0.27 * scale_f, Color(0.36, 0.26, 0.14), 7, 5)
	var frond_base := Color(0.07, 0.36, 0.16).lerp(Color(0.12, 0.46, 0.20), lrng.randf())
	var frond_tip := Color(0.28, 0.62, 0.26)
	var fronds := 9
	for fi in fronds:
		var a := TAU * float(fi) / float(fronds) + lrng.randf_range(-0.15, 0.15)
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(dir.z, 0, -dir.x)
		var length := lrng.randf_range(3.6, 4.6) * scale_f
		var lift := lrng.randf_range(0.85, 1.25)
		var prev_rib := top + Vector3(0, 0.12, 0)
		var prev_l := prev_rib
		var prev_r := prev_rib
		for si in 3:
			var t := float(si + 1) / 3.0
			var rib := top + dir * (length * t) + Vector3(0, (sin(t * PI * 0.55) * lift - t * t * 2.0) * scale_f + 0.12, 0)
			var w := (0.62 * pow(sin(PI * clampf(t * 1.12, 0.0, 1.0)), 0.7) + 0.03) * scale_f
			var left := rib - side * w - Vector3(0, 0.24 * w, 0)
			var right := rib + side * w - Vector3(0, 0.24 * w, 0)
			var col := frond_base.lerp(frond_tip, t)
			_bquad(b, "veg", prev_rib, prev_l, left, rib, col)
			_bquad(b, "veg", prev_rib, rib, right, prev_r, col)
			prev_rib = rib
			prev_l = left
			prev_r = right

func _tree_into(b: Dictionary, base: Vector3, lrng: RandomNumberGenerator) -> void:
	var height := lrng.randf_range(4.2, 6.0)
	var top := base + Vector3(lrng.randf_range(-0.5, 0.5), height, lrng.randf_range(-0.5, 0.5))
	_add_tube(b, "veg", base - Vector3(0, 0.3, 0), top, 0.34, 0.18, Color(0.36, 0.25, 0.16), 7)
	var canopy := Color(0.09, 0.40, 0.18).lerp(Color(0.20, 0.52, 0.22), lrng.randf())
	for i in 3:
		var off := Vector3(lrng.randf_range(-1.3, 1.3), lrng.randf_range(0.2, 1.4), lrng.randf_range(-1.3, 1.3))
		var rad := lrng.randf_range(1.7, 2.5)
		_add_sphere(b, "veg", top + off, Vector3(rad, rad * 0.78, rad), canopy * lrng.randf_range(0.85, 1.1), 8, 5, 0.14, lrng)

# Point d'interet : cherche un emplacement plat et sec pres du bout
# du chemin, puis construit la structure fusionnee dans le builder de
# l'ile. Le butin y pose ses coffres (voir butin.gd, spots).
func _island_poi_spot(cfg: Dictionary) -> Vector2:
	var pts: Array = cfg.path_points
	var anchor: Vector2 = pts[pts.size() - 1]
	var best := anchor
	var best_score := -1.0e9
	for ring in 5:
		for i in 16:
			var a := TAU * float(i) / 16.0
			var p := anchor + Vector2(cos(a), sin(a)) * float(ring) * 2.2
			if p.length() > float(cfg.r) * 0.72:
				continue
			var y := _island_height(cfg, p)
			var slope := _island_slope(cfg, p)
			if y < 0.9 or slope > 0.55:
				continue
			var score := y - slope * 5.0 - float(ring) * 0.4
			if score > best_score:
				best_score = score
				best = p
	return best

func _poi_into(b: Dictionary, cfg: Dictionary, p: Vector2,
		lrng: RandomNumberGenerator) -> void:
	var kind := String(cfg.poi_kind)
	if kind == "":
		return
	var y := _island_height(cfg, p)
	var base := Vector3(p.x, y, p.y)
	var yaw := lrng.randf() * TAU
	var wood := Color(0.44, 0.31, 0.19)
	var stone := Color(0.70, 0.66, 0.58)
	match kind:
		"vigie":
			# Plateforme sur pilotis, toit de palmes, echelle lisible.
			for sx in [-1.5, 1.5]:
				for sz in [-1.5, 1.5]:
					_add_tube(b, "veg", base + Vector3(sx, -0.4, sz),
						base + Vector3(sx * 0.82, 4.6, sz * 0.82),
						0.17, 0.14, wood, 6)
			_add_box(b, "veg", base + Vector3(0, 4.75, 0),
				Vector3(4.0, 0.3, 4.0), wood.lightened(0.12),
				Vector3(0, yaw, 0))
			for sx in [-1.8, 1.8]:
				_add_tube(b, "veg", base + Vector3(sx, 4.9, -1.8),
					base + Vector3(sx, 7.0, -1.8), 0.10, 0.09, wood, 5)
				_add_tube(b, "veg", base + Vector3(sx, 4.9, 1.8),
					base + Vector3(sx, 7.0, 1.8), 0.10, 0.09, wood, 5)
			_add_cyl(b, "veg", base + Vector3(0, 7.7, 0), 0.25, 3.1,
				1.7, Color(0.55, 0.48, 0.26), 9)
			for i in 6:
				_add_tube(b, "veg",
					base + Vector3(-0.55, 0.3 + float(i) * 0.75, 1.95),
					base + Vector3(0.55, 0.3 + float(i) * 0.75, 1.95),
					0.06, 0.06, wood, 5)
			_add_cyl(b, "veg", base + Vector3(2.6, 0.55, 1.2), 0.52,
				0.44, 1.1, wood.darkened(0.1), 9)
			_add_box(b, "veg", base + Vector3(-2.7, 0.55, 0.6),
				Vector3.ONE * 1.1, wood.lightened(0.08),
				Vector3(0, yaw, 0))
			colliders.append({"pos": (cfg.pos as Vector2) + p, "r": 2.0,
				"top": y + 4.6, "bottom": y - 0.5, "kind": "vigie"})
		"ruine":
			# Murs de pierre casses, colonnes, linteau tombe.
			var basis := Basis(Vector3.UP, yaw)
			for seg in [[Vector3(-3.2, 0, -2.4), Vector3(3.2, 0, -2.4), 2.6],
					[Vector3(-3.2, 0, -2.4), Vector3(-3.2, 0, 2.2), 1.7],
					[Vector3(3.2, 0, -2.4), Vector3(3.2, 0, 0.8), 3.1]]:
				var a: Vector3 = base + basis * seg[0]
				var c: Vector3 = base + basis * seg[1]
				var hh: float = seg[2]
				var mid := (a + c) * 0.5
				var length := a.distance_to(c)
				_add_box(b, "veg", mid + Vector3(0, hh * 0.5 - 0.2, 0),
					Vector3(length, hh, 0.85), stone,
					Vector3(0, atan2(-(c.z - a.z), c.x - a.x), 0))
				colliders.append({
					"a": (cfg.pos as Vector2) + Vector2(a.x, a.z),
					"b": (cfg.pos as Vector2) + Vector2(c.x, c.z),
					"r": 0.62, "top": y + hh - 0.2, "bottom": y - 0.5,
					"kind": "ruine"})
			for off in [Vector3(-1.6, 0, 1.8), Vector3(1.8, 0, 2.0)]:
				var cp: Vector3 = base + basis * off
				_add_cyl(b, "veg", cp + Vector3(0, 1.5, 0), 0.42, 0.5,
					3.4, stone.lightened(0.08), 9)
				colliders.append({"pos": (cfg.pos as Vector2)
					+ Vector2(cp.x, cp.z), "r": 0.62, "top": y + 3.2,
					"bottom": y - 0.5, "kind": "ruine"})
			_add_box(b, "veg", base + basis * Vector3(0.2, 0.35, 2.6),
				Vector3(3.4, 0.7, 0.9), stone.darkened(0.12),
				Vector3(0.06, yaw + 0.4, 0.1))
		_:
			# Campement : tente, feu de camp, tonneaux, caisse.
			var basis2 := Basis(Vector3.UP, yaw)
			_add_prism(b, "veg", base + Vector3(0, 1.15, 0),
				Vector3(3.6, 2.3, 3.0), Color(0.82, 0.74, 0.58), yaw)
			_add_box(b, "veg", base + basis2 * Vector3(0, 0.8, 1.55),
				Vector3(1.1, 1.6, 0.12), Color(0.16, 0.12, 0.09),
				Vector3(0, yaw, 0))
			var fire: Vector3 = base + basis2 * Vector3(2.9, 0, 1.4)
			for i in 7:
				var a := TAU * float(i) / 7.0
				_add_sphere(b, "veg",
					fire + Vector3(cos(a) * 0.85, 0.18, sin(a) * 0.85),
					Vector3.ONE * 0.34, stone.darkened(0.15), 6, 4,
					0.25, lrng)
			# Feu en couleur vive dans le builder veg : un materiau
			# emissive par camp couterait un MeshInstance par ile.
			_add_sphere(b, "veg", fire + Vector3(0, 0.42, 0),
				Vector3(0.42, 0.55, 0.42), Color(1.0, 0.55, 0.16), 7, 5)
			_add_cyl(b, "veg", base + basis2 * Vector3(-2.8, 0.58, 1.0),
				0.55, 0.46, 1.16, wood.darkened(0.1), 9)
			_add_box(b, "veg", base + basis2 * Vector3(-2.4, 0.63, -1.2),
				Vector3.ONE * 1.26, wood.lightened(0.08),
				Vector3(0, yaw + 0.5, 0))
			colliders.append({"pos": (cfg.pos as Vector2) + p, "r": 2.1,
				"top": y + 2.3, "bottom": y - 0.5, "kind": "camp"})

# Coraux et rochers sous-marins low-poly, fusionnes dans le builder
# de l'ile : branches coniques colorees, eponges, rochers du tablier.
# Aucun collider joueur : on nage au-dessus, le sol analytique suffit.
func _underwater_into(b: Dictionary, cfg: Dictionary,
		lrng: RandomNumberGenerator) -> void:
	var r: float = cfg.r
	var clusters := int(r * 0.85)
	var coral_cols := [Color(0.92, 0.42, 0.36), Color(0.95, 0.62, 0.30),
		Color(0.78, 0.38, 0.62), Color(0.96, 0.78, 0.42),
		Color(0.36, 0.72, 0.62)]
	for i in clusters:
		var a := lrng.randf() * TAU
		var d := r * lrng.randf_range(1.02, 1.55)
		var p := Vector2(cos(a), sin(a)) * d
		var y := _island_height(cfg, p)
		if y < -6.5 or y > -0.7:
			continue
		var base := Vector3(p.x, y - 0.15, p.y)
		var kind := lrng.randi_range(0, 2)
		if kind == 0:
			# Corail branchu : cones inclines depuis une base rocheuse.
			_add_sphere(b, "veg", base + Vector3(0, 0.22, 0),
				Vector3(0.85, 0.5, 0.85),
				Color(0.58, 0.56, 0.50), 6, 4, 0.3, lrng)
			var col: Color = coral_cols[lrng.randi_range(0,
				coral_cols.size() - 1)]
			for k in 5:
				var ba := lrng.randf() * TAU
				var lean := Vector3(cos(ba), 0, sin(ba)) \
					* lrng.randf_range(0.25, 0.7)
				var top := base + lean + Vector3(0,
					lrng.randf_range(0.9, 1.7), 0)
				_add_tube(b, "veg", base + Vector3(0, 0.3, 0), top,
					0.20, 0.07, col, 5, false, true)
		elif kind == 1:
			# Eponge tonneau et algues en lames.
			_add_cyl(b, "veg", base + Vector3(0, 0.55, 0), 0.52, 0.34,
				1.25, coral_cols[lrng.randi_range(0,
					coral_cols.size() - 1)], 8, Vector3.ZERO, false)
			for k in 4:
				var ba2 := lrng.randf() * TAU
				var dir := Vector3(cos(ba2), 0, sin(ba2))
				var side := Vector3(dir.z, 0, -dir.x) * 0.16
				var foot := base + dir * lrng.randf_range(0.5, 1.0)
				var tip := foot + dir * 0.35 + Vector3(0,
					lrng.randf_range(1.1, 1.9), 0)
				_btri(b, "veg", foot - side, foot + side, tip,
					Color(0.14, 0.52, 0.34), Vector2.ZERO, Vector2.ZERO,
					Vector2.ZERO, Vector3.UP)
		else:
			var rad := lrng.randf_range(0.9, 2.0)
			_add_sphere(b, "veg", base + Vector3(0, rad * 0.3, 0),
				Vector3(rad, rad * 0.62, rad * 0.85),
				Color(0.56, 0.58, 0.54).lerp(Color(0.70, 0.68, 0.62),
					lrng.randf()), 6, 4, 0.34, lrng, lrng.randf() * TAU)

func _island_veg(b: Dictionary, cfg: Dictionary, palms: int) -> void:
	var r: float = cfg.r
	var h: float = cfg.h
	var flat_r: float = cfg.flat_r
	var lrng := RandomNumberGenerator.new()
	lrng.seed = int(cfg.seed) + 777
	# Palmiers : palmeraie et plage haute, jamais sur falaise ni chemin.
	var placed_palms: Array = []
	var tries := 0
	while placed_palms.size() < palms and tries < palms * 60:
		tries += 1
		var a := lrng.randf() * TAU
		var d := r * sqrt(lrng.randf()) * 0.90
		var p := Vector2(cos(a), sin(a)) * d
		var y := _island_height(cfg, p)
		var slope := _island_slope(cfg, p)
		if y < 0.42 or y > h * 0.88 or slope > 0.58:
			continue
		if flat_r > 0.0 and p.length() < flat_r + 1.0:
			continue
		if _path_mask(cfg, p) > 0.30:
			continue
		var biome := _island_biome(cfg, p, y, slope)
		if String(biome[0]) == "roche":
			continue
		var too_close := false
		for q in placed_palms:
			if p.distance_to(q) < 4.4:
				too_close = true
				break
		if too_close:
			continue
		placed_palms.append(p)
		colliders.append({"pos": cfg.pos + p, "r": 0.48, "top": y + 7.0,
			"bottom": y - 0.5, "kind": "palmier"})
		_palm_into(b, Vector3(p.x, y - 0.15, p.y), lrng,
			lrng.randf_range(0.85, 1.2))
	# Arbres feuillus de jungle interieure.
	var trees := int(r / 4.2)
	for i in trees:
		var a := lrng.randf() * TAU
		var p := Vector2(cos(a), sin(a)) * r * sqrt(lrng.randf()) * 0.74
		var y := _island_height(cfg, p)
		var slope := _island_slope(cfg, p)
		if y > 1.0 and slope < 0.62 and _path_mask(cfg, p) < 0.28 \
				and (flat_r == 0.0 or p.length() > flat_r + 3.0):
			colliders.append({"pos": cfg.pos + p, "r": 0.52,
				"top": y + 5.0, "bottom": y - 0.5, "kind": "arbre"})
			_tree_into(b, Vector3(p.x, y - 0.1, p.y), lrng)
	# Buissons selon biome : secs et clairs en zone seche, denses et
	# sombres en jungle, absents de la plage et de la roche.
	var bushes := int(r * 1.45)
	for i in bushes:
		var a := lrng.randf() * TAU
		var p := Vector2(cos(a), sin(a)) * r * sqrt(lrng.randf()) * 0.92
		var y := _island_height(cfg, p)
		var slope := _island_slope(cfg, p)
		if y < 0.55 or slope > 0.72 or _path_mask(cfg, p) > 0.38:
			continue
		if flat_r > 0.0 and p.length() < flat_r + 1.5:
			continue
		var biome2 := _island_biome(cfg, p, y, slope)
		var dry := float(biome2[1])
		if String(biome2[0]) == "sec" and lrng.randf() < 0.45:
			continue
		var rad := lrng.randf_range(0.8, 1.7)
		bush_points.append({"pos": cfg.pos + p, "r": rad})
		var col := Color(0.08, 0.38, 0.17).lerp(
			Color(0.42, 0.52, 0.24), dry)
		_add_sphere(b, "veg", Vector3(p.x, y + rad * 0.35, p.y),
			Vector3(rad, rad * 0.62, rad), col, 7, 4, 0.20, lrng,
			lrng.randf() * TAU)
	# Touffes d'herbe, lames plus larges et moins nombreuses que
	# l'ancienne passe : meme lecture, triangles rendus au terrain.
	var tufts := mini(300, int(r * r * 0.42))
	for i in tufts:
		var a := lrng.randf() * TAU
		var p := Vector2(cos(a), sin(a)) * r * sqrt(lrng.randf()) * 0.94
		var y := _island_height(cfg, p)
		if y < 0.45 or _path_mask(cfg, p) > 0.42 \
				or _island_slope(cfg, p) > 0.75:
			continue
		if flat_r > 0.0 and p.length() < flat_r + 0.8:
			continue
		for blade in 3:
			var ba := lrng.randf() * TAU
			var dir := Vector3(cos(ba), 0, sin(ba))
			var side := Vector3(dir.z, 0, -dir.x) * 0.17
			var base := Vector3(p.x, y - 0.05, p.y) + dir * 0.2
			var tip := base + dir * lrng.randf_range(0.3, 0.55) \
				+ Vector3(0, lrng.randf_range(0.9, 1.5), 0)
			var col2 := Color(0.20, 0.52, 0.20).lerp(
				Color(0.58, 0.66, 0.30), lrng.randf())
			_btri(b, "veg", base - side, base + side, tip, col2,
				Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector3.UP)
	# Rochers : rivage, pied de falaise, interieur. Colliders
	# franchissables coherents avec le sommet visuel.
	var rocks := 12 + int(r / 3.0)
	for i in rocks:
		var a := lrng.randf() * TAU
		var shore := i < rocks * 2 / 3
		var d := r * (lrng.randf_range(0.86, 1.08) if shore
			else sqrt(lrng.randf()) * 0.72)
		var p := Vector2(cos(a), sin(a)) * d
		var y := _island_height(cfg, p)
		var rad := lrng.randf_range(1.1, 3.1) if shore \
			else lrng.randf_range(0.9, 2.1)
		var col3 := Color(0.54, 0.52, 0.47).lerp(
			Color(0.72, 0.69, 0.62), lrng.randf())
		colliders.append({"pos": cfg.pos + p, "r": rad * 0.82,
			"top": y + rad * 1.05, "bottom": y - rad * 0.65, "base": y,
			"climb": true, "kind": "rocher"})
		_add_sphere(b, "veg", Vector3(p.x, y + rad * 0.25, p.y),
			Vector3(rad, rad * lrng.randf_range(0.55, 0.9),
				rad * lrng.randf_range(0.7, 1.1)),
			col3, 7, 5, 0.34, lrng, lrng.randf() * TAU)
	_underwater_into(b, cfg, lrng)
	# Point d'interet au bout du chemin, hors forts.
	if String(cfg.poi_kind) != "":
		var poi_p := _island_poi_spot(cfg)
		cfg["poi_local"] = poi_p
		_poi_into(b, cfg, poi_p, lrng)
		island_pois.append({
			"pos": Vector3(cfg.pos.x + poi_p.x,
				_island_height(cfg, poi_p), cfg.pos.y + poi_p.y),
			"kind": String(cfg.poi_kind),
			"nom": String(cfg.poi_name), "ile": cfg.pos})

func _island(pos: Vector2, r: float, h: float, palms: int,
		flat_r := 0.0, archetype := "jungle") -> Dictionary:
	var cfg := _island_cfg(pos, r, h, flat_r, archetype)
	var outline := _island_outline(cfg)
	cfg["outline"] = outline
	var shore_r := 0.0
	for pt in outline:
		shore_r = maxf(shore_r, pt.length())
	cfg["shore_r"] = shore_r
	islands.append({"pos": pos, "r": r, "h": h, "cfg": cfg,
		"archetype": archetype, "outline": outline})
	var root := Node3D.new()
	root.name = "Ile_%d_%d" % [int(pos.x), int(pos.y)]
	root.position = Vector3(pos.x, 0, pos.y)
	add_child(root)
	var terrain := MeshInstance3D.new()
	terrain.mesh = _island_terrain_mesh(cfg)
	terrain.material_override = _world_mats()["terrain"]
	root.add_child(terrain)
	var b := _bld_new()
	_island_veg(b, cfg, palms)
	_bld_finish(b, root, _world_mats())
	for child in root.get_children():
		if child is MeshInstance3D and child != terrain:
			detail_meshes.append(child)
	return cfg

func _build_islands() -> void:
	_build_seabed()
	_island(Vector2(0, -95), 34, 13, 17, 0.0, "cretes")
	_island(Vector2(0, 105), 28, 10, 14, 0.0, "lagon")
	_island(Vector2(-85, 85), 22, 8, 11, 0.0, "baie")
	_island(Vector2(90, -80), 24, 9, 12, 0.0, "falaise")
	_island(Vector2(-95, -80), 18, 7, 9, 0.0, "caye")
	_island(Vector2(95, 85), 18, 7, 9, 0.0, "caye")
	_island(Vector2(0, 0), 15, 6, 7, 0.0, "crique")
	_island(Vector2(-150, 120), 20, 8, 10, 0.0, "jungle")
	_island(Vector2(150, -125), 20, 8, 10, 0.0, "rocheuse")


# --- Forts de base ---

func _add_barrel(b: Dictionary, pos: Vector3, s := 1.0) -> void:
	_add_cyl(b, "wood", pos + Vector3(0, 0.30 * s, 0), 0.60 * s, 0.47 * s, 0.60 * s, Color.WHITE, 10)
	_add_cyl(b, "wood", pos + Vector3(0, 0.90 * s, 0), 0.47 * s, 0.60 * s, 0.60 * s, Color.WHITE, 10)
	for fy in [0.22, 0.98]:
		_add_cyl(b, "dark", pos + Vector3(0, fy * s, 0), 0.56 * s, 0.56 * s, 0.10 * s, Color.WHITE, 10, Vector3.ZERO, false)

func _add_crate(b: Dictionary, pos: Vector3, s := 1.0, yaw := 0.0) -> void:
	_add_box(b, "wood", pos + Vector3(0, 0.55 * s, 0), Vector3.ONE * 1.1 * s, Color.WHITE, Vector3(0, yaw, 0))

func _add_cannon(b: Dictionary, pos: Vector3, dir: Vector3) -> void:
	var d := dir.normalized()
	var yaw := atan2(-d.z, d.x)
	_add_box(b, "wood", pos + Vector3(0, 0.45, 0), Vector3(2.0, 0.55, 1.1), Color.WHITE, Vector3(0, yaw, 0))
	var side := Vector3(d.z, 0, -d.x)
	for sgn in [-1.0, 1.0]:
		var wheel_c: Vector3 = pos + side * (0.62 * sgn) + Vector3(0, 0.42, 0)
		_add_tube(b, "dark", wheel_c - side * 0.09, wheel_c + side * 0.09, 0.42, 0.42, Color.WHITE, 10, true, true)
	# Culasse fermee, bouche ouverte (ame visible de face).
	_add_tube(b, "dark", pos + Vector3(0, 0.85, 0) - d * 0.9, pos + Vector3(0, 1.12, 0) + d * 2.0, 0.30, 0.19, Color.WHITE, 10, true, false)
	_add_tube(b, "dark", pos + Vector3(0, 1.10, 0) + d * 1.85, pos + Vector3(0, 1.14, 0) + d * 2.15, 0.26, 0.26, Color.WHITE, 10)

func _add_lantern_post(b: Dictionary, pos: Vector3, height := 3.4) -> void:
	_add_tube(b, "wood", pos, pos + Vector3(0, height, 0), 0.11, 0.09, Color.WHITE, 7)
	_add_sphere(b, "emissive", pos + Vector3(0, height + 0.32, 0), Vector3.ONE * 0.34, Color.WHITE, 9, 6)
	_add_cyl(b, "dark", pos + Vector3(0, height + 0.78, 0), 0.06, 0.52, 0.45, Color.WHITE, 9)

func _add_wall(b: Dictionary, from: Vector3, to: Vector3, base_y: float, height: float, thickness := 1.15) -> void:
	var mid := (from + to) * 0.5
	var dir := (to - from)
	var length := dir.length()
	dir = dir / length
	var yaw := atan2(-dir.z, dir.x)
	_add_box(b, "stone", Vector3(mid.x, base_y + height * 0.5, mid.z), Vector3(length, height, thickness), Color.WHITE, Vector3(0, yaw, 0))
	# Chemin de ronde et creneaux.
	_add_box(b, "stone", Vector3(mid.x, base_y + height + 0.14, mid.z), Vector3(length, 0.28, thickness + 0.55), Color(1.06, 1.04, 1.0), Vector3(0, yaw, 0))
	var steps := int(length / 2.3)
	for i in steps + 1:
		var t := (float(i) + 0.5) / float(steps + 1)
		var p := from.lerp(to, t)
		_add_box(b, "stone", Vector3(p.x, base_y + height + 0.72, p.z), Vector3(1.15, 0.9, thickness + 0.3), Color(1.1, 1.07, 1.02), Vector3(0, yaw, 0))

func _add_tower(b: Dictionary, pos: Vector3, base_y: float, radius: float, height: float, roof_key: String) -> float:
	_add_cyl(b, "stone", Vector3(pos.x, base_y + height * 0.5, pos.z), radius * 0.92, radius * 1.08, height, Color.WHITE, 14)
	_add_cyl(b, "stone", Vector3(pos.x, base_y + height + 0.3, pos.z), radius * 1.18, radius * 1.18, 0.6, Color(1.06, 1.04, 1.0), 14)
	var roof_y := base_y + height + 0.6
	if roof_key != "":
		_add_cyl(b, roof_key, Vector3(pos.x, roof_y + 1.5, pos.z), 0.16, radius * 1.34, 3.0, Color.WHITE, 14)
		_add_sphere(b, "gold", Vector3(pos.x, roof_y + 3.25, pos.z), Vector3.ONE * 0.30, Color.WHITE, 8, 6)
		return roof_y + 3.0
	# Toit plat crenele.
	for i in 10:
		var a := TAU * float(i) / 10.0
		var p := pos + Vector3(cos(a) * radius * 1.02, 0, sin(a) * radius * 1.02)
		# Grand axe tangentiel, epaisseur radiale (avant : merlons
		# en rayons, grand axe radial, comme des dents de roue).
		_add_box(b, "stone", Vector3(p.x, roof_y + 0.45, p.z), Vector3(1.05, 0.9, 0.5), Color(1.1, 1.07, 1.02), Vector3(0, PI * 0.5 - a, 0))
	return roof_y

func _add_building(b: Dictionary, center: Vector3, size: Vector3, yaw: float, wall_key: String) -> void:
	_add_box(b, wall_key, center + Vector3(0, size.y * 0.5, 0), size, Color.WHITE, Vector3(0, yaw, 0))
	_add_prism(b, "team_dark", center + Vector3(0, size.y + size.z * 0.30, 0), Vector3(size.x + 0.9, size.z * 0.62, size.z + 0.9), Color.WHITE, yaw)
	var basis := Basis.from_euler(Vector3(0, yaw, 0))
	var door_p := center + basis * Vector3(0, 1.05, size.z * 0.5 + 0.06)
	_add_box(b, "dark", door_p, Vector3(1.05, 2.1, 0.14), Color.WHITE, Vector3(0, yaw, 0))
	for fx in [-0.32, 0.32]:
		var win_p := center + basis * Vector3(size.x * fx, size.y * 0.62, size.z * 0.5 + 0.06)
		_add_box(b, "emissive", win_p, Vector3(0.85, 0.95, 0.14), Color.WHITE, Vector3(0, yaw, 0))

func _add_pennants(b: Dictionary, a: Vector3, bv: Vector3, team: int) -> void:
	var prev := a
	var cols := [TEAM_COLORS[team], Color(0.95, 0.92, 0.85), Color(0.90, 0.68, 0.25)]
	for i in 9:
		var t := float(i + 1) / 9.0
		var p := a.lerp(bv, t) - Vector3(0, sin(t * PI) * 1.5, 0)
		_add_tube(b, "dark", prev, p, 0.035, 0.035, Color.WHITE, 5)
		if i < 8:
			var mid := prev.lerp(p, 0.5)
			var dir := (p - prev).normalized()
			_btri(b, "veg", mid - dir * 0.42, mid + dir * 0.42, mid + Vector3(0, -1.05, 0), cols[i % 3])
		prev = p

func _build_bases() -> void:
	for team in 2:
		var bp: Vector2 = bases[team]
		var cfg := _island(bp, 30, 9, 12, 13.0, "fort")
		var g := _island_height(cfg, Vector2.ZERO)
		var root := Node3D.new()
		root.name = "Fort_%d" % team
		root.position = Vector3(bp.x, 0, bp.y)
		add_child(root)
		var mats := _team_mats(team)
		var b := _bld_new()
		# u : axe vers le centre de la carte, v : axe lateral.
		var dir_c := 1.0 if team == 0 else -1.0
		var P := func(u: float, v: float, y: float) -> Vector3: return Vector3(dir_c * u, y, v)
		# Terrasse de pierre du plateau.
		_add_cyl(b, "stone", Vector3(0, g - 1.1, 0), 12.4, 14.0, 2.6, Color.WHITE, 20)
		_add_cyl(b, "stone", Vector3(0, g + 0.22, 0), 11.9, 11.9, 0.24, Color(1.08, 1.05, 1.0), 20)
		# Enceinte : murs creneles, porte decalee cote centre.
		var wy := g + 0.3
		_add_wall(b, P.call(-10.5, -9.5, 0), P.call(10.5, -9.5, 0), wy, 4.2)
		_add_wall(b, P.call(-10.5, 9.5, 0), P.call(10.5, 9.5, 0), wy, 4.2)
		_add_wall(b, P.call(-10.5, -9.5, 0), P.call(-10.5, 9.5, 0), wy, 4.2)
		_add_wall(b, P.call(10.5, -9.5, 0), P.call(10.5, -8.0, 0), wy, 4.2)
		_add_wall(b, P.call(10.5, -3.0, 0), P.call(10.5, 9.5, 0), wy, 4.2)
		# Linteau et tours de porte. Ouverture 5 m, tours decalees :
		# le couloir libre joueur fait plus de 1,1 m (voir smoke dedie).
		_add_box(b, "stone", P.call(10.5, -5.5, wy + 4.35), Vector3(1.5, 1.7, 6.8), Color.WHITE)
		_add_box(b, "team", P.call(10.5, -5.5, wy + 5.45), Vector3(1.7, 0.55, 7.2), Color.WHITE)
		_add_tower(b, P.call(10.5, -8.6, 0), wy, 1.9, 6.4, "team_dark")
		_add_tower(b, P.call(10.5, -2.4, 0), wy, 1.9, 6.4, "team_dark")
		# Tours d'angle a toit conique aux couleurs.
		var corner_tops: Array = []
		for cu in [-10.5, 10.5]:
			for cv in [-9.5, 9.5]:
				var top_y := _add_tower(b, P.call(cu, cv, 0), wy, 2.7, 7.6, "team")
				corner_tops.append(P.call(cu, cv, top_y - 1.2))
				_add_box(b, "emissive", P.call(cu + (2.45 if cu > 0 else -2.45), cv, wy + 5.6), Vector3(0.16, 1.0, 0.8), Color.WHITE)
		# Donjon : tour crenelee sans toit, fenetres eclairees, canons.
		var keep: Vector3 = P.call(-6.0, -4.2, 0)
		var keep_top := _add_tower(b, keep, wy, 4.7, 11.0, "")
		for i in 6:
			var a := TAU * float(i) / 6.0 + 0.35
			var wp: Vector3 = keep + Vector3(cos(a) * 4.55, wy + 8.2, sin(a) * 4.55)
			_add_box(b, "emissive", wp, Vector3(0.85, 1.25, 0.16), Color.WHITE, Vector3(0, PI * 0.5 - a, 0))
		_add_box(b, "dark", keep + Vector3(dir_c * 4.55, wy + 1.35, 0), Vector3(0.18, 2.7, 1.4), Color.WHITE)
		_add_cannon(b, keep + Vector3(dir_c * 2.6, keep_top + 0.65, -1.8), Vector3(dir_c, 0, -0.25))
		_add_cannon(b, keep + Vector3(dir_c * 2.6, keep_top + 0.65, 1.8), Vector3(dir_c, 0, 0.25))
		_add_lantern_post(b, keep + Vector3(0, keep_top + 0.65, 0), 2.6)
		# Batiments annexes.
		_add_building(b, P.call(3.5, -6.2, wy), Vector3(7.2, 3.3, 4.6), 0.0, "white")
		# Cote nord (v positif) : demi-tour pour que porte et
		# fenetres regardent la cour, pas le mur d'enceinte.
		# Empreinte et collisions inchangees (boite symetrique).
		_add_building(b, P.call(4.2, 6.0, wy), Vector3(6.0, 3.0, 4.4), PI, "wood")
		_add_building(b, P.call(-2.2, 7.0, wy), Vector3(4.6, 2.8, 3.8), PI + 0.35 * dir_c, "white")
		_add_building(b, P.call(-8.6, 5.6, wy), Vector3(4.0, 2.6, 3.4), PI - 0.3 * dir_c, "wood")
		# Canons de defense sur le mur cote centre.
		_add_cannon(b, P.call(10.5, 2.0, wy + 4.55), Vector3(dir_c, 0, 0.15))
		_add_cannon(b, P.call(10.5, 7.0, wy + 4.55), Vector3(dir_c, 0, -0.15))
		# Tonneaux, caisses, boulets.
		for cfgp in [[7.6, 3.4], [8.5, 4.4], [7.8, 5.2], [1.2, -3.2], [-3.4, -8.0], [8.8, -0.6]]:
			_add_barrel(b, P.call(cfgp[0], cfgp[1], wy + 0.3), 1.05)
		for cfgp in [[6.4, 4.2, 0.4], [6.5, 5.6, -0.2], [0.2, 3.4, 0.7], [-4.6, 2.8, 0.1]]:
			_add_crate(b, P.call(cfgp[0], cfgp[1], wy + 0.3), 1.15, cfgp[2])
		_add_crate(b, P.call(6.45, 4.9, wy + 1.55), 1.0, 0.25)
		for i in 4:
			_add_sphere(b, "dark", P.call(9.2, 0.6 + float(i) * 0.62, wy + 0.72), Vector3.ONE * 0.34, Color.WHITE, 8, 6)
		# Fanions entre tours et donjon.
		_add_pennants(b, corner_tops[1], keep + Vector3(0, keep_top + 1.6, 0), team)
		_add_pennants(b, corner_tops[3], keep + Vector3(0, keep_top + 1.6, 0), team)
		# Mat du drapeau capturable : position historique (base + 10 en x),
		# drapeau agrandi, tres visible de loin.
		_add_cyl(b, "stone", Vector3(dir_c * 10, g + 0.9, 0), 1.7, 2.1, 1.8, Color.WHITE, 12)
		_add_tube(b, "wood", Vector3(dir_c * 10, g + 1.2, 0), Vector3(dir_c * 10, 21.5, 0), 0.20, 0.13, Color.WHITE, 8)
		_add_sphere(b, "gold", Vector3(dir_c * 10, 21.85, 0), Vector3.ONE * 0.38, Color.WHITE, 9, 6)
		_add_lantern_post(b, Vector3(dir_c * 10, g + 0.3, 2.6), 3.0)
		_add_lantern_post(b, Vector3(dir_c * 10, g + 0.3, -2.6), 3.0)
		# Phare repere de navigation, sur la pointe cote centre.
		var lh: Vector3 = P.call(19.0, -14.0, 0)
		var lh_ground := _island_height(cfg, Vector2(lh.x, lh.z))
		_add_cyl(b, "stone", Vector3(lh.x, lh_ground - 0.6, lh.z), 3.1, 3.9, 2.6, Color.WHITE, 14)
		var lh_base := maxf(lh_ground + 0.6, 1.2)
		for i in 4:
			var key := "white" if i % 2 == 0 else "team"
			var seg_y := lh_base + float(i) * 3.1
			_add_cyl(b, key, Vector3(lh.x, seg_y + 1.55, lh.z), lerpf(1.95, 1.45, float(i + 1) / 4.0), lerpf(1.95, 1.45, float(i) / 4.0), 3.1, Color.WHITE, 14)
		var lh_top := lh_base + 12.4
		_add_cyl(b, "dark", Vector3(lh.x, lh_top + 0.25, lh.z), 2.15, 2.15, 0.5, Color.WHITE, 14)
		_add_sphere(b, "emissive", Vector3(lh.x, lh_top + 1.55, lh.z), Vector3.ONE * 1.05, Color.WHITE, 12, 8)
		_add_cyl(b, "team_dark", Vector3(lh.x, lh_top + 3.1, lh.z), 0.14, 1.95, 1.9, Color.WHITE, 14)
		var lamp := OmniLight3D.new()
		lamp.position = Vector3(lh.x, lh_top + 1.55, lh.z)
		lamp.light_color = Color(1.0, 0.72, 0.38)
		lamp.light_energy = 1.35
		lamp.omni_range = 78.0
		lamp.shadow_enabled = false
		dusk_lamps.append(lamp)
		root.add_child(lamp)
		# Quai en bois sur pilotis vers le centre, decale en v = 15 pour
		# laisser libre le couloir de spawn (v = 0).
		var deck_y := 1.75
		var u := 15.0
		while u < 44.0:
			# Planche transversale : taille et lacet inverses pour
			# que le grain (axe u des UV) suive le grand axe en z.
			_add_box(b, "wood", P.call(u, 15.0, deck_y), Vector3(5.2, 0.34, 1.75), Color.WHITE, Vector3(0, PI * 0.5, 0))
			u += 1.92
		_add_box(b, "wood", P.call(29.5, 12.7, deck_y - 0.42), Vector3(30.0, 0.5, 0.45), Color.WHITE)
		_add_box(b, "wood", P.call(29.5, 17.3, deck_y - 0.42), Vector3(30.0, 0.5, 0.45), Color.WHITE)
		u = 16.0
		while u <= 44.0:
			for v in [12.9, 17.1]:
				_add_tube(b, "wood", P.call(u, v, -2.2), P.call(u, v, deck_y), 0.30, 0.30, Color.WHITE, 8)
			_add_tube(b, "wood", P.call(u, 12.9, -0.6), P.call(u + 3.0, 12.9, deck_y - 0.3), 0.14, 0.14, Color.WHITE, 6)
			_add_tube(b, "wood", P.call(u, 17.1, -0.6), P.call(u + 3.0, 17.1, deck_y - 0.3), 0.14, 0.14, Color.WHITE, 6)
			u += 6.0
		# Plateforme de bout de quai, cargaison et lanternes.
		_add_box(b, "wood", P.call(41.5, 15.0, deck_y + 0.05), Vector3(7.5, 0.4, 7.6), Color.WHITE)
		_add_barrel(b, P.call(39.6, 12.6, deck_y + 0.25), 1.1)
		_add_barrel(b, P.call(40.7, 12.4, deck_y + 0.25), 1.1)
		_add_crate(b, P.call(42.8, 17.4, deck_y + 0.25), 1.3, 0.3)
		_add_crate(b, P.call(41.4, 17.8, deck_y + 0.25), 1.1, -0.15)
		_add_lantern_post(b, P.call(44.6, 12.2, deck_y + 0.25), 3.6)
		_add_lantern_post(b, P.call(44.6, 17.8, deck_y + 0.25), 3.6)
		_add_lantern_post(b, P.call(17.0, 17.2, deck_y + 0.2), 3.2)
		# Collisions du fort : tops reels par ouvrage, pas de bouclier
		# invisible au-dessus des toits. [u, v, r, top relatif a wy]
		for cc in [[10.5, -8.6, 2.1, 10.0], [10.5, -2.4, 2.1, 10.0],
				[-10.5, -9.5, 2.9, 11.2], [-10.5, 9.5, 2.9, 11.2],
				[10.5, -9.5, 2.9, 11.2], [10.5, 9.5, 2.9, 11.2],
				[-6.0, -4.2, 5.0, 11.6]]:
			var lp: Vector3 = P.call(cc[0], cc[1], 0)
			colliders.append({"pos": bp + Vector2(lp.x, lp.z),
				"r": float(cc[2]), "top": wy + float(cc[3]),
				"bottom": wy - 1.0, "kind": "fort"})
		var lh_lp: Vector3 = P.call(19.0, -14.0, 0)
		colliders.append({"pos": bp + Vector2(lh_lp.x, lh_lp.z), "r": 2.4,
			"top": lh_top + 3.0, "bottom": lh_ground - 1.0, "kind": "phare"})
		# Batiments : segment le long du grand axe, rayon = demi-largeur.
		for bd in [[3.5, -6.2, 7.2, 4.6, 0.0], [4.2, 6.0, 6.0, 4.4, 0.0],
				[-2.2, 7.0, 4.6, 3.8, 0.35], [-8.6, 5.6, 4.0, 3.4, -0.3]]:
			var half_len := maxf((float(bd[2]) - float(bd[3])) * 0.5, 0.0)
			var axis := Vector2(cos(float(bd[4])), -sin(float(bd[4]))) * half_len
			var c_local: Vector3 = P.call(bd[0], bd[1], 0)
			var center2 := bp + Vector2(c_local.x, c_local.z)
			axis.x *= dir_c
			colliders.append({"a": center2 - axis, "b": center2 + axis,
				"r": float(bd[3]) * 0.5, "top": wy + 5.6,
				"bottom": wy - 1.0, "kind": "batiment"})
		# Socle du mat du drapeau : solide, prise a 4,2 m toujours libre.
		colliders.append({"pos": bp + Vector2(10, 0), "r": 1.9,
			"top": g + 1.8, "bottom": g - 0.5, "kind": "mat"})
		for cc2 in [[10.0, 0.0, 1.85], [7.6, 3.4, 0.75], [8.5, 4.4, 0.75],
				[7.8, 5.2, 0.75], [1.2, -3.2, 0.75], [-3.4, -8.0, 0.75],
				[8.8, -0.6, 0.75], [6.4, 4.2, 0.85], [0.2, 3.4, 0.85],
				[-4.6, 2.8, 0.85]]:
			var lp2: Vector3 = P.call(cc2[0], cc2[1], 0)
			colliders.append({"pos": bp + Vector2(lp2.x, lp2.z),
				"r": float(cc2[2]), "top": wy + 2.2, "kind": "fort"})
		for seg in [[-10.5, -9.5, 10.5, -9.5], [-10.5, 9.5, 10.5, 9.5],
				[-10.5, -9.5, -10.5, 9.5], [10.5, -9.5, 10.5, -8.0],
				[10.5, -3.0, 10.5, 9.5]]:
			var pa: Vector3 = P.call(seg[0], seg[1], 0)
			var pb: Vector3 = P.call(seg[2], seg[3], 0)
			colliders.append({"a": bp + Vector2(pa.x, pa.z),
				"b": bp + Vector2(pb.x, pb.z), "r": 0.85,
				"top": wy + 4.2, "bottom": wy - 1.0, "kind": "mur"})
		# Quai : obstacle coques seulement, le joueur marche dessus.
		var dock_a: Vector3 = P.call(14.0, 15.0, 0)
		var dock_b: Vector3 = P.call(45.0, 15.0, 0)
		ship_obstacles.append({"a": bp + Vector2(dock_a.x, dock_a.z),
			"b": bp + Vector2(dock_b.x, dock_b.z), "r": 2.8})
		_bld_finish(b, root, mats)
		# Drapeau capturable agrandi et bannieres sur les tours cote centre.
		var flag := _make_flag(TEAM_COLORS[team], 7.2)
		flag.position = Vector3(bp.x + dir_c * 10.0, 16.2, bp.y)
		add_child(flag)
		flag_nodes.append(flag)
		for cv in [-9.5, 9.5]:
			var banner := _make_flag(TEAM_COLORS[team], 3.6)
			banner.position = Vector3(dir_c * 10.5, wy + 10.6, cv)
			root.add_child(banner)

# --- Reperes de navigation entre les bases ---

func _build_navigation() -> void:
	var root := Node3D.new()
	root.name = "Navigation"
	add_child(root)
	var b := _bld_new()
	var lrng := RandomNumberGenerator.new()
	lrng.seed = 424242
	# Bouees de chenal : vertes au sud, rouges au nord, pointe emissive.
	var buoy_green := Color(0.10, 0.62, 0.30)
	var buoy_red := Color(0.82, 0.20, 0.14)
	for i in 5:
		var x := -135.0 + float(i) * 60.0
		for cfgp in [[x, 34.0, buoy_green], [x + 30.0, -34.0, buoy_red]]:
			var p := Vector3(cfgp[0], 0, cfgp[1])
			var col: Color = cfgp[2]
			_add_cyl(b, "veg", p + Vector3(0, 0.35, 0), 0.85, 1.25, 1.5, col, 10)
			_add_cyl(b, "veg", p + Vector3(0, 1.55, 0), 0.34, 0.82, 1.1, col.lightened(0.15), 10)
			_add_tube(b, "veg", p + Vector3(0, 2.1, 0), p + Vector3(0, 3.9, 0), 0.09, 0.09, Color(0.25, 0.20, 0.15), 6)
			_add_sphere(b, "emissive", p + Vector3(0, 4.25, 0), Vector3.ONE * 0.36, Color.WHITE, 9, 6)
			# Disque d'ecume plein vu du dessus, pas un anneau ouvert.
			_add_cyl(b, "foam", p + Vector3(0, 0.10, 0), 2.3, 2.3, 0.10, Color.WHITE, 18)
			ship_obstacles.append({"a": Vector2(p.x, p.z),
				"b": Vector2(p.x, p.z), "r": 1.4})
	# Rochers marquants : obstacles circulaires ajoutes a la collision.
	for cfgp in [[-48.0, 58.0], [56.0, 48.0], [-58.0, -48.0], [62.0, -22.0]]:
		var p := Vector2(cfgp[0], cfgp[1])
		islands.append({"pos": p, "r": 6.5})
		for i in 4:
			var off := Vector3(lrng.randf_range(-3.4, 3.4), 0, lrng.randf_range(-3.4, 3.4))
			var rad := lrng.randf_range(2.2, 4.2)
			var col := Color(0.42, 0.41, 0.39).lerp(Color(0.58, 0.55, 0.50), lrng.randf())
			colliders.append({"pos": p + Vector2(off.x, off.z), "r": rad * 0.85, "top": rad * 1.6, "bottom": -rad * 0.7, "base": 0.0, "climb": true, "kind": "rocher marin"})
			_add_sphere(b, "veg", Vector3(p.x, 0, p.y) + off + Vector3(0, rad * 0.55, 0), Vector3(rad, rad * lrng.randf_range(0.9, 1.5), rad * 0.85), col, 7, 5, 0.36, lrng, lrng.randf() * TAU)
	# Arche rocheuse au nord de l'ile centrale : on peut passer dessous.
	var arch_z := -40.0
	for sx in [-10.0, 10.0]:
		islands.append({"pos": Vector2(sx, arch_z), "r": 5.0})
		for i in 4:
			var rad := lerpf(4.6, 3.0, float(i) / 3.0)
			var col := Color(0.44, 0.42, 0.40).lerp(Color(0.60, 0.56, 0.50), lrng.randf())
			_add_sphere(b, "veg", Vector3(sx + lrng.randf_range(-0.7, 0.7), 1.2 + float(i) * 3.4, arch_z + lrng.randf_range(-0.7, 0.7)), Vector3(rad, rad * 0.92, rad * 0.9), col, 7, 5, 0.34, lrng, lrng.randf() * TAU)
	for i in 5:
		var t := float(i) / 4.0
		var x := lerpf(-10.0, 10.0, t)
		var y := 13.6 + sin(t * PI) * 2.6
		var col := Color(0.46, 0.44, 0.42).lerp(Color(0.62, 0.58, 0.52), lrng.randf())
		_add_sphere(b, "veg", Vector3(x, y, arch_z), Vector3(4.4, 2.7, 3.6), col, 7, 5, 0.30, lrng, lrng.randf() * TAU)
	# Touffes sur l'arche.
	for i in 7:
		var x := lrng.randf_range(-9.0, 9.0)
		var y := 15.6 + sin((x + 10.0) / 20.0 * PI) * 2.4
		_add_sphere(b, "veg", Vector3(x, y, arch_z + lrng.randf_range(-1.6, 1.6)), Vector3(1.25, 0.8, 1.25), Color(0.16, 0.48, 0.22), 7, 4, 0.2, lrng)
	_bld_finish(b, root, _world_mats())

func _count_mesh_instances(node: Node) -> int:
	var total := 1 if node is MeshInstance3D else 0
	for child in node.get_children():
		total += _count_mesh_instances(child)
	return total

func _report_mesh_counts() -> void:
	var per_island: Array = []
	var per_fort: Array = []
	for child in get_children():
		if child.name.begins_with("Ile_"):
			per_island.append(_count_mesh_instances(child))
		elif child.name.begins_with("Fort_"):
			per_fort.append(_count_mesh_instances(child))
	var ship_count := 0
	if ships.size() > 0:
		ship_count = _count_mesh_instances(ships[0].node)
	print("[pirates] MeshInstance total=%d iles=%s forts=%s navire=%d" % [
		_count_mesh_instances(self), str(per_island), str(per_fort), ship_count])

# --- Passe performance 2026-12-19, mesures dans docs/PERFORMANCE.md ---
# Deux postes trouves par perf_report sur le main commite : les
# echelles de navire en 44 petites pieces par navire (264
# MeshInstance, cylindres aux 64 segments par defaut de Godot), et
# les items de viewmodel aux memes segments par defaut (110 102
# triangles pour 72 pieces, presque toutes invisibles). La passe
# ci-dessous tourne apres fps.setup, sans toucher fps.gd : elle
# plafonne les segments des primitives et fusionne les pieces
# statiques par materiau. Rendu identique aux facettes pres sur des
# pieces de quelques centimetres.

var _fused_static_cache := {}

func _clamp_primitive_segments(node: Node, cyl_max: int,
		sphere_radial: int, sphere_rings: int, capsule_radial: int,
		seen: Dictionary) -> void:
	if node is MeshInstance3D:
		var mesh := (node as MeshInstance3D).mesh
		if mesh and not seen.has(mesh.get_instance_id()):
			seen[mesh.get_instance_id()] = true
			if mesh is CylinderMesh:
				var c := mesh as CylinderMesh
				c.radial_segments = mini(c.radial_segments, cyl_max)
			elif mesh is SphereMesh:
				var s := mesh as SphereMesh
				s.radial_segments = mini(s.radial_segments, sphere_radial)
				s.rings = mini(s.rings, sphere_rings)
			elif mesh is CapsuleMesh:
				var cap := mesh as CapsuleMesh
				cap.radial_segments = mini(cap.radial_segments, capsule_radial)
				cap.rings = mini(cap.rings, 6)
			elif mesh is TorusMesh:
				var t := mesh as TorusMesh
				t.rings = mini(t.rings, 24)
				t.ring_segments = mini(t.ring_segments, 8)
	for child in node.get_children():
		_clamp_primitive_segments(child, cyl_max, sphere_radial,
			sphere_rings, capsule_radial, seen)

# Fusionne, sous chaque racine anonyme directe du navire (nom
# automatique, sans script), les pieces MeshInstance sans script ni
# enfant, par materiau, ombre et distance de visibilite egales.
# Les racines nommees (stations, items) et les noeuds a script
# (pickups, roue) sont laisses tels quels : rien d'anime ni de
# reference ailleurs ne peut etre fusionne par erreur.
func _fuse_anonymous_static(ship_root: Node3D) -> void:
	for child in ship_root.get_children():
		if not child is Node3D or child is MeshInstance3D:
			continue
		if child.get_script() != null:
			continue
		if not String(child.name).begins_with("@"):
			continue
		var pieces: Array = []
		var ok := true
		for gc in child.get_children():
			if not gc is MeshInstance3D or gc.get_script() != null \
					or gc.get_child_count() > 0:
				ok = false
				break
			pieces.append(gc)
		if not ok or pieces.size() < 6:
			continue
		var groups := {}
		for mi in pieces:
			var material: Material = mi.material_override
			if material == null and mi.mesh \
					and mi.mesh.get_surface_count() > 0:
				material = mi.mesh.surface_get_material(0)
			if material == null or material is ShaderMaterial:
				continue
			var key := "%d|%d|%.1f" % [material.get_instance_id(),
				mi.cast_shadow, mi.visibility_range_end]
			if not groups.has(key):
				groups[key] = {"material": material, "pieces": []}
			groups[key].pieces.append(mi)
		for key in groups:
			var group: Dictionary = groups[key]
			var group_pieces: Array = group.pieces
			if group_pieces.size() < 4:
				continue
			# Signature complete des pieces : les 6 navires partagent
			# le meme mesh fusionne, aucune collision entre formes
			# differentes de meme nombre de pieces.
			var sig := ""
			for mi in group_pieces:
				sig += "%s;%s|" % [str(mi.transform),
					str(mi.mesh.get_aabb().size)]
			var cache_key := sig.hash()
			var mesh: Mesh
			if _fused_static_cache.has(cache_key):
				mesh = _fused_static_cache[cache_key]
			else:
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				for mi in group_pieces:
					for surf in mi.mesh.get_surface_count():
						st.append_from(mi.mesh, surf, mi.transform)
				mesh = st.commit()
				_fused_static_cache[cache_key] = mesh
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.material_override = group.material
			node.cast_shadow = group_pieces[0].cast_shadow
			node.visibility_range_end = group_pieces[0].visibility_range_end
			child.add_child(node)
			for mi in group_pieces:
				child.remove_child(mi)
				mi.queue_free()


# Fusion generique des pieces statiques refaites (stations, items,
# personnages) par materiau, en preservant les sous-arbres animes
# nommes : rotor de barre, treuil, cabestan, trappe, anse et eau du
# seau, flamme, aiguille, bras et jambes des personnages.
# Regle d'appel : la racine passee est le noeud de visibilite des
# pieces fusionnees, car le mesh fusionne est ajoute sous cette
# racine. Fusionner depuis un parent commun (la camera) sortirait
# les pieces de leurs noeuds d'item et les rendrait toujours
# visibles, superposees en main. Les sous-arbres masques ne sont
# jamais traverses, par defense en profondeur.
const ANIMATED_NODES := ["wheel_rotor", "winch_rotor", "capstan_rotor",
	"hatch_lid", "handle", "water", "flame", "needle",
	"arm_l", "arm_r", "leg_l", "leg_r", "body", "head"]

func _fuse_static_pieces(root: Node3D, min_pieces := 4) -> void:
	var buckets := {}
	var stack: Array = [[root, root]]
	while not stack.is_empty():
		var entry: Array = stack.pop_back()
		var node: Node = entry[0]
		var bucket_root: Node3D = entry[1]
		for child in node.get_children():
			if child is Node3D and not (child as Node3D).visible:
				continue  # sous-arbre masque : visibilite a preserver
			var child_root := bucket_root
			if String(child.name) in ANIMATED_NODES and child is Node3D:
				child_root = child
			if child is MeshInstance3D and child.get_script() == null:
				var mi := child as MeshInstance3D
				var material: Material = mi.material_override
				if material == null and mi.mesh \
						and mi.mesh.get_surface_count() > 0:
					material = mi.mesh.surface_get_material(0)
				if material != null and not material is ShaderMaterial \
						and mi.get_child_count() == 0:
					var key := "%d|%d|%d" % [child_root.get_instance_id(),
						material.get_instance_id(), mi.cast_shadow]
					if not buckets.has(key):
						buckets[key] = {"root": child_root,
							"material": material, "pieces": []}
					buckets[key].pieces.append(mi)
					continue
			if child is RigidBody3D:
				continue
			stack.append([child, child_root])
	for key in buckets:
		var bucket: Dictionary = buckets[key]
		var pieces: Array = bucket.pieces
		if pieces.size() < min_pieces:
			continue
		var broot := bucket.root as Node3D
		var inv := broot.global_transform.affine_inverse()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for mi in pieces:
			for surf in mi.mesh.get_surface_count():
				st.append_from(mi.mesh, surf, inv * mi.global_transform)
		var fused := MeshInstance3D.new()
		fused.mesh = st.commit()
		fused.material_override = bucket.material
		fused.cast_shadow = pieces[0].cast_shadow
		broot.add_child(fused)
		for mi in pieces:
			mi.get_parent().remove_child(mi)
			mi.queue_free()

func _optimize_static_scene() -> void:
	var seen := {}
	for ship in ships:
		var ship_node := ship.node as Node3D
		# Pieces de pont petites et vues de loin : 10 segments
		# suffisent, les primitives par defaut en ont 64.
		_clamp_primitive_segments(ship_node, 10, 12, 8, 12, seen)
		_fuse_anonymous_static(ship_node)
		_fuse_static_pieces(ship_node)
		# Fenetres et lanternes emissives fusionnees du navire :
		# ombre invisible, hors des splits d'ombre.
		for child in ship_node.get_children():
			if child is MeshInstance3D:
				var m := (child as MeshInstance3D).material_override
				if m is StandardMaterial3D \
						and (m as StandardMaterial3D).emission_enabled:
					(child as MeshInstance3D).cast_shadow = \
						GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if cam:
		# Viewmodel vu de tres pres : plafond plus doux, toujours
		# loin des 64 segments par defaut.
		_clamp_primitive_segments(cam, 20, 16, 8, 16, seen)
		# Fusion par item, jamais depuis la camera : chaque mesh
		# fusionne reste sous le noeud de visibilite de son item,
		# donc un seul item visible a la fois, celui equipe.
		if fps:
			for key in fps.view_nodes:
				# Seuil bas : un seul item visible, fusionner par
				# paires compense le cout de la fusion par item.
				_fuse_static_pieces(fps.view_nodes[key], 2)
	if fps:
		for c in fps.crew:
			_fuse_static_pieces(c.node)
	# Viewmodel et equipages : pas d'ombres portees, gain splits.
	var no_shadow_roots: Array = []
	if cam:
		no_shadow_roots.append(cam)
	if fps:
		for c in fps.crew:
			no_shadow_roots.append(c.node)
	for r in no_shadow_roots:
		var stack2: Array = [r]
		while not stack2.is_empty():
			var n: Node = stack2.pop_back()
			if n is MeshInstance3D:
				(n as MeshInstance3D).cast_shadow = \
					GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for ch in n.get_children():
				stack2.append(ch)


func _make_flag(color: Color, w: float) -> Node3D:
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(w, w * 0.62)
	plane.subdivide_width = 14
	plane.subdivide_depth = 6
	plane.orientation = PlaneMesh.FACE_Z
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode cull_disabled;\nuniform vec3 col : source_color;\nvoid vertex(){ VERTEX.z += sin(UV.x*9.0 - TIME*7.0) * 0.32 * UV.x; }\nvoid fragment(){ ALBEDO = col; ROUGHNESS = 0.85; }"
	m.shader = sh
	m.set_shader_parameter("col", color)
	plane.material = m
	mi.mesh = plane
	mi.position.x = w * 0.5
	var holder := Node3D.new()
	holder.add_child(mi)
	return holder

# Cache partage entre navires : geometries et materiaux construits une fois,
# pour limiter les draw calls (cible : moins de 60 MeshInstance par navire).
var _ship_cache := {}

func _ship_materials(team: int) -> Dictionary:
	if _ship_cache.has("mats_%d" % team):
		return _ship_cache["mats_%d" % team]
	var wood_sh := load("res://shaders/wood.gdshader")
	var hull_m := ShaderMaterial.new()
	hull_m.shader = wood_sh
	hull_m.set_shader_parameter("base_color", Color(0.34, 0.21, 0.12))
	hull_m.set_shader_parameter("dark_color", Color(0.18, 0.11, 0.06))
	hull_m.set_shader_parameter("stripe_color", TEAM_COLORS[team])
	hull_m.set_shader_parameter("plank_scale", Vector2(7.0, 11.0))
	hull_m.set_shader_parameter("use_bands", true)
	var deck_m := ShaderMaterial.new()
	deck_m.shader = wood_sh
	deck_m.set_shader_parameter("base_color", Color(0.55, 0.41, 0.26))
	deck_m.set_shader_parameter("dark_color", Color(0.36, 0.26, 0.16))
	deck_m.set_shader_parameter("plank_scale", Vector2(5.0, 9.0))
	var cabin_m := ShaderMaterial.new()
	cabin_m.shader = wood_sh
	cabin_m.set_shader_parameter("base_color", Color(0.40, 0.27, 0.16))
	cabin_m.set_shader_parameter("dark_color", Color(0.24, 0.15, 0.09))
	cabin_m.set_shader_parameter("plank_scale", Vector2(3.0, 6.0))
	var sail_m := ShaderMaterial.new()
	sail_m.shader = load("res://shaders/sail.gdshader")
	sail_m.set_shader_parameter("stripe_color", TEAM_COLORS[team])
	var window_m := StandardMaterial3D.new()
	window_m.albedo_color = Color(1.0, 0.72, 0.30)
	window_m.emission_enabled = true
	window_m.emission = Color(1.0, 0.62, 0.22)
	window_m.emission_energy_multiplier = 1.6
	var lantern_m := StandardMaterial3D.new()
	lantern_m.albedo_color = Color(1.0, 0.78, 0.38)
	lantern_m.emission_enabled = true
	lantern_m.emission = Color(1.0, 0.66, 0.25)
	lantern_m.emission_energy_multiplier = 2.2
	var mats := {
		"hull": hull_m, "deck": deck_m, "cabin": cabin_m, "sail": sail_m,
		"trim": mat(TEAM_COLORS[team], 0.55),
		"wood": mat(Color(0.42, 0.30, 0.18), 0.85),
		"dark": mat(Color(0.10, 0.10, 0.12), 0.45, 0.65),
		"gold": mat(Color(0.85, 0.62, 0.20), 0.35, 0.8),
		"rope": mat(Color(0.16, 0.13, 0.10), 0.95),
		"window": window_m, "lantern": lantern_m,
	}
	_ship_cache["mats_%d" % team] = mats
	return mats

func _add_grid(st: SurfaceTool, rows: Array, uvs: Array, cols: Array, flip := false) -> void:
	# rows : grilles de Vector3, uvs et cols de meme forme (Vector2, Color).
	# flip inverse le winding, donc les normales de generate_normals :
	# la coque est correcte telle quelle, le pont sortait vers le bas.
	for i in rows.size() - 1:
		for j in rows[i].size() - 1:
			var idx := [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]] if flip else [[i, j], [i + 1, j + 1], [i + 1, j], [i, j], [i, j + 1], [i + 1, j + 1]]
			for k in idx:
				st.set_uv(uvs[k[0]][k[1]])
				st.set_color(cols[k[0]][k[1]])
				st.add_vertex(rows[k[0]][k[1]])

func _hull_sections() -> Array:
	# z, demi-largeur, hauteur du bastingage, hauteur de quille.
	# Proue vers -z relevee, poupe vers +z, tonture (sheer) marquee.
	# Navire agrandi retour playtest : 18,5 m de long, 7,4 m de large
	# au lieu de 14 x 5,2. Pont lisible, circulation premiere personne,
	# stations espacees, esprit sloop Sea of Thieves sans copier.
	return [
		[8.2, 2.77, 4.75, 1.35],
		[6.6, 3.34, 4.25, 0.35],
		[3.3, 3.62, 3.70, -0.30],
		[0.0, 3.69, 3.55, -0.50],
		[-3.3, 3.48, 3.70, -0.30],
		[-6.6, 2.70, 4.15, 0.55],
		[-9.0, 1.42, 4.75, 1.90],
		[-10.3, 0.20, 5.25, 3.50],
	]

func _hull_mesh() -> ArrayMesh:
	if _ship_cache.has("hull_mesh"):
		return _ship_cache["hull_mesh"]
	var sections := _hull_sections()
	var rows: Array = []
	var uvs: Array = []
	var cols: Array = []
	for si in sections.size():
		var s: Array = sections[si]
		var row: Array = []
		var urow: Array = []
		var crow: Array = []
		for j in 17:
			var t := -1.0 + j / 8.0
			var y: float = s[3] + (s[2] - s[3]) * pow(absf(t), 2.1)
			var x: float = t * s[1] * (1.0 - 0.10 * pow(absf(t), 6.0))
			row.append(Vector3(x, y, s[0]))
			urow.append(Vector2(si / float(sections.size() - 1), j / 16.0))
			crow.append(Color(clampf((y - s[3]) / maxf(0.01, s[2] - s[3]), 0.0, 1.0), 0, 0))
		rows.append(row)
		uvs.append(urow)
		cols.append(crow)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_grid(st, rows, uvs, cols)
	# Tableau arriere (transom) : eventail sur la premiere section.
	var center := Vector3(0, 3.1, 8.2)
	for j in 16:
		# Ordre inverse de la grille : normale vers l'arriere (+z),
		# avant rentrante vers la proue.
		for v in [center, rows[0][j + 1], rows[0][j]]:
			st.set_uv(Vector2(0.5 + v.x * 0.12, v.y * 0.12))
			st.set_color(Color(clampf((v.y - 1.15) / 3.4, 0.0, 1.0), 0, 0))
			st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	_ship_cache["hull_mesh"] = mesh
	return mesh

func _deck_mesh() -> ArrayMesh:
	if _ship_cache.has("deck_mesh"):
		return _ship_cache["deck_mesh"]
	var sections := _hull_sections()
	var rows: Array = []
	var uvs: Array = []
	var cols: Array = []
	for si in sections.size() - 1:
		var s: Array = sections[si]
		var row: Array = []
		var urow: Array = []
		var crow: Array = []
		for j in 9:
			var t := -1.0 + j / 4.0
			# Pont 0.55 sous le bastingage : le bord forme le pavois.
			var y: float = s[2] - 0.55 + 0.10 * (1.0 - t * t)
			row.append(Vector3(t * s[1] * 0.97, y, s[0]))
			# UV : u le long du navire, v en travers. Le shader bois
			# met le grain sur u et les rangees de planches sur v :
			# planches longitudinales, avant transversales.
			urow.append(Vector2(si / float(sections.size() - 2) * 0.45, j / 8.0 * 1.8))
			crow.append(Color(1, 1, 1))
		rows.append(row)
		uvs.append(urow)
		cols.append(crow)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_grid(st, rows, uvs, cols, true)
	st.generate_normals()
	var mesh := st.commit()
	_ship_cache["deck_mesh"] = mesh
	return mesh

func _rail_mesh() -> ArrayMesh:
	if _ship_cache.has("rail_mesh"):
		return _ship_cache["rail_mesh"]
	var sections := _hull_sections()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0, 1.0]:
		var rows: Array = []
		var uvs: Array = []
		var cols: Array = []
		for si in sections.size():
			var s: Array = sections[si]
			# Points toujours en x croissant : sinon la lisse tribord
			# avait sa normale vers le bas, celle de babord vers le haut.
			var outer := Vector3(side * s[1] * 0.90, s[2] + 0.07, s[0])
			var inner := Vector3(side * (s[1] * 0.90 - 0.34), s[2] + 0.07, s[0])
			rows.append([outer, inner] if side < 0.0 else [inner, outer])
			uvs.append([Vector2(si, 0), Vector2(si, 1)])
			cols.append([Color(1, 1, 1), Color(1, 1, 1)])
		# flip : normales vers le haut des deux cotes.
		_add_grid(st, rows, uvs, cols, true)
	st.generate_normals()
	var mesh := st.commit()
	_ship_cache["rail_mesh"] = mesh
	return mesh

func _rigging_mesh() -> ArrayMesh:
	if _ship_cache.has("rigging_mesh"):
		return _ship_cache["rigging_mesh"]
	# Tous les cordages en une seule geometrie : haubans, etais, drisses.
	var fore_top := Vector3(0, 13.9, -4.5)
	var main_top := Vector3(0, 16.2, 0.15)
	var miz_top := Vector3(0, 12.4, 4.4)
	var sprit_tip := Vector3(0, 7.2, -14.2)
	var segs: Array = [
		[sprit_tip, fore_top], [fore_top, main_top], [main_top, miz_top],
		[miz_top, Vector3(0, 6.2, 8.3)],
		[sprit_tip, Vector3(0, 10.6, -4.5)],
		[Vector3(-3.8, 13.0, 0.15), Vector3(-3.5, 3.8, 1.2)],
		[Vector3(3.8, 13.0, 0.15), Vector3(3.5, 3.8, 1.2)],
	]
	for cfg in [[fore_top, -4.5], [main_top, 0.15], [miz_top, 4.4]]:
		var top: Vector3 = cfg[0]
		var mz: float = cfg[1]
		for side in [-1.0, 1.0]:
			segs.append([top, Vector3(side * 3.5, 3.9, mz - 1.5)])
			segs.append([top, Vector3(side * 3.5, 3.9, mz + 1.5)])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for seg in segs:
		var a: Vector3 = seg[0]
		var b: Vector3 = seg[1]
		var dir := (b - a).normalized()
		var side_v := dir.cross(Vector3.UP)
		if side_v.length() < 0.1:
			side_v = dir.cross(Vector3.RIGHT)
		side_v = side_v.normalized() * 0.035
		var up_v := dir.cross(side_v).normalized() * 0.035
		var ca := [a + side_v, a + up_v, a - side_v, a - up_v]
		var cb := [b + side_v, b + up_v, b - side_v, b - up_v]
		for j in 4:
			var j2 := (j + 1) % 4
			for v in [ca[j], cb[j], cb[j2], ca[j], cb[j2], ca[j2]]:
				st.set_uv(Vector2.ZERO)
				st.set_color(Color(1, 1, 1))
				st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	_ship_cache["rigging_mesh"] = mesh
	return mesh

func _shared_mesh(key: String, make: Callable) -> Mesh:
	if not _ship_cache.has(key):
		_ship_cache[key] = make.call()
	return _ship_cache[key]

func _beam(parent: Node3D, a: Vector3, b: Vector3, r1: float, r2: float, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = r2
	c.bottom_radius = r1
	c.height = a.distance_to(b)
	c.radial_segments = 8
	c.material = material
	mi.mesh = c
	mi.position = (a + b) * 0.5
	var dir := (b - a).normalized()
	if dir == Vector3.ZERO:
		dir = Vector3.UP
	elif dir.dot(Vector3.UP) < -0.999:
		# Quaternion arc degenere en antiparallele : demi-tour en x.
		mi.basis = Basis.from_euler(Vector3(PI, 0, 0))
		parent.add_child(mi)
		return mi
	mi.basis = Basis(Quaternion(Vector3.UP, dir))
	parent.add_child(mi)
	return mi

func _part(parent: Node3D, mesh: Mesh, pos: Vector3, material: Material, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


# Texture douce generee en code (disque a bord fondu) : fini les carres
# blancs des particules a quad brut signales en passes 3 et 4.
func _soft_texture() -> Texture2D:
	if soft_texture:
		return soft_texture
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var d := Vector2(x - size / 2.0, y - size / 2.0).length() / (size / 2.0)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a * (3.0 - 2.0 * a)))
	soft_texture = ImageTexture.create_from_image(img)
	return soft_texture

func _spray_emitter(amount: int, lifetime: float, vel_min: float, vel_max: float, spread: float, scale_max: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.amount_ratio = 0.0
	p.visibility_aabb = AABB(Vector3(-34, -12, -34), Vector3(68, 44, 68))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = spread
	pm.initial_velocity_min = vel_min
	pm.initial_velocity_max = vel_max
	pm.gravity = Vector3(0, -7.5, 0)
	pm.scale_min = 0.45
	pm.scale_max = scale_max
	pm.color = Color(0.94, 0.98, 0.97, 0.55)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.85))
	ramp.set_color(1, Color(1, 1, 1, 0.0))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(1.5, 1.5)
	var qm := StandardMaterial3D.new()
	qm.albedo_texture = _soft_texture()
	qm.albedo_color = Color(0.94, 0.98, 0.97, 0.5)
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = qm
	p.draw_pass_1 = quad
	return p


# Passe 10 : fusion des pieces statiques du navire par materiau.
# 56 MeshInstance par navire avant fusion, une vingtaine apres :
# restent separes les voiles (shader par navire), le fanion, les
# particules, et les canons fusionnes par bord (recul conserve).
# Geometries fusionnees mises en cache par equipe, partagees ensuite.
func _merge_ship_static(root: Node3D, team: int, sail_mat: Material) -> void:
	var cache_key := "merged_%d" % team
	var cannons: Dictionary = root.get_meta("cannons")
	var keep := {}
	for side in cannons:
		for c in cannons[side]:
			keep[c.barrel] = true
			keep[c.carriage] = true
	var groups := {}
	var doomed: Array = []
	for child in root.get_children():
		if not child is MeshInstance3D or keep.has(child):
			continue
		var mi := child as MeshInstance3D
		var material: Material = mi.material_override
		if material == null and mi.mesh and mi.mesh.get_surface_count() > 0:
			material = mi.mesh.surface_get_material(0)
		if material == null or material == sail_mat:
			continue
		if not groups.has(material):
			groups[material] = []
		groups[material].append(mi)
		doomed.append(mi)
	var merged_cache: Dictionary = _ship_cache.get(cache_key, {})
	for material in groups:
		var mesh: Mesh
		if merged_cache.has(material):
			mesh = merged_cache[material]
		else:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for mi in groups[material]:
				for surf in mi.mesh.get_surface_count():
					st.append_from(mi.mesh, surf, mi.transform)
			mesh = st.commit()
			merged_cache[material] = mesh
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = material
		root.add_child(node)
	_ship_cache[cache_key] = merged_cache
	for mi in doomed:
		root.remove_child(mi)
		mi.queue_free()
	# Canons : un mesh fusionne par bord et par type, recul en offset.
	var new_cannons := {}
	for side in cannons:
		var entry := {}
		for kind in ["barrel", "carriage"]:
			var ckey := "%s_%s_%s" % [cache_key, kind, str(side)]
			var mesh2: Mesh
			if _ship_cache.has(ckey):
				mesh2 = _ship_cache[ckey]
			else:
				var st2 := SurfaceTool.new()
				st2.begin(Mesh.PRIMITIVE_TRIANGLES)
				for c in cannons[side]:
					var part := c[kind] as MeshInstance3D
					st2.append_from(part.mesh, 0, part.transform)
				mesh2 = st2.commit()
				_ship_cache[ckey] = mesh2
			var node2 := MeshInstance3D.new()
			node2.mesh = mesh2
			node2.material_override = (cannons[side][0][kind] as MeshInstance3D).material_override
			root.add_child(node2)
			entry[kind] = node2
			entry[kind + "_base"] = Vector3.ZERO
		entry["gz"] = 0.0
		new_cannons[side] = [entry]
		for c in cannons[side]:
			for kind in ["barrel", "carriage"]:
				root.remove_child(c[kind])
				(c[kind] as Node).queue_free()
	root.set_meta("cannons", new_cannons)

func _build_ship_mesh(team: int) -> Node3D:
	var root := Node3D.new()
	var m := _ship_materials(team).duplicate()
	# Copie par navire : gonflement et faseyement selon son allure.
	m.sail = (m.sail as ShaderMaterial).duplicate()
	root.set_meta("sail_mat", m.sail)
	# Coque courbee par sections, pont en planches, lisse de pavois.
	_part(root, _hull_mesh(), Vector3.ZERO, m.hull)
	_part(root, _deck_mesh(), Vector3.ZERO, m.deck)
	_part(root, _rail_mesh(), Vector3.ZERO, m.trim)
	# Chateau arriere : cabine, toit aux couleurs, fenetres eclairees.
	box(root, Vector3(4.8, 2.2, 3.6), Vector3(0, 4.85, 6.35), m.cabin)
	box(root, Vector3(5.2, 0.32, 4.0), Vector3(0, 6.10, 6.35), m.trim)
	box(root, Vector3(3.6, 0.9, 0.10), Vector3(0, 5.05, 8.18), m.window)
	for side in [-1.0, 1.0]:
		box(root, Vector3(0.10, 0.75, 2.4), Vector3(side * 2.43, 5.05, 6.35), m.window)
	# Lanternes de poupe (emissives, pas de lumiere dynamique par navire).
	var lantern_mesh := _shared_mesh("lantern", func() -> Mesh:
		var s := SphereMesh.new()
		s.radius = 0.30
		s.height = 0.72
		s.radial_segments = 10
		s.rings = 6
		return s)
	for lx in [-2.1, 0.0, 2.1]:
		_part(root, lantern_mesh, Vector3(lx, 5.80, 8.35), m.lantern)
		cyl(root, 0.05, 0.05, 0.5, Vector3(lx, 6.30, 8.28), m.dark)
	# Proue : beaupre, figure de proue doree simple.
	_beam(root, Vector3(0, 4.65, -9.4), Vector3(0, 7.2, -14.2), 0.18, 0.09, m.wood)
	var figure_mesh := _shared_mesh("figure", func() -> Mesh:
		var s := SphereMesh.new()
		s.radius = 0.42
		s.height = 0.84
		s.radial_segments = 10
		s.rings = 6
		return s)
	_part(root, figure_mesh, Vector3(0, 4.75, -10.0), m.gold, Vector3(0.7, 0, 0), Vector3(0.75, 1.5, 0.75))
	var beak_mesh := _shared_mesh("beak", func() -> Mesh:
		var c := CylinderMesh.new()
		c.top_radius = 0.02
		c.bottom_radius = 0.20
		c.height = 1.15
		c.radial_segments = 8
		return c)
	_part(root, beak_mesh, Vector3(0, 5.25, -10.8), m.gold, Vector3(-1.15, 0, 0))
	# Canons sur affuts, sabords sombres, 3 par bord (aligne sur _fire).
	var barrel_mesh := _shared_mesh("cannon_barrel", func() -> Mesh:
		var c := CylinderMesh.new()
		c.top_radius = 0.15
		c.bottom_radius = 0.23
		c.height = 2.0
		c.radial_segments = 10
		return c)
	var carriage_mesh := _shared_mesh("cannon_carriage", func() -> Mesh:
		var b := BoxMesh.new()
		b.size = Vector3(0.95, 0.48, 0.72)
		return b)
	var port_mesh := _shared_mesh("gunport", func() -> Mesh:
		var b := BoxMesh.new()
		b.size = Vector3(0.10, 0.66, 0.66)
		return b)
	# Passe 7 : les affuts sont conserves par bord pour le recul et la
	# rentree des canons pendant le rechargement.
	var cannons := {-1.0: [], 1.0: []}
	for side in [-1.0, 1.0]:
		for i in 3:
			var gz := -3.5 + i * 3.5
			_part(root, port_mesh, Vector3(side * [3.40, 3.66, 3.57][i], 3.22, gz), m.dark)
			var carriage := _part(root, carriage_mesh, Vector3(side * 2.75, 3.22, gz), m.wood)
			# Haut du cylindre (bouche, petit rayon) vers l'exterieur :
			# avant, les deux bordees avaient la culasse dehors.
			var barrel := _part(root, barrel_mesh, Vector3(side * 3.45, 3.58, gz), m.dark, Vector3(0, 0, -side * PI / 2.0))
			cannons[side].append({"barrel": barrel, "carriage": carriage, "gz": gz})
	root.set_meta("cannons", cannons)
	# Tonneaux, caisses et boulets sur le pont.
	var cask_mesh := _shared_mesh("cask", func() -> Mesh:
		var c := CylinderMesh.new()
		c.top_radius = 0.34
		c.bottom_radius = 0.34
		c.height = 0.95
		c.radial_segments = 12
		return c)
	_part(root, cask_mesh, Vector3(-2.2, 3.55, -6.8), m.cabin, Vector3.ZERO, Vector3(1.18, 1.0, 1.18))
	_part(root, cask_mesh, Vector3(2.35, 3.45, 2.9), m.cabin, Vector3.ZERO, Vector3(1.18, 1.0, 1.18))
	var crate_mesh := _shared_mesh("crate", func() -> Mesh:
		var b := BoxMesh.new()
		b.size = Vector3(0.95, 0.95, 0.95)
		return b)
	_part(root, crate_mesh, Vector3(2.2, 3.52, -7.0), m.deck, Vector3(0, 0.4, 0))
	_part(root, crate_mesh, Vector3(2.45, 3.62, -5.6), m.deck, Vector3(0, -0.3, 0))
	_part(root, figure_mesh, Vector3(2.55, 3.25, 1.75), m.dark, Vector3.ZERO, Vector3(1.5, 0.72, 1.5))
	# Trois mats, vergues et voiles (shader toile, embleme d'equipe).
	# mz, base y, sommet y, voiles [largeur, hauteur, centre y]
	var masts := [
		[-4.5, 3.3, 14.1, [[7.2, 3.8, 8.05], [5.6, 2.9, 12.15]]],
		[0.15, 3.05, 16.4, [[8.2, 4.4, 8.45], [6.4, 3.3, 13.15]]],
		[4.4, 3.7, 12.6, [[5.4, 3.3, 8.85]]],
	]
	for cfg in masts:
		var mz: float = cfg[0]
		var base_y: float = cfg[1]
		var top_y: float = cfg[2]
		cyl(root, 0.13, 0.27, top_y - base_y, Vector3(0, (base_y + top_y) * 0.5, mz), m.wood)
		for sail_cfg in cfg[3]:
			var sw: float = sail_cfg[0]
			var sh_h: float = sail_cfg[1]
			var cy: float = sail_cfg[2]
			cyl(root, 0.075, 0.075, sw + 0.9, Vector3(0, cy + sh_h * 0.5, mz), m.wood, Vector3(0, 0, PI / 2))
			var sail := MeshInstance3D.new()
			var plane := PlaneMesh.new()
			plane.size = Vector2(sw, sh_h)
			plane.subdivide_width = 14
			plane.subdivide_depth = 10
			plane.orientation = PlaneMesh.FACE_Z
			plane.material = m.sail
			sail.mesh = plane
			sail.position = Vector3(0, cy, mz + 0.22)
			root.add_child(sail)
	# Hune du grand mat.
	cyl(root, 1.05, 0.80, 0.22, Vector3(0, 11.35, 0.15), m.wood)
	# Greement complet en une seule geometrie.
	_part(root, _rigging_mesh(), Vector3.ZERO, m.rope)
	# Fanion d'equipe au grand mat.
	var pen := _make_flag(TEAM_COLORS[team], 2.7)
	pen.position = Vector3(0, 16.75, 0.15)
	# Flotte vers la poupe (+z local), pas en travers a tribord.
	pen.rotation.y = -PI * 0.5
	root.add_child(pen)
	# Embruns de proue et ecume de poupe : particules douces a texture
	# ronde fondue, debit pilote par la vitesse et la houle (passe 6).
	# La trainee principale est un ruban d'ecume en espace monde,
	# construit par _update_wake, pas des particules.
	var bow_spray := _spray_emitter(90, 0.85, 2.2, 5.2, 46.0, 1.9)
	bow_spray.position = Vector3(0, 0.7, -9.3)
	root.add_child(bow_spray)
	root.set_meta("bow_spray", bow_spray)
	var stern_spray := _spray_emitter(60, 1.15, 0.7, 2.0, 38.0, 2.4)
	stern_spray.position = Vector3(0, 0.45, 8.3)
	root.add_child(stern_spray)
	root.set_meta("stern_spray", stern_spray)
	# Passe 7 : fumee de degats et feu critique, debit pilote par la
	# coque restante dans _process (amount_ratio, 0 au depart).
	var smoke := _damage_emitter("smoke")
	smoke.position = Vector3(0, 4.6, 0.6)
	root.add_child(smoke)
	root.set_meta("smoke", smoke)
	var fire := _damage_emitter("fire")
	fire.position = Vector3(0, 3.7, 0.2)
	root.add_child(fire)
	root.set_meta("fire", fire)
	_merge_ship_static(root, team, m.sail)
	return root

# Emetteur continu de degats : fumee grise qui monte et derive, ou
# flammes orange courtes. local_coords faux : la fumee traine derriere
# le navire en marche au lieu de le suivre rigidement.
func _damage_emitter(kind: String) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.local_coords = false
	p.amount_ratio = 0.0
	p.visibility_aabb = AABB(Vector3(-34, -12, -34), Vector3(68, 44, 68))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	var ramp := Gradient.new()
	var quad := QuadMesh.new()
	var qm := StandardMaterial3D.new()
	qm.albedo_texture = _soft_texture()
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if kind == "smoke":
		p.amount = 64
		p.lifetime = 2.3
		pm.emission_sphere_radius = 1.5
		pm.direction = Vector3(0, 1, 0)
		pm.spread = 24.0
		pm.initial_velocity_min = 2.4
		pm.initial_velocity_max = 4.2
		pm.gravity = Vector3(0, 1.1, 0)
		pm.damping_min = 0.4
		pm.damping_max = 0.9
		pm.scale_min = 1.1
		pm.scale_max = 2.6
		pm.color = Color(0.20, 0.19, 0.20, 0.92)
		ramp.set_color(0, Color(1, 1, 1, 0.75))
		ramp.set_color(1, Color(1, 1, 1, 0.0))
		quad.size = Vector2(3.1, 3.1)
		qm.albedo_color = Color(0.20, 0.19, 0.20, 0.92)
	else:
		p.amount = 40
		p.lifetime = 0.72
		pm.emission_sphere_radius = 1.9
		pm.direction = Vector3(0, 1, 0)
		pm.spread = 30.0
		pm.initial_velocity_min = 3.2
		pm.initial_velocity_max = 5.6
		pm.gravity = Vector3(0, 2.2, 0)
		pm.scale_min = 0.55
		pm.scale_max = 1.35
		pm.color = Color(1.0, 0.46, 0.12, 0.95)
		ramp.set_color(0, Color(1, 0.85, 0.45, 0.95))
		ramp.set_color(1, Color(0.85, 0.16, 0.03, 0.0))
		quad.size = Vector2(2.0, 2.6)
		qm.albedo_color = Color(1.0, 0.46, 0.12, 0.95)
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex
	p.process_material = pm
	quad.material = qm
	p.draw_pass_1 = quad
	return p

func _spawn_ship(team: int, is_player: bool) -> void:
	var node := _build_ship_mesh(team)
	add_child(node)
	var idx := ships.size()
	# Ruban de sillage en espace monde, reconstruit chaque frame.
	if wake_mat == null:
		wake_mat = ShaderMaterial.new()
		wake_mat.shader = load("res://shaders/wake.gdshader")
	var wake_node := MeshInstance3D.new()
	var wake_mesh := ArrayMesh.new()
	wake_node.mesh = wake_mesh
	wake_node.material_override = wake_mat
	wake_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wake_node)
	var ship := {
		"id": idx, "team": team, "player": is_player, "node": node,
		"pos": Vector2.ZERO, "heading": 0.0, "speed": 0.0, "hp": 100.0,
		"sail_hp": 100.0, "rudder_timer": 0.0, "repairing": false,
		"reload": {-1.0: 0.0, 1.0: 0.0},
		"recoil_t": {-1.0: 99.0, 1.0: 99.0},
		"cannons": node.get_meta("cannons"),
		"smoke": node.get_meta("smoke"), "fire": node.get_meta("fire"),
		"distress_side": 1.0 if idx % 2 == 0 else -1.0,
		"role": "attaquant", "role_timer": rng.randf_range(0.0, 0.5),
		"respawn": 0.0, "sinking": 0.0, "skill": rng.randf_range(0.75, 1.05),
		"wander": rng.randf() * TAU,
		"turn_rate": 0.0, "heel": 0.0, "vel": Vector2.ZERO,
		"tack_side": 1.0 if idx % 2 == 0 else -1.0, "tack_timer": 0.0,
		"patrol_side": 1.0 if idx % 2 == 0 else -1.0,
		"sail_mat": node.get_meta("sail_mat"),
		"bow_spray": node.get_meta("bow_spray"),
		"stern_spray": node.get_meta("stern_spray"),
		"wake_node": wake_node, "wake_mesh": wake_mesh,
		"wake_points": [], "wake_timer": 0.0, "wake_mesh_timer": 0.0,
		"cannons_rest": true,
	}
	ships.append(ship)
	_reset_ship(ship)

func _reset_ship(ship: Dictionary) -> void:
	var b: Vector2 = bases[ship.team]
	var slot := float(ship.id % 3) - 1.0
	ship.pos = b + Vector2((42.0 if ship.team == 0 else -42.0), slot * 22.0)
	ship.heading = PI / 2 if ship.team == 0 else -PI / 2
	ship.speed = 0.0
	ship.hp = 100.0
	ship.sail_hp = 100.0
	ship.rudder_timer = 0.0
	ship.repairing = false
	ship.reload = {-1.0: 0.0, 1.0: 0.0}
	ship.recoil_t = {-1.0: 99.0, 1.0: 99.0}
	_update_cannons(ship)
	(ship.smoke as GPUParticles3D).amount_ratio = 0.0
	(ship.fire as GPUParticles3D).amount_ratio = 0.0
	(ship.sail_mat as ShaderMaterial).set_shader_parameter("damage", 0.0)
	ship.sinking = 0.0
	ship.respawn = 0.0
	ship.turn_rate = 0.0
	ship.heel = 0.0
	ship.vel = Vector2.ZERO
	ship.role = "attaquant"
	ship.role_timer = float(ship.id % 3) * 0.17
	ship.tack_timer = 0.0
	ship.patrol_side = 1.0 if ship.id % 2 == 0 else -1.0
	ship.tack_side = 1.0 if ship.id % 2 == 0 else -1.0
	ship.wake_points.clear()
	ship.cannons_rest = true
	(ship.node as Node3D).visible = true

# --- Collisions monde : grille spatiale 16 m, requetes locales ---
# Avant : chaque boulet testait les ~450 colliders avec sqrt. La grille
# ne rend que les cellules touchees, distances au carre, sqrt seulement
# en penetration reelle. resolve itere 3 fois : pousser hors d'un
# collider ne doit pas enfoncer dans le precedent (porte, grappes).

func _build_collider_grid() -> void:
	collider_grid.clear()
	for i in colliders.size():
		var c: Dictionary = colliders[i]
		var lo: Vector2
		var hi: Vector2
		if c.has("a"):
			lo = Vector2(minf(c.a.x, c.b.x), minf(c.a.y, c.b.y))
			hi = Vector2(maxf(c.a.x, c.b.x), maxf(c.a.y, c.b.y))
		else:
			lo = c.pos
			hi = c.pos
		var pad := float(c.r) + 1.0
		lo -= Vector2(pad, pad)
		hi += Vector2(pad, pad)
		for cx in range(floori(lo.x / 16.0), floori(hi.x / 16.0) + 1):
			for cy in range(floori(lo.y / 16.0), floori(hi.y / 16.0) + 1):
				var key := Vector2i(cx, cy)
				if not collider_grid.has(key):
					collider_grid[key] = []
				collider_grid[key].append(i)
	collider_grid_count = colliders.size()

func _collider_candidates(lo: Vector2, hi: Vector2) -> Array:
	if collider_grid_count != colliders.size():
		_build_collider_grid()
	collider_query_stamp += 1
	var out: Array = []
	for cx in range(floori(lo.x / 16.0), floori(hi.x / 16.0) + 1):
		for cy in range(floori(lo.y / 16.0), floori(hi.y / 16.0) + 1):
			for i in collider_grid.get(Vector2i(cx, cy), []):
				var c: Dictionary = colliders[i]
				if int(c.get("_q", -1)) == collider_query_stamp:
					continue
				c["_q"] = collider_query_stamp
				out.append(c)
	return out

func _collider_center(c: Dictionary, p2: Vector2) -> Vector2:
	if c.has("a"):
		var a: Vector2 = c.a
		var ab: Vector2 = c.b - a
		var t := clampf((p2 - a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
		return a + ab * t
	return c.pos

# Rochers franchissables (retour Jules 2026-12-19 : impossible de
# monter dessus, ça repoussait). Avant : cylindre plein, poussée
# horizontale pure, et le sol ne connaissait jamais le sommet, donc
# même en sautant dessus on était éjecté de côté en retombant.
# Maintenant : surface en dôme (base au bord, top au centre, profil
# adouci au bord), support_height donne le sol sur le rocher, et
# resolve laisse entrer si les pieds sont à step-up près de la
# surface sous le bord du corps. Pente type île : hauteur/rayon
# environ 1,28, franchissable en marchant ; le glissement tangentiel
# de la poussée circulaire reste pour les obstacles raides.
const ROCK_STEP_UP := 0.9

func rock_surface(c: Dictionary, p2: Vector2) -> float:
	var base := float(c.get("base", float(c.get("bottom", 0.0))))
	var t := clampf(p2.distance_to(c.pos) / maxf(float(c.r), 0.01), 0.0, 1.0)
	return base + (float(c.top) - base) * pow(sqrt(maxf(0.0, 1.0 - t * t)), 1.8)

# Hauteur de sol offerte par les rochers sous p2, -999 si aucune.
# Acceptée si la surface est à step-up au-dessus des pieds ou plus
# bas (debout dessus, chute dessus, sortie de nage sur le bord).
func support_height(p2: Vector2, feet_y: float) -> float:
	var best := -999.0
	for c in _collider_candidates(p2 - Vector2(2, 2), p2 + Vector2(2, 2)):
		if not bool(c.get("climb", false)) or c.has("a"):
			continue
		if p2.distance_squared_to(c.pos) > float(c.r) * float(c.r):
			continue
		var surf := rock_surface(c, p2)
		if surf <= feet_y + ROCK_STEP_UP:
			best = maxf(best, surf)
	return best

# Pousse un point hors des colliders circulaires et des murs segment.
# pos.y = pieds : ignore si pieds au-dessus du top, ou tete (pieds+1,7)
# sous le bottom (nage profonde sous un rocher de rivage).
func resolve_colliders(pos: Vector3, radius := 0.42) -> Vector3:
	var p2 := Vector2(pos.x, pos.z)
	for _pass in 3:
		var moved := false
		for c in _collider_candidates(p2 - Vector2(2, 2), p2 + Vector2(2, 2)):
			if pos.y > float(c.top) or pos.y + 1.7 < float(c.get("bottom", -999.0)):
				continue
			if bool(c.get("climb", false)) and not c.has("a"):
				# Surface sous le bord du corps, pas sous le centre :
				# on enjambe le bord bas du dôme, puis le support
				# fait monter. Trop raide ou trop haut : bloqué.
				var edge := p2 + (Vector2(c.pos) - p2).normalized() * -radius \
					if p2.distance_squared_to(c.pos) > 0.0001 else p2
				# Garde anti-traversée : si la surface sous le centre
				# est très au-dessus des pieds (terrain en contrebas),
				# on bloque au lieu de laisser traverser le rocher.
				if pos.y >= rock_surface(c, edge) - ROCK_STEP_UP \
						and rock_surface(c, p2) <= pos.y + ROCK_STEP_UP + 0.35:
					continue
			var center := _collider_center(c, p2)
			var min_d: float = float(c.r) + radius
			var d := p2 - center
			if d.length_squared() >= min_d * min_d:
				continue
			var dist := d.length()
			if dist < 0.001:
				d = Vector2(1, 0)
				dist = 1.0
			p2 = center + d / dist * min_d
			moved = true
		if not moved:
			break
	return Vector3(p2.x, pos.y, p2.y)

# Vrai si le segment 3D traverse un collider (tir hitscan, ligne de
# vue des gardes, boulet balaye). Hauteur interpolee au point proche.
func colliders_near(a: Vector2, b: Vector2, margin := 10.0) -> Array:
	return _collider_candidates(
		Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * margin,
		Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * margin)

func segment_blocked_colliders(from: Vector3, to: Vector3, pad := 0.0) -> bool:
	var a2 := Vector2(from.x, from.z)
	var b2 := Vector2(to.x, to.z)
	var lo := Vector2(minf(a2.x, b2.x), minf(a2.y, b2.y)) - Vector2(2, 2)
	var hi := Vector2(maxf(a2.x, b2.x), maxf(a2.y, b2.y)) + Vector2(2, 2)
	var ab := b2 - a2
	var len2 := maxf(ab.length_squared(), 0.0001)
	for c in _collider_candidates(lo, hi):
		var center: Vector2
		var t: float
		if c.has("a"):
			# Distance segment-segment approchee par echantillons des
			# deux segments : exact pour les murs droits du fort.
			var best := 1.0e9
			t = 0.0
			for k in 9:
				var q: Vector2 = c.a + (c.b - c.a) * (float(k) / 8.0)
				var tk := clampf((q - a2).dot(ab) / len2, 0.0, 1.0)
				var dk := q.distance_squared_to(a2 + ab * tk)
				if dk < best:
					best = dk
					t = tk
					center = q
			if best >= pow(float(c.r) + pad, 2.0):
				continue
		else:
			center = c.pos
			t = clampf((center - a2).dot(ab) / len2, 0.0, 1.0)
			if center.distance_squared_to(a2 + ab * t) >= pow(float(c.r) + pad, 2.0):
				continue
		var y := lerpf(from.y, to.y, t)
		if y <= float(c.top) and y >= float(c.get("bottom", -999.0)):
			return true
	return false

func _setup_audio() -> void:
	# Vrais fichiers audio du repo d'origine (assets/music, assets/sounds).
	# Le procédural ne reste que pour splash, bell et hit, sans équivalent réel.
	sounds["cannon"] = load("res://assets/sounds/player/shoot.mp3")
	sounds["reload"] = load("res://assets/sounds/player/reload.mp3")
	sounds["ui_open"] = load("res://assets/sounds/ui/open.mp3")
	sounds["ui_switch"] = load("res://assets/sounds/ui/switch.mp3")
	for n in ["splash", "bell", "hit"]:
		sounds[n] = _synth(n)
	# Musique : les 4 pistes d'origine en rotation, Caribbean Tidewatch d'abord
	# (piste de jour dans l'ancien MusicManager).
	music_tracks = [
		"Caribbean Tidewatch.mp3",
		"Tide of Lanterns.mp3",
		"Harbor Lantern Glow.mp3",
		"Tide of Quiet Sails.mp3",
	]
	music_player = AudioStreamPlayer.new()
	music_player.bus = "Music"
	music_player.volume_db = -15.0
	add_child(music_player)
	music_player.finished.connect(_play_next_track)
	_play_next_track()
	# Vent global, reference gardee : volume suit wind_strength et
	# plonge sous l'eau (ducking dans _update_ambience).
	wind_player = AudioStreamPlayer.new()
	var wind_stream: AudioStreamMP3 = load("res://assets/sounds/ambiance/wind.mp3")
	if wind_stream:
		wind_stream.loop = true
	wind_player.stream = wind_stream
	wind_player.bus = "SFX"
	wind_player.volume_db = -25.0
	add_child(wind_player)
	if wind_stream:
		wind_player.play()
	# Vagues spatialisees, attenuation inverse, volumes par contexte
	# dans _update_ambience (terres, hauteur, interieur, voix
	# dominantes). Bases baissees et portees raccourcies : avant,
	# 23 boucles a 110-120 m s'additionnaient meme au coeur d'une
	# ile, le ressac permanent signale par Jules. Sondes scriptées
	# par position : wave_probe(), tests/lumiere_vagues_tests.gd.
	# Doppler en IDLE_STEP : navires et camera bougent dans _process,
	# pas en physique. Phases decalees et pitch varie par emetteur :
	# 23 boucles identiques en phase donnaient un effet de peigne.
	var waves_stream: AudioStreamMP3 = load("res://assets/sounds/ambiance/waves.mp3")
	if not waves_stream:
		return
	waves_stream.loop = true
	var wave_len := maxf(waves_stream.get_length(), 1.0)
	var em_index := 0
	for ship in ships:
		for local in [Vector3(0, 0.6, -6.5), Vector3(0, 0.6, 5.8)]:
			var em := AudioStreamPlayer3D.new()
			em.stream = waves_stream
			em.bus = "SFX"
			em.volume_db = -19.0
			em.unit_size = 5.0
			em.max_distance = 80.0
			em.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
			em.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_IDLE_STEP
			em.pitch_scale = 0.96 + 0.08 * fposmod(float(em_index) * 0.618, 1.0)
			em.position = local
			em.set_meta("base_volume_db", -19.0)
			em.set_meta("kind", "coque")
			(ship.node as Node3D).add_child(em)
			em.play(fposmod(float(em_index) * 0.618, 1.0) * wave_len)
			wave_emitters.append(em)
			em_index += 1
	# Rivages : un emetteur par ile, replace sur le point du cercle
	# le plus proche de la camera (avant : centre de l'ile, enterre
	# sous le terrain, vagues plus fortes dans le fort qu'a la plage).
	for isl in islands:
		if not isl.has("cfg"):
			continue
		var em2 := AudioStreamPlayer3D.new()
		em2.stream = waves_stream
		em2.bus = "SFX"
		em2.volume_db = -16.0
		em2.unit_size = 7.0
		em2.max_distance = 85.0
		em2.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		em2.pitch_scale = 0.96 + 0.08 * fposmod(float(em_index) * 0.618, 1.0)
		em2.position = Vector3(isl.pos.x + isl.r, 0.4, isl.pos.y)
		em2.set_meta("base_volume_db", -16.0)
		em2.set_meta("kind", "rivage")
		add_child(em2)
		em2.play(fposmod(float(em_index) * 0.618, 1.0) * wave_len)
		wave_emitters.append(em2)
		shore_emitters.append({"node": em2, "pos": isl.pos,
			"r": float(isl.r), "outline": isl.outline})
		em_index += 1
	_update_shore_emitters()

# Replace les emetteurs de rivage sur le bord le plus proche camera.
func _update_shore_emitters() -> void:
	if not cam:
		return
	var cp := Vector2(cam.position.x, cam.position.z)
	for se in shore_emitters:
		# Point du contour de cote reel le plus proche de la camera.
		var best: Vector2 = se.pos + Vector2(float(se.r), 0)
		var best_d := 1.0e18
		for pt in se.outline:
			var wp: Vector2 = se.pos + pt
			var d := cp.distance_squared_to(wp)
			if d < best_d:
				best_d = d
				best = wp
		(se.node as Node3D).position = Vector3(best.x, 0.4, best.y)

func set_underwater_audio(on: bool) -> void:
	underwater_audio = on

# Contexte d'ecoute des vagues en un point : distance signee au
# rivage le plus proche (negative dans les terres), facteur
# interieur des forts, gain relatif pur de logic.gd.
func _wave_context(listener: Vector3) -> Dictionary:
	var p2 := Vector2(listener.x, listener.z)
	var shore_dist := 999.0
	for isl in islands:
		var d: float = p2.distance_to(isl.pos) - float(isl.r)
		shore_dist = minf(shore_dist, d)
	var interior := 0.0
	for team in 2:
		var bp: Vector2 = bases[team]
		var dir_c := 1.0 if team == 0 else -1.0
		var u := dir_c * (listener.x - bp.x)
		var v := listener.z - bp.y
		# Enceinte du fort : |u| < 10,5, |v| < 9,5, sous les murs.
		var fx := 1.0 - smoothstep(8.0, 11.5, absf(u))
		var fz := 1.0 - smoothstep(7.0, 10.5, absf(v))
		var fy := 1.0 - smoothstep(11.0, 16.0, listener.y)
		interior = maxf(interior, fx * fz * fy)
	return {
		"shore_dist": shore_dist,
		"interior": interior,
		"height": listener.y,
		"context_db": Logic.wave_context_db(shore_dist, listener.y,
			interior),
	}

# Cibles de volume de chaque emetteur de vagues pour un auditeur :
# base + contexte + gestion des voix. Seuls les 3 rivages et les
# 4 coques les plus proches jouent a plein contexte, les autres
# passent en fond a -18 / -14 dB : la somme de 23 boucles ne
# sature plus l'interieur des iles.
func _wave_targets(listener: Vector3) -> Array:
	var ctx := _wave_context(listener)
	var gain := float(ctx.context_db)
	var ranked: Array = []
	for i in wave_emitters.size():
		var em: AudioStreamPlayer3D = wave_emitters[i]
		ranked.append({"i": i, "kind": str(em.get_meta("kind", "")),
			"d": listener.distance_to(em.global_position)})
	var shore_rank := {}
	var hull_rank := {}
	var shores: Array = ranked.filter(
		func(r: Dictionary) -> bool: return r.kind == "rivage")
	var hulls: Array = ranked.filter(
		func(r: Dictionary) -> bool: return r.kind != "rivage")
	shores.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.d) < float(b.d))
	hulls.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.d) < float(b.d))
	for r in shores.size():
		shore_rank[int(shores[r].i)] = r
	for r in hulls.size():
		hull_rank[int(hulls[r].i)] = r
	var targets: Array = []
	for i in wave_emitters.size():
		var em2: AudioStreamPlayer3D = wave_emitters[i]
		var target := float(em2.get_meta("base_volume_db", -16.0)) + gain
		if str(em2.get_meta("kind", "")) == "rivage":
			if int(shore_rank.get(i, 99)) >= 3:
				target -= 18.0
		elif int(hull_rank.get(i, 99)) >= 4:
			target -= 14.0
		targets.append(target)
	return targets

# Sonde de volume des vagues en un point, pour tests et reglages :
# niveau effectif estime, contexte et nombre d'emetteurs audibles.
# Deterministe : cibles calculees pour ce point, pas l'etat fondu
# courant des lecteurs.
func wave_probe(listener: Vector3) -> Dictionary:
	var ctx := _wave_context(listener)
	var targets := _wave_targets(listener)
	var emitters: Array = []
	var audible := 0
	for i in wave_emitters.size():
		var em: AudioStreamPlayer3D = wave_emitters[i]
		emitters.append({"pos": em.global_position,
			"db": float(targets[i]), "unit": em.unit_size,
			"maxd": em.max_distance})
		if listener.distance_to(em.global_position) <= em.max_distance:
			audible += 1
	return {
		"db": Logic.wave_probe_db(emitters, listener),
		"context_db": float(ctx.context_db),
		"shore_dist": float(ctx.shore_dist),
		"interior": float(ctx.interior),
		"height": listener.y,
		"audible": audible,
	}

# Ambiance continue : vent selon force reelle, vagues par contexte
# (terres, hauteur, interieur, voix dominantes), ducking sous
# l'eau (vent -12, vagues -10, musique -9) et en menu ou pause.
# Rivages suivent la camera. Fonde doux, pas de boucle agressive
# a terre : le contexte fait le travail, le fondu evite les sauts.
func _update_ambience(dt: float, duck_all := false) -> void:
	ambience_timer -= dt
	if ambience_timer <= 0.0:
		ambience_timer = 0.25
		_update_shore_emitters()
	var k := clampf(dt * 2.2, 0.0, 1.0)
	var listener := cam.global_position if cam else Vector3.ZERO
	var ctx := _wave_context(listener)
	var interior := float(ctx.interior)
	if wind_player:
		var target := -27.0 + clampf(wind_strength - 0.72, 0.0, 0.5) * 10.0
		target -= 8.0 * interior
		if underwater_audio:
			target -= 12.0
		if duck_all:
			target -= 14.0
		wind_player.volume_db = lerpf(wind_player.volume_db, target, k)
	var targets := _wave_targets(listener)
	for i in wave_emitters.size():
		var em: AudioStreamPlayer3D = wave_emitters[i]
		var target2 := float(targets[i])
		if underwater_audio:
			target2 -= 10.0
		if duck_all:
			target2 -= 14.0
		em.volume_db = lerpf(em.volume_db, target2, k)
	if music_player:
		var target3 := -15.0 - 3.0 * interior
		if underwater_audio:
			target3 -= 9.0
		if duck_all:
			target3 -= 8.0
		music_player.volume_db = lerpf(music_player.volume_db, target3, k)

# Musique : sur le web, les 4 pistes de Jules sont servies en fichiers
# separes a cote du jeu (dossier music/) et telechargees en arriere
# plan, une par une. Le pck initial passe ainsi de 29,8 Mo a environ
# 2 Mo, le jeu demarre sans attendre 28 Mo de musique. Les fichiers
# sont strictement les originaux, aucune recompression. Hors web,
# lecture classique depuis res://.
func _play_next_track() -> void:
	if music_tracks.is_empty() or player_is_bot:
		return
	var file_name: String = music_tracks[music_idx % music_tracks.size()]
	music_idx += 1
	if music_cache.has(file_name):
		music_player.stream = music_cache[file_name]
		music_player.play()
		return
	if OS.has_feature("web"):
		var http := HTTPRequest.new()
		http.accept_gzip = false
		add_child(http)
		http.request_completed.connect(
			_on_track_downloaded.bind(file_name, http))
		var err := http.request(_music_url(file_name))
		if err != OK:
			print("[pirates] musique web, requete refusee : ", file_name)
			http.queue_free()
	else:
		var stream: AudioStream = load("res://assets/music/" + file_name)
		if stream:
			music_cache[file_name] = stream
			music_player.stream = stream
			music_player.play()

# HTTPRequest exige une URL absolue : on reconstruit la base depuis
# l'adresse de la page, le jeu marche donc a la racine comme dans un
# sous-dossier (GitHub Pages de projet, par exemple).
func _music_url(file_name: String) -> String:
	var base := ""
	if OS.has_feature("web"):
		base = String(JavaScriptBridge.eval(
			"window.location.origin + window.location.pathname.replace(/[^/]*$/, '')"))
	return base + "music/" + file_name.uri_encode()

func _on_track_downloaded(result: int, code: int, _headers: PackedStringArray,
		body: PackedByteArray, file_name: String, http: HTTPRequest) -> void:
	http.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or body.is_empty():
		print("[pirates] musique web indisponible : ", file_name,
			" code=", code)
		return
	var stream := AudioStreamMP3.new()
	stream.data = body
	music_cache[file_name] = stream
	print("[pirates] musique chargee : ", file_name, " ",
		body.size() / 1024, " Ko")
	if not music_player.playing:
		music_player.stream = stream
		music_player.play()
	# Precharger la piste suivante pendant l'ecoute, sans bloquer.
	var next_name: String = music_tracks[music_idx % music_tracks.size()]
	if not music_cache.has(next_name):
		var http2 := HTTPRequest.new()
		http2.accept_gzip = false
		add_child(http2)
		http2.request_completed.connect(
			_on_track_downloaded.bind(next_name, http2))
		http2.request(_music_url(next_name))

func _synth(kind: String) -> AudioStreamWAV:
	# Procédural, seulement pour les sons sans fichier d'origine : splash, bell, hit.
	var sr := 22050
	var dur: float = {"cannon": 0.7, "splash": 0.5, "bell": 1.2, "hit": 0.3}[kind]
	var frames := int(sr * dur)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var lp := 0.0
	var r := RandomNumberGenerator.new()
	r.seed = 7
	for i in frames:
		var t := float(i) / sr
		var v := 0.0
		match kind:
			"cannon":
				lp += 0.08 * (r.randf_range(-1.0, 1.0) - lp)
				v = (lp * 2.2 + sin(TAU * (90.0 - 60.0 * t) * t) * 0.7) * exp(-t * 7.0)
			"splash":
				lp += 0.35 * (r.randf_range(-1.0, 1.0) - lp)
				v = lp * 1.4 * exp(-t * 6.0) * minf(1.0, t * 30.0)
			"bell":
				v = (sin(TAU * 880.0 * t) * 0.5 + sin(TAU * 1320.0 * t) * 0.25) * exp(-t * 3.0)
			"hit":
				v = (r.randf_range(-1.0, 1.0) * 0.6 + sin(TAU * 180.0 * t) * 0.5) * exp(-t * 18.0)
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = sr
	stream.data = data
	return stream

func _play(name: String, pos: Vector3, vol := -6.0) -> void:
	if player_is_bot:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = sounds[name]
	p.position = pos
	p.volume_db = vol
	p.bus = "SFX"
	# unit_size par son : le defaut 1.0 rendait un canon ennemi a
	# 40 m a -36 dB effectifs, inaudible malgre max_distance 320.
	p.unit_size = float({"cannon": 16.0, "bell": 14.0, "shoot": 10.0,
		"splash": 8.0, "hit": 6.0, "reload": 5.0}.get(name, 8.0))
	p.max_distance = 320.0 if name in ["cannon", "bell"] else 170.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

func _play_ui(name: String) -> void:
	if player_is_bot:
		return
	var p := AudioStreamPlayer.new()
	p.stream = sounds[name]
	p.bus = "SFX"
	p.volume_db = -5.0
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)

func _show_msg(t: String) -> void:
	# Message monde bref : plein 2,6 s puis fondu, jamais permanent.
	if msg_label:
		msg_label.text = t
		msg_label.visible = t != ""
		msg_label.modulate.a = 1.0
		msg_t = 3.4 if t != "" else 0.0

# Banniere score et objectif : seulement quand l'etat de la partie
# change (debut, vol, retour, capture), puis elle s'efface. La pause
# reste l'endroit ou relire score et objectif a tout moment.
func _show_hud_banner(seconds := 4.5) -> void:
	hud_banner_t = maxf(hud_banner_t, seconds)
	marker_flash_t = maxf(marker_flash_t, seconds)

func _objective_key() -> String:
	var mine: Dictionary = logic.flags[0]
	var theirs: Dictionary = logic.flags[1]
	return "%d:%d|%d,%s|%d,%s" % [logic.score[0], logic.score[1],
		mine.carrier, mine.dropped, theirs.carrier, theirs.dropped]


# Detection plateforme : sur le web, un pointeur grossier (mobile,
# tablette) active les controles tactiles et la qualite basse par
# defaut, sauf si Jules a deja choisi une qualite dans les reglages.
# Le parametre ?touch=1 force le mode tactile, utile pour tester.
func _detect_touch_and_quality() -> void:
	var coarse := false
	var forced := false
	if OS.has_feature("web"):
		var js := JavaScriptBridge.get_interface("window")
		if js:
			coarse = bool(JavaScriptBridge.eval(
				"window.matchMedia && window.matchMedia('(pointer: coarse)').matches"))
			forced = bool(JavaScriptBridge.eval(
				"window.location.search.indexOf('touch=1') >= 0"))
	if DisplayServer.is_touchscreen_available() or coarse or forced:
		touch_mode = true
	if touch_mode and not settings_loaded:
		quality_name = "basse"
		dyn_scale = 0.85
	if OS.has_feature("web"):
		print("[pirates] web touch=", touch_mode, " qualite=", quality_name)

func _touch_btn(parent: Control, text: String, pos: Vector2, size: Vector2,
		anchors: int) -> Button:
	var btn := Button.new()
	btn.text = text
	DS.place(btn, anchors, pos, size)
	btn.add_theme_font_size_override("font_size", 19)
	DS.apply_button(btn, "touch")
	parent.add_child(btn)
	touch_buttons[text] = btn
	return btn

# Controles tactiles : joystick a gauche, actions a droite, pause sous
# le HUD sante (pas de collision), objets pour ouvrir la roue au doigt.
# Chrome teck et corail du design system, transparent au repos.
func _build_touch_ui() -> void:
	touch_layer = CanvasLayer.new()
	touch_layer.layer = 4
	add_child(touch_layer)
	touch_root = Control.new()
	touch_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	touch_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	touch_root.visible = false
	touch_layer.add_child(touch_root)
	joy_base = Control.new()
	DS.place(joy_base, Control.PRESET_BOTTOM_LEFT,
		Vector2(36, -216), Vector2(180, 180))
	joy_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var base_panel := Panel.new()
	base_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	var bs := DS.style(DS.HUD_PILL_SOFT, 90, DS.LINE_STRONG, 2, 0, 0)
	base_panel.add_theme_stylebox_override("panel", bs)
	base_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_base.add_child(base_panel)
	joy_knob = Panel.new()
	joy_knob.custom_minimum_size = Vector2(76, 76)
	joy_knob.size = Vector2(76, 76)
	joy_knob.position = Vector2(52, 52)
	var ks := DS.style(Color(DS.CORAL, 0.85), 38, DS.CREAM, 2, 0, 0)
	joy_knob.add_theme_stylebox_override("panel", ks)
	joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_base.add_child(joy_knob)
	touch_root.add_child(joy_base)
	var fire_l := _touch_btn(touch_root, "ACTION", Vector2(-316, -104),
		Vector2(140, 84), Control.PRESET_BOTTOM_RIGHT)
	fire_l.pressed.connect(func() -> void: if fps: fps.interact())
	var fire_r := _touch_btn(touch_root, "TIRER", Vector2(-160, -104),
		Vector2(140, 84), Control.PRESET_BOTTOM_RIGHT)
	fire_r.pressed.connect(func() -> void: if fps: fps.attack())
	var jump := _touch_btn(touch_root, "SAUT", Vector2(-316, -188),
		Vector2(96, 72), Control.PRESET_BOTTOM_RIGHT)
	jump.pressed.connect(func() -> void: if fps: fps.touch_jump = true)
	var arme := _touch_btn(touch_root, "ARME", Vector2(-212, -188),
		Vector2(96, 72), Control.PRESET_BOTTOM_RIGHT)
	arme.pressed.connect(func() -> void:
		if fps:
			var order := ["pistol", "sniper", "saber"]
			var idx := order.find(fps.equipped)
			fps.equip(order[(idx + 1) % order.size()]))
	var objets := _touch_btn(touch_root, "OBJETS", Vector2(-108, -188),
		Vector2(88, 72), Control.PRESET_BOTTOM_RIGHT)
	objets.pressed.connect(func() -> void:
		if fps and fps.wheel:
			fps.wheel.toggle_touch())
	var canon_btn := _touch_btn(touch_root, "CANON G", Vector2(-316, -100),
		Vector2(96, 72), Control.PRESET_BOTTOM_RIGHT)
	canon_btn.pressed.connect(func() -> void:
		if fps and fps.station == "cannon":
			fps.launch_from_cannon())
	var plonger := _touch_btn(touch_root, "PLONGER", Vector2(-212, -100),
		Vector2(96, 72), Control.PRESET_BOTTOM_RIGHT)
	plonger.button_down.connect(func() -> void:
		if fps: fps.touch_dive = true)
	plonger.button_up.connect(func() -> void:
		if fps: fps.touch_dive = false)
	var pause_btn := _touch_btn(touch_root, "II", Vector2(20, 88),
		Vector2(64, 56), Control.PRESET_TOP_LEFT)
	pause_btn.tooltip_text = "Pause"
	pause_btn.pressed.connect(_toggle_pause)

func _refresh_touch_visibility() -> void:
	if touch_root:
		touch_root.visible = touch_mode and game_state == "playing"
	_update_touch_hud()

# Tactile epure : seuls les boutons utiles au contexte, transparents
# au repos, pleins sous le doigt. CANON G et PLONGER ne recouvrent
# plus ACTION et TIRER en permanence.
func _update_touch_hud() -> void:
	if not touch_root:
		return
	# Roue ouverte : les boutons tactiles s'effacent, elle a l'ecran.
	var wheel_open: bool = fps != null and fps.wheel != null \
		and fps.wheel.is_open
	touch_root.visible = touch_mode and game_state == "playing" \
		and not wheel_open
	if not touch_root.visible:
		return
	for btn_name in touch_buttons:
		var btn := touch_buttons[btn_name] as Button
		match String(btn_name):
			"CANON G":
				btn.visible = fps != null and fps.station == "cannon"
			"PLONGER":
				btn.visible = fps != null and fps.mode == "swim"
			_:
				btn.visible = true
		btn.modulate.a = 0.95 if btn.button_pressed else 0.5
	if joy_base:
		joy_base.modulate.a = 0.95 if joy_touch_id != -1 else 0.55

# Resolution dynamique : si le FPS moyen passe sous 45 pendant 2 s,
# on baisse l'echelle de rendu 3D par paliers, on la remonte si le
# jeu tient 58 fps. Le HUD reste net, seule la 3D change.
func _update_dynamic_resolution(dt: float) -> void:
	if player_is_bot or game_state != "playing":
		return
	dyn_timer += dt
	dyn_frames += 1
	if dyn_timer < 1.25:
		return
	var fps := float(dyn_frames) / dyn_timer
	dyn_timer = 0.0
	dyn_frames = 0
	var result: Dictionary = Logic.dynamic_scale_next(
		dyn_scale, fps, dyn_good_windows, quality_dyn_floor)
	dyn_good_windows = int(result.good_windows)
	var next_scale := float(result.scale)
	if absf(next_scale - dyn_scale) < 0.001:
		return
	dyn_scale = next_scale
	get_viewport().scaling_3d_scale = dyn_scale
	print("[pirates] resolution dynamique fps=", snappedf(fps, 0.1),
		" echelle=", dyn_scale)

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	hud_layer = layer
	add_child(layer)
	# Racine plein ecran : sans elle, les ancres des enfants directs
	# d'un CanvasLayer ne se resolvent pas et le HUD part hors ecran.
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud_root)
	var layer_root := hud_root
	# Banniere score et objectif : pastille encre, mais seulement en
	# contexte (voir _show_hud_banner), invisible au repos.
	top_panel = PanelContainer.new()
	DS.place(top_panel, Control.PRESET_CENTER_TOP,
		Vector2(-230, 14), Vector2(460, 92))
	top_panel.add_theme_stylebox_override("panel",
		DS.style(DS.HUD_PILL, 16, DS.LINE, 1, 22, 10))
	top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_panel.modulate.a = 0.0
	top_panel.visible = false
	layer_root.add_child(top_panel)
	var top := VBoxContainer.new()
	top.add_theme_constant_override("separation", 2)
	top_panel.add_child(top)
	score_label = DS.label(top, "", 23, DS.CREAM, HORIZONTAL_ALIGNMENT_CENTER)
	DS.shadowed(score_label)
	objective_label = DS.label(top, "", 16, DS.SAND,
		HORIZONTAL_ALIGNMENT_CENTER)
	DS.shadowed(objective_label)
	context_label = DS.label(top, "", 15, DS.GOLD,
		HORIZONTAL_ALIGNMENT_CENTER)
	DS.shadowed(context_label)
	# Message monde : texte seul, ombre portee, pas de pastille.
	msg_label = DS.hud_label(layer_root, "", 22, DS.CREAM,
		HORIZONTAL_ALIGNMENT_CENTER, false)
	DS.place(msg_label, Control.PRESET_CENTER,
		Vector2(-320, -208), Vector2(640, 40))
	msg_label.visible = false
	# Minimap masquee par defaut : la carte en main (roue Tab) sert a
	# se reperer. Option dans Reglages > Jeu, persistee.
	minimap = Control.new()
	DS.place(minimap, Control.PRESET_TOP_RIGHT,
		Vector2(-148, 18), Vector2(130, 130))
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.modulate.a = 0.9
	minimap.visible = minimap_enabled
	minimap.draw.connect(_draw_minimap)
	layer_root.add_child(minimap)
	# Carte en main enrichie : parchemin lisible seulement quand la
	# carte est levée (roue Tab > Carte, clic droit). Pas de minimap
	# permanente : la croix du coffre vit ici, avec or, renommée et
	# temps restant, lus en contexte.
	map_overlay = Control.new()
	map_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_overlay.visible = false
	map_overlay.draw.connect(_draw_hand_map)
	layer_root.add_child(map_overlay)
	# Fin de partie : meme panneau, meme boutons que les menus.
	end_panel = PanelContainer.new()
	DS.place(end_panel, Control.PRESET_CENTER,
		Vector2(-340, -230), Vector2(680, 460))
	end_panel.add_theme_stylebox_override("panel", DS.panel_style())
	ui_panels.append([end_panel, Vector2(680, 460)])
	end_panel.visible = false
	layer_root.add_child(end_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", DS.SPACE_MD)
	end_panel.add_child(vb)
	DS.label(vb, "FIN DE LA BATAILLE", DS.TEXT_CAPTION, DS.CORAL,
		HORIZONTAL_ALIGNMENT_CENTER)
	end_label = DS.label(vb, "", DS.TEXT_TITLE, DS.CREAM,
		HORIZONTAL_ALIGNMENT_CENTER)
	end_title_label = DS.label(vb, "", DS.TEXT_H1, DS.GOLD,
		HORIZONTAL_ALIGNMENT_CENTER)
	DS.separator(vb)
	end_stats_label = DS.label(vb, "", DS.TEXT_BODY, DS.MUTED,
		HORIZONTAL_ALIGNMENT_CENTER)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)
	DS.button(vb, "Reprendre la mer", _restart, "primary", 22)
	DS.button(vb, "Menu principal", _go_menu, "secondary", 20)
	for team in 2:
		var mk := Label.new()
		mk.add_theme_font_size_override("font_size", 16)
		mk.add_theme_color_override("font_color",
			Color(TEAM_COLORS[team]).lightened(0.3))
		DS.shadowed(mk)
		mk.visible = false
		mk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer_root.add_child(mk)
		flag_markers.append(mk)

# ---------------------------------------------------------------------------
# Passe 9 : menus, reglages persistants, tutoriel, etats de jeu.
# Tout est construit en code, comme le reste. Les reglages vivent dans
# user://pirates_settings.cfg (difficulte, qualite, volumes, tutoriel vu).
# ---------------------------------------------------------------------------

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	settings_loaded = true
	set_difficulty(String(cfg.get_value("jeu", "difficulte", difficulty)))
	quality_name = String(cfg.get_value("video", "qualite", quality_name))
	music_vol = clampf(float(cfg.get_value("audio", "musique", music_vol)), 0.0, 1.0)
	sfx_vol = clampf(float(cfg.get_value("audio", "effets", sfx_vol)), 0.0, 1.0)
	tutorial_seen = bool(cfg.get_value("jeu", "tutoriel_vu", false))
	minimap_enabled = bool(cfg.get_value("jeu", "minimap", false))

func _save_settings() -> void:
	if player_is_bot:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("jeu", "difficulte", difficulty)
	cfg.set_value("jeu", "tutoriel_vu", tutorial_seen)
	cfg.set_value("jeu", "minimap", minimap_enabled)
	cfg.set_value("video", "qualite", quality_name)
	cfg.set_value("audio", "musique", music_vol)
	cfg.set_value("audio", "effets", sfx_vol)
	cfg.save(SETTINGS_PATH)

# Presets qualite : ils pilotent les variables quality_* de la passe 5,
# la subdivision de l'ocean et le MSAA. Appliques a chaud, ocean compris.
func _apply_quality() -> void:
	if quality_name not in ["basse", "normale", "haute"]:
		quality_name = "normale"
	var preset: Dictionary = Logic.quality_preset(quality_name)
	water_subdiv = int(preset.water_subdiv)
	quality_particle_ratio = float(preset.particle_ratio)
	quality_wake_interval = float(preset.wake_interval)
	quality_cloud_coverage = float(preset.cloud_coverage)
	quality_shadow_distance = float(preset.shadow_distance)
	quality_shadow_blur = float(preset.shadow_blur)
	quality_glow_intensity = float(preset.glow)
	quality_vignette = float(preset.vignette)
	quality_fog_end = float(preset.fog_end)
	quality_dyn_floor = float(preset.dyn_floor)
	if dyn_scale < quality_dyn_floor:
		dyn_scale = quality_dyn_floor

func _apply_quality_runtime() -> void:
	_apply_quality()
	if sky_mat:
		sky_mat.set_shader_parameter("cloud_coverage", quality_cloud_coverage)
	if env_ref:
		env_ref.glow_enabled = quality_glow_intensity > 0.01
		env_ref.glow_intensity = quality_glow_intensity
		env_ref.fog_depth_end = quality_fog_end
	if sun_light:
		sun_light.shadow_enabled = quality_shadow_distance > 1.0
		if sun_light.shadow_enabled:
			sun_light.directional_shadow_max_distance = quality_shadow_distance
		sun_light.shadow_blur = quality_shadow_blur
	if vignette_mat:
		vignette_mat.set_shader_parameter("strength", quality_vignette)
	if ocean_mi and ocean_mi.mesh is PlaneMesh:
		var plane := ocean_mi.mesh as PlaneMesh
		if plane.subdivide_width != water_subdiv:
			plane.subdivide_width = water_subdiv
			plane.subdivide_depth = water_subdiv
	var vp := get_viewport()
	if vp:
		var preset: Dictionary = Logic.quality_preset(quality_name)
		match int(preset.msaa):
			0:
				vp.msaa_3d = Viewport.MSAA_DISABLED
			4:
				vp.msaa_3d = Viewport.MSAA_4X
			_:
				vp.msaa_3d = Viewport.MSAA_2X
		vp.scaling_3d_scale = dyn_scale
	var detail_range := float(Logic.quality_preset(quality_name).detail_range)
	for mi in detail_meshes:
		(mi as MeshInstance3D).visibility_range_end = detail_range
		(mi as MeshInstance3D).cast_shadow = \
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON \
			if quality_name == "haute" \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if fps:
		for c in fps.crew:
			for child in (c.node as Node3D).get_children():
				if child is MeshInstance3D:
					(child as MeshInstance3D).visibility_range_end = \
						maxf(detail_range, 180.0) if detail_range > 0.0 else 0.0
	if mer:
		mer.set_quality(quality_name)
	_refresh_option_buttons()

func _apply_audio_volumes() -> void:
	var mi := AudioServer.get_bus_index("Music")
	var si := AudioServer.get_bus_index("SFX")
	if mi >= 0:
		AudioServer.set_bus_volume_db(mi, linear_to_db(maxf(music_vol, 0.001)))
		AudioServer.set_bus_mute(mi, music_vol <= 0.01)
	if si >= 0:
		AudioServer.set_bus_volume_db(si, linear_to_db(maxf(sfx_vol, 0.001)))
		AudioServer.set_bus_mute(si, sfx_vol <= 0.01)

# Menus refondus (docs/UI-REFERENCES.md) : en-tete haut, onglets,
# cartes HEBERGER / REJOINDRE, categories JEU / CONTROLES / AUDIO.
# Tous les etats (normal, hover, pressed, focus, selected, disabled)
# viennent de design.gd.
func _ui_style(bg: Color, radius := 8) -> StyleBoxFlat:
	return DS.style(bg, radius)

func _ui_overlay(layer: CanvasLayer) -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	layer.add_child(root)
	var dim := ColorRect.new()
	dim.color = DS.DIM
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	return root

func _ui_panel(root: Control, size: Vector2) -> VBoxContainer:
	var panel := PanelContainer.new()
	DS.place(panel, Control.PRESET_CENTER, -size / 2.0, size)
	panel.add_theme_stylebox_override("panel", DS.panel_style())
	ui_panels.append([panel, size])
	root.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)
	return vb

func _ui_label(parent: Control, text: String, size: int,
		col := DS.CREAM) -> Label:
	return DS.label(parent, text, size, col, HORIZONTAL_ALIGNMENT_CENTER)

func _ui_button(parent: Control, text: String, action: Callable,
		size := 24, variant := "primary") -> Button:
	return DS.button(parent, text, action, variant, size)

func _option_row(parent: Control, title: String, options: Array,
		store: Dictionary, action: Callable) -> void:
	DS.label(parent, title, DS.TEXT_BODY, DS.MUTED)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	for opt in options:
		var btn := DS.button(row, String(opt).capitalize(),
			action.bind(String(opt)), "option", 19)
		btn.custom_minimum_size = Vector2(104, 46)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.toggle_mode = true
		btn.set_meta("ds_base_text", String(opt).capitalize())
		store[String(opt)] = btn

func _refresh_option_buttons() -> void:
	for key in difficulty_buttons:
		DS.set_selected(difficulty_buttons[key], key == difficulty)
	for key in quality_buttons:
		DS.set_selected(quality_buttons[key], key == quality_name)
	for key in minimap_buttons:
		DS.set_selected(minimap_buttons[key],
			key == ("oui" if minimap_enabled else "non"))

func _screen_layout(root: Control, title: String,
		subtitle := "") -> Array:
	# Refonte : en-tete haut, onglets horizontaux, cartes dessous,
	# pied de page discret. Contenu defilant : aucun texte coupe,
	# meme sur telephone en paysage ou portrait.
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(margin)
	ui_margins.append(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", DS.SPACE_LG)
	col.add_child(head)
	var title_lab := DS.label(head, title, DS.TEXT_TITLE, DS.CREAM)
	title_lab.autowrap_mode = TextServer.AUTOWRAP_OFF
	ui_titles.append(title_lab)
	if subtitle != "":
		var sub := DS.label(head, subtitle, DS.TEXT_SMALL, DS.MUTED,
			HORIZONTAL_ALIGNMENT_RIGHT)
		sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", DS.SPACE_SM)
	col.add_child(nav)
	DS.separator(col)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(scroll)
	var content := MarginContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", DS.SPACE_MD)
	col.add_child(footer)
	ui_footers.append(footer)
	return [nav, content, footer]

func _apply_responsive_ui() -> void:
	# Marges qui bornent le contenu a CONTENT_MAX_W, panneaux bornes
	# a l'ecran, cartes empilees et controles en une colonne si etroit.
	var vp := get_viewport().get_visible_rect().size
	# Etroit = portrait ou quasi carre : le stretch expand garde une
	# largeur logique de 1280, c'est le ratio qui dit la forme reelle.
	var narrow := vp.x < 980.0 or vp.x / maxf(vp.y, 1.0) < 1.15
	var side := clampf((vp.x - float(DS.CONTENT_MAX_W)) / 2.0, 18.0, 260.0)
	var vert := 14.0 if vp.y <= 760.0 else 32.0
	for m in ui_margins:
		(m as MarginContainer).add_theme_constant_override(
			"margin_left", int(side))
		(m as MarginContainer).add_theme_constant_override(
			"margin_right", int(side))
		(m as MarginContainer).add_theme_constant_override(
			"margin_top", int(vert))
		(m as MarginContainer).add_theme_constant_override(
			"margin_bottom", int(vert))
	for t in ui_titles:
		(t as Label).add_theme_font_size_override("font_size",
			34 if narrow else DS.TEXT_TITLE)
	for entry in ui_panels:
		var panel := entry[0] as PanelContainer
		var want := entry[1] as Vector2
		var size := Vector2(minf(want.x, vp.x - 32.0),
			minf(want.y, vp.y - 32.0))
		DS.place(panel, Control.PRESET_CENTER, -size / 2.0, size)
	if menu_cards_box:
		menu_cards_box.vertical = narrow
	for g in ui_controls_grids:
		(g as GridContainer).columns = 1 if narrow else (3 if vp.x >= 1100.0 else 2)
	if pause_controls_grid:
		# Ecran bas : score, objectif et boutons d'abord, rappels en
		# options > controles.
		pause_controls_grid.visible = vp.y >= 600.0
	for f in ui_footers:
		(f as Control).visible = vp.y >= 600.0
	for group in nav_groups:
		for key in nav_groups[group]:
			(nav_groups[group][key] as Button).add_theme_font_size_override(
				"font_size", 17 if narrow else 20)

func _apply_ui_scale() -> void:
	# Telephone : le stretch expand rendrait le texte minuscule en
	# pixels reels. On grossit l'interface, la 3D garde son cadrage.
	if player_is_bot:
		return
	var win := get_window()
	var phys := Vector2(win.size)
	if phys.x <= 0.0:
		return
	var target := 1.0
	if touch_mode and phys.x < 1150.0:
		target = clampf(1150.0 / phys.x, 1.1, 1.7)
	if absf(win.content_scale_factor - target) > 0.01:
		win.content_scale_factor = target
	_apply_responsive_ui.call_deferred()

func _nav_button(parent: Control, text: String, action: Callable,
		group := "", key := "") -> Button:
	var btn := DS.nav_button(parent, text, action)
	if group != "":
		if not nav_groups.has(group):
			nav_groups[group] = {}
		nav_groups[group][key if key != "" else text] = btn
	return btn

func _set_nav_active(group: String, key: String) -> void:
	if not nav_groups.has(group):
		return
	for k in nav_groups[group]:
		DS.set_selected(nav_groups[group][k], k == key)

func _menu_card(parent: Control, title: String, desc: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", DS.card_style())
	parent.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)
	DS.label(vb, title, DS.TEXT_H2, DS.SAND)
	DS.label(vb, desc, DS.TEXT_SMALL, DS.MUTED)
	DS.separator(vb)
	return vb

func _content_card(parent: Control) -> VBoxContainer:
	# Fond encre pour le contenu : contraste garanti sur la scene claire.
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", DS.card_style())
	parent.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)
	return vb

func _controls_grid(parent: Control, rows: Array) -> GridContainer:
	# Touches en pastilles, action a droite : lisible d'un coup d'oeil.
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", DS.SPACE_XL)
	grid.add_theme_constant_override("v_separation", 6)
	ui_controls_grids.append(grid)
	parent.add_child(grid)
	for row in rows:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 12)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cell)
		DS.key_pill(cell, String(row[0]))
		var lab := DS.label(cell, String(row[1]), 17, DS.MUTED)
		lab.custom_minimum_size = Vector2(150, 0)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return grid

func _build_menus() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	# Menu principal, structure d'origine.
	menu_root = _ui_overlay(layer)
	var menu_parts := _screen_layout(menu_root, "PIRATES",
		"Capture le drapeau, à la voile et à pied.")
	var menu_nav: HBoxContainer = menu_parts[0]
	var menu_content: MarginContainer = menu_parts[1]
	_nav_button(menu_nav, "JOUER", func() -> void:
		_set_nav_active("menu", "jouer")
		_play_ui("ui_switch"), "menu", "jouer")
	_nav_button(menu_nav, "OPTIONS", func() -> void:
		_open_settings("menu"), "menu", "options")
	_nav_button(menu_nav, "QUITTER", func() -> void: get_tree().quit(),
		"menu", "quitter")
	var menu_hint := DS.label(menu_parts[2],
		"Tab : roue d'objets · 1 pistolet · 2 Eye of Reach · 3 sabre · Echap : pause",
		DS.TEXT_CAPTION, DS.FAINT)
	menu_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	menu_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_set_nav_active("menu", "jouer")
	var play_hbox := BoxContainer.new()
	play_hbox.add_theme_constant_override("separation", DS.SPACE_LG)
	menu_content.add_child(play_hbox)
	menu_cards_box = play_hbox
	var host_vb := _menu_card(play_hbox, "HÉBERGER EXPÉDITION",
		"Crée un nouveau monde pour ton équipage.")
	DS.line_edit(host_vb, "Graine du monde (optionnel)")
	_option_row(host_vb, "Difficulté des équipages",
		["facile", "normal", "difficile"], difficulty_buttons,
		_on_difficulty_chosen)
	_ui_button(host_vb, "LANCER L'EXPÉDITION", _start_game)
	_ui_button(host_vb, "Tutoriel", _show_tutorial, 19, "secondary")
	var host_spacer := Control.new()
	host_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host_vb.add_child(host_spacer)
	DS.label(host_vb,
		"Expédition solo : capture le drapeau rouge, premier équipage à 3.",
		DS.TEXT_SMALL, DS.FAINT)
	DS.label(host_vb,
		"Butin : la croix de ta carte mène au coffre, livre-le à ton fort, l'or et la renommée font ton titre.",
		DS.TEXT_SMALL, DS.GOLD)
	var join_vb := _menu_card(play_hbox, "REJOINDRE ÉQUIPAGE",
		"Rejoins le serveur d'un capitaine.")
	DS.line_edit(join_vb, "Adresse IP (ex. 192.168.1.5)")
	_ui_button(join_vb, "CONNEXION", func() -> void:
		join_msg.text = "Le multijoueur de la première version n'est pas encore rebranché. Lance une expédition solo, les équipages bots t'attendent."
		_play_ui("ui_switch"), 24, "secondary")
	var join_spacer := Control.new()
	join_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	join_vb.add_child(join_spacer)
	join_msg = DS.label(join_vb, "", DS.TEXT_SMALL, DS.LAGOON)
	# Pause utile : objectif, score et rappels, pas un ecran vide.
	pause_root = _ui_overlay(layer)
	var pause_parts := _screen_layout(pause_root, "PAUSE",
		"La bataille t'attend, capitaine.")
	var pause_nav: HBoxContainer = pause_parts[0]
	var pause_content: MarginContainer = pause_parts[1]
	_nav_button(pause_nav, "REPRENDRE", _toggle_pause, "pause", "reprendre")
	_nav_button(pause_nav, "OPTIONS", func() -> void:
		_open_settings("paused"), "pause", "options")
	_nav_button(pause_nav, "MENU PRINCIPAL", _go_menu, "pause", "menu")
	_nav_button(pause_nav, "QUITTER", func() -> void: get_tree().quit(),
		"pause", "quitter")
	_set_nav_active("pause", "reprendre")
	var pause_vb := _content_card(pause_content)
	pause_vb.add_theme_constant_override("separation", DS.SPACE_MD)
	DS.label(pause_vb, "Bataille en cours", DS.TEXT_H1, DS.CREAM)
	pause_info_label = DS.label(pause_vb, "", DS.TEXT_BODY, DS.MUTED)
	DS.separator(pause_vb)
	pause_controls_grid = _controls_grid(pause_vb, [
		["ZQSD", "Marcher"], ["Souris", "Regarder"],
		["F", "Interagir"], ["Tab", "Roue d'objets"],
		["1 · 2 · 3", "Pistolet · Eye of Reach · sabre"],
		["Echap", "Reprendre"]])
	var pause_spacer := Control.new()
	pause_spacer.custom_minimum_size = Vector2(0, DS.SPACE_MD)
	pause_vb.add_child(pause_spacer)
	_ui_button(pause_vb, "Reprendre la bataille", _toggle_pause, 21)
	_ui_button(pause_vb, "Recommencer la bataille", _restart, 20, "secondary")
	# Options, categories d'origine, libelles en francais.
	settings_root = _ui_overlay(layer)
	var opt_parts := _screen_layout(settings_root, "OPTIONS",
		"Réglages gardés sur cet appareil.")
	var opt_nav: HBoxContainer = opt_parts[0]
	var opt_content: MarginContainer = opt_parts[1]
	_nav_button(opt_nav, "JEU", func() -> void:
		_show_settings_panel("jeu"), "options", "jeu")
	_nav_button(opt_nav, "CONTRÔLES", func() -> void:
		_show_settings_panel("controles"), "options", "controles")
	_nav_button(opt_nav, "AUDIO", func() -> void:
		_show_settings_panel("audio"), "options", "audio")
	_nav_button(opt_nav, "RETOUR", _close_settings, "options", "retour")
	_set_nav_active("options", "jeu")
	var gameplay_vb := _content_card(opt_content)
	settings_panels["jeu"] = gameplay_vb.get_parent()
	DS.label(gameplay_vb, "Paramètres de jeu", DS.TEXT_H1, DS.CREAM)
	var fov_parts := DS.slider(gameplay_vb, "Champ de vision", 60.0, 100.0,
		1.0, SettingsManager.fov,
		func(v: float) -> String: return "%d°" % int(v))
	fov_slider = fov_parts[0]
	slider_values["fov"] = fov_parts[1]
	fov_slider.value_changed.connect(func(v: float) -> void:
		SettingsManager.set_fov(v)
		SettingsManager.save_settings())
	var sens_parts := DS.slider(gameplay_vb, "Sensibilité souris", 0.0005,
		0.005, 0.0001, SettingsManager.mouse_sensitivity,
		func(v: float) -> String: return "%.1f" % (v * 1000.0))
	sens_slider = sens_parts[0]
	slider_values["sens"] = sens_parts[1]
	sens_slider.value_changed.connect(func(v: float) -> void:
		SettingsManager.set_sensitivity(v)
		SettingsManager.save_settings())
	_option_row(gameplay_vb, "Qualité graphique",
		["basse", "normale", "haute"], quality_buttons, _on_quality_chosen)
	DS.label(gameplay_vb,
		"La qualité basse allège l'eau et les ombres, utile sur mobile.",
		DS.TEXT_SMALL, DS.FAINT)
	_option_row(gameplay_vb, "Minimap en jeu",
		["non", "oui"], minimap_buttons, _on_minimap_chosen)
	DS.label(gameplay_vb,
		"Masquée par défaut : carte en main (roue Tab) et pause donnent score et objectif.",
		DS.TEXT_SMALL, DS.FAINT)
	var controls_vb := _content_card(opt_content)
	controls_vb.get_parent().visible = false
	settings_panels["controles"] = controls_vb.get_parent()
	DS.label(controls_vb, "Contrôles", DS.TEXT_H1, DS.CREAM)
	_controls_grid(controls_vb, [
		["Z · Q · S · D", "Marcher"], ["Souris", "Regarder"],
		["Maj", "Courir"], ["Espace", "Sauter"],
		["Ctrl", "S'accroupir"], ["F", "Interagir"],
		["Tab (maintenir)", "Roue d'objets"], ["1", "Pistolet"],
		["2", "Eye of Reach"], ["3", "Sabre"],
		["Clic droit", "Viser"], ["R", "Recharger"],
		["B", "Manger une banane"], ["X", "Ranger l'objet"],
		["Echap", "Pause"]])
	DS.label(controls_vb, "Au tactile", DS.TEXT_H2, DS.CREAM)
	_controls_grid(controls_vb, [
		["Joystick", "Marcher"], ["Glisser", "Caméra"],
		["ACTION", "Interagir"], ["TIRER", "Tirer"],
		["OBJETS", "Roue d'objets"], ["II", "Pause"]])
	var audio_vb := _content_card(opt_content)
	audio_vb.get_parent().visible = false
	settings_panels["audio"] = audio_vb.get_parent()
	DS.label(audio_vb, "Audio", DS.TEXT_H1, DS.CREAM)
	var pct := func(v: float) -> String: return "%d %%" % int(round(v * 100.0))
	var master_parts := DS.slider(audio_vb, "Volume principal", 0.0, 1.0,
		0.01, SettingsManager.master_volume, pct)
	master_slider = master_parts[0]
	slider_values["master"] = master_parts[1]
	master_slider.value_changed.connect(func(v: float) -> void:
		SettingsManager.set_volume("Master", v)
		SettingsManager.save_settings())
	var music_parts := DS.slider(audio_vb, "Volume musique", 0.0, 1.0,
		0.01, music_vol, pct)
	music_slider = music_parts[0]
	slider_values["musique"] = music_parts[1]
	music_slider.value_changed.connect(_on_music_volume)
	var sfx_parts := DS.slider(audio_vb, "Volume effets", 0.0, 1.0,
		0.01, sfx_vol, pct)
	sfx_slider = sfx_parts[0]
	slider_values["effets"] = sfx_parts[1]
	sfx_slider.value_changed.connect(_on_sfx_volume)
	# Tutoriel coherent avec les menus : progression, titre, actions.
	tutorial_root = _ui_overlay(layer)
	var tv := _ui_panel(tutorial_root, Vector2(640, 540))
	DS.label(tv, "TUTORIEL", DS.TEXT_CAPTION, DS.CORAL,
		HORIZONTAL_ALIGNMENT_CENTER)
	tutorial_title = DS.label(tv, "", 34, DS.CREAM,
		HORIZONTAL_ALIGNMENT_CENTER)
	tutorial_progress = ProgressBar.new()
	tutorial_progress.min_value = 0
	tutorial_progress.max_value = TUTORIAL_STEPS.size()
	tutorial_progress.custom_minimum_size = Vector2(0, 8)
	DS.progress(tutorial_progress, DS.CORAL)
	tv.add_child(tutorial_progress)
	tutorial_label = DS.label(tv, "", 19, DS.MUTED)
	tutorial_label.custom_minimum_size = Vector2(0, 190)
	tutorial_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tutorial_next_btn = _ui_button(tv, "Suivant", _tutorial_next)
	tutorial_skip_btn = _ui_button(tv, "Passer le tutoriel",
		_tutorial_done, 19, "ghost")
	_refresh_option_buttons()
	get_viewport().size_changed.connect(_apply_ui_scale)
	_apply_ui_scale()
	_apply_responsive_ui()

func _show_settings_panel(panel_name: String) -> void:
	for key in settings_panels:
		(settings_panels[key] as Control).visible = key == panel_name
	_set_nav_active("options", panel_name)
	if settings_root.visible and nav_groups.has("options") \
			and nav_groups["options"].has(panel_name):
		(nav_groups["options"][panel_name] as Button).grab_focus()
	_play_ui("ui_switch")


func _on_difficulty_chosen(name: String) -> void:
	set_difficulty(name)
	_refresh_option_buttons()
	_save_settings()
	_play_ui("ui_switch")

func _on_quality_chosen(name: String) -> void:
	quality_name = name
	_apply_quality_runtime()
	_save_settings()
	_play_ui("ui_switch")

func _on_minimap_chosen(name: String) -> void:
	minimap_enabled = name == "oui"
	if minimap:
		minimap.visible = minimap_enabled
		if minimap_enabled:
			minimap.queue_redraw()
	_refresh_option_buttons()
	_save_settings()
	_play_ui("ui_switch")

func _on_music_volume(v: float) -> void:
	music_vol = v
	SettingsManager.set_volume("Music", v)
	SettingsManager.save_settings()
	_apply_audio_volumes()
	_save_settings()

func _on_sfx_volume(v: float) -> void:
	sfx_vol = v
	SettingsManager.set_volume("SFX", v)
	SettingsManager.save_settings()
	_apply_audio_volumes()
	_save_settings()

func _refresh_hud_visibility() -> void:
	if hud_layer:
		hud_layer.visible = game_state == "playing" or game_state == "ended"
	if game_state == "ended":
		hud_banner_t = 0.0
		msg_t = 0.0
		if top_panel:
			top_panel.visible = false
		if msg_label:
			msg_label.visible = false
	if fps and fps.prompt_label and game_state != "playing":
		fps.prompt_label.visible = false
	_refresh_touch_visibility()

func _hide_menus() -> void:
	for r in [menu_root, pause_root, settings_root, tutorial_root]:
		if r:
			(r as Control).visible = false

func _show_menu() -> void:
	game_state = "menu"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hide_menus()
	end_panel.visible = false
	menu_root.visible = true
	_refresh_hud_visibility()
	_refresh_option_buttons()
	if nav_groups.has("menu"):
		(nav_groups["menu"]["jouer"] as Button).grab_focus()

func _go_menu() -> void:
	_restart()
	_show_menu()

func _start_game() -> void:
	_play_ui("ui_open")
	if not tutorial_seen:
		_show_tutorial()
		return
	# Le menu fait tourner le cycle en fond, la partie part le matin.
	day_phase = DAY_START_PHASE
	_update_sky(0.0)
	_hide_menus()
	game_state = "playing"
	if not touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_refresh_hud_visibility()
	_show_hud_banner(6.0)

func _toggle_pause() -> void:
	if game_state == "playing":
		game_state = "paused"
		_set_nav_active("pause", "reprendre")
		if pause_info_label and ships.size() > 0:
			pause_info_label.text = "Score : violets %d, rouges %d.\n%s\n%s" % [
				logic.score[0], logic.score[1], _objective_text(ships[0]),
				renommee.context_line(logic.score)]
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_hide_menus()
		pause_root.visible = true
		_refresh_hud_visibility()
		if nav_groups.has("pause"):
			(nav_groups["pause"]["reprendre"] as Button).grab_focus()
		_play_ui("ui_open")
	elif game_state == "paused":
		game_state = "playing"
		if not touch_mode:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_hide_menus()
		_refresh_hud_visibility()
		_play_ui("ui_switch")

func _open_settings(from: String) -> void:
	settings_from = from
	_hide_menus()
	settings_root.visible = true
	if hud_layer:
		hud_layer.visible = false
	music_slider.set_value_no_signal(music_vol)
	sfx_slider.set_value_no_signal(sfx_vol)
	if slider_values.has("musique"):
		slider_values["musique"].text = "%d %%" % int(round(music_vol * 100.0))
	if slider_values.has("effets"):
		slider_values["effets"].text = "%d %%" % int(round(sfx_vol * 100.0))
	_show_settings_panel("jeu")
	_refresh_option_buttons()
	if nav_groups.has("options"):
		(nav_groups["options"]["jeu"] as Button).grab_focus()
	_play_ui("ui_switch")

func _close_settings() -> void:
	_hide_menus()
	if settings_from == "paused":
		game_state = "paused"
		pause_root.visible = true
		_set_nav_active("pause", "reprendre")
	else:
		game_state = "menu"
		menu_root.visible = true
		_set_nav_active("menu", "jouer")
	_play_ui("ui_switch")

func _show_tutorial() -> void:
	game_state = "tutorial"
	tutorial_step = 0
	_hide_menus()
	tutorial_root.visible = true
	_refresh_hud_visibility()
	tutorial_next_btn.grab_focus()
	_tutorial_refresh()
	_play_ui("ui_open")

func _tutorial_refresh() -> void:
	var step: Array = TUTORIAL_STEPS[tutorial_step]
	tutorial_title.text = String(step[0])
	tutorial_label.text = String(step[1])
	if tutorial_progress:
		tutorial_progress.value = tutorial_step + 1
	if tutorial_next_btn:
		tutorial_next_btn.text = "Commencer" \
			if tutorial_step >= TUTORIAL_STEPS.size() - 1 else "Suivant"

func _tutorial_next() -> void:
	tutorial_step += 1
	if tutorial_step >= TUTORIAL_STEPS.size():
		_tutorial_done()
		return
	_tutorial_refresh()
	_play_ui("ui_switch")

func _tutorial_done() -> void:
	tutorial_seen = true
	_save_settings()
	day_phase = DAY_START_PHASE
	_update_sky(0.0)
	_hide_menus()
	game_state = "playing"
	_refresh_hud_visibility()
	_show_hud_banner(6.0)
	_play_ui("ui_open")

# Camera de menu : orbite lente au-dessus de la baie, navires a flot.
func _menu_camera(dt: float) -> void:
	time += dt
	_update_sky(dt)
	_update_wind()
	if water_mat:
		water_mat.set_shader_parameter("wave_time", time)
	for ship in ships:
		var node := ship.node as Node3D
		node.position = Vector3(ship.pos.x,
			wave_height(ship.pos, time) * 0.85, ship.pos.y)
		node.rotation = Vector3(0.0, -ship.heading, sin(time * 0.7 + float(ship.id)) * 0.02)
	var center := Vector3(-40.0, 0.0, 0.0)
	var a := time * 0.045
	cam.position = center + Vector3(sin(a) * 175.0, 62.0, cos(a) * 175.0)
	cam.look_at(Vector3(30.0, 8.0, 0.0), Vector3.UP)
	if minimap and minimap.visible:
		minimap.queue_redraw()

# Objectif courant, une phrase, toujours à jour.
func _objective_text(player: Dictionary) -> String:
	if butin:
		var butin_objective: String = butin.objective_override()
		if butin_objective != "":
			return butin_objective
	var mine: Dictionary = logic.flags[0]
	var theirs: Dictionary = logic.flags[1]
	if theirs.carrier == player.id:
		if mine.carrier == -1 and not mine.dropped:
			return "Tu portes le drapeau rouge : cap sur ton fort violet !"
		return "Tu portes le drapeau rouge, mais le tien n'est pas à la maison."
	if mine.carrier != -1 and mine.carrier != player.id:
		return "Ton drapeau est volé : intercepte le porteur rouge !"
	if mine.dropped:
		return "Ton drapeau est à la mer : touche-le pour le rendre au fort."
	if theirs.dropped:
		return "Le drapeau rouge est à la mer : ramasse-le !"
	if theirs.carrier != -1:
		return "Un allie porte le drapeau rouge : escorte-le."
	return "Objectif : voler le drapeau rouge, à %d m." % int(player.pos.distance_to(theirs.pos))

# Marqueurs ecran pour les drapeaux hors champ : un losange colore
# au bord, sans pastille. Distance seulement a moins de 140 m ou
# juste apres un evenement de drapeau, opacite selon la distance.
# Drapeau visible dans le monde : pas de marqueur, le monde parle.
func _update_flag_markers(player: Dictionary) -> void:
	var vp_size := get_viewport().get_visible_rect().size
	for team in 2:
		var mk := flag_markers[team] as Label
		var f: Dictionary = logic.flags[team]
		var world := Vector3(f.pos.x, 16.0, f.pos.y)
		var dist := int(player.pos.distance_to(f.pos))
		var behind := cam.is_position_behind(world)
		var sp := cam.unproject_position(world)
		var margin := 70.0
		var on_screen := not behind and sp.x > margin and sp.x < vp_size.x - margin \
			and sp.y > margin and sp.y < vp_size.y - margin
		if on_screen or game_state != "playing":
			mk.visible = false
			continue
		if team == 0 and f.carrier == -1 and not f.dropped:
			mk.visible = false
			continue
		if behind:
			sp = Vector2(vp_size.x - sp.x, vp_size.y - 40.0)
		var show_dist := dist < 140 or marker_flash_t > 0.0
		mk.text = "◆ %d m" % dist if show_dist else "◆"
		mk.reset_size()
		mk.position = Vector2(
			clampf(sp.x - mk.size.x / 2.0, 10.0, vp_size.x - mk.size.x - 10.0),
			clampf(sp.y - mk.size.y / 2.0, 56.0, vp_size.y - mk.size.y - 56.0))
		if marker_flash_t > 0.0 or dist < 140:
			mk.modulate.a = 0.95
		elif dist < 260:
			mk.modulate.a = 0.6
		else:
			mk.modulate.a = 0.42
		mk.visible = true

func _draw_minimap() -> void:
	var c := minimap.size / 2
	var scale_f := minimap.size.x / (WORLD * 1.05)
	minimap.draw_circle(c, c.x, DS.HUD_PILL)
	for ring in [0.33, 0.66, 0.98]:
		minimap.draw_arc(c, c.x * ring, 0, TAU, 48, Color(DS.MUTED, 0.18), 1.0)
	minimap.draw_arc(c, c.x - 1, 0, TAU, 48, DS.GOLD, 2.0)
	minimap.draw_string(ThemeDB.fallback_font, c + Vector2(-4, -c.x + 16), "N",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, DS.SAND)
	for isl in islands:
		if isl.has("outline"):
			var poly := PackedVector2Array()
			for pt in isl.outline:
				poly.append(c + (isl.pos + pt) * scale_f)
			minimap.draw_colored_polygon(poly, DS.GOLD)
			var loop := poly.duplicate()
			loop.append(poly[0])
			minimap.draw_polyline(loop, Color(DS.GOLD, 0.55), 1.0)
		else:
			minimap.draw_circle(c + isl.pos * scale_f,
				maxf(2.0, isl.r * scale_f), DS.GOLD)
	for team in 2:
		var bp: Vector2 = c + bases[team] * scale_f
		minimap.draw_rect(Rect2(bp - Vector2(6, 6), Vector2(12, 12)), TEAM_COLORS[team])
		minimap.draw_rect(Rect2(bp - Vector2(6, 6), Vector2(12, 12)), Color.WHITE, false, 1.2)
	var wv := wind_vector()
	var w_from := c - wv * (c.x - 14.0)
	var w_to := c + wv * (c.x - 14.0)
	minimap.draw_line(w_from, w_to, Color(DS.CYAN, 0.55), 2.0)
	minimap.draw_circle(w_from, 4.0, Color(DS.CYAN, 0.9))
	for ship in ships:
		if ship.sinking > 0.0:
			continue
		var sp: Vector2 = c + ship.pos * scale_f
		var fwd := Vector2(sin(ship.heading), -cos(ship.heading))
		var wedge := PackedVector2Array([
			sp + fwd * 7.0, sp + fwd.rotated(2.5) * 4.5, sp + fwd.rotated(-2.5) * 4.5])
		minimap.draw_colored_polygon(wedge, TEAM_COLORS[ship.team])
		if ship.player:
			minimap.draw_arc(sp, 8.0, 0, TAU, 24, Color.WHITE, 1.6)
	# Coffre visé : croix rouge, comme sur la carte en main.
	if ships.size() > 0:
		var target: Dictionary = renommee.chest_target(ships[0].pos)
		if not target.is_empty():
			var xp: Vector2 = c + target.pos * scale_f
			minimap.draw_line(xp + Vector2(-5, -5), xp + Vector2(5, 5),
				Color(0.92, 0.30, 0.24), 2.4)
			minimap.draw_line(xp + Vector2(5, -5), xp + Vector2(-5, 5),
				Color(0.92, 0.30, 0.24), 2.4)
	# Drapeaux : losange plein, anneau pulsant si porte, croix si à la mer.
	for team in 2:
		var f: Dictionary = logic.flags[team]
		var fp: Vector2 = c + f.pos * scale_f
		var diamond := PackedVector2Array([
			fp + Vector2(0, -7), fp + Vector2(5, 0), fp + Vector2(0, 7), fp + Vector2(-5, 0)])
		minimap.draw_colored_polygon(diamond, TEAM_COLORS[team])
		minimap.draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]),
			Color.WHITE, 1.4)
		if f.carrier != -1:
			var pulse := 10.0 + sin(time * 5.0) * 2.5
			minimap.draw_arc(fp, pulse, 0, TAU, 28, Color(TEAM_COLORS[team], 0.85), 2.0)
		elif f.dropped:
			minimap.draw_line(fp + Vector2(-6, -6), fp + Vector2(6, 6), Color.WHITE, 2.0)
			minimap.draw_line(fp + Vector2(6, -6), fp + Vector2(-6, 6), Color.WHITE, 2.0)

# ---------------------------------------------------------------------------
# Update « Butin et renommée » : hooks minimaux vers renommee.gd.
# Le bloc butin (coffres physiques) branche ici, sans toucher au HUD :
#   butin_clear_chests() retire les rumeurs par défaut, puis
#   butin_register_chest(id, pos, valeur, marque) par coffre actif,
#   butin_deliver_chest(team, id) à la livraison au fort (bannière),
#   butin_add_gold(team, montant, renommee) pour tout autre gain.
# ---------------------------------------------------------------------------

func butin_clear_chests() -> void:
	renommee.clear_chests()


func butin_register_chest(id: String, pos: Vector2, value := 100,
		marked := false, active := true) -> void:
	renommee.register_chest(id, pos, value, marked, active)


# Secret de mer vivante livre au fort violet : or et renommee par
# la meme voie que les coffres (butin_add_gold), jamais un second
# compteur d'equipe. Renommee d'un secret : 10 + valeur / 20,
# moins qu'un coffre (25 + valeur / 20), c'est un bonus.
func _on_secret_delivered(_kind: String, value: int,
		_total_secrets: int) -> void:
	butin_add_gold(0, value, 10 + value / 20)


func butin_add_gold(team: int, amount: int, renown_gain := 0) -> void:
	renommee.add_gold(team, amount, renown_gain)
	_show_hud_banner(3.5)


# Comptabilite seule : or et renommee, une seule fois par coffre.
# La presentation (message selon la source, pieces, gerbe) reste au
# bloc butin, qui appelle ce hook a la livraison physique.
func butin_deliver_chest(team: int, id: String) -> Dictionary:
	var detail: Dictionary = renommee.deliver_chest(team, id)
	if detail.is_empty():
		return detail
	_show_hud_banner(4.5)
	return detail


# Capture comptée : renommée d'équipe, puis fin si 3 captures.
func renommee_on_capture(team: int) -> void:
	renommee.on_capture(team)
	_show_hud_banner(4.5)
	if logic.winner != -1 and game_state == "playing":
		_finish_match(logic.winner, "captures")


# Fin de manche unique : 3 captures, ou temps écoulé aux points
# combinés (captures pondérées + or), égalité dite proprement.
# Titre gagné selon la renommée du joueur, persistance locale.
func _finish_match(winner: int, by: String) -> void:
	if game_state != "playing":
		return
	renommee.finish(winner, by)
	var persist: Dictionary = {"best_title": renommee.best_title(),
		"lifetime_gold": renommee.lifetime_gold, "new_best": false} \
		if player_is_bot else renommee.commit_persistence(0)
	if winner == Renommee.TIE:
		end_label.text = "Égalité, la mer n'a pas tranché."
		end_label.add_theme_color_override("font_color", DS.CREAM)
	elif by == "temps":
		end_label.text = "Temps écoulé : les %s gagnent aux points." % \
			TEAM_NAMES[winner].to_lower()
		end_label.add_theme_color_override("font_color",
			DS.CYAN if winner == 0 else DS.RED)
	else:
		end_label.text = "Victoire des %s !" % TEAM_NAMES[winner].to_lower()
		end_label.add_theme_color_override("font_color",
			DS.CYAN if winner == 0 else DS.RED)
	var title: String = Renommee.title_for(renommee.renown[0])
	end_title_label.text = "Titre gagné : %s · renommée %d" % [
		title, renommee.renown[0]]
	if bool(persist.new_best):
		end_title_label.text += " · nouveau meilleur titre"
	var mins := int(match_time) / 60
	var secs := int(match_time) % 60
	var acc := 0
	if stat_shots > 0:
		acc = int(100.0 * float(stat_hits) / float(maxi(1, stat_shots * 3)))
	var lines: Array = renommee.end_lines(logic.score)
	end_stats_label.text = "%s\n%s\nBataille de %d min %02d s · difficulté %s\nTes bordées : %d · impacts : %d (%d %%) · navires coulés par toi : %d\nMeilleur titre : %s · or total livré : %d" % [
		lines[0], lines[1], mins, secs, difficulty,
		stat_shots, stat_hits, acc, stat_sunk,
		String(persist.best_title), int(persist.lifetime_gold)]
	end_panel.visible = true
	if map_overlay:
		map_overlay.visible = false
	game_state = "ended"
	_refresh_hud_visibility()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_play_ui("ui_open")


# Carte en main : parchemin centré, îles sable, forts, drapeaux,
# navire du joueur, croix rouge du coffre visé, pied or, renommée
# et temps restant. Nord en haut, comme la minimap optionnelle.
func _draw_hand_map() -> void:
	var vp := map_overlay.size
	var side := minf(vp.x, vp.y) * 0.78
	var rect := Rect2((vp - Vector2(side, side)) / 2.0, Vector2(side, side))
	var parchment := Color(0.93, 0.85, 0.66, 0.96)
	var ink := Color(0.23, 0.16, 0.10)
	map_overlay.draw_rect(rect.grow(6), Color(0.35, 0.24, 0.14, 0.95))
	map_overlay.draw_rect(rect, parchment)
	map_overlay.draw_rect(rect, ink, false, 2.0)
	var head_h := 44.0
	var foot_h := 58.0
	var plot := Rect2(rect.position + Vector2(18, head_h),
		Vector2(side - 36, side - head_h - foot_h))
	var sea := Color(0.62, 0.78, 0.80)
	map_overlay.draw_rect(plot, sea)
	map_overlay.draw_rect(plot, ink, false, 1.5)
	var scale_f := plot.size.x / (WORLD * 1.02)
	var c := plot.get_center()
	var font := ThemeDB.fallback_font
	map_overlay.draw_string(font, rect.position + Vector2(22, 30), "CARTE",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 24, ink)
	map_overlay.draw_string(font,
		rect.position + Vector2(side - 52, 30), "N",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 24, ink)
	map_overlay.draw_line(rect.position + Vector2(side - 44, 36),
		rect.position + Vector2(side - 44, head_h + 14), ink, 2.0)
	for isl in islands:
		if isl.has("outline"):
			var poly := PackedVector2Array()
			for pt in isl.outline:
				poly.append(c + (isl.pos + pt) * scale_f)
			map_overlay.draw_colored_polygon(poly,
				Color(0.85, 0.74, 0.50))
			var loop := poly.duplicate()
			loop.append(poly[0])
			map_overlay.draw_polyline(loop, Color(ink, 0.55), 1.2)
		else:
			var ip: Vector2 = c + isl.pos * scale_f
			map_overlay.draw_circle(ip, maxf(4.0, isl.r * scale_f),
				Color(0.85, 0.74, 0.50))
	for team in 2:
		var bp: Vector2 = c + bases[team] * scale_f
		map_overlay.draw_rect(Rect2(bp - Vector2(8, 8), Vector2(16, 16)),
			TEAM_COLORS[team])
		map_overlay.draw_rect(Rect2(bp - Vector2(8, 8), Vector2(16, 16)),
			ink, false, 1.6)
		var f: Dictionary = logic.flags[team]
		var fp: Vector2 = c + f.pos * scale_f
		var diamond := PackedVector2Array([fp + Vector2(0, -8),
			fp + Vector2(6, 0), fp + Vector2(0, 8), fp + Vector2(-6, 0)])
		map_overlay.draw_colored_polygon(diamond, TEAM_COLORS[team])
		map_overlay.draw_polyline(PackedVector2Array([diamond[0],
			diamond[1], diamond[2], diamond[3], diamond[0]]), ink, 1.4)
	# Croix du coffre : marqué d'abord, sinon actif le plus proche.
	var player: Dictionary = ships[0]
	var target: Dictionary = renommee.chest_target(player.pos)
	var foot_y := rect.position.y + side - foot_h + 24.0
	if target.is_empty():
		map_overlay.draw_string(font, Vector2(rect.position.x + 22, foot_y),
			"Aucun coffre signalé.", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)
	else:
		var xp: Vector2 = c + target.pos * scale_f
		var pulse := 15.0 + sin(time * 4.0) * 3.0
		map_overlay.draw_arc(xp, pulse, 0, TAU, 32,
			Color(0.78, 0.14, 0.10, 0.8), 2.0)
		map_overlay.draw_line(xp + Vector2(-11, -11), xp + Vector2(11, 11),
			Color(0.78, 0.14, 0.10), 5.0)
		map_overlay.draw_line(xp + Vector2(11, -11), xp + Vector2(-11, 11),
			Color(0.78, 0.14, 0.10), 5.0)
		var label := "Coffre %s à %d m · environ %d or" % [
			"marqué" if target.marked else "le plus proche",
			int(target.dist), int(target.value)]
		map_overlay.draw_string(font, Vector2(rect.position.x + 22, foot_y),
			label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)
	# Navire du joueur, cap lu d'un coup d'œil.
	var sp: Vector2 = c + player.pos * scale_f
	var fwd := Vector2(sin(player.heading), -cos(player.heading))
	var wedge := PackedVector2Array([sp + fwd * 11.0,
		sp + fwd.rotated(2.5) * 7.0, sp + fwd.rotated(-2.5) * 7.0])
	map_overlay.draw_colored_polygon(wedge, Color.WHITE)
	map_overlay.draw_polyline(PackedVector2Array([wedge[0], wedge[1],
		wedge[2], wedge[0]]), ink, 1.6)
	# Pied : or, renommée, titre en cours, temps restant. Le minuteur
	# ne vit que sur la carte et en dernière minute de manche.
	var foot2 := "Or %d : %d · Renommée %d : %d · %s · reste %s" % [
		renommee.gold[0], renommee.gold[1], renommee.renown[0],
		renommee.renown[1], Renommee.title_for(renommee.renown[0]),
		Renommee.format_clock(renommee.time_left())]
	map_overlay.draw_string(font, Vector2(rect.position.x + 22, foot_y + 26),
		foot2, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(ink, 0.85))

func _restart() -> void:
	logic = Logic.new(bases)
	renommee.reset_match()
	if mer:
		mer.reset_match()
	match_time = 0.0
	day_phase = DAY_START_PHASE
	_update_sky(0.0)
	stat_shots = 0
	stat_hits = 0
	stat_sunk = 0
	_hide_menus()
	game_state = "playing"
	for ship in ships:
		_reset_ship(ship)
		ship.sail_amount = 0.0 if ship.player else 1.0
		ship.anchored = bool(ship.player)
	if fps:
		fps.reset_player()
		fps.reset_crew()
	if butin:
		butin.reset()
	if not touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	for b in balls:
		(b.node as Node).queue_free()
	balls.clear()
	end_panel.visible = false
	_play_ui("ui_open")
	_show_msg("Nouvelle bataille !")
	_show_hud_banner(5.0)

func _unhandled_input(event: InputEvent) -> void:
	if fps and fps.handle_input(event):
		return
	# Premier contact tactile : on bascule en mode tactile, meme sur
	# un appareil non detecte au demarrage.
	if event is InputEventScreenTouch and not touch_mode:
		touch_mode = true
		_refresh_touch_visibility()
	if game_state == "playing" and touch_mode:
		_handle_touch_event(event)
	if event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_ESCAPE or event.keycode == KEY_P):
		if game_state == "playing" or game_state == "paused":
			_toggle_pause()
		return
	if game_state != "playing":
		return
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		cam_yaw -= event.relative.x * 0.005
		cam_pitch = clampf(cam_pitch + event.relative.y * 0.004, 0.12, 1.15)
	if event is InputEventKey and event.pressed and event.keycode == KEY_R:
		_restart()
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_dist_target = clampf(cam_dist_target - 5.0, 26.0, 82.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist_target = clampf(cam_dist_target + 5.0, 26.0, 82.0)


# Joystick (zone bas gauche), camera (glisser ailleurs), zoom pince.
# Les boutons sont des Control, ils consomment leurs propres touches
# avant _unhandled_input.
func _handle_touch_event(event: InputEvent) -> void:
	var vp := get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			var joy_center := Vector2(126, vp.y - 126)
			if joy_touch_id == -1 and t.position.distance_to(joy_center) < 150.0:
				joy_touch_id = t.index
				_update_joystick(t.position, joy_center)
			elif cam_touch_id == -1:
				cam_touch_id = t.index
				cam_touch_last = t.position
		else:
			if t.index == joy_touch_id:
				joy_touch_id = -1
				joy_value = Vector2.ZERO
				if joy_knob:
					joy_knob.position = Vector2(52, 52)
			if t.index == cam_touch_id:
				cam_touch_id = -1
				pinch_dist = 0.0
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == joy_touch_id:
			_update_joystick(d.position, Vector2(126, vp.y - 126))
		elif d.index == cam_touch_id:
			if fps:
				fps.yaw -= d.relative.x * 0.006
				fps.pitch = clampf(fps.pitch - d.relative.y * 0.005, -1.35, 1.35)
			cam_touch_last = d.position
	# Pince : deux doigts hors joystick, distance entre les contacts.
	if joy_touch_id == -1:
		# On suit le second doigt via les evenements drag d'un
		# index different de celui de la camera.
		if event is InputEventScreenDrag and cam_touch_id != -1 \
				and (event as InputEventScreenDrag).index != cam_touch_id:
			var other := (event as InputEventScreenDrag).position
			var dist := other.distance_to(cam_touch_last)
			if pinch_dist > 0.0 and dist > 0.0:
				cam_dist_target = clampf(
					cam_dist_target * pinch_dist / dist, 26.0, 82.0)
			pinch_dist = dist

func _update_joystick(pos: Vector2, center: Vector2) -> void:
	var delta := pos - center
	if delta.length() > 62.0:
		delta = delta.normalized() * 62.0
	joy_value = delta / 62.0
	if joy_knob:
		joy_knob.position = Vector2(52, 52) + delta

# Recul puis rentree des canons : rentree rapide a l'impact du tir,
# ressortie lente qui se termine avec le rechargement du bord.
func _update_cannons(ship: Dictionary) -> void:
	if bool(ship.get("cannons_rest", false)) \
			and float(ship.recoil_t[-1.0]) > Logic.RELOAD_TIME \
			and float(ship.recoil_t[1.0]) > Logic.RELOAD_TIME:
		return
	ship.cannons_rest = float(ship.recoil_t[-1.0]) > Logic.RELOAD_TIME \
		and float(ship.recoil_t[1.0]) > Logic.RELOAD_TIME
	for side in [-1.0, 1.0]:
		var t: float = ship.recoil_t[side]
		var k := 0.0
		if t < 0.12:
			k = t / 0.12
		elif t < Logic.RELOAD_TIME:
			var u := (t - 0.12) / (Logic.RELOAD_TIME - 0.12)
			k = 1.0 - u * u * (3.0 - 2.0 * u)
		for c in ship.cannons[side]:
			var bbase: Vector3 = c.get("barrel_base", Vector3(side * 3.45, 3.58, c.gz))
			var cbase: Vector3 = c.get("carriage_base", Vector3(side * 2.75, 3.22, c.gz))
			(c.barrel as Node3D).position = bbase + Vector3(-side * 0.62 * k, 0.05 * k, 0)
			(c.carriage as Node3D).position = cbase + Vector3(-side * 0.42 * k, 0, 0)

func _muzzle_smoke(pos: Vector3, dir: Vector2) -> void:
	if player_is_bot:
		return
	var p := GPUParticles3D.new()
	p.amount = maxi(3, int(round(9.0 * quality_particle_ratio)))
	p.lifetime = 1.7
	p.one_shot = true
	p.explosiveness = 0.9
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-34, -12, -34), Vector3(68, 44, 68))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(dir.x, 0.22, dir.y).normalized()
	pm.spread = 17.0
	pm.initial_velocity_min = 4.5
	pm.initial_velocity_max = 8.5
	pm.gravity = Vector3(0, 0.85, 0)
	pm.damping_min = 1.1
	pm.damping_max = 1.8
	pm.scale_min = 0.8
	pm.scale_max = 1.9
	pm.color = Color(0.88, 0.87, 0.84, 0.85)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.8))
	ramp.set_color(1, Color(1, 1, 1, 0.0))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(2.3, 2.3)
	var qm := StandardMaterial3D.new()
	qm.albedo_texture = _soft_texture()
	qm.albedo_color = Color(0.88, 0.87, 0.84, 0.85)
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = qm
	p.draw_pass_1 = quad
	p.position = pos
	add_child(p)
	p.emitting = true
	get_tree().create_timer(2.1).timeout.connect(p.queue_free)

func _ball_trail() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(6, int(round(26.0 * quality_particle_ratio)))
	p.lifetime = 0.38
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-20, -10, -20), Vector3(40, 30, 40))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.15
	pm.initial_velocity_max = 0.55
	pm.gravity = Vector3(0, 0.4, 0)
	pm.scale_min = 0.35
	pm.scale_max = 0.8
	pm.color = Color(0.92, 0.90, 0.85, 0.55)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(DS.CREAM, 0.65))
	ramp.set_color(1, Color(1, 1, 1, 0.0))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.85, 0.85)
	var qm := StandardMaterial3D.new()
	qm.albedo_texture = _soft_texture()
	qm.albedo_color = Color(0.92, 0.90, 0.85, 0.55)
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = qm
	p.draw_pass_1 = quad
	return p

# aim_angle : traverse des canons (bots, borne a 0.42 rad), 0 pour le
# joueur qui vise en manoeuvrant. Dispersion par boulet : faible pour
# le joueur, selon l'adresse pour les bots.
func _fire(ship: Dictionary, side: float, aim_angle := 0.0) -> void:
	if ship.reload[side] > 0.0 or ship.sinking > 0.0:
		return
	ship.reload[side] = Logic.RELOAD_TIME * (1.0 if ship.player else Logic.BOT_RELOAD_FACTOR)
	if ship.player:
		stat_shots += 1
	ship.recoil_t[side] = 0.0
	ship.cannons_rest = false
	var fwd := Vector2(sin(ship.heading), -cos(ship.heading))
	var right := Vector2(-fwd.y, fwd.x)
	var beam: Vector2 = right * side
	var diff_spread: float = 1.0 if ship.player else float(ship_params(ship).spread)
	var spread: float = (0.010 if ship.player else Logic.aim_spread_rad(ship.skill)) * diff_spread
	var vy_spread: float = (0.8 if ship.player else 1.1) * diff_spread
	for i in 3:
		var origin: Vector2 = ship.pos + beam * Logic.BALL_ORIGIN_X + fwd * (3.5 - i * 3.5)
		var node := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.42
		sph.height = 0.84
		sph.material = mat(Color(0.08, 0.08, 0.09), 0.45, 0.7)
		node.mesh = sph
		node.position = Vector3(origin.x, Logic.BALL_ORIGIN_Y, origin.y)
		var trail: GPUParticles3D = null
		if not player_is_bot:
			trail = _ball_trail()
			node.add_child(trail)
		add_child(node)
		var dir: Vector2 = beam.rotated(aim_angle + rng.randfn(0.0, spread))
		var vel: Vector2 = dir * Logic.BALL_SPEED + fwd * ship.speed * 0.6
		balls.append({"node": node, "trail": trail,
			"vel": Vector3(vel.x, Logic.BALL_VY + rng.randfn(0.0, vy_spread), vel.y),
			"team": ship.team, "owner": ship.id, "life": 2.6})
		_muzzle_smoke(Vector3(origin.x, 3.35, origin.y) + Vector3(beam.x, 0, beam.y) * 1.6, beam)
	_play("cannon", Vector3(ship.pos.x, 3, ship.pos.y), -4.0)
	if ship.player:
		add_cam_shake(0.16)
		# Son de rechargement cale pour finir avec la jauge du bord.
		var at := Vector3(ship.pos.x, 3, ship.pos.y)
		get_tree().create_timer(Logic.RELOAD_TIME - 0.55).timeout.connect(
			func() -> void: _play("reload", at, -10.0))
	_burst(Vector3(ship.pos.x, 3.2, ship.pos.y) + Vector3(beam.x, 0, beam.y) * 5.0, Color(1.0, 0.72, 0.35), 12, 6.0)

func _burst(pos: Vector3, color: Color, amount: int, speed: float) -> void:
	if player_is_bot:
		return
	var p := GPUParticles3D.new()
	p.amount = maxi(3, int(round(float(amount) * quality_particle_ratio)))
	p.lifetime = 0.9
	p.one_shot = true
	p.explosiveness = 0.92
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 65.0
	pm.initial_velocity_min = speed * 0.5
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0, -9.0, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	pm.color = color
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0.95))
	ramp.set_color(1, Color(1, 1, 1, 0.0))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.9, 0.9)
	var qm := StandardMaterial3D.new()
	qm.albedo_texture = _soft_texture()
	qm.albedo_color = color
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = qm
	p.draw_pass_1 = quad
	p.position = pos
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.4).timeout.connect(p.queue_free)

# Degats localises : zone decidee par Logic.hit_zone. Coque pleine,
# barre a la poupe (gouvernail lent 5 s), voiles en hauteur (vitesse
# reduite, toile dechiree via le shader).
func _damage(ship: Dictionary, zone: String, at: Vector3, owner_id: int) -> void:
	if ship.sinking > 0.0 or zone == "":
		return
	var dmg: Dictionary = Logic.damage_for_zone(zone)
	if owner_id == 0 and not ship.player:
		stat_hits += 1
	ship.hp -= float(dmg.hull)
	ship.sail_hp = maxf(0.0, ship.sail_hp - float(dmg.sail))
	if zone == "rudder":
		ship.rudder_timer = Logic.RUDDER_TIME
		if ship.player:
			_show_msg("Barre touchée ! Gouvernail lent.")
	elif zone == "sails" and ship.player and ship.sail_hp < 55.0:
		_show_msg("Voiles déchirées ! Vitesse réduite.")
	if ship.player:
		add_cam_shake(0.55 if zone == "hull" else 0.42)
	elif owner_id == 0:
		add_cam_shake(0.12)
	# Impact coque : eclats de bois. Voiles : toile pale. Barre : sombre.
	var col := Color(0.95, 0.55, 0.25)
	if zone == "sails":
		col = Color(0.93, 0.87, 0.74)
	elif zone == "rudder":
		col = Color(0.45, 0.32, 0.20)
	_burst(at, col, 16, 8.0)
	_play("hit", at, -8.0)
	if ship.hp <= 0.0:
		if owner_id == 0 and not ship.player:
			stat_sunk += 1
		ship.sinking = 0.001
		ship.respawn = Logic.RESPAWN_TIME if ship.player and not player_is_bot \
			else Logic.BOT_RESPAWN_TIME
		if logic.drop_flag(ship.id, ship.pos):
			_show_msg("Le drapeau %s est à la mer !" % TEAM_NAMES[1 - ship.team].to_lower())
		_show_msg("Tu coules un navire !" if ship.team == 1 else "L'ennemi coule un navire !")

# Passe 8 : reattribution des roles a intervalle regulier (reaction
# selon la difficulte), logique pure dans Logic.assign_roles.
func _refresh_roles() -> void:
	# Objectif secondaire equilibrage : les vrais coffres actifs,
	# points d'approche en eau libre, maudit jamais propose aux bots.
	loot_points = butin.loot_points() if butin else []
	var info: Array = []
	for s in ships:
		info.append({"id": s.id, "team": s.team, "pos": s.pos, "hp": s.hp,
			"sail_hp": s.sail_hp, "repairing": s.repairing,
			"sinking": s.sinking,
			"human": bool(s.player) and not player_is_bot})
	var ally: Dictionary = difficulty_params_for_team(0)
	var enemy: Dictionary = difficulty_params_for_team(1)
	var roles: Dictionary = Logic.assign_roles(info, logic.flags, bases,
		float(ally.flee_hp), float(ally.aggression),
		[float(ally.flee_hp), float(enemy.flee_hp)],
		[float(ally.aggression), float(enemy.aggression)],
		loot_points)
	for s in ships:
		if roles.has(s.id):
			s.role = roles[s.id]
	# Le bloc butin garde un seul chasseur par equipe : si un navire
	# chasse deja (cible ou coffre a bord), le role butin d'un
	# coequipier redevient attaquant au lieu de detourner deux coques.
	for s in ships:
		if String(s.role) != "butin":
			continue
		for other in ships:
			if other.id != s.id and other.team == s.team \
					and (other.has("butin_cible")
					or other.has("butin_coffre")):
				s.role = "attaquant"
				break

func _nearest_enemy(ship: Dictionary, max_dist: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for other in ships:
		if other.team == ship.team or other.sinking > 0.0:
			continue
		var d: float = ship.pos.distance_to(other.pos)
		if d < best_d:
			best_d = d
			best = other
	return best

# Station de bordée : les canons tirent par le travers, donc un bot
# qui vise la position de sa cible la poursuit par la poupe ou la
# charge de face, sans jamais presenter son bord. A portee, on vise
# un poste parallele a la cible, decale sur le bord ou l'on se trouve
# deja (ou selon le slot pour repartir les deux intercepteurs).
func _broadside_target(ship: Dictionary, enemy: Dictionary) -> Vector2:
	var dist: float = ship.pos.distance_to(enemy.pos)
	if dist > 105.0:
		return enemy.pos + enemy.vel * 1.2
	var efwd := Vector2(sin(enemy.heading), -cos(enemy.heading))
	var eright := Vector2(-efwd.y, efwd.x)
	var side := signf((ship.pos - enemy.pos).dot(eright))
	if side == 0.0:
		side = 1.0 if int(ship.id) % 2 == 0 else -1.0
	return enemy.pos + eright * side * 36.0 + efwd * 16.0 + enemy.vel * 0.7

func _bot_target(ship: Dictionary) -> Vector2:
	if butin:
		var override: Dictionary = butin.bot_target_override(ship)
		if bool(override.active):
			return override.pos
	var team: int = ship.team
	var dir_home := 1.0 if team == 0 else -1.0
	var enemy_flag: Dictionary = logic.flags[1 - team]
	var own_flag: Dictionary = logic.flags[team]
	var slot := float(ship.id % 3) - 1.0
	match String(ship.role):
		"porteur":
			if int(own_flag.carrier) != -1 or bool(own_flag.dropped):
				# Double prise : on tient une patrouille avancee
				# devant le fort, cible mobile et atteignable, au
				# lieu de camper a la base en reparation.
				var hold: Vector2 = bases[team] + Vector2(dir_home * 80.0,
					float(ship.get("patrol_side", 1.0)) * 46.0)
				if ship.pos.distance_to(hold) < 18.0:
					ship.patrol_side = -float(ship.get("patrol_side", 1.0))
					hold.y = bases[team].y + float(ship.patrol_side) * 46.0
				return hold
			# Viser le centre du fort : le score se declenche a 52,
			# un point d'arrivee decale faisait orbiter le porteur.
			return bases[team]
		"reparation":
			# Dans l'anneau de reparation : stop, on repare.
			if ship.pos.distance_to(bases[team]) < 56.0:
				return ship.pos
			return bases[team] + Vector2(dir_home * 44.0, slot * 18.0)
		"intercepteur":
			if own_flag.carrier != -1:
				var thief: Dictionary = ships[own_flag.carrier]
				return _broadside_target(ship, thief)
			return own_flag.pos
		"retour":
			return own_flag.pos
		"escorte":
			if enemy_flag.carrier != -1:
				var carrier: Dictionary = ships[enemy_flag.carrier]
				# Menace proche du porteur : s'interposer.
				var threat := _nearest_enemy(carrier, 66.0)
				if not threat.is_empty():
					return _broadside_target(ship, threat)
				# Sinon station derriere-laterale du porteur.
				return carrier.pos + Vector2(-dir_home * 26.0, slot * 22.0)
			return bases[team] + Vector2(dir_home * 55.0, slot * 30.0)
		"abordage":
			# Epingler le defenseur ennemi le plus proche de son fort
			# en station de bordée, l'attaquant court le drapeau.
			var pinned: Dictionary = {}
			var pinned_d := 150.0
			for other in ships:
				if other.team == team or other.sinking > 0.0:
					continue
				var dd: float = other.pos.distance_to(bases[1 - team])
				if dd < pinned_d:
					pinned_d = dd
					pinned = other
			if not pinned.is_empty():
				return _broadside_target(ship, pinned)
			return bases[1 - team] + Vector2(-dir_home * 62.0, slot * 34.0)
		"butin":
			var best_loot: Dictionary = {}
			var best_loot_d := 1.0e9
			for loot in loot_points:
				if bool(loot.get("taken", false)):
					continue
				var dd2: float = ship.pos.distance_to(loot.pos)
				if dd2 < best_loot_d:
					best_loot_d = dd2
					best_loot = loot
			if not best_loot.is_empty():
				return best_loot.pos
			return enemy_flag.pos
		"defenseur":
			# Ennemi proche du fort ou du drapeau : le charger.
			var threat := _nearest_enemy(ship, 104.0)
			if not threat.is_empty() \
					and threat.pos.distance_to(bases[team]) < 102.0:
				return _broadside_target(ship, threat)
			var patrol: Vector2 = bases[team] + Vector2(dir_home * 58.0,
				float(ship.get("patrol_side", 1.0)) * 52.0)
			if ship.pos.distance_to(patrol) < 17.0:
				ship.patrol_side = -float(ship.get("patrol_side", 1.0))
				patrol.y = bases[team].y + float(ship.patrol_side) * 52.0
			return patrol
		_:  # attaquant
			if enemy_flag.dropped:
				return enemy_flag.pos
			if enemy_flag.carrier != -1:
				# Le porteur allie rentre, l'attaquant couvre le retour
				# par le couloir oppose a l'escorte, et engage en
				# bordée toute menace proche du porteur.
				var carrier: Dictionary = ships[enemy_flag.carrier]
				var cover_threat := _nearest_enemy(carrier, 78.0)
				if not cover_threat.is_empty() \
						and ship.pos.distance_to(cover_threat.pos) < 105.0:
					return _broadside_target(ship, cover_threat)
				return carrier.pos + Vector2(-dir_home * 10.0, -slot * 34.0)
			# Couloirs d'approche differents selon le slot : nord,
			# centre, sud. Pas tous sur le meme point.
			var approach: Vector2 = enemy_flag.pos \
				+ Vector2(-dir_home * 16.0, slot * 30.0)
			if ship.pos.distance_to(enemy_flag.pos) < 85.0:
				# Cap direct sur le drapeau : la prise se fait a 40,
				# un point decale de 16 faisait rater la prise.
				return enemy_flag.pos
			return approach

func _steer(ship: Dictionary, target: Vector2, dt: float, max_speed: float) -> void:
	var to: Vector2 = target - ship.pos
	# Arrivee : on coupe l'erre au lieu d'orbiter le point cible en
	# demi-tours lents (reparation, attente du porteur a la base).
	if to.length() < 7.0:
		ship.speed = move_toward(ship.speed, 0.0, 2.4 * dt)
		ship.turn_rate = move_toward(ship.turn_rate, 0.0, 1.5 * dt)
		return
	# Evitement des iles, borne et directionnel. Avant equilibrage :
	# repulsion de (r + 30 - dist) * 3.4 dans toutes les directions,
	# soit jusqu'a 102 m de vecteur parasite, plus que le vecteur
	# cible pres d'un fort : les bots orbitaient les iles a moins de
	# 2 m/s la moitie du temps en simulation. Ici : seulement les
	# iles devant ou tres proches, poussee plafonnee, et aucune
	# repulsion de l'ile qui contient la cible (drapeau, base),
	# la collision de coque garde le dernier mot a r + 5.
	var to_dir := to.normalized()
	for isl in islands:
		if target.distance_to(isl.pos) < float(isl.r) + 16.0:
			continue
		var d: Vector2 = ship.pos - isl.pos
		var dist := d.length()
		var clear := dist - (float(isl.r) + 6.0)
		if clear >= 20.0 or dist <= 0.1:
			continue
		var ahead: float = (-d / dist).dot(to_dir)
		if ahead < 0.15 and clear > 4.0:
			continue
		var push: float = minf((20.0 - clear) * 2.1, 42.0)
		var tangent := Vector2(-d.y, d.x).normalized()
		if tangent.dot(to) < 0.0:
			tangent = -tangent
		to += d.normalized() * push + tangent * push * 0.9
	# Bordures du monde : repulsion douce vers l'interieur.
	var margin := WORLD - 75.0
	if absf(ship.pos.x) > margin:
		to.x -= signf(ship.pos.x) * (absf(ship.pos.x) - margin) * 4.0
	if absf(ship.pos.y) > margin:
		to.y -= signf(ship.pos.y) * (absf(ship.pos.y) - margin) * 4.0
	var desired := atan2(to.x, -to.y)
	# Passe 6 : les bots subissent le vent. Cible face au vent : ils
	# tirent des bords en zigzag au lieu de ramer droit dans le vent.
	ship.tack_timer -= dt
	if Logic.point_of_sail(desired, wind_to) < 0.72:
		if ship.tack_timer <= 0.0:
			ship.tack_side = -ship.tack_side
			ship.tack_timer = randf_range(9.0, 15.0)
		desired += ship.tack_side * 0.82
	var diff := Logic.angle_diff(desired, ship.heading)
	# Inertie de barre, comme le joueur, mais franche : un bot qui
	# vire ne doit pas ramper pendant tout le demi-tour.
	var want_turn := clampf(diff * 1.7, -0.85, 0.85) * Logic.rudder_turn_factor(ship.rudder_timer)
	ship.turn_rate = move_toward(ship.turn_rate, want_turn, 2.2 * dt)
	ship.heading += ship.turn_rate * dt * clampf(absf(ship.speed) / 8.0 + 0.55, 0.55, 1.15)
	var throttle := clampf(1.0 - absf(diff) * 0.30, 0.50, 1.0)
	var target_speed := max_speed * throttle * Logic.wind_factor(ship.heading, wind_to) * wind_strength
	var rate := 5.0 if target_speed > ship.speed else 3.2
	ship.speed = move_toward(ship.speed, target_speed, rate * dt)

func _update_wind() -> void:
	var wt := time + wind_phase
	# Le vent vire lentement sur 360 degres (periode ~28 min) : avant,
	# il soufflait toujours vers l'est et favorisait structurellement
	# l'attaque violette (mesure en simulation passe 8).
	wind_to = PI / 2.0 + wt * 0.0037 + sin(wt * 0.011) * 0.35
	wind_strength = clampf(0.98 + sin(wt * 0.017 + 0.6) * 0.14 + sin(wt * 0.0051) * 0.10, 0.72, 1.22)

func wind_vector() -> Vector2:
	return Vector2(sin(wind_to), -cos(wind_to))

# Tremblement camera prepare pour la passe 7 (impacts, abordages).
func add_cam_shake(amount: float) -> void:
	cam_shake = clampf(cam_shake + amount, 0.0, 1.2)

# Ruban d'ecume : points de poupe echantillonnes, largeur qui grandit,
# alpha qui fond avec l'age, hauteur sur la houle visible.
func _update_wake(ship: Dictionary, dt: float) -> void:
	var points: Array = ship.wake_points
	ship.wake_timer -= dt
	ship.wake_mesh_timer -= dt
	var fwd := Vector2(sin(ship.heading), -cos(ship.heading))
	if ship.wake_timer <= 0.0 and absf(ship.speed) > 2.5 and ship.sinking == 0.0:
		ship.wake_timer = 0.14
		var stern: Vector2 = ship.pos - fwd * 6.0
		points.push_front({"pos": stern, "right": Vector2(-fwd.y, fwd.x),
			"age": 0.0, "strength": clampf(absf(ship.speed) / 20.0, 0.25, 1.0), "jitter": randf_range(0.82, 1.18)})
	for i in range(points.size() - 1, -1, -1):
		points[i].age += dt
		if points[i].age > 3.6:
			points.remove_at(i)
	var node := ship.wake_node as MeshInstance3D
	if points.size() < 2:
		node.visible = false
		return
	node.visible = true
	if float(ship.wake_mesh_timer) > 0.0:
		return
	ship.wake_mesh_timer = quality_wake_interval
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	for i in points.size() - 1:
		var quad: Array = []
		for pt in [points[i], points[i + 1]]:
			var age_f: float = clampf(pt.age / 3.6, 0.0, 1.0)
			var half_w := lerpf(1.7, 6.2, pow(age_f, 0.7)) * (0.55 + 0.45 * float(pt.strength)) * float(pt.get("jitter", 1.0))
			var alpha := (1.0 - age_f) * 0.55 * float(pt.strength)
			var center: Vector2 = pt.pos
			var right: Vector2 = pt.right
			var y := wave_height(center, time) + 0.16
			quad.append([
				[Vector3(center.x - right.x * half_w, y, center.y - right.y * half_w), Vector2(0, age_f), alpha],
				[Vector3(center.x + right.x * half_w, y, center.y + right.y * half_w), Vector2(1, age_f), alpha],
			])
		for idx in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
			var v: Array = quad[idx[0]][idx[1]]
			verts.append(v[0])
			uvs.append(v[1])
			colors.append(Color(1, 1, 1, v[2]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ship.wake_mesh as ArrayMesh
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

func _process(dt: float) -> void:
	_update_underwater(dt)
	if game_state == "paused":
		_update_ambience(dt, true)
		if fps and fps.has_method("stop_loop_audio"):
			fps.stop_loop_audio()
		return
	if game_state == "menu" or game_state == "ended":
		_menu_camera(dt)
		_update_ambience(dt)
		if fps and fps.has_method("stop_loop_audio"):
			fps.stop_loop_audio()
		return
	if game_state == "tutorial":
		_menu_camera(dt * 0.35)
		_update_ambience(dt)
		if fps and fps.has_method("stop_loop_audio"):
			fps.stop_loop_audio()
		return
	_update_ambience(dt)
	match_time += dt
	time += dt
	for home in logic.tick_flags(dt):
		_show_msg("Drapeau %s rentré à son fort." % TEAM_NAMES[home].to_lower())
		_play("bell", Vector3(bases[home].x, 8, bases[home].y), -6.0)
	match renommee.check_clock(match_time):
		"derniere_minute":
			if not player_is_bot:
				_show_msg("Dernière minute : les points vont décider.")
				_show_hud_banner(6.0)
		"temps":
			_finish_match(renommee.decide(logic.score), "temps")
			return
	_update_dynamic_resolution(dt)
	if not player_is_bot:
		# Pas fixe de 0,1 s avant : à 24 fps le cycle perdait 20 %
		# du temps réel (dépassement jeté à chaque mise à jour).
		# Accumulateur : on avance du temps réellement écoulé.
		# dt = 0 force l'application (scripts de capture).
		sky_timer += dt
		if sky_timer >= 0.1 or dt == 0.0:
			_update_sky(sky_timer)
			sky_timer = 0.0
	_update_wind()
	if wake_mat and not player_is_bot:
		wake_mat.set_shader_parameter("wake_time", time)
	if water_mat and not player_is_bot:
		water_mat.set_shader_parameter("wave_time", time)
		for i in ships.size():
			var ship: Dictionary = ships[i]
			water_ship_data[i] = Vector4(ship.pos.x, ship.pos.y,
				ship.heading, ship.speed if ship.sinking == 0.0 else 0.0)
		water_mat.set_shader_parameter("ships", water_ship_data)
	var player: Dictionary = ships[0]
	for ship in ships:
		for side in [-1.0, 1.0]:
			ship.reload[side] = maxf(0.0, ship.reload[side] - dt)
			ship.recoil_t[side] += dt
		ship.rudder_timer = maxf(0.0, ship.rudder_timer - dt)
		_update_cannons(ship)
		if ship.sinking > 0.0:
			ship.sinking += dt
			ship.respawn -= dt
			var n := ship.node as Node3D
			n.position.y = -ship.sinking * 2.4
			n.rotation.z = ship.sinking * 0.22
			if ship.respawn <= 0.0:
				n.rotation.z = 0.0
				_reset_ship(ship)
			continue
		if ship.player and fps:
			fps.ship_control(ship, dt)
		else:
			ship.role_timer -= dt
			if ship.role_timer <= 0.0:
				ship.role_timer = float(ship_params(ship).decision)
				_refresh_roles()
			var bot_speed: float = 23.5 * ship.skill * float(ship_params(ship).speed) \
				* Logic.sail_speed_factor(ship.sail_hp) \
				* clampf(1.0 - float(ship.get("water", 0.0)) / 260.0, 0.55, 1.0)
			if String(ship.role) == "porteur":
				bot_speed *= 1.12
			if butin:
				bot_speed *= butin.ship_speed_factor(ship)
			_steer(ship, _bot_target(ship), dt, bot_speed)
			# Tir : cible prioritaire au travers, a portee, sans ile
			# entre les deux. Porteur ennemi d'abord, puis coque basse,
			# puis distance. Traverse bornee, dispersion selon adresse
			# et difficulte, cadence de decision selon reaction.
			var fwd := Vector2(sin(ship.heading), -cos(ship.heading))
			var right := Vector2(-fwd.y, fwd.x)
			var best: Dictionary = {}
			var best_score := -1.0e9
			var best_side := 1.0
			for other in ships:
				if other.team == ship.team or other.sinking > 0.0:
					continue
				var rel: Vector2 = other.pos - ship.pos
				var dist := rel.length()
				if dist >= Logic.CANNON_RANGE or dist <= 14.0:
					continue
				var side_dot := rel.normalized().dot(right)
				if absf(side_dot) <= 0.78:
					continue
				if Logic.segment_blocked(ship.pos, other.pos, islands):
					continue
				var score: float = -dist + (100.0 - other.hp) * 0.6
				if logic.flags[ship.team].carrier == other.id:
					score += 120.0
				if score > best_score:
					best_score = score
					best = other
					best_side = signf(side_dot)
			if not best.is_empty() and rng.randf() < dt * 1.25 * ship.skill \
					* float(difficulty_params().reaction) \
					* float(difficulty_params().aggression):
				var rel2: Vector2 = best.pos - ship.pos
				var aim := clampf((right * best_side).angle_to(rel2.normalized()), -0.42, 0.42)
				# Anticipation simple : viser devant la cible.
				aim -= clampf(best.vel.dot(fwd) / Logic.BALL_SPEED, -0.18, 0.18) * best_side
				_fire(ship, best_side, clampf(aim, -0.46, 0.46))
		var fwd2 := Vector2(sin(ship.heading), -cos(ship.heading))
		var right_pre := Vector2(-fwd2.y, fwd2.x)
		var leeway := wind_vector().dot(right_pre) * wind_strength * 0.85 * clampf(absf(ship.speed) / 19.0, 0.0, 1.0)
		ship.vel = fwd2 * ship.speed + right_pre * leeway
		ship.pos += ship.vel * dt
		ship.pos.x = clampf(ship.pos.x, -WORLD, WORLD)
		ship.pos.y = clampf(ship.pos.y, -WORLD, WORLD)
		for isl in islands:
			var d: Vector2 = ship.pos - isl.pos
			var min_d: float = isl.r + 5.0
			if d.length() < min_d and d.length() > 0.01:
				ship.pos = isl.pos + d.normalized() * min_d
				ship.speed *= pow(0.40, dt)
		# Quais et bouees : les coques ne les traversent plus.
		for ob in ship_obstacles:
			var oc := _collider_center(ob, ship.pos)
			var od: Vector2 = ship.pos - oc
			var omin: float = float(ob.r) + 4.5
			if od.length() < omin and od.length() > 0.01:
				ship.pos = oc + od.normalized() * omin
				ship.speed *= pow(0.45, dt)
		# Separation douce entre coques : pas de fusion de navires.
		for other in ships:
			if other.id <= ship.id or other.sinking > 0.0:
				continue
			var sd: Vector2 = other.pos - ship.pos
			var sdist := sd.length()
			if sdist < 12.0 and sdist > 0.01:
				var push := sd / sdist * (12.0 - sdist) * 0.5
				ship.pos -= push
				other.pos += push
				ship.speed *= pow(0.80, dt)
				other.speed *= pow(0.80, dt)
		# CTF interactions
		for home in 2:
			var f: Dictionary = logic.flags[home]
			if ship.player and fps:
				continue
			if f.carrier == -1 and ship.pos.distance_to(f.pos) < Logic.FLAG_TOUCH_RADIUS:
				var ev: String = logic.touch_flag(ship.id, ship.team, home)
				if ev == "pickup":
					_show_msg("%s le drapeau %s !" % ["Tu prends" if ship.player else "Les " + TEAM_NAMES[ship.team].to_lower() + " prennent", TEAM_NAMES[home].to_lower()])
					_play("bell", Vector3(ship.pos.x, 6, ship.pos.y), -5.0)
					if ship.player:
						_play_ui("ui_switch")
				elif ev == "return":
					_show_msg("Drapeau %s rendu à sa base." % TEAM_NAMES[home].to_lower())
		if not (ship.player and fps) and ship.pos.distance_to(bases[ship.team]) < Logic.SCORE_RADIUS and logic.try_score(ship.id, ship.team):
			_show_msg("Capture pour les %s ! %d : %d" % [TEAM_NAMES[ship.team].to_lower(), logic.score[0], logic.score[1]])
			_play("bell", Vector3(ship.pos.x, 8, ship.pos.y), -2.0)
			_burst(Vector3(bases[ship.team].x, 14, bases[ship.team].y), TEAM_COLORS[ship.team], 60, 13.0)
			renommee_on_capture(ship.team)
		# Reparation a la base d'origine : coque et voiles remontent,
		# barre reparee plus vite. Pas de touche dediee, pas d'abordage.
		# Pas de reparation a la base pour le porteur : sinon un
		# porteur bloque par la double prise se regenere plus vite
		# qu'un intercepteur seul ne peut le couler.
		ship.repairing = ship.pos.distance_to(bases[ship.team]) < Logic.REPAIR_RADIUS \
			and (ship.hp < 100.0 or ship.sail_hp < 100.0) \
			and not logic.is_carrier(ship.id)
		if ship.repairing:
			ship.hp = minf(100.0, ship.hp + Logic.REPAIR_HULL_RATE * dt)
			ship.sail_hp = minf(100.0, ship.sail_hp + Logic.REPAIR_SAIL_RATE * dt)
			ship.rudder_timer = maxf(0.0, ship.rudder_timer - dt * 2.0)
		# Etats visuels de degats : fumee des 70 % de coque, feu sous
		# 38 %, voiles dechirees selon sail_hp.
		(ship.smoke as GPUParticles3D).amount_ratio = \
			clampf((70.0 - ship.hp) / 55.0, 0.0, 1.0) * quality_particle_ratio
		(ship.fire as GPUParticles3D).amount_ratio = \
			clampf((38.0 - ship.hp) / 30.0, 0.0, 1.0) * quality_particle_ratio
		(ship.sail_mat as ShaderMaterial).set_shader_parameter(
			"damage", 1.0 - ship.sail_hp / 100.0)
		# Sync node : flottaison sur la houle de Gerstner visible,
		# tangage et roulis deduits de la pente locale (amortis).
		var node := ship.node as Node3D
		var slope := wave_slope(ship.pos, time)
		var right2 := Vector2(-fwd2.y, fwd2.x)
		var pitch := clampf(atan(slope.dot(fwd2)) * 0.75, -0.09, 0.09)
		var roll := clampf(atan(slope.dot(right2)) * 0.75, -0.10, 0.10)
		# Gite : poussee laterale du vent (plus fort au travers) et
		# inclinaison dans le virage, lissee pour le poids du navire.
		var lateral := wind_vector().dot(right2)
		var heel_target := clampf(-lateral * wind_strength * 0.13 * clampf(absf(ship.speed) / 16.0, 0.0, 1.0)
			- ship.turn_rate * clampf(ship.speed, 0.0, 24.0) * 0.0035, -0.20, 0.20)
		# Gite de detresse : coque percee, le navire penche et s'enfonce.
		if ship.hp < 55.0:
			heel_target += ship.distress_side * (55.0 - ship.hp) / 55.0 * 0.10
		ship.heel = lerpf(ship.heel, heel_target, clampf(dt * 1.8, 0.0, 1.0))
		var sink_offset: float = (1.0 - ship.hp / 100.0) * 0.45 if ship.hp < 60.0 else 0.0
		node.position = Vector3(ship.pos.x,
			wave_height(ship.pos, time) * 0.85 - sink_offset, ship.pos.y)
		node.rotation = Vector3(pitch, -ship.heading, roll + ship.heel)
		# Voiles selon l'allure, embruns selon vitesse et crete de houle.
		var fullness := Logic.sail_fullness(ship.heading, wind_to)
		var sail_m := ship.sail_mat as ShaderMaterial
		sail_m.set_shader_parameter("fullness", fullness)
		sail_m.set_shader_parameter("luff", clampf(1.0 - fullness * 1.6, 0.0, 1.0) * clampf(absf(ship.speed) / 8.0 + 0.35, 0.0, 1.0))
		sail_m.set_shader_parameter("phase_offset", float(ship.id) * 2.39)
		var bow_pos: Vector2 = ship.pos + fwd2 * 9.3
		var crest := clampf(wave_height(bow_pos, time) * 1.4 + 0.35, 0.0, 1.0)
		if not player_is_bot:
			(ship.bow_spray as GPUParticles3D).amount_ratio = clampf((absf(ship.speed) - 7.0) / 16.0, 0.0, 1.0) * (0.45 + 0.55 * crest) * quality_particle_ratio
			(ship.stern_spray as GPUParticles3D).amount_ratio = clampf((absf(ship.speed) - 4.0) / 18.0, 0.0, 0.8) * quality_particle_ratio
			_update_wake(ship, dt)
	# Cannonballs : balayage segment prev > pos, pas d'echantillon
	# ponctuel. A 52-62 m/s et 30 fps le pas fait 1,7-2,1 m, plus
	# large qu'un tronc (1,0 m) ou un mur (1,7 m) : tunneling avant.
	for i in range(balls.size() - 1, -1, -1):
		var b: Dictionary = balls[i]
		b.life -= dt
		b["age"] = float(b.get("age", 0.0)) + dt
		b.vel.y -= 22.0 * dt
		var node := b.node as MeshInstance3D
		var prev: Vector3 = node.position
		node.position += b.vel * dt
		var dead: bool = b.life <= 0.0
		var sp := Vector2(node.position.x, node.position.z)
		var prev2 := Vector2(prev.x, prev.z)
		if not dead and float(b.age) > 0.05:
			# Terrain reel : echantillons du sol analytique le long
			# du segment, falaise et baie comprises.
			for k in 4:
				var t := float(k) / 3.0
				var gp := prev2.lerp(sp, t)
				var gy := ground_height_world(gp)
				if gy > -0.5 and lerpf(prev.y, node.position.y, t) \
						<= gy + 0.2:
					_burst(node.position, Color(0.62, 0.55, 0.44), 12, 6.0)
					dead = true
					break
		if not dead and float(b.age) > 0.05:
			# Arbres, rochers, murs, batiments : meme balayage.
			if segment_blocked_colliders(prev, node.position, 0.30):
				_burst(node.position, Color(0.55, 0.48, 0.38), 10, 5.0)
				dead = true
		if not dead:
			# Equipages et joueur a pied : le boulet ne traverse plus.
			if fps and not player_is_bot:
				if int(b.team) == 1 and fps.dead_t <= 0.0:
					var pp: Vector3 = fps.player_world_pos() + Vector3(0, 1.0, 0)
					if node.position.distance_to(pp) < 1.0:
						fps.damage_player(18.0)
						dead = true
				if not dead:
					for c in fps.crew:
						if c.hp <= 0.0 or int(c.team) == int(b.team):
							continue
						var cp: Vector3 = fps.crew_world_pos(c) + Vector3(0, 1.0, 0)
						if node.position.distance_to(cp) < 1.0:
							fps.damage_crew(c, 50.0)
							dead = true
							break
			# Arbres, rochers et murs arretent aussi les boulets.
			for c in colliders_near(sp, sp, 8.0):
				if node.position.y > float(c.top):
					continue
				var center: Vector2
				if c.has("a"):
					var ab: Vector2 = c.b - c.a
					var tt := clampf((sp - c.a).dot(ab) / maxf(ab.length_squared(), 0.01), 0.0, 1.0)
					center = c.a + ab * tt
				else:
					center = c.pos
				if sp.distance_to(center) < float(c.r):
					_burst(node.position, Color(0.55, 0.48, 0.38), 10, 5.0)
					dead = true
					break
		if not dead:
			for ship in ships:
				if ship.team == b.team or ship.sinking > 0.0:
					continue
				var rel: Vector2 = sp - ship.pos
				if rel.length() > 11.0:
					continue
				var sfwd := Vector2(sin(ship.heading), -cos(ship.heading))
				var sright := Vector2(-sfwd.y, sfwd.x)
				var zone := Logic.hit_zone(rel.dot(sfwd), rel.dot(sright), node.position.y)
				if zone != "":
					_damage(ship, zone, node.position, b.owner)
					dead = true
					break
		if not dead:
			# Eau : surface de houle reelle, pas y=0,2 fixe. Volume
			# selon vitesse d'impact verticale.
			var water_y := wave_height(sp, time)
			if node.position.y < water_y + 0.05:
				_burst(Vector3(sp.x, water_y + 0.5, sp.y),
					Color(0.82, 0.94, 0.98), 20, 8.5)
				_play("splash", Vector3(sp.x, water_y + 0.3, sp.y),
					clampf(-17.0 + absf(b.vel.y) * 0.7, -17.0, -7.0))
				dead = true
		if dead:
			# La trainee finit de se dissiper apres la mort du boulet.
			var trail := b.trail as GPUParticles3D
			if trail != null:
				node.remove_child(trail)
				trail.position = node.position
				trail.emitting = false
				add_child(trail)
				get_tree().create_timer(0.5).timeout.connect(trail.queue_free)
			node.queue_free()
			balls.remove_at(i)
	# Flag visuals follow carriers
	for home in 2:
		var f: Dictionary = logic.flags[home]
		var node := flag_nodes[home] as Node3D
		if f.carrier != -1:
			var c: Dictionary = ships[f.carrier]
			if f.carrier == 0 and fps and fps.carrying:
				node.position = fps.flag_carrier_pos()
				# Drapeau derriere le porteur, suit son regard.
				node.rotation.y = fps.yaw - PI * 0.5
				f.pos = Vector2(node.position.x, node.position.z)
			else:
				node.position = Vector3(c.pos.x, 15.6, c.pos.y)
				# Drapeau vers la poupe du navire porteur, pas fige
				# vers l'est quel que soit le cap.
				node.rotation.y = -float(c.heading) - PI * 0.5
				f.pos = c.pos
		else:
			node.rotation.y = 0.0
			var flag_dir := 1.0 if home == 0 else -1.0
			node.position = Vector3(f.pos.x + (flag_dir * 10.0 if not f.dropped else 0.0), 16.2 if not f.dropped else 3.4, f.pos.y)
	if butin:
		butin.update(dt)
	if fps and not player_is_bot:
		fps.update(dt)
	if player_is_bot:
		return
	_update_hud_epure(dt, player)

# HUD contextuel : banniere et message en fondu, marqueurs discrets,
# minimap seulement si l'option est active, tactile transparent.
func _update_hud_epure(dt: float, player: Dictionary) -> void:
	var key := _objective_key()
	if last_objective_key != "" and key != last_objective_key \
			and game_state == "playing":
		_show_hud_banner()
	last_objective_key = key
	hud_banner_t = maxf(0.0, hud_banner_t - dt)
	marker_flash_t = maxf(0.0, marker_flash_t - dt)
	if top_panel:
		if hud_banner_t > 0.0:
			score_label.text = "VIOLETS  %d : %d  ROUGES" % [
				logic.score[0], logic.score[1]]
			objective_label.text = _objective_text(player)
			context_label.text = renommee.context_line(logic.score)
			if renommee.in_final_minute():
				context_label.text += " · reste %s" % \
					Renommee.format_clock(renommee.time_left())
		var target := 1.0 if hud_banner_t > 0.0 else 0.0
		top_panel.modulate.a = DS.fade_toward(
			top_panel.modulate.a, target, dt)
		top_panel.visible = top_panel.modulate.a > 0.01
	if msg_label:
		msg_t = maxf(0.0, msg_t - dt)
		msg_label.modulate.a = clampf(msg_t / 0.8, 0.0, 1.0)
		msg_label.visible = msg_label.modulate.a > 0.01
	_update_flag_markers(player)
	if map_overlay:
		var map_up: bool = fps != null and fps.equipped == "map" \
			and fps.item_raised and game_state == "playing"
		map_overlay.visible = map_up
		if map_up:
			map_overlay.queue_redraw()
			if top_panel:
				top_panel.visible = false  # la carte dit déjà tout
	if minimap and minimap.visible:
		minimap_timer -= dt
		if minimap_timer <= 0.0:
			minimap_timer = 1.0 / 12.0
			minimap.queue_redraw()
	if touch_mode:
		_update_touch_hud()
