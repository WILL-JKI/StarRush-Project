shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec4 core_color : source_color = vec4(1.0, 0.22, 0.12, 1.0);
uniform vec4 rim_color : source_color = vec4(1.0, 0.72, 0.25, 1.0);
uniform float pulse_speed = 4.5;
uniform float emission_strength = 3.2;

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float scan = 0.85 + 0.15 * sin(TIME * pulse_speed + VERTEX.y * 10.0);
	vec3 col = mix(core_color.rgb, rim_color.rgb, fresnel * 0.65);

	ALBEDO = col;
	ROUGHNESS = 0.18;
	METALLIC = 0.1;
	EMISSION = col * emission_strength * scan * (1.0 + fresnel * 0.8);
}
