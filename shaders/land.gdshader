shader_type spatial;
// The ground: wild land, rock where it is steep, the road, ice, and painted arrows before the jumps.
uniform vec3 low : source_color;
uniform vec3 low2 : source_color;
uniform vec3 rock : source_color;
uniform vec3 road : source_color;
uniform float snow = 999.0;
uniform float strata = 0.0;
uniform float glow = 0.0;           // lava light near the bottom
uniform vec3 glow_color : source_color = vec3(1.0, 0.25, 0.03);
uniform float size = 640.0;
uniform sampler2D plan : filter_linear, repeat_disable;       // road, cliff, ice, along the road
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D dents : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 w;
varying vec3 wn;
void vertex() {
	w = VERTEX;
	wn = NORMAL;
}
void fragment() {
	vec4 p = texture(plan, w.xz / size + 0.5);
	vec3 n = normalize(wn);
	float big = texture(grain, w.xz * 0.009).r;
	float mid = texture(grain, w.xz * 0.06).r;
	float fine = texture(grain, w.xz * 0.37).r;
	float side = texture(grain, vec2(w.x + w.z, w.y * 1.3) * 0.07).r;
	float side2 = texture(grain, vec2(w.x - w.z, w.y * 1.6) * 0.3).r;
	fine = mix(fine, side2, smoothstep(0.9, 0.72, n.y));
	vec3 wild = mix(low, low2, smoothstep(0.35, 0.68, big * 0.6 + mid * 0.4));
	wild *= 0.72 + fine * 0.56;
	float steep = smoothstep(0.80, 0.66, n.y + (mid - 0.5) * 0.16);
	vec3 stone = rock * (0.5 + side * 0.65 + side2 * 0.4);
	float band = sin(w.y * 1.7 + side * 3.0) * 0.5 + 0.5;
	stone = mix(stone, mix(stone * 0.72, stone * 1.35 + vec3(0.05, 0.03, 0.0), band), strata);
	float white = smoothstep(snow - 6.0, snow + 6.0, w.y + (mid - 0.5) * 14.0);
	wild = mix(wild, vec3(0.86, 0.9, 0.96) * (0.85 + fine * 0.2), white);
	vec3 c = mix(wild, stone, max(steep, p.g * smoothstep(0.93, 0.8, n.y)));
	float r = smoothstep(0.35, 0.65, p.r + (mid - 0.5) * 0.5 + (fine - 0.5) * 0.25) * smoothstep(0.55, 0.75, n.y);
	vec3 dirt = road * (0.68 + fine * 0.4 + mid * 0.25);
	// tracks worn by wheels
	float worn = smoothstep(0.55, 1.0, p.r) * (0.5 + 0.5 * smoothstep(0.4, 0.6, texture(grain, w.xz * 0.02).r));
	dirt *= 1.0 - worn * 0.16;
	c = mix(c, dirt, r);
	float ice = smoothstep(0.4, 0.6, p.b) * r;
	c = mix(c, vec3(0.36, 0.62, 0.78) + (side2 - 0.5) * 0.2 + smoothstep(0.47, 0.5, mid) * smoothstep(0.53, 0.5, mid) * 0.35, ice);
	ALBEDO = c;
	ROUGHNESS = mix(mix(0.95, 0.78, steep), 0.08, ice);
	SPECULAR = mix(0.25, 0.6, ice);
	vec3 d = texture(dents, w.xz * 0.21).xyz * 2.0 - 1.0;
	vec3 d2 = texture(dents, vec2(w.x + w.z, w.y) * 0.12).xyz * 2.0 - 1.0;
	float far = clamp(1.0 - length(VERTEX) / 170.0, 0.0, 1.0);
	vec3 bent = n + (vec3(d.x, 0.0, d.y) * mix(0.55, 0.8, r) * (1.0 - ice) + vec3(d2.x, d2.y, d2.x) * steep * 1.1) * far;
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
	AO = clamp(0.6 + fine * 0.7, 0.0, 1.0);
	float hot = glow * smoothstep(6.0, -1.0, w.y);
	EMISSION = glow_color * hot * (0.25 + side * side2 * 1.6);
}
