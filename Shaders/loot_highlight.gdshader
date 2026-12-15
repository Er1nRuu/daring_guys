shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

uniform vec4 highlight_color : source_color = vec4(1.0, 0.78, 0.15, 1.0);
uniform float highlight : hint_range(0.0, 1.0) = 0.0;

uniform float fresnel_power : hint_range(1.0, 8.0) = 3.0;
uniform float rim_strength : hint_range(0.0, 3.0) = 1.4;
uniform float fill_strength : hint_range(0.0, 1.0) = 0.06;

uniform float pulse_speed : hint_range(0.0, 10.0) = 3.0;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.18;

void fragment() {
	if (highlight <= 0.001) {
		discard;
	}

	float ndotv = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, fresnel_power);

	float pulse = 1.0 + sin(TIME * pulse_speed) * pulse_amount;
	float alpha = clamp((fresnel * rim_strength + fill_strength) * highlight * pulse, 0.0, 1.0);

	ALBEDO = highlight_color.rgb;
	ALPHA = alpha;
}
