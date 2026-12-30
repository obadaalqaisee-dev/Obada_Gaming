shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.25, 1.0, 0.65);
void fragment() {
	float up = 1.0 - UV.y;
	ALBEDO = tint * (pow(1.0 - up, 3.0) * 0.55 + 0.35 * smoothstep(0.06, 0.0, abs(fract(up * 2.0 - TIME * 0.45) - 0.5)) * (1.0 - up));
}
