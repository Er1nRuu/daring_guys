extends Node

# Autoload "WeatherSystem" — применяет профиль погоды из RunData к сцене мира:
# небо (шейдер Sky.gdshader), туман/свет Environment, направленный свет и дождь.

const RAIN_GROUP := "weather_rain"

var current_weather_id: String = ""
var profile: Dictionary = {}

var _sky_material: ShaderMaterial = null
var _environment: Environment = null
var _rain_nodes: Array[GPUParticles3D] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


# Вызывается WorldGenerator после генерации карты.
func apply_for_new_run() -> void:
	var w := RunData.weather
	if w == "random" or w == "" or not GameCatalog.weather_profiles.has(w):
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		w = GameCatalog.roll_weather(RunData.selected_map(), rng)
	RunData.weather = w
	profile = GameCatalog.get_weather_profile(w)
	current_weather_id = w
	print("[Weather] Профиль: %s (%s)" % [w, profile.get("name", "?")])


func bind_world(world_root: Node) -> void:
	if current_weather_id == "":
		apply_for_new_run()
	# _find_sky_material() заодно кэширует Environment в _environment,
	# отдельного метода _find_environment() нет.
	_environment = null
	_sky_material = null
	_find_sky_material(world_root)
	# Если неба со Sky-шейдером нет — ищем любой WorldEnvironment (туман всё равно нужен).
	if _environment == null:
		for env_node in _find_all_of_type(world_root, WorldEnvironment):
			var we := env_node as WorldEnvironment
			if we.environment != null:
				_environment = we.environment
				break
	_apply_sky()
	_apply_environment()
	_apply_directional_light(world_root)
	_setup_rain(world_root)


# ============================================================
# ПРИМЕНЕНИЕ
# ============================================================

func _apply_sky() -> void:
	if _sky_material == null:
		return
	var sky_params: Dictionary = profile.get("sky", {})
	for key in sky_params:
		_sky_material.set_shader_parameter(key, sky_params[key])


func _apply_environment() -> void:
	if _environment == null:
		return
	var env: Dictionary = profile.get("env", {})
	_environment.fog_enabled = true
	_environment.fog_light_color = env.get("fog_light_color", Color(0.3, 0.35, 0.4))
	_environment.fog_density = env.get("fog_density", 0.01)
	_environment.ambient_light_energy = env.get("ambient_energy", 0.03)


func _apply_directional_light(root: Node) -> void:
	var env: Dictionary = profile.get("env", {})
	var energy: float = env.get("light_energy", 1.0)
	for n in _find_all_of_type(root, DirectionalLight3D):
		var l := n as DirectionalLight3D
		l.light_energy = energy


func _setup_rain(root: Node) -> void:
	_clear_rain()
	if not bool(profile.get("rain", false)):
		return
	var amount := int(profile.get("rain_amount", 1000))
	var rain := _make_rain_particles(amount)
	root.add_child(rain)
	_rain_nodes.append(rain)


func _clear_rain() -> void:
	for r in _rain_nodes:
		if is_instance_valid(r):
			r.queue_free()
	_rain_nodes.clear()


func _make_rain_particles(amount: int) -> GPUParticles3D:
	var particles := GPUParticles3D.new()
	particles.name = "WeatherRain"
	particles.amount = amount
	particles.lifetime = 1.6
	particles.one_shot = false
	particles.visibility_aabb = AABB(Vector3(-40, -20, -40), Vector3(80, 60, 80))
	particles.emit_position = Vector3.ZERO
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var proc := ParticleProcessMaterial.new()
	proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	proc.emission_box_extents = Vector3(25, 1, 25)
	proc.direction = Vector3(0.15, -1, 0.05)
	proc.spread = 4.0
	proc.gravity = Vector3(0, -30, 0)
	proc.initial_velocity_min = 8.0
	proc.initial_velocity_max = 12.0
	proc.scale_min = 0.6
	proc.scale_max = 1.4
	particles.process_material = proc

	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.02, 0.45, 0.02)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.65, 0.75, 0.95, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.4, 0.55, 0.8)
	mat.emission_energy_multiplier = 0.6
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	particles.mesh = mesh
	return particles


# Дождь следует за игроком, чтобы не выходить за пределы зоны видимости
func _process(_delta: float) -> void:
	if _rain_nodes.is_empty():
		return
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	for r in _rain_nodes:
		if is_instance_valid(r):
			r.global_position = Vector3(player.global_position.x, player.global_position.y + 18.0, player.global_position.z)


# ============================================================
# ПОИСК РЕСУРСОВ В СЦЕНЕ
# ============================================================

func _find_sky_material(root: Node) -> void:
	_sky_material = null
	for env_node in _find_all_of_type(root, WorldEnvironment):
		var we := env_node as WorldEnvironment
		if we.environment and we.environment.background_mode == Environment.BG_SKY:
			var sky := we.environment.sky
			if sky and sky.sky_material is ShaderMaterial:
				_sky_material = sky.sky_material as ShaderMaterial
				_environment = we.environment
				return


func _find_all_of_type(root: Node, type: Variant) -> Array:
	var out: Array = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n := stack.pop_back()
		if is_instance_of(n, type):
			out.append(n)
		for c in n.get_children():
			stack.push_back(c)
	return out


# ============================================================
# МОДИФИКАТОРЫ ДЛЯ ДРУГИХ СИСТЕМ
# ============================================================

func get_threat_multiplier() -> float:
	return float(profile.get("threat_mult", 1.0))


func get_speed_multiplier() -> float:
	return float(profile.get("speed_mult", 1.0))
