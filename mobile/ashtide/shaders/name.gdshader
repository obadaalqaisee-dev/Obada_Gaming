shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, depth_draw_opaque;
// The opening name: struck steel that an ember line writes from side to side, and that later crumbles into ash.
// mask is the text drawn once into a texture, so any font or script works.
uniform sampler2D mask : filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 ember : source_color = vec3(1.0, 0.36, 0.08);
uniform float aspect = 8.0;
uniform float reveal = -0.3;   // -0.3 hidden .. 1.4 written
uniform float crumble = 0.0;   // 0 whole .. 1 gone
void fragment() {
	vec2 nuv = vec2(UV.x * aspect, UV.y) * 0.45;
	vec3 n = texture(noise_tex, nuv).rgb;
	float grain = texture(noise_tex, nuv * 5.0).b;
	float a = texture(mask, UV).r;
	float w = reveal - UV.x + (n.g - 0.5) * 0.10;
	float c = n.g * 0.6 + grain * 0.25 + UV.y * 0.15 - crumble * 1.15 + 0.06;
	vec2 px = 2.5 / vec2(textureSize(mask, 0));
	float dx = texture(mask, UV + vec2(px.x, 0.0)).r - texture(mask, UV - vec2(px.x, 0.0)).r;
	float dy = texture(mask, UV + vec2(0.0, px.y)).r - texture(mask, UV - vec2(0.0, px.y)).r;
	float on = step(0.0, w) * step(0.0, crumble > 0.001 ? c : 1.0);
	float hot = exp(-max(w, 0.0) * 14.0) + (crumble > 0.001 ? exp(-max(c, 0.0) * 24.0) : 0.0);
	float bevel = clamp(length(vec2(dx, dy)), 0.0, 1.0);
	ALPHA = smoothstep(0.35, 0.65, a) * on;
	ALBEDO = mix(vec3(0.78, 0.75, 0.70), vec3(0.34, 0.32, 0.31), grain * 0.55 + UV.y * 0.25);
	METALLIC = 0.55;
	ROUGHNESS = 0.34 + grain * 0.25;
	NORMAL_MAP = vec3(0.5 - dx * 0.5, 0.5 + dy * 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.4;
	EMISSION = ember * hot * 2.6 + vec3(0.62, 0.52, 0.42) * (0.10 + 0.55 * bevel * max(0.0, dy + 0.25));
}
