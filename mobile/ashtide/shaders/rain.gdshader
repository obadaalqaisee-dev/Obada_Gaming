shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform, fog_disabled;
// Streaks in a box that wraps around the camera: one draw call, nothing to simulate. Dry under the roof north of roof_z.
uniform vec3 box = vec3(20.0, 9.0, 20.0);
uniform float roof_z = -18.6;
uniform vec3 tint : source_color = vec3(0.55, 0.66, 0.80);
varying float fade;

void vertex() {
	vec3 lean = vec3(-1.6, -13.0, 0.9);
	vec3 p = INSTANCE_CUSTOM.xyz * box + lean * TIME * (0.85 + 0.3 * INSTANCE_CUSTOM.w);
	vec3 low = CAMERA_POSITION_WORLD - box * vec3(0.5, 0.45, 0.5);
	vec3 w = low + mod(p - low, box);
	vec3 away = w - CAMERA_POSITION_WORLD;
	vec3 along = normalize(lean);
	vec3 side = normalize(cross(along, away));
	float far = length(away);
	w += side * VERTEX.x * (0.010 + far * 0.0010) + along * VERTEX.y * 0.55;
	fade = smoothstep(0.8, 2.5, far) * smoothstep(10.0, 6.0, far) * step(roof_z, w.z) * step(0.0, w.y);
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	ALBEDO = tint * fade * across * 0.34 * sin(UV.y * PI);
}
