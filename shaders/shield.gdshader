shader_type spatial;
render_mode unshaded, blend_add, cull_back, shadows_disabled, depth_draw_never;
void fragment() {
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.5);
	float hex = 0.5 + 0.5 * sin(UV.x * 70.0) * sin(UV.y * 45.0 + TIME * 3.0);
	ALBEDO = vec3(0.3, 0.75, 1.0) * (rim * 1.6 + hex * 0.12);
	ALPHA = clamp(rim + hex * 0.1, 0.0, 1.0);
}
