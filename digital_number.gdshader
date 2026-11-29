
shader_type canvas_item;

uniform sampler2D digits_tex : filter_linear_mipmap;

// 輪郭の数字サイズと太さ・透け具合
uniform float edge_grid_rows = 18.0;
uniform float edge_thickness = 0.015;
uniform float edge_digit_opacity : hint_range(0.0, 1.0) = 0.35;
uniform float digit_change_fps = 24.0;

// 藍色グラデーションの調整
uniform vec4 indigo_color : source_color = vec4(0.08, 0.25, 0.55, 1.0);
uniform float indigo_spread = 0.04;
uniform float indigo_strength : hint_range(0.0, 1.0) = 0.85;

// 外側へ流れる数字の調整
uniform vec2 trail_flow_dir = vec2(0.35, -1.0);
uniform float trail_length = 0.09;
uniform float trail_speed = 0.25;
uniform float trail_breakup = 0.32;

uniform float alpha_threshold = 0.15;
uniform float glow_intensity = 1.4;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec4 base_col = texture(TEXTURE, UV);
	vec2 tex_px = 1.0 / TEXTURE_PIXEL_SIZE;
	float aspect = tex_px.x / tex_px.y;
	float time_step = floor(TIME * digit_change_fps);

	// 1. 本体（輪郭だけ半透明で藍色の数字を混ぜる）
	if (base_col.a >= alpha_threshold) {
		float min_a = 1.0;
		float avg_a_wide = 0.0;
		for (int i = 0; i < 8; i++) {
			float ang = float(i) * 0.785398;
			vec2 dir_i = vec2(cos(ang), sin(ang));

			vec2 n_uv = clamp(UV + dir_i * edge_thickness, vec2(0.0), vec2(1.0));
			min_a = min(min_a, texture(TEXTURE, n_uv).a);

			vec2 w_uv = clamp(UV + dir_i * indigo_spread, vec2(0.0), vec2(1.0));
			avg_a_wide += texture(TEXTURE, w_uv).a * 0.125;
		}

		float is_center = smoothstep(0.1, 0.9, min_a);
		float outer_factor = smoothstep(0.98, 0.35, avg_a_wide) * indigo_strength;

		vec2 grid_dims = vec2(edge_grid_rows * aspect, edge_grid_rows);
		vec2 cell_id = floor(UV * grid_dims);
		vec2 cell_center = clamp((cell_id + 0.5) / grid_dims, vec2(0.0), vec2(1.0));
		vec4 src = texture(TEXTURE, cell_center);

		float rnd = hash21(cell_id + vec2(time_step * 0.37, time_step * 0.71));
		int digit = int(floor(rnd * 10.0)) % 10;

		vec2 local_uv = fract(UV * grid_dims);
		vec2 digit_uv = vec2((float(digit) + local_uv.x) / 10.0, local_uv.y);
		vec4 d_col = texture(digits_tex, digit_uv);

		vec3 tinted_rgb = mix(src.rgb, indigo_color.rgb, outer_factor);
		vec4 edge_digit = vec4(tinted_rgb * d_col.rgb * glow_intensity, src.a * d_col.a);

		float digit_mask = (1.0 - is_center) * edge_digit_opacity;
		COLOR = mix(base_col, edge_digit, digit_mask);
	}
	// 2. 外側（藍色の数字が途切れ途切れに流れて消える）
	else {
		vec2 dir = normalize(trail_flow_dir);
		vec2 to_center = normalize(vec2(0.5) - UV + vec2(0.0001));
		vec2 sample_back_dir = normalize(mix(-dir, to_center, 0.45));

		float trail_alpha = 0.0;
		vec3 trail_rgb = vec3(0.0);
		const int STEPS = 5;

		for (int s = 1; s <= STEPS; s++) {
			float t = float(s) / float(STEPS);
			vec2 back_uv = UV + sample_back_dir * (trail_length * t);
			if (back_uv.x >= 0.0 && back_uv.x <= 1.0 && back_uv.y >= 0.0 && back_uv.y <= 1.0) {
				vec4 s_col = texture(TEXTURE, back_uv);
				if (s_col.a > alpha_threshold) {
					float fade = (1.0 - t);
					if (fade > trail_alpha) {
						trail_alpha = fade;
						trail_rgb = s_col.rgb;
					}
				}
			}
		}

		if (trail_alpha > 0.01) {
			vec2 scrolled_uv = UV - dir * (TIME * trail_speed);
			vec2 grid_dims = vec2(edge_grid_rows * aspect, edge_grid_rows);
			vec2 cell_id = floor(scrolled_uv * grid_dims);
			vec2 local_uv = fract(scrolled_uv * grid_dims);

			float cell_alive = hash21(cell_id + vec2(floor(TIME * 4.0) * 0.19, 7.3));
			float breakup_mask = smoothstep(trail_breakup, trail_breakup + 0.15, cell_alive + trail_alpha * 0.3);

			float rnd = hash21(cell_id + vec2(time_step * 0.37, time_step * 0.71));
			int digit = int(floor(rnd * 10.0)) % 10;
			vec2 digit_uv = vec2((float(digit) + local_uv.x) / 10.0, local_uv.y);
			vec4 d_tex = texture(digits_tex, digit_uv);

			vec3 outer_rgb = mix(trail_rgb, indigo_color.rgb, indigo_strength);
			float final_a = d_tex.a * trail_alpha * breakup_mask;
			COLOR = vec4(outer_rgb * d_tex.rgb * glow_intensity, final_a);
		} else {
			COLOR = vec4(0.0);
		}
	}
}