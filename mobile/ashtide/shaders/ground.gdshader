shader_type spatial;
// Quay surface: tiled asphalt, macro variation, rain puddles, drifted ash and painted markings.
uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float tile = 0.30;
uniform float wetness = 1.0;
uniform float quay_edge = 17.0;
varying vec3 wp;

void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 uv = wp.xz * tile;
	vec3 a = texture(albedo_tex, uv).rgb;
	vec3 orm = texture(orm_tex, uv).rgb;
	float macro = texture(noise_tex, wp.xz * 0.021).g;
	float mid = texture(noise_tex, wp.xz * 0.083 + 0.31).g;
	float grain = texture(noise_tex, wp.xz * 0.9).b;
	float puddle = smoothstep(0.55, 0.64, macro * 0.72 + mid * 0.34) * wetness;
	float damp = smoothstep(0.38, 0.62, macro * 0.72 + mid * 0.34) * wetness;
	vec3 col = a * mix(0.62, 1.05, macro);
	// lane paint and the hazard band along the water
	float wear = smoothstep(0.30, 0.55, grain * 0.6 + mid * 0.55);
	float lane = step(abs(abs(wp.x) - 7.0), 0.07) * step(-13.5, wp.z) * step(wp.z, 13.6);
	float edge = step(quay_edge - 1.15, wp.z) * step(wp.z, quay_edge - 0.55);
	float stripe = step(0.5, fract((wp.x + wp.z) * 0.62));
	col = mix(col, vec3(0.42, 0.36, 0.20), lane * wear * 0.7);
	col = mix(col, mix(vec3(0.035), vec3(0.50, 0.30, 0.03), stripe), edge * wear * 0.85);
	float ash = smoothstep(0.56, 0.80, texture(noise_tex, wp.xz * 0.047 + 0.6).g + grain * 0.18) * (1.0 - damp);
	col = mix(col, vec3(0.20, 0.20, 0.205), ash * 0.65);
	col *= mix(1.0, 0.46, damp);
	ALBEDO = col;
	AO = orm.r;
	ROUGHNESS = mix(mix(orm.g, 0.42, damp), 0.045, puddle);
	SPECULAR = mix(0.4, 0.62, puddle);
	NORMAL_MAP = mix(texture(normal_tex, uv).rgb, vec3(0.5, 0.5, 1.0), puddle * 0.94);
	NORMAL_MAP_DEPTH = 1.1;
}
