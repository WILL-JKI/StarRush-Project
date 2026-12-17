shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 root_color : source_color = vec4(0.07, 0.22, 0.16, 1.0);
uniform vec4 tip_color : source_color = vec4(0.32, 0.78, 0.42, 1.0);
uniform vec4 flower_color : source_color = vec4(0.98, 0.85, 0.35, 1.0);
uniform float flower_emission = 0.45;
uniform float wind_speed = 2.1;
uniform float wind_strength = 0.22;
uniform float wind_scale = 0.16;

varying float blade_height;
varying float is_flower;
varying vec3 instance_tint;

void vertex() {
	blade_height = clamp(UV.y, 0.0, 1.0);
	is_flower = step(1.5, UV.x);
	instance_tint = COLOR.rgb;

	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = world_origin.x * wind_scale + world_origin.z * wind_scale * 0.72;
	float gust = sin(TIME * wind_speed + phase) + 0.45 * cos(TIME * wind_speed * 1.65 + phase * 1.7);
	float sway = gust * wind_strength * blade_height * blade_height;

	VERTEX.x += sway;
	VERTEX.z += sway * 0.55;
}

void fragment() {
	if (is_flower > 0.5) {
		vec3 f_col = flower_color.rgb * mix(vec3(0.85), instance_tint, 0.35);
		ALBEDO = f_col;
		ROUGHNESS = 0.5;
		METALLIC = 0.0;
		EMISSION = f_col * flower_emission;
	} else {
		vec3 base = mix(root_color.rgb, tip_color.rgb, pow(blade_height, 0.72));
		ALBEDO = base * instance_tint;
		ROUGHNESS = 0.72;
		METALLIC = 0.0;
		BACKLIGHT = tip_color.rgb * 0.45;
	}
}
