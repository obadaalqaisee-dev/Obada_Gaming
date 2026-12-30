shader_type canvas_item;
uniform float hurt = 0.0;
uniform float base = 0.42;
uniform sampler2D noise_tex : repeat_enable;
void fragment() {
	vec2 p = (UV - 0.5) * vec2(1.75, 1.75);
	float r = dot(p, p);
	float n = texture(noise_tex, UV * vec2(2.0, 1.0)).g;
	float h = smoothstep(0.35, 1.5, r + n * 0.5) * hurt;
	COLOR = vec4(mix(vec3(0.0), vec3(0.55, 0.05, 0.01), clamp(h * 2.0, 0.0, 1.0)), clamp(smoothstep(0.35, 1.9, r) * base + h * 0.75, 0.0, 0.92));
}
