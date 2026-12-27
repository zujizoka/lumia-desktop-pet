shader_type canvas_item;

// Viền nét vẽ anime màu nâu ấm (#4A332D) mượt theo alpha SubViewport 3D
// Không bao giờ lỗi GL Compatibility cull_front, sắc nét mọi góc nhìn trên Intel Iris Xe!

uniform vec4 outline_color : source_color = vec4(0.29, 0.20, 0.176, 0.92);
uniform float outline_px : hint_range(0.5, 4.0) = 1.6;

void fragment() {
	vec4 col = texture(TEXTURE, UV);
	if (col.a >= 0.92) {
		COLOR = col;
	} else {
		vec2 px = TEXTURE_PIXEL_SIZE * outline_px;
		float max_a = 0.0;
		max_a = max(max_a, texture(TEXTURE, UV + vec2( px.x,  0.0)).a);
		max_a = max(max_a, texture(TEXTURE, UV + vec2(-px.x,  0.0)).a);
		max_a = max(max_a, texture(TEXTURE, UV + vec2( 0.0,  px.y)).a);
		max_a = max(max_a, texture(TEXTURE, UV + vec2( 0.0, -px.y)).a);
		max_a = max(max_a, texture(TEXTURE, UV + vec2( px.x,  px.y) * 0.72).a);
		max_a = max(max_a, texture(TEXTURE, UV + vec2(-px.x,  px.y) * 0.72).a);
		max_a = max(max_a, texture(TEXTURE, UV + vec2( px.x, -px.y) * 0.72).a);
		max_a = max(max_a, texture(TEXTURE, UV + vec2(-px.x, -px.y) * 0.72).a);
		float ol_a = clamp(max_a * outline_color.a, 0.0, 1.0);
		vec3 blended = mix(outline_color.rgb, col.rgb, col.a);
		COLOR = vec4(blended, max(col.a, ol_a));
	}
}
