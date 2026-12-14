shader_type canvas_item;

// Правильный синтаксис Godot 4: nearest для чётких пикселей
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

// Количество пикселей по горизонтали (PS1 = 320x240)
uniform int pixel_count_x = 160;
uniform int pixel_count_y = 120;
uniform float color_depth = 32.0;
uniform bool enable_dithering = true;

void fragment() {
	// ПРАВИЛЬНАЯ формула: умножаем на число пикселей, потом делим
	vec2 pixels = vec2(float(pixel_count_x), float(pixel_count_y));
	vec2 snapped = floor(SCREEN_UV * pixels) / pixels;
	
	// Читаем экран
	vec4 color = textureLod(screen_texture, snapped, 0.0);
	
	// Квантование палитры (без +0.5 чтобы не убить тёмное — используем round)
	color.rgb = round(color.rgb * color_depth) / color_depth;
	
	// Дизеринг
	if (enable_dithering) {
		float noise = fract(sin(dot(snapped * 300.0 + TIME, vec2(12.9898, 78.233))) * 43758.5453);
		color.rgb += (noise - 0.5) / color_depth;
	}
	
	COLOR = color;
}
