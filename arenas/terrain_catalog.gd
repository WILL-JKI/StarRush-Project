extends RefCounted
## Catálogo central dos terrenos (fases) do StarRush.
##
## Cada terreno é uma run completa: fase de preparação derrotando monstros e
## juntando upgrades até o boss dono do terreno surgir (transição formal,
## invocação antecipada e desbloqueio sequencial no item 6). Desde o item
## 12, cada entrada também define identidade/props, hazard próprio e três
## objetivos secundários opcionais (moedas bônus; nunca bloqueiam unlock).
## Os terrenos desbloqueiam em sequência e servem como nível de dificuldade:
## Floresta 1 tem 5 minutos de preparação; as seguintes, 10 minutos.
##
## Etapa 29 (diretor de pressão): "max_enemies" é o cap duro de vivos do
## terreno (52/64/72/80; expert/modos nunca passam de 80) e
## "pressure_budget_peak" é o orçamento de ameaça no fim da preparação —
## quem limita a horda no dia a dia é o orçamento, não o cap. O HP base de
## cada boss já embute o terreno, por isso "boss_hp_multiplier" é 1,0.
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
		"description": "Clareira gelatinosa de cogumelos e troncos. Aprenda o loop de preparação e enfrente o Rei Geleia, um alvo grande e fácil de acertar.",
		"identity_name": "Clareira Gelatinosa",
		"identity_description": "Cogumelos, troncos e poças brilhantes marcam o território do Rei Geleia.",
		"hazard_id": "slime_puddles",
		"hazard_name": "Poças de Geleia",
		"hazard_description": "Poças verdes desaceleram você e os monstros; pular/dash atravessa sem o efeito.",
		"secondary_objectives": [
			{"id": "f1_gems", "type": "gems", "target": 25, "reward_coins": 10, "label": "Colete 25 gemas de XP"},
			{"id": "f1_elite", "type": "elites", "target": 1, "reward_coins": 12, "reward_item": true, "label": "Derrote 1 elite"},
			{"id": "f1_event", "type": "events", "target": 1, "reward_coins": 10, "label": "Complete 1 evento"},
		],
		"duration_seconds": 300,
		"boss_id": "slime_king",
		"boss_label": "Rei Geleia",
		"difficulty_label": "Dificuldade I",
		"boss_hp_multiplier": 1.0,
		"expected_level": 11,
		"base_reward_coins": 100,
		"unlock_requires": "",
		"available": true,
		"scene_path": "res://arenas/boss_arena.tscn",
		"enemy_pool": ["forest_slime", "forest_sprite", "forest_spitter", "thorn_charger", "ember_bomber"],
		"enemy_density": 1.0,
		"enemy_hp_multiplier": 1.0,
		"enemy_damage_multiplier": 1.0,
		"enemy_speed_multiplier": 1.0,
		"max_enemies": 52,
		"pressure_budget_peak": 42.0,
		"max_xp_gems": 180,
		"xp_magnet_radius": 7.5,
		"theme": {
			"accent": Color(0.35, 0.85, 0.45),
			"floor_base": Color(0.07, 0.13, 0.09),
			"floor_grid": Color(0.13, 0.27, 0.17),
			"floor_major": Color(0.24, 0.62, 0.33),
			"moss": Color(0.09, 0.28, 0.14),
			"sky_zenith": Color(0.04, 0.11, 0.09),
			"sky_mid": Color(0.09, 0.23, 0.17),
			"sky_horizon": Color(0.26, 0.45, 0.30),
			"sky_ground": Color(0.05, 0.12, 0.08),
			"ambient": Color(0.45, 0.65, 0.50),
			"light": Color(0.95, 1.0, 0.88),
			"fog": Color(0.16, 0.29, 0.20),
		},
	},
	{
		"id": "floresta_2",
		"display_name": "Floresta 2",
		"description": "Fundição abandonada de cristais metálicos e conduítes. A serpente metálica patrulha entre placas e descargas.",
		"identity_name": "Fundição Abandonada",
		"identity_description": "Cristais de aço, placas e conduítes elétricos formam corredores de cobertura.",
		"hazard_id": "electric_conduits",
		"hazard_name": "Conduítes Elétricos",
		"hazard_description": "Linhas no chão telegrafam em amarelo e descarregam: saia, pule ou dê dash.",
		"secondary_objectives": [
			{"id": "f2_kills", "type": "kills", "target": 180, "reward_coins": 18, "label": "Derrote 180 monstros"},
			{"id": "f2_elites", "type": "elites", "target": 2, "reward_coins": 20, "reward_item": true, "label": "Derrote 2 elites"},
			{"id": "f2_early", "type": "early_summon", "target": 1, "reward_coins": 18, "label": "Invoque o boss antecipadamente"},
		],
		"duration_seconds": 600,
		"boss_id": "destroyer_serpent",
		"boss_label": "The Destroyer",
		"difficulty_label": "Dificuldade II",
		"boss_hp_multiplier": 1.0,
		"expected_level": 16,
		"base_reward_coins": 180,
		"unlock_requires": "floresta_1",
		"available": true,
		"scene_path": "res://arenas/boss_arena.tscn",
		"enemy_pool": ["forest_wolf", "rune_acolyte", "forest_sprite", "forest_spitter", "thorn_charger", "bark_shieldbearer", "spore_summoner", "ember_bomber"],
		"enemy_density": 1.05,
		"enemy_hp_multiplier": 1.35,
		"enemy_damage_multiplier": 1.20,
		"enemy_speed_multiplier": 1.08,
		"max_enemies": 64,
		"pressure_budget_peak": 54.0,
		"max_xp_gems": 200,
		"xp_magnet_radius": 7.5,
		"theme": {
			"accent": Color(0.95, 0.32, 0.28),
			"floor_base": Color(0.06, 0.09, 0.14),
			"floor_grid": Color(0.13, 0.22, 0.34),
			"floor_major": Color(0.26, 0.45, 0.72),
			"moss": Color(0.10, 0.18, 0.24),
			"sky_zenith": Color(0.03, 0.06, 0.15),
			"sky_mid": Color(0.08, 0.16, 0.31),
			"sky_horizon": Color(0.24, 0.37, 0.56),
			"sky_ground": Color(0.05, 0.08, 0.14),
			"ambient": Color(0.45, 0.58, 0.76),
			"light": Color(0.92, 0.96, 1.0),
			"fog": Color(0.15, 0.23, 0.36),
		},
	},
	{
		"id": "floresta_3",
		"display_name": "Floresta 3",
		"description": "Palco violeta de pilares, cortinas e runas onde as Irmãs da Dança ensaiam a coreografia mortal.",
		"identity_name": "Palco do Compasso",
		"identity_description": "Pilares de palco, cortinas translúcidas e círculos de runas marcam o ritmo da luta.",
		"hazard_id": "compass_circles",
		"hazard_name": "Círculos do Compasso",
		"hazard_description": "Fique num círculo rosa/ciano para ganhar dano e cadência; no compasso o bônus é maior.",
		"secondary_objectives": [
			{"id": "f3_level", "type": "level", "target": 14, "reward_coins": 20, "label": "Alcance o nível 14"},
			{"id": "f3_events", "type": "events", "target": 2, "reward_coins": 20, "reward_item": true, "label": "Complete 2 eventos"},
			{"id": "f3_compass", "type": "hazard_seconds", "target": 45, "reward_coins": 18, "label": "Use os Círculos do Compasso por 45s"},
		],
		"duration_seconds": 600,
		"boss_id": "dance_sisters",
		"boss_label": "Aurelia & Serena",
		"difficulty_label": "Dificuldade III",
		"boss_hp_multiplier": 1.0,
		"expected_level": 16,
		"base_reward_coins": 260,
		"unlock_requires": "floresta_2",
		"available": true,
		"scene_path": "res://arenas/boss_arena.tscn",
		"enemy_pool": ["forest_wolf", "rune_acolyte", "forest_sprite", "forest_spitter", "thorn_charger", "bark_shieldbearer", "spore_summoner", "ember_bomber"],
		"enemy_density": 1.10,
		"enemy_hp_multiplier": 1.60,
		"enemy_damage_multiplier": 1.35,
		"enemy_speed_multiplier": 1.14,
		"max_enemies": 72,
		"pressure_budget_peak": 60.0,
		"max_xp_gems": 220,
		"xp_magnet_radius": 8.0,
		"theme": {
			"accent": Color(0.95, 0.45, 0.75),
			"floor_base": Color(0.09, 0.06, 0.14),
			"floor_grid": Color(0.20, 0.13, 0.30),
			"floor_major": Color(0.66, 0.30, 0.52),
			"moss": Color(0.16, 0.10, 0.26),
			"sky_zenith": Color(0.05, 0.03, 0.14),
			"sky_mid": Color(0.15, 0.08, 0.27),
			"sky_horizon": Color(0.38, 0.21, 0.42),
			"sky_ground": Color(0.08, 0.05, 0.14),
			"ambient": Color(0.55, 0.45, 0.75),
			"light": Color(1.0, 0.88, 0.96),
			"fog": Color(0.22, 0.14, 0.32),
		},
	},
	{
		"id": "floresta_4",
		"display_name": "Floresta 4",
		"description": "Jardim de obeliscos e cristais sob eclipse permanente. Vesper tece fios entre âncoras; quebre-as e use a luz.",
		"identity_name": "Jardim do Eclipse",
		"identity_description": "Obeliscos, cristais âmbar e fios estáticos dividem a arena entre sombra e luz.",
		"hazard_id": "eclipse_bands",
		"hazard_name": "Sombra e Luz do Eclipse",
		"hazard_description": "Faixas de sombra desaceleram; círculos de luz âmbar aceleram você.",
		"secondary_objectives": [
			{"id": "f4_elites", "type": "elites", "target": 3, "reward_coins": 28, "reward_item": true, "label": "Derrote 3 elites"},
			{"id": "f4_items", "type": "items", "target": 3, "reward_coins": 20, "label": "Colete 3 itens da run"},
			{"id": "f4_early", "type": "early_summon", "target": 1, "reward_coins": 28, "label": "Invoque a Vesper antecipadamente"},
		],
		"duration_seconds": 600,
		"boss_id": "vesper_weaver",
		"boss_label": "Vesper, a Tecelã do Eclipse",
		"difficulty_label": "Dificuldade IV",
		"boss_hp_multiplier": 1.0,
		"expected_level": 16,
		"base_reward_coins": 360,
		"unlock_requires": "floresta_3",
		"available": true,
		"scene_path": "res://arenas/boss_arena.tscn",
		"enemy_pool": ["eclipse_moth", "thread_acolyte", "forest_wolf", "rune_acolyte", "forest_spitter", "thorn_charger", "bark_shieldbearer", "spore_summoner", "ember_bomber"],
		"enemy_density": 1.15,
		"enemy_hp_multiplier": 1.90,
		"enemy_damage_multiplier": 1.50,
		"enemy_speed_multiplier": 1.20,
		"max_enemies": 80,
		"pressure_budget_peak": 66.0,
		"max_xp_gems": 220,
		"xp_magnet_radius": 8.0,
		"theme": {
			"accent": Color(0.95, 0.62, 0.25),
			"floor_base": Color(0.11, 0.07, 0.05),
			"floor_grid": Color(0.27, 0.17, 0.09),
			"floor_major": Color(0.68, 0.43, 0.17),
			"moss": Color(0.22, 0.16, 0.08),
			"sky_zenith": Color(0.10, 0.05, 0.05),
			"sky_mid": Color(0.26, 0.13, 0.08),
			"sky_horizon": Color(0.52, 0.31, 0.17),
			"sky_ground": Color(0.14, 0.08, 0.05),
			"ambient": Color(0.72, 0.56, 0.42),
			"light": Color(1.0, 0.90, 0.76),
			"fog": Color(0.34, 0.22, 0.13),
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


## Id do terreno seguinte na cadeia (quem aponta unlock_requires para este),
## ou "" se for o último. O seguinte pode estar "em breve" (available false).
static func get_next_terrain_id(terrain_id: String) -> String:
	for terrain in TERRAINS:
		if str(terrain.get("unlock_requires", "")) == terrain_id:
			return str(terrain.get("id", ""))
	return ""


static func get_terrain_index(terrain_id: String) -> int:
	for i in range(TERRAINS.size()):
		if str(TERRAINS[i].get("id", "")) == terrain_id:
			return i
	return -1


## Resumo legível dos objetivos secundários para cartões do hub/docs.
static func secondary_objective_summary(terrain: Dictionary) -> String:
	var parts: Array[String] = []
	for objective in terrain.get("secondary_objectives", []):
		if objective is Dictionary:
			parts.append("%s (+%d)" % [
				str(objective.get("label", "Objetivo")),
				int(objective.get("reward_coins", 0)),
			])
	return " • ".join(parts)
