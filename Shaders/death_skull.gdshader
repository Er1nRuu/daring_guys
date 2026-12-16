shader_type canvas_item;
render_mode unshaded;

uniform sampler2D skull_tex : source_color, filter_linear, repeat_disable;

uniform float open_amount : hint_range(-0.20, 0.40) = 0.0;
uniform float split_y_left : hint_range(0.0, 1.0) = 0.55;
uniform float split_y_right : hint_range(0.0, 1.0) = 0.55;

uniform vec4 blood_color : source_color = vec4(0.72, 0.02, 0.01, 1.0);
uniform vec4 glow_color : source_color = vec4(1.0, 0.18, 0.08, 1.0);
uniform float glow_power : hint_range(0.0, 4.0) = 1.1;
uniform float alpha : hint_range(0.0, 1.0) = 1.0;
uniform float shake_amount : hint_range(0.0, 2.0) = 0.0;

void fragment() {
	vec2 uv = UV;

	if (shake_amount > 0.0001) {
		float t = TIME * 45.0;
		uv += vec2(sin(t), cos(t * 1.3)) * 0.004 * shake_amount;
	}

	// Диагональная граница между верхней частью черепа и челюстью
	float split_y = mix(split_y_left, split_y_right, clamp(UV.x, 0.0, 1.0));

	if (UV.y > split_y) {
		// Нижняя челюсть: открывается вниз / захлопывается вверх
		uv.y -= open_amount;
	} else {
		// Верхняя часть чуть приподнимается для эффекта укуса
		uv.y += open_amount * 0.18;
	}

	if (uv.y < 0.0 || uv.y > 1.0 || uv.x < 0.0 || uv.x > 1.0) {
		discard;
	}

	vec4 tex = texture(skull_tex, uv);

	// Убираем белый фон
	float min_ch = min(tex.r, min(tex.g, tex.b));
	float mask = 1.0 - smoothstep(0.90, 0.985, min_ch);
	mask *= tex.a;

	if (mask <= 0.02) {
		discard;
	}

	float lum = dot(tex.rgb, vec3(0.299, 0.587, 0.114));
	float norm_lum = clamp((lum - 0.12) / 0.78, 0.0, 1.0);

	// Глазницы / нос / щели — тёмные
	float socket = smoothstep(0.04, 0.34, norm_lum);

	// Кроваво-красная кость с сохранением объёма
	vec3 base_col = blood_color.rgb * (0.20 + 0.95 * norm_lum) * mix(0.10, 1.0, socket);

	// Светящиеся блики на выступающих частях
	float highlight = pow(norm_lum, 2.6) * glow_power;
	vec3 col = base_col + glow_color.rgb * highlight;

	// Пульсация
	col += glow_color.rgb * 0.10 * (0.5 + 0.5 * sin(TIME * 14.0)) * norm_lum;

	COLOR = vec4(col, mask * alpha);
}
