shader_type sky;
// Sky, sun, slow clouds, and rows of far mountains.
uniform vec3 top : source_color;
uniform vec3 low : source_color;
uniform vec3 hill : source_color = vec3(0.4, 0.5, 0.6);
uniform float cloud = 0.5;
uniform float stars = 0.0;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
float peak(float a, float f, float s) {
	return texture(grain, vec2(a * f + s, s * 0.37)).r * 0.65 + texture(grain, vec2(a * f * 3.1 + s, s * 0.71)).r * 0.35;
}
void sky() {
	vec3 d = EYEDIR;
	float h = max(d.y, 0.0);
	vec3 c = mix(low, top, pow(clamp(h * 1.5, 0.0, 1.0), 0.6));
	float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
	c += LIGHT0_COLOR * LIGHT0_ENERGY * (pow(s, 6.0) * 0.12 + pow(s, 90.0) * 0.35 + smoothstep(0.9993, 0.9997, s) * 6.0);
	if (stars > 0.0) c += stars * vec3(0.8, 0.9, 1.0) * step(0.9975, fract(sin(dot(floor(d * 190.0), vec3(12.9, 78.2, 37.7))) * 43758.5)) * h;
	if (d.y > 0.015) {
		vec2 uv = d.xz / (d.y + 0.12);
		float a = texture(grain, uv * 0.045 + TIME * 0.0006).r * 0.6 + texture(grain, uv * 0.13 - TIME * 0.0009).r * 0.3 + texture(grain, uv * 0.4).r * 0.12;
		float k = smoothstep(0.62 - cloud * 0.22, 0.8 - cloud * 0.14, a) * smoothstep(0.015, 0.2, d.y);
		vec3 lit = mix(low * 0.85, mix(vec3(1.0), LIGHT0_COLOR, 0.4) * (0.65 + 0.35 * LIGHT0_ENERGY), smoothstep(0.85, 0.5, a));
		c = mix(c, lit + LIGHT0_COLOR * pow(s, 12.0) * 0.5, k * 0.85);
	}
	float a = atan(d.x, d.z) / 6.28318;
	for (int i = 0; i < 3; i++) {
		float fi = float(i);
		float y = peak(a, 1.0 + fi, 0.17 + fi * 0.31) * (0.3 - fi * 0.07) - 0.055;
		float k = smoothstep(0.0, 0.004, y - d.y);
		c = mix(c, mix(low, hill, 0.3 + fi * 0.27), k);
	}
	if (d.y < 0.0) c = mix(c, low * 0.8, smoothstep(0.0, -0.1, d.y));
	COLOR = c;
}
