shader_type spatial;
uniform float instance_alpha : hint_range(0.0, 1.0) = 1.0;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 grass_color_a : source_color = vec4(0.16, 0.44, 0.22, 1.0);
uniform vec4 grass_color_b : source_color = vec4(0.24, 0.56, 0.26, 1.0);
uniform vec4 dirt_color : source_color = vec4(0.32, 0.25, 0.18, 1.0);
uniform vec4 rock_color : source_color = vec4(0.34, 0.36, 0.40, 1.0);

varying vec3 world_pos;
varying vec3 world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	ALPHA = instance_alpha;
	float n1 = value_noise(world_pos.xz * 0.08);
	float n2 = value_noise(world_pos.xz * 0.24);
	float meadow_mix = smoothstep(0.32, 0.68, n1 * 0.65 + n2 * 0.35);

	vec3 grass = mix(grass_color_a.rgb, grass_color_b.rgb, meadow_mix);
	float dirt_mask = smoothstep(0.68, 0.85, n2) * 0.38;
	vec3 ground = mix(grass, dirt_color.rgb, dirt_mask);

	float slope = clamp(world_normal.y, 0.0, 1.0);
	float rock_mask = 1.0 - smoothstep(0.72, 0.88, slope);

	ALBEDO = mix(ground, rock_color.rgb, rock_mask);
	ROUGHNESS = mix(0.88, 0.78, rock_mask);
	METALLIC = 0.0;
}
