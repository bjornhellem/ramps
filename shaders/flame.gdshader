shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
uniform vec3 hot : source_color = vec3(0.75, 0.93, 1.0);
uniform vec3 cool : source_color = vec3(0.1, 0.35, 1.0);
void fragment() {
	float k = clamp(1.0 - UV.y * 2.0, 0.0, 1.0);
	float flick = 0.8 + 0.2 * sin(TIME * 90.0 + UV.y * 40.0);
	float edge = pow(abs(dot(NORMAL, VIEW)), 1.5);
	ALBEDO = mix(hot, cool, smoothstep(0.0, 0.6, k)) * 2.4 * flick;
	ALPHA = edge * (1.0 - k) * 0.9;
}
