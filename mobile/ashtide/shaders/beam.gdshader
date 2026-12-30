shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Cheap light shaft: UV.y runs along the beam, fades at grazing angles and near the camera.
uniform vec3 tint : source_color = vec3(1.0, 0.85, 0.6);
uniform float strength = 0.2;
void fragment() {
	float rim = pow(abs(dot(NORMAL, VIEW)), 1.6);
	float near = smoothstep(0.4, 3.0, -VERTEX.z);
	ALBEDO = tint * strength * rim * pow(clamp(1.0 - UV.y * 2.0, 0.0, 1.0), 1.5) * near;
}
