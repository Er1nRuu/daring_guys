shader_type canvas_item;

// Важно: filter_linear для размытия как на старой кассете
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform float chromatic_aberration = 0.003; // Сила расслоения цветов (RGB сдвиг)
uniform float scanline_intensity = 0.25;    // Сила горизонтальных полос
uniform float vignette_strength = 1.2;      // Затемнение по краям
uniform vec4 tint_color : source_color = vec4(0.85, 1.0, 0.85, 1.0); // Зеленоватый оттенок
uniform float noise_amount = 0.08;          // Шум (помехи)

void fragment() {
	vec2 uv = SCREEN_UV;
	
	// 1. Хроматическая аберрация (сдвиг красного и синего каналов)
	float r = texture(screen_texture, uv + vec2(chromatic_aberration, 0.0)).r;
	float g = texture(screen_texture, uv).g;
	float b = texture(screen_texture, uv - vec2(chromatic_aberration, 0.0)).b;
	vec3 color = vec3(r, g, b);
	
	// 2. Сканлайны (горизонтальные полосы)
	float scanline = sin(uv.y * 800.0) * 0.5 + 0.5;
	color *= 1.0 - (scanline * scanline_intensity);
	
	// 3. Виньетка (затемнение углов)
	float dist = distance(uv, vec2(0.5));
	color *= 1.0 - (dist * vignette_strength);
	
	// 4. Шум (помехи)
	float noise = fract(sin(dot(uv * 100.0 + TIME, vec2(12.9898, 78.233))) * 43758.5453);
	color += (noise - 0.5) * noise_amount;
	
	// 5. Цветовой оттенок (тонирование)
	color *= tint_color.rgb;
	
	COLOR = vec4(color, 1.0);
}
