shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled;

uniform vec4 outline_color : source_color = vec4(1.0, 0.78, 0.15, 1.0);
uniform float highlight : hint_range(0.0, 1.0) = 0.0;
uniform float outline_width : hint_range(0.0, 0.08) = 0.018;

void vertex() {
	// Расширяем вершины от центра меша (а не по нормали) — оболочка остаётся цельной
	// даже на кубах и низкополигональных мешах, без щелей в углах.
	vec3 dir = VERTEX;
	float len = length(dir);
	if (len > 0.0001) {
		dir /= len;
	} else {
		dir = NORMAL;
	}
	VERTEX += dir * outline_width * highlight;
}

void fragment() {
	if (highlight <= 0.001) {
		discard;
	}
	ALBEDO = outline_color.rgb;
}
