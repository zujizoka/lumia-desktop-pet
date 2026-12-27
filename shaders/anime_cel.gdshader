shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

// Anime NPR Cel-Shading chuẩn màu 2D cho Lumia 3D trên Godot 4.7.2 (GL Compatibility / Intel Iris Xe)
// Chống cháy sáng (chia LIGHT_COLOR cho PI) và dùng shadow_tint ấm (đào/oải hương) thay vì bóng xám đục.

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_texture = false;
uniform vec3 shadow_tint : source_color = vec3(0.88, 0.82, 0.84);
uniform float cel_threshold : hint_range(-0.5, 0.8) = 0.12;
uniform float cel_softness : hint_range(0.01, 0.35) = 0.08;
uniform float rim_strength : hint_range(0.0, 0.6) = 0.10;
uniform vec3 rim_color : source_color = vec3(1.0, 0.98, 0.96);
uniform bool unlit_mode = false;
uniform bool use_alpha_scissor = false;
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.22;

void fragment() {
	vec4 base = albedo_color;
	if (use_texture) {
		base *= texture(albedo_tex, UV);
	}
	if (use_alpha_scissor) {
		ALPHA = base.a;
		ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	}
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	ALBEDO = base.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	if (unlit_mode) {
		EMISSION = base.rgb;
		ALBEDO = vec3(0.0);
	}
}

void light() {
	if (unlit_mode) {
		DIFFUSE_LIGHT = vec3(0.0);
	} else {
		float ndotl = dot(NORMAL, LIGHT);
		float cel = smoothstep(cel_threshold - cel_softness, cel_threshold + cel_softness, ndotl);
		vec3 lit = ALBEDO;
		vec3 shaded = ALBEDO * shadow_tint;
		vec3 col = mix(shaded, lit, cel);

		// Viền sáng nhẹ kiểu anime
		float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float rim = pow(1.0 - ndotv, 3.2) * rim_strength * smoothstep(-0.1, 0.5, ndotl);
		col += rim_color * rim;

		// Godot 4 nhân LIGHT_COLOR với PI (~3.14159) -> chia PI để giữ đúng 100% màu sRGB gốc!
		vec3 norm_light = min(LIGHT_COLOR / 3.14159265, vec3(1.05));
		DIFFUSE_LIGHT += col * norm_light * ATTENUATION;
	}
}

