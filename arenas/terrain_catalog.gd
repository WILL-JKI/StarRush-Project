extends RefCounted
## Catálogo central dos terrenos (fases) do StarRush.
##
## Cada terreno é uma run completa: fase de preparação derrotando monstros e
## juntando upgrades (item 3 da lista) até o boss dono do terreno surgir.
## Os terrenos desbloqueiam em sequência e servem como nível de dificuldade:
## Floresta 1 tem 5 minutos de preparação; as seguintes, 10 minutos.
##
## Para adicionar um terreno:
## 1. Adicione uma entrada em TERRAINS com id único e o boss_id do catálogo
##    de bosses (bosses/boss_catalog.gd).
## 2. Aponte unlock_requires para o terreno anterior ("" = liberado).
## 3. O debug_hub, a boss_arena e o DevMode passam a enxergar o terreno.
##
## Terreno com "available": false ainda não tem boss/run: aparece na seleção
## como "em breve" e não pode ser selecionado nem no Modo Dev.

const DEFAULT_TERRAIN_ID := "floresta_1"

const TERRAINS: Array[Dictionary] = [
	{
		"id": "floresta_1",
		"display_name": "Floresta 1",
		"description": "Clareira inicial da floresta. Aprenda o loop de preparação e enfrente a serpente metálica.",
		"duration_seconds": 300,
		"boss_id": "destroyer_serpent",
		"boss_label": "The Destroyer",
		"difficulty_label": "Dificuldade I",
		"boss_hp_multiplier": 1.0,
		"unlock_requires": "",
		"available": true,
		"scene_path": "res://arenas/boss_arena.tscn",
		"enemy_pool": ["forest_slime", "forest_sprite"],
		"enemy_density": 1.0,
		"enemy_hp_multiplier": 1.0,
		"enemy_damage_multiplier": 1.0,
		"enemy_speed_multiplier": 1.0,
		"max_enemies": 90,
		"max_xp_gems": 180,
		"xp_magnet_radius": 7.5,
		"theme": {
			"accent": Color(0.35, 0.85, 0.45),
			"floor_base": Color(0.10, 0.17, 0.13),
			"floor_grid": Color(0.18, 0.36, 0.24),
			"floor_major": Color(0.35, 0.85, 0.45),
			"moss": Color(0.09, 0.28, 0.14),
			"sky_zenith": Color(0.08, 0.20, 0.16),
			"sky_mid": Color(0.16, 0.38, 0.28),
			"sky_horizon": Color(0.42, 0.66, 0.46),
			"sky_ground": Color(0.05, 0.12, 0.08),
			"ambient": Color(0.62, 0.85, 0.66),
			"light": Color(0.95, 1.0, 0.88),
			"fog": Color(0.30, 0.48, 0.34),
		},
	},
	{
		"id": "floresta_2",
		"display_name": "Floresta 2",
		"description": "Bosque profundo onde as Irmãs da Dança ensaiam. Preparação mais longa e coreografia mortal.",
		"duration_seconds": 600,
		"boss_id": "dance_sisters",
		"boss_label": "Aurelia & Serena",
		"difficulty_label": "Dificuldade II",
		"boss_hp_multiplier": 1.15,
		"unlock_requires": "floresta_1",
		"available": true,
		"scene_path": "res://arenas/boss_arena.tscn",
		"enemy_pool": ["forest_wolf", "rune_acolyte", "forest_sprite"],
		"enemy_density": 1.35,
		"enemy_hp_multiplier": 1.45,
		"enemy_damage_multiplier": 1.25,
		"enemy_speed_multiplier": 1.08,
		"max_enemies": 110,
		"max_xp_gems": 200,
		"xp_magnet_radius": 7.5,
		"theme": {
			"accent": Color(0.95, 0.45, 0.75),
			"floor_base": Color(0.14, 0.10, 0.20),
			"floor_grid": Color(0.30, 0.20, 0.42),
			"floor_major": Color(0.62, 0.42, 0.95),
			"moss": Color(0.16, 0.10, 0.26),
			"sky_zenith": Color(0.10, 0.06, 0.24),
			"sky_mid": Color(0.26, 0.14, 0.42),
			"sky_horizon": Color(0.58, 0.34, 0.62),
			"sky_ground": Color(0.08, 0.05, 0.14),
			"ambient": Color(0.72, 0.60, 0.95),
			"light": Color(1.0, 0.88, 0.96),
			"fog": Color(0.38, 0.24, 0.50),
		},
	},
	{
		"id": "floresta_3",
		"display_name": "Floresta 3",
		"description": "O coração antigo da floresta. O boss deste terreno ainda não existe.",
		"duration_seconds": 600,
		"boss_id": "",
		"boss_label": "Boss futuro — em breve",
		"difficulty_label": "Dificuldade III",
		"boss_hp_multiplier": 1.3,
		"unlock_requires": "floresta_2",
		"available": false,
		"scene_path": "res://arenas/boss_arena.tscn",
		"enemy_pool": [],
		"enemy_density": 1.7,
		"enemy_hp_multiplier": 1.9,
		"enemy_damage_multiplier": 1.5,
		"enemy_speed_multiplier": 1.16,
		"max_enemies": 120,
		"max_xp_gems": 220,
		"xp_magnet_radius": 8.0,
		"theme": {
			"accent": Color(0.95, 0.62, 0.25),
			"floor_base": Color(0.18, 0.12, 0.08),
			"floor_grid": Color(0.40, 0.26, 0.14),
			"floor_major": Color(0.95, 0.62, 0.25),
			"moss": Color(0.22, 0.16, 0.08),
			"sky_zenith": Color(0.20, 0.10, 0.08),
			"sky_mid": Color(0.42, 0.22, 0.12),
			"sky_horizon": Color(0.78, 0.48, 0.26),
			"sky_ground": Color(0.14, 0.08, 0.05),
			"ambient": Color(0.95, 0.76, 0.58),
			"light": Color(1.0, 0.90, 0.76),
			"fog": Color(0.55, 0.36, 0.22),
		},
	},
]


static func get_all() -> Array[Dictionary]:
	return TERRAINS


static func has_terrain(terrain_id: String) -> bool:
	for terrain in TERRAINS:
		if str(terrain.get("id", "")) == terrain_id:
			return true
	return false


static func get_terrain(terrain_id: String) -> Dictionary:
	for terrain in TERRAINS:
		if str(terrain.get("id", "")) == terrain_id:
			return terrain
	if TERRAINS.is_empty():
		return {}
	return TERRAINS[0]


static func format_duration(duration_seconds: int) -> String:
	var minutes := duration_seconds / 60
	var seconds := duration_seconds % 60
	if seconds == 0:
		return "%d min" % minutes
	return "%d:%02d min" % [minutes, seconds]
