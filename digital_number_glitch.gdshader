shader_type canvas_item;

uniform sampler2D digits_tex : filter_linear_mipmap;

// グリッド密度（中心と輪郭）
uniform float center_grid_rows = 100.0;
uniform float edge_grid_rows = 10.0;
// 輪郭とみなす太さ（UV基準）
uniform float edge_thickness = 0.025;

// 藍色グラデーションの調整
uniform vec4 indigo_color : source_color = vec4(0.08, 0.25, 0.55, 1.0); // 藍色
uniform float indigo_spread = 0.06;   // 中心からどれくらい内側まで藍色にするか
uniform float indigo_strength = 1.0;  // 藍色の強さ（0.0〜1.0）

// 流動的デジタル化の調整
uniform float digit_change_fps = 24.0;


// 外側へ流れる数字の調整
uniform vec2 trail_flow_dir = vec2(0.35, -1.0);
uniform float trail_length = 0.09;
uniform float trail_speed = 0.25;
uniform float trail_breakup = 0.32;

//半透明ブレンドの数値
uniform float edge_digit_opacity = 0.35;

// スクリプト（2D_Digitalnumber_glitch.gd）から一瞬だけ操作する値
uniform float glitch_amount = 0.0;
uniform float alpha_threshold = 0.15;
uniform float glow_intensity = 1.4;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

vec4 render_digit_at(sampler2D tex, sampler2D d_tex, vec2 uv, float rows, float aspect, float time_step, float seed_offset, float outer_factor) {
	vec2 grid_dims = vec2(rows * aspect, rows);
	vec2 cell_id = floor(uv * grid_dims);
	vec2 cell_center = (cell_id + 0.5) / grid_dims;

	if (cell_center.x < 0.0 || cell_center.x > 1.0 || cell_center.y < 0.0 || cell_center.y > 1.0) {
		return vec4(0.0);
	}

	vec4 src = texture(tex, cell_center);
	float rnd = hash21(cell_id + vec2(time_step * 0.37 + seed_offset, time_step * 0.71));
	int digit = int(floor(rnd * 10.0)) % 10;

	vec2 local_uv = fract(uv * grid_dims);
	vec2 digit_uv = vec2((float(digit) + local_uv.x) / 10.0, local_uv.y);
	vec4 d_col = texture(d_tex, digit_uv);

	// 中心は元画像の色、外側に行くほど藍色にブレンド
	vec3 tinted_rgb = mix(src.rgb, indigo_color.rgb, outer_factor);
	return vec4(tinted_rgb * d_col.rgb * glow_intensity, src.a * d_col.a);
}

void fragment() {
	vec2 tex_px = 1.0 / TEXTURE_PIXEL_SIZE;
	float aspect = tex_px.x / tex_px.y;
	float time_step = floor(TIME * digit_change_fps);

	vec2 uv = UV;
	if (glitch_amount > 0.01) {
		float slice_id = floor(uv.y * 28.0);
		float slice_rnd = hash21(vec2(slice_id, time_step)) - 0.5;
		uv.x += slice_rnd * 0.04 * glitch_amount;
	}

	vec4 base_col = texture(TEXTURE, uv);

	float grid_scale = mix(1.0, 0.35, glitch_amount);
	float cur_center_rows = max(4.0, center_grid_rows * grid_scale);
	float cur_edge_rows = max(4.0, edge_grid_rows * grid_scale);

	// 1. 立ち絵内部の処理
	if (base_col.a >= alpha_threshold) {
		float min_a = 1.0;
		float avg_a_wide = 0.0;

		for (int i = 0; i < 8; i++) {
			float ang = float(i) * 0.785398;
			vec2 dir_i = vec2(cos(ang), sin(ang));

			// グリッド切り替え用（細い輪郭判定）
			vec2 n_uv = clamp(uv + dir_i * edge_thickness, vec2(0.0), vec2(1.0));
			min_a = min(min_a, texture(TEXTURE, n_uv).a);

			// 藍色グラデーション用（広めの輪郭距離判定）
			vec2 w_uv = clamp(uv + dir_i * indigo_spread, vec2(0.0), vec2(1.0));
			avg_a_wide += texture(TEXTURE, w_uv).a * 0.125;
		}

		float is_center = smoothstep(0.1, 0.9, min_a);
		// 中心(0.0)から輪郭(1.0)へ向かって滑らかに藍色化
		float outer_factor = smoothstep(0.98, 0.35, avg_a_wide) * indigo_strength;

		vec4 center_digit = render_digit_at(TEXTURE, digits_tex, uv, cur_center_rows, aspect, time_step, 0.0, outer_factor);
		vec4 edge_digit = render_digit_at(TEXTURE, digits_tex, uv, cur_edge_rows, aspect, time_step, 13.7, outer_factor);
		vec4 digit_col = mix(edge_digit, center_digit, step(0.5, is_center));

		float digit_mask = clamp((1.0 - is_center) * edge_digit_opacity + glitch_amount * 0.8, 0.0, 1.0);

		COLOR = mix(base_col, digit_col, digit_mask);
	}
	// 2. 立ち絵の外側：藍色になりながら途切れ途切れに流れて消える処理
	else {
		vec2 dir = normalize(trail_flow_dir);
		vec2 to_center = normalize(vec2(0.5) - uv + vec2(0.0001));
		vec2 sample_back_dir = normalize(mix(-dir, to_center, 0.45));

		float trail_alpha = 0.0;
		vec3 trail_rgb = vec3(0.0);
		const int STEPS = 5;

		for (int s = 1; s <= STEPS; s++) {
			float t = float(s) / float(STEPS);
			vec2 back_uv = uv + sample_back_dir * (trail_length * t);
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
			vec2 scrolled_uv = uv - dir * (TIME * trail_speed);
			vec2 grid_dims = vec2(cur_edge_rows * aspect, cur_edge_rows);
			vec2 cell_id = floor(scrolled_uv * grid_dims);
			vec2 local_uv = fract(scrolled_uv * grid_dims);

			float cell_alive = hash21(cell_id + vec2(floor(TIME * 4.0) * 0.19, 7.3));
			float breakup_mask = smoothstep(trail_breakup, trail_breakup + 0.15, cell_alive + trail_alpha * 0.3);

			float rnd = hash21(cell_id + vec2(time_step * 0.37, time_step * 0.71));
			int digit = int(floor(rnd * 10.0)) % 10;
			vec2 digit_uv = vec2((float(digit) + local_uv.x) / 10.0, local_uv.y);
			vec4 d_tex = texture(digits_tex, digit_uv);

			// 輪郭外側はしっかり藍色へ寄せる
			vec3 outer_rgb = mix(trail_rgb, indigo_color.rgb, indigo_strength);
			float final_a = d_tex.a * trail_alpha * breakup_mask;
			COLOR = vec4(outer_rgb * d_tex.rgb * glow_intensity, final_a);
		} else {
			COLOR = vec4(0.0);
		}
	}
}