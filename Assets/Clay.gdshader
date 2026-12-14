shader_type spatial;

// Мягкие модели освещения для пластилина
render_mode diffuse_burley, specular_schlick_ggx;

// === Настройки материала ===
uniform vec4 base_color : source_color = vec4(0.9, 0.2, 0.2, 1.0); // Красный пластилин по умолчанию
uniform float roughness = 0.65;   // Высокая шероховатость (матовость)
uniform float specular = 0.15;    // Слабые блики
uniform float sss_strength = 0.5; // Сила "просвечивания" на краях (Subsurface Scattering)

// === Текстура "отпечатков пальцев" ===
uniform float noise_scale = 12.0; // Размер "комков" пластилина
uniform float noise_strength = 0.08; // Насколько заметна текстура

// Простой шум (Value Noise)
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float noise2d(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	float a = hash(i); float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0)); float d = hash(i + vec2(1.0, 1.0));
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(a, b, u.x) + (c - a) * u.y * (1.0 - u.x) + (d - b) * u.x * u.y;
}

void fragment() {
	// 1. Генерируем легкую текстуру поверхности (как будто лепили руками)
	float n = noise2d(UV * noise_scale);
	vec3 clay_albedo = base_color.rgb * (1.0 - n * noise_strength);
	ALBEDO = clay_albedo;
	
	// 2. Настраиваем блики (мягкие и тусклые)
	ROUGHNESS = roughness;
	SPECULAR = specular;

	// 3. Фейковый Subsurface Scattering (свечение на краях)
	// Вычисляем угол между нормалью поверхности и камерой
	float rim = 1.0 - dot(NORMAL, VIEW);
	float sss = pow(rim, 3.0) * sss_strength;
	
	// Пластилин на просвет всегда теплее и ярче основного цвета
	EMISSION = base_color.rgb * 1.5 * sss; 
}
