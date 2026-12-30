shader_type spatial;
render_mode specular_schlick_ggx;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 wp;
float h(vec2 p) {
	return texture(noise_tex, p * 0.030 + vec2(TIME * 0.010, TIME * 0.006)).g + texture(noise_tex, p * 0.071 - vec2(TIME * 0.013, -TIME * 0.009)).g * 0.6;
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float e = 0.35;
	float c = h(wp.xz);
	vec2 g = vec2(h(wp.xz + vec2(e, 0.0)) - c, h(wp.xz + vec2(0.0, e)) - c) / e;
	float fade = clamp(1.0 - length(wp - CAMERA_POSITION_WORLD) / 130.0, 0.12, 1.0);
	vec3 n = normalize(vec3(-g.x * 1.9 * fade, 1.0, -g.y * 1.9 * fade));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float shore = 1.0 - smoothstep(0.0, 1.6, wp.z - 17.0 - c * 0.6);
	ALBEDO = mix(vec3(0.004, 0.010, 0.014), vec3(0.16, 0.17, 0.17), clamp(shore, 0.0, 1.0) * step(17.0, wp.z) * 0.5);
	ROUGHNESS = 0.09 + 0.10 * (1.0 - fade);
	SPECULAR = 0.65;
}
