shader_type spatial;
// Car paint: a stripe, a clear coat, and dirt that creeps up from below.
uniform vec3 paint : source_color = vec3(0.9, 0.3, 0.1);
uniform vec3 second : source_color = vec3(0.95, 0.92, 0.85);
uniform vec3 dirt : source_color = vec3(0.25, 0.17, 0.1);
uniform int pattern = 0;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap;
varying vec3 p;
void vertex() { p = VERTEX; }
void fragment() {
	float s = 0.0;
	if (pattern == 0) s = smoothstep(0.02, 0.0, abs(abs(p.x) - 0.2) - 0.09);
	else if (pattern == 1) s = step(0.5, fract((p.z + p.y * 0.8) * 1.1)) * smoothstep(0.02, 0.0, p.y - 0.12);
	else if (pattern == 2) s = smoothstep(0.55, 0.6, abs(p.x) + p.y * 0.4);
	else if (pattern == 3) s = step(0.5, fract((p.z + abs(p.x) * 0.9) * 1.25));
	else if (pattern == 4) s = smoothstep(0.03, 0.0, abs(p.y - 0.12 - sin(p.z * 3.0) * 0.07) - 0.05);
	else s = smoothstep(0.02, 0.0, abs(p.x) - 0.24 - p.z * 0.06);
	float g = texture(grain, p.xz * 0.35 + p.y * 0.2).r;
	float d = smoothstep(0.22, -0.4, p.y + (g - 0.5) * 0.75) * 0.8;
	vec3 base = mix(paint, pattern == 3 ? vec3(0.03) : second, s);
	ALBEDO = mix(base, dirt, d);
	METALLIC = 0.25 * (1.0 - d);
	ROUGHNESS = mix(0.32, 0.95, d);
	CLEARCOAT = 0.7 * (1.0 - d);
	CLEARCOAT_ROUGHNESS = 0.12;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
