// The Ashen: charcoal skin split by embers. COLOR = (skin, eyes, mouth) masks painted by the character pipeline.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 ember : source_color = vec3(1.0, 0.27, 0.045);
instance uniform float heat = 0.0;
instance uniform float dissolve = 0.0;
instance uniform float seed = 0.0;
varying float wy;

void vertex() {
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	vec3 base = texture(albedo_tex, UV).rgb;
	vec3 n = texture(noise_tex, UV * 5.0 + seed).rgb;
	float grain = texture(noise_tex, UV * 17.0 + seed * 1.7).b;
	float skin = COLOR.r;
	float patchy = smoothstep(0.42, 0.68, n.g);
	float crack = (1.0 - smoothstep(0.02, 0.14, n.r)) * patchy;
	float lum = dot(base, vec3(0.3, 0.6, 0.1));
	vec3 ash = mix(vec3(0.035, 0.036, 0.040), vec3(0.30, 0.30, 0.31), clamp(lum * 1.7 + grain * 0.35 - 0.12, 0.0, 1.0));
	vec3 col = mix(base, ash, skin * 0.88);
	col *= mix(1.0, 0.18, crack * skin);
	float grime = smoothstep(0.30, 0.75, texture(noise_tex, UV * 2.3 + seed * 0.37).g);
	col = mix(col, col * vec3(0.30, 0.24, 0.21), grime * (1.0 - skin) * 0.85);
	col = mix(col, vec3(0.33, 0.33, 0.34), (1.0 - skin) * smoothstep(0.55, 0.9, grain) * 0.35);
	float pulse = 0.72 + 0.28 * sin(TIME * 2.6 + seed * 40.0 + n.g * 9.0);
	vec3 glow = ember * crack * skin * (1.15 + heat * 2.6) * pulse;
	glow += ember * COLOR.b * 0.25 * pulse;
	glow += vec3(1.0, 0.42, 0.10) * COLOR.g * 3.4;
	ALBEDO = col;
	ROUGHNESS = mix(0.86, 0.68, skin);
	SPECULAR = 0.3;
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = 1.15;
#ifdef DISSOLVE
	float k = n.g * 0.65 + n.b * 0.25 + (1.0 - clamp(wy * 0.55, 0.0, 1.0)) * 0.10;
	float e = k - dissolve * 1.08;
	if (e < 0.0) { discard; }
	glow += ember * (1.0 - smoothstep(0.0, 0.075, e)) * step(0.001, dissolve) * 7.0;
#endif
	EMISSION = glow;
}
