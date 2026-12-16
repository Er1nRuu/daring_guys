shader_type sky;

// 0.0 = День, 0.5 = Закат/Рассвет, 1.0 = Ночь
uniform float time_of_day : hint_range(0.0, 1.0, 0.005) = 1.0;
uniform float sun_azimuth_deg : hint_range(-180.0, 180.0, 1.0) = 35.0;

// --- ОБЛАКА ---
uniform float cloud_coverage : hint_range(0.0, 1.0, 0.01) = 0.42;
uniform float cloud_scale : hint_range(0.2, 4.0, 0.05) = 0.85;
uniform float cloud_volume : hint_range(0.1, 3.0, 0.05) = 1.2;
uniform float cloud_speed : hint_range(0.0, 0.3, 0.005) = 0.02;
uniform float cloud_detail : hint_range(0.0, 1.0, 0.01) = 0.6;
uniform float cloud_thickness : hint_range(0.05, 0.8, 0.01) = 0.25;

// --- ЗВЁЗДЫ ---
uniform float stars_intensity : hint_range(0.0, 4.0, 0.1) = 1.8;
uniform float stars_density : hint_range(0.3, 2.0, 0.05) = 1.0;
uniform float stars_twinkle_speed : hint_range(0.0, 6.0, 0.1) = 2.0;

uniform float sun_size : hint_range(0.01, 0.12, 0.002) = 0.035;

// --- ШУМ ---
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm2(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = rot * p * 2.03;
		a *= 0.5;
	}
	return v;
}

// --- ПЛОТНОСТЬ ОБЛАКА ---
float cloud_density(vec2 p, float h) {
	vec2 macro_uv = p * 0.22 + vec2(3.7, 8.1);
	float macro = fbm2(macro_uv);

	vec2 q = p * 0.75 + vec2(1.3, 5.7);
	vec2 warp = vec2(
		fbm2(q * 0.45 + vec2(1.7, 2.3)),
		fbm2(q * 0.45 + vec2(8.3, 4.1))
	) - 0.5;
	q += warp * 1.1 * cloud_detail;

	float n = fbm2(q);
	float billow = 1.0 - abs(n * 2.0 - 1.0);
	float shape = mix(n, billow, 0.35);

	float detail = fbm2(q * 2.6 + vec2(4.1, 1.9));
	shape += (detail - 0.5) * 0.25 * cloud_detail;

	float cov = mix(0.78, 0.34, cloud_coverage);
	float h_thresh = cov + h * 0.26 - (macro - 0.5) * 0.38;

	float d = smoothstep(h_thresh, h_thresh + 0.14, shape);

	float base_fade = smoothstep(0.0, 0.14, h);
	float top_fade = 1.0 - smoothstep(0.72, 1.0, h);
	return d * base_fade * top_fade;
}

// Проекция направления на грань куба -> uv в [-1, 1] + номер грани
vec2 dir_to_face_uv(vec3 dir, out float face) {
	vec3 ad = abs(dir);
	if (ad.x >= ad.y && ad.x >= ad.z) {
		face = dir.x > 0.0 ? 0.0 : 1.0;
		return dir.yz / max(ad.x, 0.0001);
	} else if (ad.y >= ad.z) {
		face = dir.y > 0.0 ? 2.0 : 3.0;
		return dir.xz / max(ad.y, 0.0001);
	} else {
		face = dir.z > 0.0 ? 4.0 : 5.0;
		return dir.xy / max(ad.z, 0.0001);
	}
}

// Обычная круглая звезда
float star_layer_round(vec3 dir, float density, float radius, float chance, float seed, out float cell_hash) {
	float face = 0.0;
	vec2 uv = dir_to_face_uv(dir, face);

	vec2 p = uv * density + vec2(seed * 17.3, seed * 9.1);
	vec2 cell = floor(p);
	vec2 f = fract(p);

	float face_seed = face * 37.13 + seed * 11.7;

	float h_exist = hash12(cell + vec2(face_seed, face_seed * 0.73));
	float h_x = hash12(cell + vec2(face_seed * 1.91 + 5.2, face_seed * 0.41 + 1.3));
	float h_y = hash12(cell + vec2(face_seed * 0.67 + 8.7, face_seed * 2.13 + 4.9));

	cell_hash = h_exist;

	// Центр звезды в пределах [0.3, 0.7], чтобы не обрезалась краем ячейки
	vec2 star_pos = vec2(0.3) + vec2(h_x, h_y) * 0.4;
	float dist = length(f - star_pos);

	float exists = step(1.0 - chance, h_exist);
	// ВАЖНО: edge0 < edge1, иначе на D3D12 вернёт 0
	float star = 1.0 - smoothstep(0.0, radius, dist);

	return star * exists;
}

// Яркая звезда с 4-лучевым крестиком
float star_layer_cross(vec3 dir, float density, float radius, float chance, float seed, out float cell_hash) {
	float face = 0.0;
	vec2 uv = dir_to_face_uv(dir, face);

	vec2 p = uv * density + vec2(seed * 23.1, seed * 13.7);
	vec2 cell = floor(p);
	vec2 f = fract(p);

	float face_seed = face * 41.7 + seed * 17.3;

	float h_exist = hash12(cell + vec2(face_seed, face_seed * 0.61));
	float h_x = hash12(cell + vec2(face_seed * 1.31 + 3.1, face_seed * 0.89 + 6.4));
	float h_y = hash12(cell + vec2(face_seed * 0.53 + 9.2, face_seed * 1.77 + 2.8));

	cell_hash = h_exist;

	vec2 star_pos = vec2(0.3) + vec2(h_x, h_y) * 0.4;
	vec2 delta = f - star_pos;
	float dist = length(delta);

	float exists = step(1.0 - chance, h_exist);

	float core = 1.0 - smoothstep(0.0, radius, dist);

	// Крестик
	float spike_len = radius * 3.0;
	float spike_thick = radius * 0.28;
	float cross_x = (1.0 - smoothstep(0.0, spike_thick, abs(delta.y))) * (1.0 - smoothstep(0.0, spike_len, abs(delta.x)));
	float cross_y = (1.0 - smoothstep(0.0, spike_thick, abs(delta.x))) * (1.0 - smoothstep(0.0, spike_len, abs(delta.y)));
	float cross = max(cross_x, cross_y);

	// Мягкое гало
	float halo = (1.0 - smoothstep(0.0, radius * 2.6, dist)) * 0.35;

	return (core + cross * 0.85 + halo * core) * exists;
}

void sky() {
	vec3 dir = normalize(EYEDIR);

	float day_w = clamp(1.0 - time_of_day * 2.0, 0.0, 1.0);
	float night_w = clamp(time_of_day * 2.0 - 1.0, 0.0, 1.0);
	float sunset_w = 1.0 - abs(time_of_day * 2.0 - 1.0);

	// --- ПАЛИТРЫ НЕБА ---
	vec3 zen_day = vec3(0.07, 0.36, 0.88);
	vec3 mid_day = vec3(0.24, 0.64, 0.98);
	vec3 hor_day = vec3(0.74, 0.92, 1.00);

	vec3 zen_sun = vec3(0.15, 0.12, 0.42);
	vec3 mid_sun = vec3(0.65, 0.25, 0.45);
	vec3 hor_sun = vec3(1.00, 0.55, 0.25);

	vec3 zen_night = vec3(0.012, 0.022, 0.068);
	vec3 mid_night = vec3(0.032, 0.062, 0.150);
	vec3 hor_night = vec3(0.072, 0.115, 0.220);

	vec3 zenith_col = zen_day * day_w + zen_sun * sunset_w + zen_night * night_w;
	vec3 mid_col = mid_day * day_w + mid_sun * sunset_w + mid_night * night_w;
	vec3 horizon_col = hor_day * day_w + hor_sun * sunset_w + hor_night * night_w;

	float up = clamp(dir.y, 0.0, 1.0);
	vec3 col = mix(horizon_col, mid_col, smoothstep(0.0, 0.26, up));
	col = mix(col, zenith_col, smoothstep(0.26, 0.85, up));

	if (dir.y < 0.0) {
		vec3 ground_col = mix(horizon_col * 0.42, zenith_col * 0.22, 0.5);
		// ИСПРАВЛЕНО: без перевёрнутого smoothstep
		float below = 1.0 - smoothstep(-0.25, 0.0, dir.y);
		col = mix(col, ground_col, below);
	}

	// --- СОЛНЦЕ И ЛУНА ---
	float az = radians(sun_azimuth_deg);
	float sun_elev = mix(0.58, -0.28, time_of_day);
	float hor_len = sqrt(max(0.001, 1.0 - sun_elev * sun_elev));
	vec3 sun_dir = normalize(vec3(sin(az) * hor_len, sun_elev, cos(az) * hor_len));

	float moon_elev = mix(-0.25, 0.52, time_of_day);
	vec3 moon_dir = normalize(vec3(sin(az + 2.3) * 0.75, moon_elev, cos(az + 2.3) * 0.75));

	vec3 cloud_light_dir = normalize(mix(sun_dir, moon_dir, night_w));
	if (cloud_light_dir.y < 0.08) {
		cloud_light_dir = normalize(vec3(cloud_light_dir.x, 0.12, cloud_light_dir.z));
	}

	float sun_vis = smoothstep(-0.08, 0.04, sun_dir.y);
	float sun_dot = dot(dir, sun_dir);

	vec3 glow_day = vec3(1.0, 0.96, 0.82);
	vec3 glow_sun = vec3(1.0, 0.46, 0.16);
	vec3 glow_night = vec3(0.45, 0.60, 0.90);
	vec3 glow_col = glow_day * day_w + glow_sun * sunset_w + glow_night * night_w;

	float glow = pow(clamp(sun_dot, 0.0, 1.0), 12.0) * 0.55;
	float halo = pow(clamp(sun_dot, 0.0, 1.0), 90.0) * 1.4;
	col += glow_col * (glow + halo) * sun_vis;

	float sun_disc = smoothstep(cos(sun_size * 1.25), cos(sun_size * 0.82), sun_dot);
	col += glow_col * sun_disc * 3.2 * sun_vis;

	float moon_vis = smoothstep(0.55, 0.88, time_of_day);
	float moon_dot = dot(dir, moon_dir);
	float moon_r = 0.034;
	float moon_disc = smoothstep(cos(moon_r), cos(moon_r * 0.80), moon_dot);
	float moon_halo = pow(clamp(moon_dot, 0.0, 1.0), 36.0) * 0.35;
	col += vec3(0.72, 0.84, 1.0) * moon_halo * moon_vis;
	col += vec3(0.95, 0.97, 1.0) * moon_disc * 1.8 * moon_vis;

	// --- ЗВЁЗДЫ ---
	float star_vis = smoothstep(0.45, 0.85, time_of_day);
	float horizon_star_fade = smoothstep(0.0, 0.15, dir.y);

	if (dir.y > 0.0 && star_vis > 0.001) {
		// Млечный Путь
		vec3 mw_axis = normalize(vec3(0.42, 0.58, -0.70));
		float mw_band = exp(-pow(dot(dir, mw_axis) * 2.6, 2.0));
		float mw_noise = fbm2(dir.xz * 3.2 + vec2(dir.y * 1.7));
		vec3 mw_col = vec3(0.14, 0.20, 0.38) * (0.35 + 0.65 * mw_noise);
		col += mw_col * mw_band * horizon_star_fade * star_vis * stars_intensity * 0.45;

		// Слой 1: мелкая звёздная пыль (крупнее, чтобы не пропадать в кубмапе)
		float h1 = 0.0;
		float s1 = star_layer_round(dir, 55.0 * stars_density, 0.24, 0.38, 1.0, h1);

		// Слой 2: средние звёзды
		float h2 = 0.0;
		float s2 = star_layer_round(dir, 28.0 * stars_density, 0.22, 0.34, 7.0, h2);

		// Слой 3: крупные яркие звёзды с крестиком
		float h3 = 0.0;
		float s3 = star_layer_cross(dir, 14.0 * stars_density, 0.20, 0.26, 19.0, h3);

		float tw1 = 0.72 + 0.28 * sin(TIME * stars_twinkle_speed * 1.4 + h1 * 90.0);
		float tw2 = 0.68 + 0.32 * sin(TIME * stars_twinkle_speed * 1.8 + h2 * 120.0);
		float tw3 = 0.65 + 0.35 * sin(TIME * stars_twinkle_speed * 2.2 + h3 * 150.0);

		vec3 star_col = vec3(0.0);
		star_col += vec3(0.78, 0.88, 1.00) * s1 * tw1 * 0.85;
		vec3 med_tint = mix(vec3(0.82, 0.90, 1.00), vec3(1.00, 0.94, 0.82), h2);
		star_col += med_tint * s2 * tw2 * 1.65;
		vec3 hero_tint = mix(vec3(0.84, 0.93, 1.00), vec3(1.00, 0.90, 0.72), h3);
		star_col += hero_tint * s3 * tw3 * 2.8;

		col += star_col * horizon_star_fade * star_vis * stars_intensity;
	}

	// --- ОБЪЁМНЫЕ ОБЛАКА ---
	if (dir.y > 0.008 && cloud_coverage > 0.005) {
		float horizon_clamp = max(dir.y, 0.07);
		vec2 base_proj = (dir.xz / horizon_clamp) * cloud_scale;
		vec2 wind = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);

		const int STEPS = 6;
		float transmittance = 1.0;
		vec3 cloud_accum = vec3(0.0);

		vec3 shd_day = vec3(0.44, 0.60, 0.86);
		vec3 mid_day_c = vec3(0.84, 0.91, 0.99);
		vec3 lit_day = vec3(1.00, 0.99, 0.97);

		vec3 shd_sun = vec3(0.32, 0.19, 0.44);
		vec3 mid_sun_c = vec3(0.88, 0.48, 0.42);
		vec3 lit_sun = vec3(1.00, 0.78, 0.44);

		vec3 shd_night = vec3(0.040, 0.060, 0.130);
		vec3 mid_night_c = vec3(0.13, 0.19, 0.35);
		vec3 lit_night = vec3(0.58, 0.70, 0.94);

		vec3 c_shd = shd_day * day_w + shd_sun * sunset_w + shd_night * night_w;
		vec3 c_mid = mid_day_c * day_w + mid_sun_c * sunset_w + mid_night_c * night_w;
		vec3 c_lit = lit_day * day_w + lit_sun * sunset_w + lit_night * night_w;

		float sun_align = clamp(dot(dir, cloud_light_dir), 0.0, 1.0);

		for (int i = 0; i < STEPS; i++) {
			float h = (float(i) + 0.5) / float(STEPS);
			float dist_scale = 1.0 + h * cloud_thickness;
			vec2 p = base_proj * dist_scale + wind * (0.7 + 0.5 * h);

			float d = cloud_density(p, h);
			if (d > 0.005) {
				vec2 l_off1 = cloud_light_dir.xz * 0.12;
				vec2 l_off2 = cloud_light_dir.xz * 0.26;
				float d1 = cloud_density(p + l_off1, min(h + 0.12, 1.0));
				float d2 = cloud_density(p + l_off2, min(h + 0.25, 1.0));

				float occ = d1 * 0.65 + d2 * 0.45;
				float light_trans = exp(-occ * cloud_volume * 2.5);

				float lit = clamp(light_trans * 0.85 + h * 0.25 + sun_align * 0.15, 0.0, 1.0);

				vec3 cloud_col = mix(c_shd, c_mid, smoothstep(0.20, 0.52, lit));
				cloud_col = mix(cloud_col, c_lit, smoothstep(0.58, 0.88, lit));

				// ИСПРАВЛЕНО: нормальный порядок краёв smoothstep
				float rim = (1.0 - smoothstep(0.15, 0.55, d)) * smoothstep(0.03, 0.25, d);
				vec3 rim_col = vec3(1.0, 0.92, 0.78) * day_w
							 + vec3(1.0, 0.55, 0.22) * sunset_w
							 + vec3(0.65, 0.80, 1.0) * night_w;
				cloud_col += rim_col * rim * (0.3 + 0.45 * sun_align);

				float scatter = pow(sun_align, 5.0) * (1.0 - light_trans) * 0.5;
				cloud_col += rim_col * scatter * d;

				float alpha = 1.0 - exp(-d * cloud_volume * 0.45);

				cloud_accum += transmittance * alpha * cloud_col;
				transmittance *= (1.0 - alpha);

				if (transmittance < 0.02) {
					break;
				}
			}
		}

		float horizon_vis = smoothstep(0.012, 0.11, dir.y);
		col = col * mix(1.0, transmittance, horizon_vis) + cloud_accum * horizon_vis;
	}

	COLOR = col;
}
