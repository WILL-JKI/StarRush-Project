shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.09, 0.16, 0.30);
uniform vec3 mid_sky_color : source_color = vec3(0.18, 0.31, 0.52);
uniform vec3 horizon_color : source_color = vec3(0.36, 0.54, 0.78);
uniform vec3 ground_color : source_color = vec3(0.07, 0.10, 0.16);
uniform float star_density = 110.0;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = dir.y;

	vec3 sky_col;
	if (y >= 0.0) {
		float h_blend = pow(1.0 - clamp(y, 0.0, 1.0), 2.4);
		float mid_blend = smoothstep(0.0, 0.55, y);
		sky_col = mix(mid_sky_color, zenith_color * 0.72, mid_blend);
		sky_col = mix(sky_col, horizon_color, h_blend * 0.72);
		// Faixa de horizonte mais definida separa céu e chão à distância.
		sky_col += horizon_color * 0.16 * exp(-abs(y) * 14.0);

		// Subtle crisp starfield in upper sky
		vec3 star_cell = floor(dir * star_density);
		float n = hash31(star_cell);
		if (n > 0.996) {
			float twinkle = 0.45 + 0.25 * sin(TIME * 2.2 + n * 120.0);
			sky_col += vec3(0.75, 0.88, 1.0) * twinkle * smoothstep(0.18, 0.55, y);
		}
	} else {
		sky_col = mix(horizon_color * 0.55, ground_color, smoothstep(0.0, -0.35, y));
	}

	COLOR = sky_col;
}
