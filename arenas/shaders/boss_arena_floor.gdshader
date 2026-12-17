shader_type spatial;
uniform float instance_alpha : hint_range(0.0, 1.0) = 1.0;
render_mode specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.115, 0.155, 0.225, 1.0);
uniform vec4 grid_color : source_color = vec4(0.22, 0.36, 0.55, 1.0);
uniform vec4 major_grid_color : source_color = vec4(0.35, 0.68, 0.95, 1.0);
uniform vec4 border_color : source_color = vec4(0.95, 0.28, 0.22, 1.0);
uniform vec4 moss_color : source_color = vec4(0.09, 0.23, 0.15, 1.0);
uniform sampler2D grass_mask_tex : hint_default_black, filter_linear;
uniform float moss_blend_strength = 0.78;
uniform float arena_half_size = 70.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float grid_line(vec2 coord, float spacing, float thickness) {
	vec2 p = abs(fract(coord / spacing - 0.5) - 0.5) * spacing;
	float d = min(p.x, p.y);
	return 1.0 - smoothstep(thickness * 0.5, thickness * 1.5, d);
}

void fragment() {
	ALPHA = instance_alpha;
	float minor = grid_line(world_pos.xz, 4.0, 0.045);
	float major = grid_line(world_pos.xz, 20.0, 0.10);
	// Variação tonal procedural em placas grandes (sem textura externa):
	// quebra o chão chapado sem competir com telegraphs.
	vec2 plate = floor(world_pos.xz / 10.0);
	float plate_hash = fract(sin(dot(plate, vec2(127.1, 311.7))) * 43758.5453);
	float checker = mod(plate.x + plate.y, 2.0);

	float edge_dist = max(abs(world_pos.x), abs(world_pos.z));
	float danger_zone = smoothstep(arena_half_size - 4.5, arena_half_size - 0.5, edge_dist);
	float center_ring = 1.0 - smoothstep(0.14, 0.38, abs(length(world_pos.xz) - 22.0));
	float pulse = 0.85 + 0.15 * sin(TIME * 2.5);

	vec2 mask_uv = clamp((world_pos.xz + vec2(arena_half_size)) / (arena_half_size * 2.0), 0.0, 1.0);
	float moss_mask = smoothstep(0.32, 0.72, texture(grass_mask_tex, mask_uv).r) * moss_blend_strength;

	vec3 color = base_color.rgb * (0.92 + plate_hash * 0.14 + checker * 0.035);
	color = mix(color, grid_color.rgb, minor * 0.30);
	color = mix(color, major_grid_color.rgb, major * 0.45);
	color = mix(color, moss_color.rgb, moss_mask);
	color = mix(color, major_grid_color.rgb, center_ring * 0.40);
	// Borda da arena: faixa com listras diagonais = "limite", não decoração.
	float stripes = step(0.5, fract((world_pos.x + world_pos.z) * 0.22));
	color = mix(color, border_color.rgb * (0.55 + stripes * 0.45), danger_zone * 0.50);

	ALBEDO = color;
	ROUGHNESS = mix(0.68, 0.92, moss_mask);
	METALLIC = mix(0.22, 0.02, moss_mask);
	EMISSION = major_grid_color.rgb * (major * 0.10 * (1.0 - moss_mask * 0.65) + center_ring * 0.22) * pulse + border_color.rgb * (danger_zone * 0.30);
}
