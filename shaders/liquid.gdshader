shader_type spatial;
// Water, icy water, lava and glowing pools. `land` holds the height of the ground, for the shore.
uniform int kind = 0;          // 0 water, 1 ice, 2 lava, 3 glow
uniform vec3 shallow : source_color = vec3(0.16, 0.42, 0.42);
uniform vec3 deep : source_color = vec3(0.02, 0.09, 0.15);
uniform sampler2D land : filter_linear, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform sampler2D dents : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float size = 640.0;
varying vec3 w;
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 t = vec2(TIME * 0.02, TIME * 0.013);
	float h = texture(land, w.xz / size + 0.5).r;
	vec2 uv = w.xz / size + 0.5;
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) h = -9.0;
	float depth = clamp(-h / 6.0, 0.0, 1.0);
	vec3 n = (texture(dents, w.xz * 0.045 + t).xyz + texture(dents, w.xz * 0.11 - t * 1.7).xyz) - 1.0;
	float a = texture(grain, w.xz * 0.05 + t * 1.3).r;
	float b = texture(grain, w.xz * 0.12 - t).r;
	vec3 c = mix(shallow, deep, depth);
	float foam = smoothstep(0.75, 0.0, -h - a * 0.9) + smoothstep(0.71, 0.8, a * 0.6 + b * 0.5) * 0.25;
	ROUGHNESS = 0.07;
	SPECULAR = 0.6;
	if (kind == 2) {
		float crust = smoothstep(0.42, 0.62, a * 0.65 + b * 0.35);
		ALBEDO = mix(vec3(0.2, 0.02, 0.0), vec3(0.03), crust);
		EMISSION = mix(vec3(1.0, 0.28, 0.02) * 2.6, vec3(0.25, 0.02, 0.0), crust) + vec3(1.0, 0.5, 0.08) * smoothstep(0.42, 0.3, a) * 2.0;
		ROUGHNESS = 0.9;
	} else {
		if (kind == 1) {
			float floe = smoothstep(0.5, 0.53, texture(grain, w.xz * 0.018).r * 0.6 + a * 0.35 + 0.03);
			c = mix(c, vec3(0.78, 0.87, 0.93), floe);
			ROUGHNESS = mix(0.06, 0.5, floe);
			n *= 1.0 - floe;
		}
		c = mix(c, vec3(0.85, 0.92, 0.94), clamp(foam, 0.0, 1.0) * 0.8);
		ALBEDO = c;
		if (kind == 3) EMISSION = vec3(0.05, 0.75, 0.6) * (0.15 + pow(a, 3.0) * 2.5) + foam * vec3(0.1, 0.8, 0.6);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(vec3(n.x, 2.2, n.y), 0.0)).xyz);
}
