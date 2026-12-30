shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float power = 1.0;
void vertex() {
	// billboard around the vertical axis
	vec3 o = MODEL_MATRIX[3].xyz;
	vec3 f = CAMERA_POSITION_WORLD - o; f.y = 0.0; f = normalize(f);
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f));
	vec3 w = o + r * VERTEX.x * length(MODEL_MATRIX[0].xyz) + vec3(0.0, 1.0, 0.0) * VERTEX.y * length(MODEL_MATRIX[1].xyz);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(w, 1.0);
}
void fragment() {
	vec2 uv = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float n = texture(noise_tex, vec2(uv.x * 0.22 + 0.4, uv.y * 0.28 - TIME * 0.55)).g;
	float m = texture(noise_tex, vec2(uv.x * 0.45, uv.y * 0.5 - TIME * 0.95)).g;
	uv.x += (n - 0.5) * uv.y * 1.1;
	float body = 1.0 - abs(uv.x) / mix(0.72, 0.10, pow(uv.y, 0.8));
	float f = clamp(body, 0.0, 1.0) * smoothstep(0.0, 0.10, uv.y) * (1.0 - uv.y);
	f = smoothstep(0.10, 0.62, f * (0.55 + n + m * 0.7));
	ALBEDO = mix(vec3(0.95, 0.16, 0.015), vec3(1.0, 0.72, 0.28), f * f) * f * power * 2.2;
}
