shader_type canvas_item;

// --- Сэмплер экрана ---
// filter_linear нужен для хроматической аберрации/VHS,
// а чёткость пикселей обеспечивается квантованием UV ниже.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

// =========================================================
// PS1 / ПИКСЕЛИЗАЦИЯ
// =========================================================
uniform int pixel_count_x = 160;
uniform int pixel_count_y = 120;
uniform float color_depth : hint_range(2.0, 256.0) = 32.0;
uniform bool enable_dithering = true;

// =========================================================
// VHS / CRT
// =========================================================
uniform float chromatic_aberration : hint_range(0.0, 0.02) = 0.003;
uniform float scanline_intensity : hint_range(0.0, 1.0) = 0.25;
uniform float scanline_frequency : hint_range(100.0, 2000.0) = 800.0;
uniform float vignette_strength : hint_range(0.0, 3.0) = 1.2;
uniform vec4 tint_color : source_color = vec4(0.85, 1.0, 0.85, 1.0);
uniform float noise_amount : hint_range(0.0, 0.5) = 0.08;

void fragment() {
	// 1. Квантование экранных координат под PS1-сетку
	vec2 pixels = vec2(float(pixel_count_x), float(pixel_count_y));
	vec2 snapped = floor(SCREEN_UV * pixels) / pixels;

	// 2. Хроматическая аберрация на квантованных UV
	//    (R и B сдвигаются влево/вправо относительно G)
	float r = textureLod(screen_texture, snapped + vec2(chromatic_aberration, 0.0), 0.0).r;
	float g = textureLod(screen_texture, snapped, 0.0).g;
	float b = textureLod(screen_texture, snapped - vec2(chromatic_aberration, 0.0), 0.0).b;
	vec3 color = vec3(r, g, b);

	// 3. Квантование палитры (PS1)
	color = round(color * color_depth) / color_depth;

	// 4. Дизеринг PS1 (по квантованным координатам, чтобы не «плавал»)
	if (enable_dithering) {
		float dither = fract(sin(dot(snapped * 300.0 + TIME, vec2(12.9898, 78.233))) * 43758.5453);
		color += (dither - 0.5) / color_depth;
	}

	// 5. Сканлайны CRT (по обычному SCREEN_UV, чтобы шли ровно по строкам экрана)
	float scanline = sin(SCREEN_UV.y * scanline_frequency) * 0.5 + 0.5;
	color *= 1.0 - (scanline * scanline_intensity);

	// 6. Виньетка
	float dist = distance(SCREEN_UV, vec2(0.5));
	color *= 1.0 - clamp(dist * vignette_strength, 0.0, 1.0);

	// 7. Шум VHS (по обычному SCREEN_UV, чтобы рябил как помехи)
	float noise = fract(sin(dot(SCREEN_UV * 100.0 + TIME, vec2(12.9898, 78.233))) * 43758.5453);
	color += (noise - 0.5) * noise_amount;

	// 8. Цветовой оттенок
	color *= tint_color.rgb;

	// Защита от выхода за пределы
	color = clamp(color, vec3(0.0), vec3(1.0));

	COLOR = vec4(color, 1.0);
}
