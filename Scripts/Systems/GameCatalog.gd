class_name GameCatalog
extends RefCounted

# Реестр карт, погод и таймеров забега.
# Чистые данные — без состояния ран (для этого есть RunData).


# ============================================================
# КАРТЫ
# ============================================================

static var maps: Array[Dictionary] = [
	{
		"id": "forest_bunker",
		"name": "Лес и бункер",
		"description": "Открытая местность с густым лесом и подземным бункером. Много лута, но далеко до эвакуации.",
		"scene": "res://Scenes/TestWorld.tscn",
		"biome": "Forest",
		"time_limit_sec": 900.0,
		"seed": 12345,
		"weather_chance": {"Clear": 0.35, "Rain": 0.3, "Fog": 0.2, "Storm": 0.15},
	},
	{
		"id": "factory",
		"name": "Завод",
		"description": "Плотные коридоры и темные цеха. Высокая угроза монстров, короткое окно безопасности.",
		"scene": "res://Scenes/TestWorld.tscn",
		"biome": "Factory",
		"time_limit_sec": 600.0,
		"seed": 777,
		"weather_chance": {"Clear": 0.2, "Rain": 0.35, "Fog": 0.25, "Storm": 0.2},
	},
	{
		"id": "hospital",
		"name": "Больница",
		"description": "Тихие этажи с ценным медицинским лутом. Туман скрывает не только видимость...",
		"scene": "res://Scenes/TestWorld.tscn",
		"biome": "Hospital",
		"time_limit_sec": 720.0,
		"seed": 4242,
		"weather_chance": {"Clear": 0.25, "Rain": 0.25, "Fog": 0.4, "Storm": 0.1},
	},
	{
		"id": "garages",
		"name": "Гаражи",
		"description": "Компактная карта для быстрого рейда. Штормы здесь бывают внезапно.",
		"scene": "res://Scenes/TestWorld.tscn",
		"biome": "Garages",
		"time_limit_sec": 480.0,
		"seed": 90210,
		"weather_chance": {"Clear": 0.3, "Rain": 0.2, "Fog": 0.15, "Storm": 0.35},
	},
]


static func get_map(map_id: String) -> Dictionary:
	for m in maps:
		if m.get("id", "") == map_id:
			return m
	return maps[0] if not maps.is_empty() else {}


static func get_map_index(map_id: String) -> int:
	for i in range(maps.size()):
		if maps[i].get("id", "") == map_id:
			return i
	return 0


# ============================================================
# ПОГОДА
# ============================================================
# Каждый профиль описывает:
#  - sky: параметры шейдера Shaders/Sky.gdshader (cloud_*, stars_*)
#  - env: цвет тумана / плотность / энергия направленного света
#  - rain: включен ли дождь (GPUParticles3D) и его интенсивность
#  - threat_mult: множитель скорости накопления угрозы у монстров
#  - speed_mult: множитель скорости передвижения игрока

static var weather_profiles: Dictionary = {
	"Clear": {
		"name": "Ясно",
		"sky": {
			"cloud_coverage": 0.12,
			"cloud_thickness": 0.25,
			"cloud_speed": 0.02,
			"stars_intensity": 0.05,
		},
		"env": {
			"fog_light_color": Color(0.35, 0.42, 0.5),
			"fog_density": 0.004,
			"light_energy": 1.0,
			"ambient_energy": 0.05,
		},
		"rain": false,
		"threat_mult": 1.0,
		"speed_mult": 1.0,
	},
	"Cloudy": {
		"name": "Облачно",
		"sky": {
			"cloud_coverage": 0.55,
			"cloud_thickness": 0.5,
			"cloud_speed": 0.05,
			"stars_intensity": 0.05,
		},
		"env": {
			"fog_light_color": Color(0.3, 0.33, 0.38),
			"fog_density": 0.008,
			"light_energy": 0.65,
			"ambient_energy": 0.04,
		},
		"rain": false,
		"threat_mult": 1.05,
		"speed_mult": 1.0,
	},
	"Rain": {
		"name": "Дождь",
		"sky": {
			"cloud_coverage": 0.85,
			"cloud_thickness": 0.65,
			"cloud_speed": 0.09,
			"stars_intensity": 0.0,
		},
		"env": {
			"fog_light_color": Color(0.22, 0.26, 0.32),
			"fog_density": 0.018,
			"light_energy": 0.4,
			"ambient_energy": 0.03,
		},
		"rain": true,
		"rain_amount": 800,
		"threat_mult": 0.8,
		"speed_mult": 0.95,
	},
	"Fog": {
		"name": "Туман",
		"sky": {
			"cloud_coverage": 0.4,
			"cloud_thickness": 0.4,
			"cloud_speed": 0.02,
			"stars_intensity": 0.05,
		},
		"env": {
			"fog_light_color": Color(0.5, 0.52, 0.55),
			"fog_density": 0.06,
			"light_energy": 0.5,
			"ambient_energy": 0.06,
		},
		"rain": false,
		"threat_mult": 1.2,
		"speed_mult": 1.0,
	},
	"Storm": {
		"name": "Шторм",
		"sky": {
			"cloud_coverage": 1.0,
			"cloud_thickness": 0.8,
			"cloud_speed": 0.22,
			"stars_intensity": 0.0,
		},
		"env": {
			"fog_light_color": Color(0.12, 0.14, 0.2),
			"fog_density": 0.03,
			"light_energy": 0.25,
			"ambient_energy": 0.02,
		},
		"rain": true,
		"rain_amount": 2200,
		"threat_mult": 1.5,
		"speed_mult": 0.9,
	},
	"Night": {
		"name": "Ночь",
		"sky": {
			"cloud_coverage": 0.2,
			"cloud_thickness": 0.3,
			"cloud_speed": 0.015,
			"stars_intensity": 2.5,
		},
		"env": {
			"fog_light_color": Color(0.05, 0.07, 0.14),
			"fog_density": 0.02,
			"light_energy": 0.08,
			"ambient_energy": 0.01,
		},
		"rain": false,
		"threat_mult": 1.35,
		"speed_mult": 1.0,
	},
}


static func weather_names() -> Array:
	return weather_profiles.keys()


static func get_weather_profile(weather_id: String) -> Dictionary:
	return weather_profiles.get(weather_id, weather_profiles["Clear"])


static func roll_weather(map_data: Dictionary, rng: RandomNumberGenerator) -> String:
	var chances: Dictionary = map_data.get("weather_chance", {})
	if chances.is_empty():
		return "Clear"
	var total := 0.0
	for k in chances:
		total += float(chances[k])
	var roll := rng.randf() * total
	var acc := 0.0
	for k in chances:
		acc += float(chances[k])
		if roll <= acc:
			return str(k)
	return str(chances.keys()[0])
