shader_type canvas_item;
render_mode unshaded;

// ───────── 泡（下から上へシュワシュワ）─────────
uniform sampler2D noise_texture : repeat_enable;
uniform float effect_strength : hint_range(0.0, 2.0) = 0.0;
uniform float phase = 0.0;
uniform float bubble_contrast : hint_range(1.0, 8.0) = 3.0;
uniform vec4 glow_color : source_color = vec4(0.0, 0.5, 1.0, 1.0);

// ───────── 発光（白飛び防止調整済み）─────────
uniform vec4 emit_color : source_color = vec4(0.449, 1.0, 0.863, 1.0);
uniform float emit : hint_range(0.0, 2.0) = 0.0;
uniform float flash : hint_range(0.0, 3.0) = 0.0;
uniform float halo : hint_range(0.0, 2.0) = 0.0;
uniform float halo_radius : hint_range(1.0, 120.0) = 40.0;
uniform float pulse_speed : hint_range(0.0, 20.0) = 7.0;
uniform float pulse_amount : hint_range(0.0, 1.0) = 0.25;

void fragment() {
	vec4 tex_color = texture(TEXTURE, UV);
	float body = tex_color.a;

	// 1. 泡（下から上へ＋2層重ね）
	vec2 noise_uv1 = UV;
	noise_uv1.y += phase;
	noise_uv1.x += sin(phase * 0.6 + UV.y * 3.0) * 0.08;
	float b1 = pow(texture(noise_texture, noise_uv1).r, bubble_contrast);

	vec2 noise_uv2 = UV * 2.8 + vec2(0.37, 0.19);
	noise_uv2.y += phase * 1.7;
	noise_uv2.x -= sin(phase * 1.1 + UV.y * 5.0) * 0.05;
	float b2 = pow(texture(noise_texture, noise_uv2).r, bubble_contrast + 1.5);

	float bubbles = (b1 * 0.6 + b2 * 0.9) * effect_strength;

	vec3 rgb = mix(tex_color.rgb, glow_color.rgb, clamp(bubbles, 0.0, 1.0));
	rgb += glow_color.rgb * bubbles * 0.35;

	// 2. 数字そのものの発光（上限キャップ付き）
	float pulse = 1.0 + sin(TIME * pulse_speed) * pulse_amount;
	rgb += emit_color.rgb * (emit * pulse + flash) * 0.5 * body;
	rgb = min(rgb, vec3(1.05));

	// 3. 外側へにじむ光（ふんわり抑えめ）
	float halo_a = 0.0;
	float halo_gain = halo + flash * 0.5;
	if (halo_gain > 0.001) {
		vec2 px = TEXTURE_PIXEL_SIZE * halo_radius;
		float acc = 0.0;
		for (int ring = 1; ring <= 3; ring++) {
			float r = float(ring) / 3.0;
			for (int i = 0; i < 12; i++) {
				float a = (float(i) + float(ring) * 0.5) * 0.5235988;
				acc += texture(TEXTURE, UV + vec2(cos(a), sin(a)) * px * r).a;
			}
		}
		halo_a = clamp(pow(acc / 36.0, 1.4) * 0.55 * halo_gain, 0.0, 0.65);
	}

	// 4. 合成
	float out_a = body + halo_a * (1.0 - body);
	vec3 out_rgb = (rgb * body + emit_color.rgb * halo_a * (1.0 - body)) / max(out_a, 0.0001);
	COLOR = vec4(out_rgb, out_a);
}
