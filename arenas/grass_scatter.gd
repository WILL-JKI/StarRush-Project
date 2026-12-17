extends Node3D

const GRASS_SHEET: Texture2D = preload("res://assets/terrain/grass1.png")
const CELL_WIDTH := 192.0
const CELL_HEIGHT := 216.0
const COLUMN_COUNT := 6
const ARENA_HALF_SIZE := 70.0
const EDGE_MARGIN := 8.0
const GRID_SPACING := 6.5
const MIN_TUFT_SPRITES := 8
const MAX_TUFT_SPRITES := 12

@export_range(-1.0, 1.0, 0.01) var grass_density_threshold := 0.1
@export var noise_seed := 6212026

var noise_map := FastNoiseLite.new()


func _ready() -> void:
	noise_map.seed = noise_seed
	noise_map.frequency = 0.012
	noise_map.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise_map.fractal_octaves = 2
	noise_map.fractal_gain = 0.5
	_generate_grass_map()


func _generate_grass_map() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = noise_seed
	var usable_half_size := ARENA_HALF_SIZE - EDGE_MARGIN
	var grid_segments := int(ceil((usable_half_size * 2.0) / GRID_SPACING))

	for grid_x in range(grid_segments + 1):
		for grid_z in range(grid_segments + 1):
			var sample_x := lerpf(-usable_half_size, usable_half_size, float(grid_x) / grid_segments)
			var sample_z := lerpf(-usable_half_size, usable_half_size, float(grid_z) / grid_segments)
			var point := Vector2(
			sample_x + rng.randf_range(-GRID_SPACING * 0.1, GRID_SPACING * 0.1),
			sample_z + rng.randf_range(-GRID_SPACING * 0.1, GRID_SPACING * 0.1)
			)
			if noise_map.get_noise_2d(point.x, point.y) < grass_density_threshold:
				continue
			_add_grass_tuft(point, rng)


func _add_grass_tuft(center: Vector2, rng: RandomNumberGenerator) -> void:
	_add_ground_cover_patch(center, rng)
	var sprite_count := rng.randi_range(MIN_TUFT_SPRITES, MAX_TUFT_SPRITES)
	for index in range(sprite_count):
		var sprite := Sprite3D.new()
		sprite.name = "GrassSprite_%d" % index
		sprite.texture = GRASS_SHEET
		sprite.region_enabled = true

		var frame := rng.randi_range(6, 17)
		if rng.randf() < 0.25:
			frame = rng.randi_range(18, 23)
		var column := frame % COLUMN_COUNT
		var row := frame / COLUMN_COUNT
		sprite.region_rect = Rect2(column * CELL_WIDTH, row * CELL_HEIGHT, CELL_WIDTH, CELL_HEIGHT)

		sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sprite.pixel_size = rng.randf_range(0.006, 0.008)
		sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sprite.position = Vector3(
			center.x + rng.randf_range(-3.2, 3.2),
			CELL_HEIGHT * sprite.pixel_size * 0.4,
			center.y + rng.randf_range(-3.2, 3.2)
		)
		sprite.rotation.y = rng.randf_range(0.0, TAU)
		add_child(sprite)


func _add_ground_cover_patch(center: Vector2, rng: RandomNumberGenerator) -> void:
	var sprite := Sprite3D.new()
	sprite.name = "GrassCover"
	sprite.texture = GRASS_SHEET
	sprite.region_enabled = true
	var cover_frames: Array[int] = [15, 16, 17, 18, 20]
	var frame: int = cover_frames[rng.randi_range(0, cover_frames.size() - 1)]
	var column := frame % COLUMN_COUNT
	var row := frame / COLUMN_COUNT
	sprite.region_rect = Rect2(column * CELL_WIDTH, row * CELL_HEIGHT, CELL_WIDTH, CELL_HEIGHT)
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.pixel_size = rng.randf_range(0.008, 0.01)
	var patch_scale := rng.randf_range(3.5, 4.8)
	sprite.scale = Vector3(patch_scale, 0.65, 1.0)
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.position = Vector3(center.x, 0.42, center.y)
	sprite.rotation.y = rng.randf_range(0.0, TAU)
	add_child(sprite)
