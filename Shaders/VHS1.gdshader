shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

// === Основные эффекты ===
uniform float chromatic_aberration = 0.004;   // Цветовое расслоение (RGB сдвиг)
uniform float noise_amount = 0.12;            // Интенсивность шума
uniform float scanline_intensity = 0.15;      // Горизонтальные полосы (сканлайны)
uniform float vignette_strength = 0.8;        // Затемнение краёв

// === VHS-специфичные ===
uniform float tracking_error = 0.0;           // Сила "срыва" синхронизации (0-1)
uniform float tracking_speed = 2.0;           // Скорость прокрутки полос
uniform float dropout_chance = 0.02;          // Вероятность "выпадения" строки (0-0.1)
uniform float horizontal_blur = 0.003;        // Размытие по горизонтали (характерно для VHS)
uniform float flicker_amount = 0.05;          // Мерцание яркости
uniform float color_bleed = 0.002;            // "Растекание" цветов

void fragment() {
	vec2 uv = SCREEN_UV;
	
	// === 1. Tracking error (горизонтальные полосы прокрутки) ===
	// Создаём несколько полос, которые движутся по экрану
	float tracking_pos = mod(TIME * tracking_speed, 1.0);
	float tracking_line = abs(uv.y - tracking_pos);
	float tracking_line2 = abs(uv.y - (tracking_pos - 0.5));
	
	// Смещение пикселей в зоне полосы
	float tracking_offset = 0.0;
	if (tracking_line < 0.05 || tracking_line2 < 0.05) {
		tracking_offset = sin(uv.y * 50.0 + TIME * 10.0) * tracking_error * 0.02;
	}
	
	// === 2. Dropout (выпадение строк) ===
	float dropout = 0.0;
	float line_noise = fract(sin(floor(uv.y * 200.0) * 12.9898) * 43758.5453);
	if (line_noise < dropout_chance) {
		dropout = (fract(sin(TIME * 100.0 + uv.y * 100.0) * 12.9898) * 43758.5453) * 0.5;
	}
	
	// === 3. Основное смещение UV ===
	vec2 distorted_uv = uv;
	distorted_uv.x += tracking_offset;
	distorted_uv.x += dropout;
	
	// === 4. Цветовое расслоение (хроматическая аберрация) ===
	float r = texture(screen_texture, distorted_uv + vec2(chromatic_aberration, 0.0)).r;
	float g = texture(screen_texture, distorted_uv).g;
	float b = texture(screen_texture, distorted_uv - vec2(chromatic_aberration, 0.0)).b;
	vec3 color = vec3(r, g, b);
	
	// === 5. Горизонтальное размытие (color bleed) ===
	float bleed_r = texture(screen_texture, distorted_uv + vec2(color_bleed, 0.0)).r;
	float bleed_b = texture(screen_texture, distorted_uv - vec2(color_bleed, 0.0)).b;
	color.r = mix(color.r, bleed_r, 0.3);
	color.b = mix(color.b, bleed_b, 0.3);
	
	// === 6. Шум (зерно) ===
	float noise = fract(sin(dot(uv * 100.0 + TIME * 10.0, vec2(12.9898, 78.233))) * 43758.5453);
	color += (noise - 0.5) * noise_amount;
	
	// === 7. Сканлайны (горизонтальные полосы) ===
	float scanline = sin(uv.y * 600.0) * 0.5 + 0.5;
	color *= 1.0 - (scanline * scanline_intensity);
	
	// === 8. Мерцание яркости ===
	float flicker = 1.0 + sin(TIME * 20.0) * flicker_amount * 0.5;
	color *= flicker;
	
	// === 9. Виньетка (затемнение краёв) ===
	float dist = distance(uv, vec2(0.5));
	color *= 1.0 - (dist * vignette_strength);
	
	// === 10. Лёгкое обесцвечивание (VHS теряет насыщенность) ===
	float lum = dot(color.rgb, vec3(0.299, 0.587, 0.114));
	color.rgb = mix(vec3(lum), color.rgb, 0.85); // 15% обесцвечивание
	
	COLOR = vec4(color, 1.0);
}
