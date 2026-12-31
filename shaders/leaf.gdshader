shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
// Leaves, needles and grass: painted per corner, and moved by the wind.
uniform float sway = 0.05;
uniform float shine = 0.0;
uniform vec4 tint_a : source_color = vec4(1.0);
uniform vec4 tint_b : source_color = vec4(1.0);
global uniform vec4 wind;
global uniform vec4 pusher;       // our car: the grass bends away from it
uniform float bends = 0.0;
varying vec3 c;
void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float up = max(VERTEX.y, 0.0);
	float w = sin(TIME * 1.7 + o.x * 0.13 + o.z * 0.11) + 0.5 * sin(TIME * 4.3 + at.x * 0.7 + at.z * 0.5);
	vec3 push = vec3(wind.x, 0.0, wind.y) * w * sway * up * up;
	vec3 d = at - pusher.xyz;
	push += bends * up * normalize(vec3(d.x, 0.001, d.z)) * smoothstep(2.6, 0.6, length(d)) * 1.3;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(push, 0.0)).xyz;
	float r = fract(sin(dot(o.xz, vec2(12.98, 78.23))) * 43758.5);
	c = pow(COLOR.rgb, vec3(2.2)) * mix(tint_a.rgb, tint_b.rgb, r);
}
void fragment() {
	ALBEDO = c;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	EMISSION = c * shine;
	BACKLIGHT = c * 0.35;
}
