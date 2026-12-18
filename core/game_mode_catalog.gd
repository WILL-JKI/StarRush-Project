extends RefCounted
class_name GameModeCatalog

## Modos de jogo (item 16) e catálogo reutilizável de modificadores.
##
## Requisitos usam terrenos CONCLUÍDOS no save (não desbloqueio de sessão
## do F1): Diário após a Floresta 1; Boss Rush e Endless após a Floresta 4.
## O Diário é determinístico a partir da data local + estado de desbloqueio
## (terrenos/personagens/habilidades disponíveis naquele momento), sem
## servidor. Modificadores agregam com caps para não explodir performance.

const TerrainCatalog := preload("res://arenas/terrain_catalog.gd")
const ShopCatalogScript := preload("res://core/shop_catalog.gd")
const UpgradeCatalogScript := preload("res://core/upgrade_catalog.gd")
const WeaponCatalogScript := preload("res://core/weapon_catalog.gd")

const DEFAULT_MODE_ID := "normal"
const TERRAIN_ORDER := ["floresta_1", "floresta_2", "floresta_3", "floresta_4"]

const BOSS_RUSH_PREP_FIRST := 90.0
const BOSS_RUSH_PREP_NEXT := 75.0
const BOSS_RUSH_HEAL_FRACTION := 0.35
const BOSS_RUSH_SEGMENT_REWARD_FRACTION := 0.55
const BOSS_RUSH_COMPLETION_BONUS := 250
const DAILY_BONUS_COINS := 150
const ENDLESS_PREP_SECONDS := 180.0
const ENDLESS_HEAL_FRACTION := 0.25
const ENDLESS_SCALE_PER_CYCLE := 0.12

const MODES: Array[Dictionary] = [
	{
		"id": "normal", "name": "Normal", "icon": "◇",
		"requirement_completed": [],
		"requirement_text": "Sempre disponível",
		"description": "Escolha um terreno, prepare-se e derrote o boss dele. Concluir desbloqueia o próximo terreno.",
		"reward_text": "Recompensa base do terreno (+ bônus usuais).",
	},
	{
		"id": "boss_rush", "name": "Boss Rush", "icon": "♛",
		"requirement_completed": ["floresta_1", "floresta_2", "floresta_3", "floresta_4"],
		"requirement_text": "Conclua as 4 Florestas",
		"description": "Os 4 bosses em sequência, cada um no seu terreno/hazard. Preparação curta (90s, depois 75s), build mantida, cura de 35% entre bosses e timer total. Morrer encerra.",
		"reward_text": "55% da base de cada terreno por boss + 250 ao completar (antes de Expert/itens/objetivos).",
	},
	{
		"id": "daily", "name": "Desafio Diário", "icon": "☀",
		"requirement_completed": ["floresta_1"],
		"requirement_text": "Conclua a Floresta 1",
		"description": "Seed da data local fixa terreno, personagem, arma desbloqueada, 3 modificadores e 2 cartas iniciais. Repetir no mesmo dia é treino.",
		"reward_text": "Recompensa normal + bônus de 150 moedas só na primeira vitória do dia.",
	},
	{
		"id": "endless", "name": "Endless", "icon": "∞",
		"requirement_completed": ["floresta_4"],
		"requirement_text": "Conclua a Floresta 4",
		"description": "Ciclos de 3min de preparação + boss, girando pelos terrenos. Cada ciclo escala inimigos e boss em +12%, cura 25% ao avançar e mantém a build. Sobreviva o máximo; morrer encerra.",
		"reward_text": "50 + 30×ciclo moedas por boss derrotado (+ itens/objetivos/Expert); derrota paga parcial do ciclo atual.",
	},
]

## polarity: "positivo", "desafio" ou "misto". effects é agregado por
## aggregate_effects() com caps duros.
const MODIFIERS: Array[Dictionary] = [
	{
		"id": "dense_horde", "name": "Horda Densa", "polarity": "desafio",
		"description": "Horda 35% mais densa e teto de monstros +15. +10% de moedas do segmento.",
		"effects": {"density_multiplier": 1.35, "max_enemies_bonus": 15, "reward_bonus_fraction": 0.10},
	},
	{
		"id": "elite_frenzy", "name": "Frenesi de Elites", "polarity": "desafio",
		"description": "Elites 4× mais frequentes, teto simultâneo +1. +10% de moedas do segmento.",
		"effects": {"elite_chance_multiplier": 4.0, "elite_cap_bonus": 1, "reward_bonus_fraction": 0.10},
	},
	{
		"id": "xp_abundance", "name": "XP Abundante", "polarity": "positivo",
		"description": "+50% de XP coletado: a build sobe de nível bem mais rápido.",
		"effects": {"xp_multiplier": 1.5},
	},
	{
		"id": "glass_cannon", "name": "Canhão de Vidro", "polarity": "misto",
		"description": "Você causa +35% de dano, mas recebe +50% de dano. +10% de moedas do segmento.",
		"effects": {"player_damage_multiplier": 1.35, "damage_taken_multiplier": 1.5, "reward_bonus_fraction": 0.10},
	},
	{
		"id": "swift_dash", "name": "Dash Infinito", "polarity": "positivo",
		"description": "Recarga do dash 55% mais rápida (quase sem espera).",
		"effects": {"dash_cooldown_multiplier": 0.45},
	},
	{
		"id": "intense_hazards", "name": "Hazards Intensos", "polarity": "desafio",
		"description": "Hazard do terreno 60% mais forte (dano e lentidão). +8% de moedas do segmento.",
		"effects": {"hazard_intensity": 1.6, "reward_bonus_fraction": 0.08},
	},
	{
		"id": "rare_cards", "name": "Cartas Raras", "polarity": "positivo",
		"description": "Cartas raras/épicas aparecem com peso muito maior no level up.",
		"effects": {"rare_weight_multiplier": 2.5},
	},
	{
		"id": "sturdy_horde", "name": "Horda Robusta", "polarity": "misto",
		"description": "Monstros com +25% de HP, mas +25% de XP coletado.",
		"effects": {"enemy_hp_multiplier": 1.25, "xp_multiplier": 1.25},
	},
]


static func get_modes() -> Array[Dictionary]:
	return MODES.duplicate(true)


static func get_mode(mode_id: String) -> Dictionary:
	for mode in MODES:
		if str(mode.get("id", "")) == mode_id:
			return mode.duplicate(true)
	return MODES[0].duplicate(true)


static func has_mode(mode_id: String) -> bool:
	for mode in MODES:
		if str(mode.get("id", "")) == mode_id:
			return true
	return false


static func mode_name(mode_id: String) -> String:
	return str(get_mode(mode_id).get("name", "Normal"))


static func is_mode_unlocked(mode_id: String, completed_terrain_ids: Array) -> bool:
	for required in get_mode(mode_id).get("requirement_completed", []):
		if not completed_terrain_ids.has(str(required)):
			return false
	return true


static func get_modifiers() -> Array[Dictionary]:
	return MODIFIERS.duplicate(true)


static func get_modifier(modifier_id: String) -> Dictionary:
	for modifier in MODIFIERS:
		if str(modifier.get("id", "")) == modifier_id:
			return modifier.duplicate(true)
	return {}


static func modifier_names(modifier_ids: Array) -> Array[String]:
	var names: Array[String] = []
	for modifier_id in modifier_ids:
		var modifier := get_modifier(str(modifier_id))
		if not modifier.is_empty():
			names.append(str(modifier.get("name", modifier_id)))
	return names


static func modifiers_summary(modifier_ids: Array) -> String:
	if modifier_ids.is_empty():
		return "Sem modificadores"
	var parts: Array[String] = []
	for modifier_id in modifier_ids:
		var modifier := get_modifier(str(modifier_id))
		if modifier.is_empty():
			continue
		var tag := "+"
		match str(modifier.get("polarity", "")):
			"desafio":
				tag = "−"
			"misto":
				tag = "±"
		parts.append("%s %s: %s" % [
			tag, str(modifier.get("name", modifier_id)),
			str(modifier.get("description", "")),
		])
	return "\n".join(parts)


## Agrega efeitos com caps: mesmo empilhando modificadores futuros, a
## horda/dano/XP nunca passa do teto de performance e legibilidade.
static func aggregate_effects(modifier_ids: Array) -> Dictionary:
	var effects := {
		"density_multiplier": 1.0,
		"max_enemies_bonus": 0,
		"elite_chance_multiplier": 1.0,
		"elite_cap_bonus": 0,
		"xp_multiplier": 1.0,
		"enemy_hp_multiplier": 1.0,
		"enemy_damage_multiplier": 1.0,
		"enemy_speed_multiplier": 1.0,
		"player_damage_multiplier": 1.0,
		"damage_taken_multiplier": 1.0,
		"dash_cooldown_multiplier": 1.0,
		"hazard_intensity": 1.0,
		"rare_weight_multiplier": 1.0,
		"reward_bonus_fraction": 0.0,
	}
	for modifier_id in modifier_ids:
		var modifier := get_modifier(str(modifier_id))
		var raw: Dictionary = modifier.get("effects", {}) \
			if modifier.get("effects", {}) is Dictionary else {}
		for key in raw:
			if key in ["max_enemies_bonus", "elite_cap_bonus"]:
				effects[key] = int(effects.get(key, 0)) + int(raw[key])
			elif key == "reward_bonus_fraction":
				effects[key] = float(effects.get(key, 0.0)) + float(raw[key])
			elif effects.has(key):
				effects[key] = float(effects[key]) * float(raw[key])
	effects["density_multiplier"] = clampf(float(effects["density_multiplier"]), 0.5, 1.8)
	effects["max_enemies_bonus"] = clampi(int(effects["max_enemies_bonus"]), 0, 25)
	effects["elite_chance_multiplier"] = clampf(float(effects["elite_chance_multiplier"]), 0.25, 6.0)
	effects["elite_cap_bonus"] = clampi(int(effects["elite_cap_bonus"]), 0, 2)
	effects["xp_multiplier"] = clampf(float(effects["xp_multiplier"]), 0.5, 2.0)
	effects["enemy_hp_multiplier"] = clampf(float(effects["enemy_hp_multiplier"]), 0.6, 1.8)
	effects["enemy_damage_multiplier"] = clampf(float(effects["enemy_damage_multiplier"]), 0.6, 1.6)
	effects["enemy_speed_multiplier"] = clampf(float(effects["enemy_speed_multiplier"]), 0.7, 1.4)
	effects["player_damage_multiplier"] = clampf(float(effects["player_damage_multiplier"]), 0.7, 1.6)
	effects["damage_taken_multiplier"] = clampf(float(effects["damage_taken_multiplier"]), 0.7, 1.75)
	effects["dash_cooldown_multiplier"] = clampf(float(effects["dash_cooldown_multiplier"]), 0.35, 1.5)
	effects["hazard_intensity"] = clampf(float(effects["hazard_intensity"]), 0.6, 1.8)
	effects["rare_weight_multiplier"] = clampf(float(effects["rare_weight_multiplier"]), 0.5, 3.0)
	effects["reward_bonus_fraction"] = clampf(float(effects["reward_bonus_fraction"]), 0.0, 0.35)
	return effects


static func local_date_string() -> String:
	var now := Time.get_datetime_dict_from_system()
	return "%04d-%02d-%02d" % [int(now.get("year", 2000)), int(now.get("month", 1)), int(now.get("day", 1))]


## Hash FNV-1a estável (não depende de hash() do Godot entre versões).
static func seed_for_date(date_string: String) -> int:
	var value := 2166136261
	var text := "starrush-daily:" + date_string
	for i in range(text.length()):
		value = int((value ^ text.unicode_at(i)) & 0xffffffff)
		value = int((value * 16777619) & 0xffffffff)
	return maxi(1, value & 0x7fffffff)


## Configuração completa do dia. Determinística para a mesma data e o
## mesmo conjunto de desbloqueios; sem servidor nem relógio online.
static func daily_config(
	date_string: String,
	unlocked_terrain_ids: Array,
	unlocked_character_ids: Array,
	unlocked_ability_ids: Array,
	unlocked_weapon_ids: Array = []
) -> Dictionary:
	var seed_value := seed_for_date(date_string)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var terrains: Array = []
	for terrain_id in TERRAIN_ORDER:
		if unlocked_terrain_ids.has(terrain_id):
			terrains.append(terrain_id)
	if terrains.is_empty():
		terrains = [TerrainCatalog.DEFAULT_TERRAIN_ID]
	var terrain_id := str(terrains[rng.randi_range(0, terrains.size() - 1)])
	var characters: Array = []
	for character in ShopCatalogScript.get_characters():
		var character_id := str(character.get("id", ""))
		if unlocked_character_ids.has(character_id):
			characters.append(character_id)
	if characters.is_empty():
		characters = [ShopCatalogScript.DEFAULT_CHARACTER_ID]
	var character_id := str(characters[rng.randi_range(0, characters.size() - 1)])
	# 1 positivo + 1 desafio + 1 qualquer restante: sempre legível.
	var positives: Array = []
	var challenges: Array = []
	var all_ids: Array = []
	for modifier in MODIFIERS:
		var modifier_id := str(modifier.get("id", ""))
		all_ids.append(modifier_id)
		if str(modifier.get("polarity", "")) == "positivo":
			positives.append(modifier_id)
		elif str(modifier.get("polarity", "")) == "desafio":
			challenges.append(modifier_id)
	var modifier_ids: Array = []
	modifier_ids.append(str(positives[rng.randi_range(0, positives.size() - 1)]))
	modifier_ids.append(str(challenges[rng.randi_range(0, challenges.size() - 1)]))
	var remaining: Array = []
	for modifier_id in all_ids:
		if not modifier_ids.has(modifier_id):
			remaining.append(modifier_id)
	modifier_ids.append(str(remaining[rng.randi_range(0, remaining.size() - 1)]))
	# Cartas iniciais do pool realmente disponível (sem evolução/fallback).
	var card_pool: Array = []
	for upgrade in UpgradeCatalogScript.get_all():
		if str(upgrade.get("category", "")) == "evolução":
			continue
		var unlock_id := str(upgrade.get("unlock_id", ""))
		if not unlock_id.is_empty() and not unlocked_ability_ids.has(unlock_id):
			continue
		card_pool.append(str(upgrade.get("id", "")))
	var starting_cards: Array = []
	while starting_cards.size() < 2 and not card_pool.is_empty():
		var index := rng.randi_range(0, card_pool.size() - 1)
		starting_cards.append(str(card_pool[index]))
		card_pool.remove_at(index)
	var terrain := TerrainCatalog.get_terrain(terrain_id)
	# Fluxo separado para a arma: não desloca terreno/personagem/
	# modificadores/cartas que a seed já escolhia antes do item 17.
	var weapons: Array = []
	for weapon in WeaponCatalogScript.get_all():
		var candidate_id := str(weapon.get("id", ""))
		if unlocked_weapon_ids.has(candidate_id):
			weapons.append(candidate_id)
	if weapons.is_empty():
		weapons = [WeaponCatalogScript.DEFAULT_WEAPON_ID]
	var weapon_rng := RandomNumberGenerator.new()
	weapon_rng.seed = maxi(1, seed_value ^ 0x5eed17)
	var weapon_id := str(weapons[weapon_rng.randi_range(0, weapons.size() - 1)])
	return {
		"mode_id": "daily",
		"date": date_string,
		"seed": seed_value,
		"terrain_id": terrain_id,
		"character_id": character_id,
		"weapon_id": weapon_id,
		"modifier_ids": modifier_ids,
		"starting_card_ids": starting_cards,
		"duration_seconds": minf(float(terrain.get("duration_seconds", 300)), 420.0),
		"bonus_coins": DAILY_BONUS_COINS,
	}


static func boss_rush_segment(index: int) -> Dictionary:
	var clamped := clampi(index, 0, TERRAIN_ORDER.size() - 1)
	var terrain_id := str(TERRAIN_ORDER[clamped])
	var terrain := TerrainCatalog.get_terrain(terrain_id)
	return {
		"segment_index": clamped,
		"terrain_id": terrain_id,
		"duration_seconds": BOSS_RUSH_PREP_FIRST if clamped == 0 else BOSS_RUSH_PREP_NEXT,
		"expected_level": 11 + clamped * 2,
		"reward_base_coins": int(round(
			float(terrain.get("base_reward_coins", 100)) * BOSS_RUSH_SEGMENT_REWARD_FRACTION
		)),
		"heal_fraction": BOSS_RUSH_HEAL_FRACTION,
	}


static func endless_cycle(cycle: int) -> Dictionary:
	var safe_cycle := maxi(1, cycle)
	var terrain_id := str(TERRAIN_ORDER[(safe_cycle - 1) % TERRAIN_ORDER.size()])
	return {
		"cycle": safe_cycle,
		"terrain_id": terrain_id,
		"duration_seconds": ENDLESS_PREP_SECONDS,
		"expected_level": mini(24, 10 + safe_cycle),
		"reward_base_coins": 50 + 30 * safe_cycle,
		"heal_fraction": ENDLESS_HEAL_FRACTION,
		"scale": 1.0 + ENDLESS_SCALE_PER_CYCLE * float(safe_cycle - 1),
	}


static func daily_score(victory: bool, kills: int, level: int, duration_seconds: float) -> int:
	var score := kills * 10 + level * 100
	if victory:
		score += 10000 + maxi(0, 3000 - int(duration_seconds) * 2)
	return maxi(0, score)
