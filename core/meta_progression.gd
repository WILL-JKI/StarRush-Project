extends Node

## Meta-progressão persistente (itens 7 e 13): save versionado em user://,
## moeda permanente, compras da loja, personagem selecionado, opções
## expert/troca de boss, progresso de terrenos, estatísticas detalhadas,
## conquistas/títulos, contadores do códice e histórico de runs.
##
## Autoload "MetaProgression" (carrega antes do DevMode, que sincroniza os
## desbloqueios de terreno a partir daqui).
##
## Formato do save (JSON, `version` atual = 4; saves antigos migram
## por padrões — amuletos da etapa 37 entram como stats novos):
## {
##   "version": 1,
##   "coins": int,
##   "completed_terrain_ids": [String], "unlocked_terrain_ids": [String],
##   "purchases": [item_id], "selected_character_id": String,
##   "selected_weapon_by_character": {character_id: weapon_id},
##   "expert_enabled": bool, "boss_swap": {terrain_id: boss_id},
##   "stats": {totais + by_terrain/by_boss/by_character/kills_by_archetype/
##             encounters_by_archetype/elite_kills_by_modifier/items_by_id/
##             events_by_type/abilities_used/synergies_used/evolutions_used},
##   "achievements": {id: {"unlocked_at": unix, "reward_coins": int}},
##   "selected_title": String, "run_history": [resumo] (últimas 20),
##   "credited_run_ids": [String]  # idempotência da recompensa (últimos 50)
## }
##
## Segurança: arquivo ausente = save novo (sem gravar até a primeira
## mudança); JSON corrompido tenta o backup `.bak` e, se falhar, guarda a
## cópia `.corrupt` e começa do zero. Toda gravação copia o save anterior
## para `.bak` antes de substituir. Campos faltando (save antigo) são
## preenchidos com padrões — migração simples por versão.

signal meta_changed
signal achievements_unlocked(unlocks: Array)

const ShopCatalogScript := preload("res://core/shop_catalog.gd")
const TerrainCatalog := preload("res://arenas/terrain_catalog.gd")
const BossCatalog := preload("res://bosses/boss_catalog.gd")
const AchievementCatalogScript := preload("res://core/achievement_catalog.gd")
const UpgradeCatalogScript := preload("res://core/upgrade_catalog.gd")
const GameModeCatalogScript := preload("res://core/game_mode_catalog.gd")
const WeaponCatalogScript := preload("res://core/weapon_catalog.gd")
const AmuletCatalogScript := preload("res://core/amulet_catalog.gd")

const SAVE_VERSION := 4
const DEFAULT_SAVE_PATH := "user://starrush_save.json"
const MAX_CREDITED_RUN_IDS := 50
const MAX_RUN_HISTORY := 20

var save_path: String = DEFAULT_SAVE_PATH
var coins: int = 0
var completed_terrain_ids: Array[String] = []
var unlocked_terrain_ids: Array[String] = [TerrainCatalog.DEFAULT_TERRAIN_ID]
var purchases: Array[String] = []
var selected_character_id: String = ShopCatalogScript.DEFAULT_CHARACTER_ID
var selected_weapon_by_character: Dictionary = {}
var expert_enabled: bool = false
var boss_swap: Dictionary = {}
var stats: Dictionary = {}
var achievements: Dictionary = {}
var selected_title: String = ""
var run_history: Array = []
## Recordes dos modos (item 16): Boss Rush/Diário/Endless.
var mode_records: Dictionary = {}
var credited_run_ids: Array[String] = []
## Toasts de conquistas ainda não exibidos pelo PolishOverlay (sessão).
var pending_achievement_toasts: Array = []
## Verdadeiro se o último load precisou recuperar de backup/corrupção.
var recovered_from_corruption: bool = false


func _ready() -> void:
	load_save()


## Aponta para outro arquivo de save e recarrega (smokes usam caminho
## isolado para nunca tocar no save real do jogador).
func configure_save_path(path: String) -> void:
	save_path = path
	load_save()
	meta_changed.emit()


static func default_mode_records() -> Dictionary:
	return {
		"boss_rush": {
			"attempts": 0, "completions": 0, "best_bosses": 0,
			"best_time_seconds": 0.0, "last_date": "",
		},
		"daily": {
			"attempts": 0, "completions": 0, "best_date": "",
			"best_score": 0, "best_victory": false,
			"best_duration_seconds": 0.0, "best_kills": 0,
			"bonus_claimed_date": "", "last_date": "",
		},
		"endless": {
			"attempts": 0, "best_cycle_reached": 0,
			"best_cycles_completed": 0, "best_time_seconds": 0.0,
			"best_kills": 0, "last_date": "",
		},
	}


static func default_stats() -> Dictionary:
	return {
		"runs": 0, "victories": 0, "defeats": 0, "kills": 0,
		"coins_earned": 0, "coins_spent": 0, "objectives_completed": 0,
		"gems_collected": 0, "xp_collected": 0, "items_collected": 0,
		"elites_defeated": 0, "events_completed": 0, "early_summons": 0,
		"expert_runs": 0, "expert_victories": 0, "boss_swaps": 0,
		"play_seconds": 0.0, "preparation_seconds": 0.0, "boss_seconds": 0.0,
		"highest_level": 0, "damage_dealt": 0.0, "damage_taken": 0.0,
		"no_damage_boss_victories": 0,
		"boss_rush_completions": 0, "daily_completions": 0,
		"daily_bonus_claims": 0, "endless_best_cycle": 0,
		"endless_bosses_defeated": 0,
		"by_mode": {}, "modifiers_seen": {},
		"by_terrain": {}, "by_boss": {}, "by_character": {}, "by_weapon": {},
		"kills_by_archetype": {}, "encounters_by_archetype": {},
		"elite_kills_by_modifier": {}, "elite_encounters_by_modifier": {},
		"items_by_id": {}, "events_by_type": {},
		"amulets_offered": 0, "amulets_accepted": 0, "amulets_refused": 0,
		"amulets_replaced": 0, "amulets_destroyed": 0, "last_coin_uses": 0,
		"amulets_by_id": {}, "amulet_offers_by_source": {},
		"abilities_used": {}, "synergies_used": {}, "evolutions_used": {},
	}


func default_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"coins": 0,
		"completed_terrain_ids": [],
		"unlocked_terrain_ids": [TerrainCatalog.DEFAULT_TERRAIN_ID],
		"purchases": [],
		"selected_character_id": ShopCatalogScript.DEFAULT_CHARACTER_ID,
		"selected_weapon_by_character": {},
		"expert_enabled": false,
		"boss_swap": {},
		"stats": default_stats(),
		"achievements": {},
		"selected_title": "",
		"run_history": [],
		"mode_records": default_mode_records(),
		"credited_run_ids": [],
	}


func to_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"coins": coins,
		"completed_terrain_ids": Array(completed_terrain_ids),
		"unlocked_terrain_ids": Array(unlocked_terrain_ids),
		"purchases": Array(purchases),
		"selected_character_id": selected_character_id,
		"selected_weapon_by_character": selected_weapon_by_character.duplicate(true),
		"expert_enabled": expert_enabled,
		"boss_swap": boss_swap.duplicate(true),
		"stats": stats.duplicate(true),
		"achievements": achievements.duplicate(true),
		"selected_title": selected_title,
		"run_history": run_history.duplicate(true),
		"mode_records": mode_records.duplicate(true),
		"credited_run_ids": Array(credited_run_ids),
	}


func _apply_data(data: Dictionary) -> void:
	var merged := default_data()
	for key in data:
		merged[key] = data[key]
	coins = maxi(0, int(merged.get("coins", 0)))
	completed_terrain_ids = _string_array(merged.get("completed_terrain_ids", []))
	unlocked_terrain_ids = _string_array(merged.get("unlocked_terrain_ids", []))
	if not unlocked_terrain_ids.has(TerrainCatalog.DEFAULT_TERRAIN_ID):
		unlocked_terrain_ids.push_front(TerrainCatalog.DEFAULT_TERRAIN_ID)
	# Terreno concluído implica ele e o próximo desbloqueados. Saves antigos
	# (v1 sem a lista) ou editados à mão não podem travar a progressão.
	for terrain_id in completed_terrain_ids:
		if not TerrainCatalog.has_terrain(terrain_id):
			continue
		if not unlocked_terrain_ids.has(terrain_id):
			unlocked_terrain_ids.append(terrain_id)
		var next_id := TerrainCatalog.get_next_terrain_id(terrain_id)
		if not next_id.is_empty() \
				and bool(TerrainCatalog.get_terrain(next_id).get("available", true)) \
				and not unlocked_terrain_ids.has(next_id):
			unlocked_terrain_ids.append(next_id)
	purchases = _string_array(merged.get("purchases", []))
	selected_character_id = str(merged.get("selected_character_id", ShopCatalogScript.DEFAULT_CHARACTER_ID))
	if not ShopCatalogScript.has_character(selected_character_id) or not is_character_unlocked(selected_character_id):
		selected_character_id = ShopCatalogScript.DEFAULT_CHARACTER_ID
	selected_weapon_by_character = _sanitize_weapon_selection(merged.get("selected_weapon_by_character", {}))
	expert_enabled = bool(merged.get("expert_enabled", false)) and has_purchase("option_expert_mode")
	boss_swap = (merged.get("boss_swap", {}) as Dictionary).duplicate(true) if merged.get("boss_swap", {}) is Dictionary else {}
	stats = _sanitize_stats(merged.get("stats", {}))
	achievements = _sanitize_achievements(merged.get("achievements", {}))
	selected_title = str(merged.get("selected_title", ""))
	if not _is_title_unlocked(selected_title):
		selected_title = ""
	run_history = _sanitize_run_history(merged.get("run_history", []))
	mode_records = _sanitize_mode_records(merged.get("mode_records", {}))
	credited_run_ids = _string_array(merged.get("credited_run_ids", []))
	_seed_migrated_progress(int(data.get("version", 1)))


## Migração v1 -> v2: o save antigo só tinha totais. Terrenos concluídos
## implicam ao menos uma vitória contra o boss dono; compras/personagens
## alimentam o códice. Conquistas retroativas são avaliadas no load.
func _seed_migrated_progress(source_version: int) -> void:
	if source_version >= SAVE_VERSION:
		return
	for terrain_id in completed_terrain_ids:
		if not TerrainCatalog.has_terrain(terrain_id):
			continue
		var terrain_entry := _nested_entry(stats, "by_terrain", terrain_id)
		terrain_entry["runs"] = maxi(1, int(terrain_entry.get("runs", 0)))
		terrain_entry["victories"] = maxi(1, int(terrain_entry.get("victories", 0)))
		terrain_entry["completed"] = true
		var boss_id := str(TerrainCatalog.get_terrain(terrain_id).get("boss_id", ""))
		if not boss_id.is_empty():
			var boss_entry := _nested_entry(stats, "by_boss", boss_id)
			boss_entry["encounters"] = maxi(1, int(boss_entry.get("encounters", 0)))
			boss_entry["victories"] = maxi(1, int(boss_entry.get("victories", 0)))


func _sanitize_stats(value: Variant) -> Dictionary:
	var result := default_stats()
	var raw: Dictionary = value if value is Dictionary else {}
	for key in result:
		if result[key] is Dictionary:
			result[key] = _sanitize_counter_map(raw.get(key, {}))
		elif result[key] is float:
			result[key] = maxf(0.0, float(raw.get(key, 0.0)))
		else:
			result[key] = maxi(0, int(raw.get(key, 0)))
	return result


func _sanitize_counter_map(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not (value is Dictionary):
		return result
	for key in value:
		var entry: Variant = value[key]
		if entry is Dictionary:
			var clean: Dictionary = {}
			for sub_key in entry:
				var sub_value: Variant = entry[sub_key]
				if sub_value is bool:
					clean[str(sub_key)] = bool(sub_value)
				elif sub_value is float:
					clean[str(sub_key)] = maxf(0.0, float(sub_value))
				else:
					clean[str(sub_key)] = maxi(0, int(sub_value))
			result[str(key)] = clean
		elif entry is float:
			result[str(key)] = maxf(0.0, float(entry))
		else:
			result[str(key)] = maxi(0, int(entry))
	return result


func _sanitize_achievements(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	if not (value is Dictionary):
		return result
	for achievement_id in value:
		var id := str(achievement_id)
		if not AchievementCatalogScript.has_achievement(id):
			continue
		var entry: Variant = value[achievement_id]
		if entry is Dictionary:
			result[id] = {
				"unlocked_at": maxi(0, int(entry.get("unlocked_at", 0))),
				"reward_coins": maxi(0, int(entry.get("reward_coins", 0))),
			}
		elif bool(entry):
			result[id] = {"unlocked_at": 0, "reward_coins": 0}
	return result


func _sanitize_mode_records(value: Variant) -> Dictionary:
	var result := default_mode_records()
	if not (value is Dictionary):
		return result
	for mode_id in result:
		var raw: Variant = value.get(mode_id, {})
		if not (raw is Dictionary):
			continue
		for key in result[mode_id]:
			if result[mode_id][key] is bool:
				result[mode_id][key] = bool(raw.get(key, false))
			elif result[mode_id][key] is float:
				result[mode_id][key] = maxf(0.0, float(raw.get(key, 0.0)))
			elif result[mode_id][key] is String:
				result[mode_id][key] = str(raw.get(key, ""))
			else:
				result[mode_id][key] = maxi(0, int(raw.get(key, 0)))
	return result


func _sanitize_run_history(value: Variant) -> Array:
	var result: Array = []
	if value is Array:
		for entry in value:
			if entry is Dictionary:
				result.append(_sanitize_history_entry(entry))
			if result.size() >= MAX_RUN_HISTORY:
				break
	return result


func _sanitize_history_entry(entry: Dictionary) -> Dictionary:
	return {
		"run_id": str(entry.get("run_id", "")),
		"date_iso": str(entry.get("date_iso", "")),
		"terrain_id": str(entry.get("terrain_id", "")),
		"terrain_name": str(entry.get("terrain_name", "")),
		"boss_id": str(entry.get("boss_id", "")),
		"boss_name": str(entry.get("boss_name", "")),
		"character_id": str(entry.get("character_id", "")),
		"character_name": str(entry.get("character_name", "")),
		"weapon_id": str(entry.get("weapon_id", WeaponCatalogScript.DEFAULT_WEAPON_ID)),
		"weapon_name": str(entry.get("weapon_name", "")),
		"victory": bool(entry.get("victory", false)),
		"expert_mode": bool(entry.get("expert_mode", false)),
		"early_summon": bool(entry.get("early_summon", false)),
		"level": maxi(0, int(entry.get("level", 0))),
		"kills": maxi(0, int(entry.get("kills", 0))),
		"coins": maxi(0, int(entry.get("coins", 0))),
		"duration_seconds": maxf(0.0, float(entry.get("duration_seconds", 0.0))),
		"build_summary": str(entry.get("build_summary", "")),
		"build_stacks": _sanitize_counter_map(entry.get("build_stacks", {})),
		"mode_id": str(entry.get("mode_id", "normal")),
		"mode_name": str(entry.get("mode_name", "Normal")),
		"seed": maxi(0, int(entry.get("seed", 0))),
		"mode_date": str(entry.get("mode_date", "")),
		"cycle": maxi(0, int(entry.get("cycle", 0))),
		"bosses_defeated": maxi(0, int(entry.get("bosses_defeated", 0))),
		"modifier_ids": _string_array(entry.get("modifier_ids", [])),
		"score": maxi(0, int(entry.get("score", 0))),
		"daily_bonus_coins": maxi(0, int(entry.get("daily_bonus_coins", 0))),
		"amulet_ids": _sanitize_amulet_ids(entry.get("amulet_ids", [])),
		"amulets_accepted": maxi(0, int(entry.get("amulets_accepted", 0))),
		"amulets_refused": maxi(0, int(entry.get("amulets_refused", 0))),
	}



func _sanitize_amulet_ids(value: Variant) -> Array:
	var result: Array = []
	if value is Array:
		for entry in value:
			var amulet_id := str(entry)
			if AmuletCatalogScript.has_amulet(amulet_id) and not result.has(amulet_id):
				result.append(amulet_id)
	return result


## Seleção de arma é por personagem. Save antigo/inválido cai para a arma
## recomendada se desbloqueada, senão para o Bolt inicial — nunca equipa
## arma bloqueada por edição manual do JSON.
func _sanitize_weapon_selection(value: Variant) -> Dictionary:
	var result: Dictionary = {}
	var raw: Dictionary = value if value is Dictionary else {}
	for character in ShopCatalogScript.get_characters():
		var character_id := str(character.get("id", ""))
		var weapon_id := str(raw.get(character_id, ""))
		if not WeaponCatalogScript.has_weapon(weapon_id) or not is_weapon_unlocked(weapon_id):
			var recommended := str(character.get("recommended_weapon_id", WeaponCatalogScript.DEFAULT_WEAPON_ID))
			weapon_id = recommended if is_weapon_unlocked(recommended) else WeaponCatalogScript.DEFAULT_WEAPON_ID
		result[character_id] = weapon_id
	return result


func _string_array(value: Variant) -> Array[String]:
	var result: Array[String] = []
	if value is Array:
		for entry in value:
			var text := str(entry)
			if not text.is_empty() and not result.has(text):
				result.append(text)
	return result


func load_save() -> void:
	recovered_from_corruption = false
	if not FileAccess.file_exists(save_path):
		_apply_data(default_data())
		return
	var data := _read_json(save_path)
	if data.is_empty():
		# Corrompido: tenta o backup; se também falhar, preserva a cópia
		# corrompida para inspeção e começa um save novo.
		recovered_from_corruption = true
		var backup := _read_json(save_path + ".bak")
		if not backup.is_empty():
			_apply_data(backup)
			_evaluate_achievements(true)
			return
		DirAccess.copy_absolute(
			ProjectSettings.globalize_path(save_path),
			ProjectSettings.globalize_path(save_path + ".corrupt")
		)
		_apply_data(default_data())
		return
	_apply_data(data)
	# Migração/recompensas retroativas: grava uma vez se algo mudou.
	_evaluate_achievements(true)


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var json := JSON.new()
	var err := json.parse(file.get_as_text())
	file.close()
	if err != OK:
		return {}
	return json.data if json.data is Dictionary else {}


func save_game() -> bool:
	var global_path := ProjectSettings.globalize_path(save_path)
	var dir := global_path.get_base_dir()
	DirAccess.make_dir_recursive_absolute(dir)
	if FileAccess.file_exists(save_path):
		DirAccess.copy_absolute(global_path, global_path + ".bak")
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		push_error("MetaProgression: não consegui gravar o save em %s" % save_path)
		return false
	file.store_string(JSON.stringify(to_data(), "\t"))
	file.close()
	return true


## Apaga o progresso e volta ao padrão. Exige confirmação explícita de quem
## chama (UI/F1 usam dois cliques); aqui só executa.
func reset_save() -> void:
	pending_achievement_toasts.clear()
	_apply_data(default_data())
	save_game()
	meta_changed.emit()


# ------------------------------------------------------------------- moeda

func add_coins(amount: int) -> void:
	if amount == 0:
		return
	coins = maxi(0, coins + amount)
	save_game()
	meta_changed.emit()


## Crédito de teste do Modo Dev (persiste, como qualquer moeda).
func dev_grant_coins(amount: int) -> void:
	add_coins(amount)


# -------------------------------------------------------------------- loja

func has_purchase(item_id: String) -> bool:
	return purchases.has(item_id)


func is_character_unlocked(character_id: String) -> bool:
	if character_id == ShopCatalogScript.DEFAULT_CHARACTER_ID:
		return true
	for item in ShopCatalogScript.get_items():
		if str(item.get("character_id", "")) == character_id:
			return has_purchase(str(item.get("id", "")))
	return false


func get_selected_character() -> Dictionary:
	return ShopCatalogScript.get_character(selected_character_id)


func select_character(character_id: String) -> bool:
	if not is_character_unlocked(character_id):
		return false
	selected_character_id = character_id
	save_game()
	meta_changed.emit()
	return true


func is_weapon_unlocked(weapon_id: String) -> bool:
	if weapon_id == WeaponCatalogScript.DEFAULT_WEAPON_ID:
		return true
	if not WeaponCatalogScript.has_weapon(weapon_id):
		return false
	for item in ShopCatalogScript.get_items():
		if str(item.get("weapon_id", "")) == weapon_id:
			return has_purchase(str(item.get("id", "")))
	return false


func unlocked_weapon_ids() -> Array:
	var result: Array = []
	for weapon in WeaponCatalogScript.get_all():
		var weapon_id := str(weapon.get("id", ""))
		if is_weapon_unlocked(weapon_id):
			result.append(weapon_id)
	return result


func get_selected_weapon(character_id: String = "") -> Dictionary:
	var owner_id := character_id if not character_id.is_empty() else selected_character_id
	if not ShopCatalogScript.has_character(owner_id):
		owner_id = ShopCatalogScript.DEFAULT_CHARACTER_ID
	var weapon_id := str(selected_weapon_by_character.get(owner_id, ""))
	if not is_weapon_unlocked(weapon_id):
		var character := ShopCatalogScript.get_character(owner_id)
		var recommended := str(character.get("recommended_weapon_id", WeaponCatalogScript.DEFAULT_WEAPON_ID))
		weapon_id = recommended if is_weapon_unlocked(recommended) else WeaponCatalogScript.DEFAULT_WEAPON_ID
		selected_weapon_by_character[owner_id] = weapon_id
	return WeaponCatalogScript.get_weapon(weapon_id)


func selected_weapon_id(character_id: String = "") -> String:
	return str(get_selected_weapon(character_id).get("id", WeaponCatalogScript.DEFAULT_WEAPON_ID))


func select_weapon(weapon_id: String, character_id: String = "") -> bool:
	var owner_id := character_id if not character_id.is_empty() else selected_character_id
	if not ShopCatalogScript.has_character(owner_id) or not is_weapon_unlocked(weapon_id):
		return false
	selected_weapon_by_character[owner_id] = weapon_id
	save_game()
	meta_changed.emit()
	return true


## unlock_ids das habilidades compradas, para o pool do level up.
func unlocked_ability_ids() -> Array:
	var result: Array = []
	for item in ShopCatalogScript.get_items():
		var unlock_id := str(item.get("unlock_id", ""))
		if str(item.get("category", "")) == "habilidades" and not unlock_id.is_empty() \
				and has_purchase(str(item.get("id", ""))):
			result.append(unlock_id)
	return result


func expert_unlocked() -> bool:
	return has_purchase("option_expert_mode")


func boss_swap_unlocked() -> bool:
	return has_purchase("option_boss_swap")


func strategy_table_unlocked() -> bool:
	return has_purchase("option_strategy_table")


func set_expert_enabled(enabled: bool) -> bool:
	if enabled and not expert_unlocked():
		return false
	expert_enabled = enabled
	save_game()
	meta_changed.emit()
	return true


## Boss alternativo escolhido para o terreno ("" = boss dono do terreno).
## Só vale com a Troca de Boss comprada e o terreno já concluído.
func get_boss_swap(terrain_id: String) -> String:
	if not boss_swap_unlocked() or not completed_terrain_ids.has(terrain_id):
		return ""
	var boss_id := str(boss_swap.get(terrain_id, ""))
	if boss_id.is_empty() or not BossCatalog.has_boss(boss_id):
		return ""
	if boss_id == str(TerrainCatalog.get_terrain(terrain_id).get("boss_id", "")):
		return ""
	return boss_id


func set_boss_swap(terrain_id: String, boss_id: String) -> bool:
	if boss_id.is_empty():
		boss_swap.erase(terrain_id)
		save_game()
		meta_changed.emit()
		return true
	if not boss_swap_unlocked() or not completed_terrain_ids.has(terrain_id):
		return false
	if not BossCatalog.has_boss(boss_id):
		return false
	boss_swap[terrain_id] = boss_id
	save_game()
	meta_changed.emit()
	return true


## Tenta comprar um item. Retorna {ok, reason} — reason legível para a UI:
## "ok", "unknown_item", "already_owned", "requirement", "insufficient_coins".
func buy_item(item_id: String) -> Dictionary:
	var item := ShopCatalogScript.get_item(item_id)
	if item.is_empty():
		return {"ok": false, "reason": "unknown_item"}
	if has_purchase(item_id):
		return {"ok": false, "reason": "already_owned"}
	var requires := str(item.get("requires_completed_terrain", ""))
	if not requires.is_empty() and not completed_terrain_ids.has(requires):
		return {"ok": false, "reason": "requirement", "requires_terrain_id": requires}
	var price := int(item.get("price", 0))
	if coins < price:
		return {"ok": false, "reason": "insufficient_coins", "price": price, "coins": coins}
	coins -= price
	purchases.append(item_id)
	var bought_weapon_id := str(item.get("weapon_id", ""))
	if not bought_weapon_id.is_empty():
		selected_weapon_by_character[selected_character_id] = bought_weapon_id
	stats["coins_spent"] = int(stats.get("coins_spent", 0)) + price
	var unlocks := _evaluate_achievements(false)
	save_game()
	meta_changed.emit()
	return {
		"ok": true, "reason": "ok", "price": price, "coins": coins,
		"achievement_unlocks": unlocks,
	}


# ------------------------------------------- conquistas/códice/estatísticas

func _nested_entry(parent: Dictionary, map_key: String, entry_id: String) -> Dictionary:
	if entry_id.is_empty():
		return {}
	if not (parent.get(map_key, {}) is Dictionary):
		parent[map_key] = {}
	var map: Dictionary = parent[map_key]
	if not map.has(entry_id) or not (map[entry_id] is Dictionary):
		map[entry_id] = {}
	return map[entry_id]


func _add_counter(map_key: String, entry_id: String, amount: int = 1) -> void:
	if entry_id.is_empty() or amount == 0:
		return
	if not (stats.get(map_key, {}) is Dictionary):
		stats[map_key] = {}
	var map: Dictionary = stats[map_key]
	map[entry_id] = maxi(0, int(map.get(entry_id, 0)) + amount)


func _merge_counter_map(map_key: String, values: Variant) -> void:
	if not (values is Dictionary):
		return
	for entry_id in values:
		_add_counter(map_key, str(entry_id), maxi(0, int(values[entry_id])))


func _counter_value(map_key: String, entry_id: String) -> int:
	var map: Dictionary = stats.get(map_key, {}) if stats.get(map_key, {}) is Dictionary else {}
	return maxi(0, int(map.get(entry_id, 0)))


func _nested_counter(map_key: String, entry_id: String, field: String) -> int:
	var map: Dictionary = stats.get(map_key, {}) if stats.get(map_key, {}) is Dictionary else {}
	var entry: Dictionary = map.get(entry_id, {}) if map.get(entry_id, {}) is Dictionary else {}
	return maxi(0, int(entry.get(field, 0)))


func achievement_metric_value(metric: String) -> float:
	if metric.begins_with("boss_victories:"):
		return float(_nested_counter("by_boss", metric.trim_prefix("boss_victories:"), "victories"))
	if metric.begins_with("weapon_victories:"):
		return float(_nested_counter("by_weapon", metric.trim_prefix("weapon_victories:"), "victories"))
	match metric:
		"completed_terrains":
			return float(completed_terrain_ids.size())
		"purchases":
			return float(purchases.size())
		"characters_unlocked":
			var count := 0
			for character in ShopCatalogScript.get_characters():
				if is_character_unlocked(str(character.get("id", ""))):
					count += 1
			return float(count)
		"weapons_unlocked":
			return float(unlocked_weapon_ids().size())
		"distinct_weapon_victories":
			var distinct := 0
			var by_weapon: Dictionary = stats.get("by_weapon", {}) if stats.get("by_weapon", {}) is Dictionary else {}
			for weapon_id in by_weapon:
				var entry: Dictionary = by_weapon[weapon_id] if by_weapon[weapon_id] is Dictionary else {}
				if int(entry.get("victories", 0)) > 0:
					distinct += 1
			return float(distinct)
		"weapon_victories_total":
			var total := 0
			var weapon_map: Dictionary = stats.get("by_weapon", {}) if stats.get("by_weapon", {}) is Dictionary else {}
			for weapon_id in weapon_map:
				var weapon_entry: Dictionary = weapon_map[weapon_id] if weapon_map[weapon_id] is Dictionary else {}
				total += maxi(0, int(weapon_entry.get("victories", 0)))
			return float(total)
		"distinct_amulets":
			return float((stats.get("amulets_by_id", {}) as Dictionary).size())
		"distinct_synergies":
			return float((stats.get("synergies_used", {}) as Dictionary).size())
		"distinct_evolutions":
			return float((stats.get("evolutions_used", {}) as Dictionary).size())
		_:
			return float(stats.get(metric, 0))


func is_achievement_unlocked(achievement_id: String) -> bool:
	return achievements.has(achievement_id)


func achievement_progress(achievement_id: String) -> Dictionary:
	var achievement := AchievementCatalogScript.get_achievement(achievement_id)
	if achievement.is_empty():
		return {}
	var target := maxf(1.0, float(achievement.get("target", 1)))
	var value := achievement_metric_value(str(achievement.get("metric", "")))
	return {
		"achievement": achievement,
		"value": value,
		"target": target,
		"fraction": clampf(value / target, 0.0, 1.0),
		"unlocked": is_achievement_unlocked(achievement_id),
	}


func unlocked_achievement_count() -> int:
	return achievements.size()


func _is_title_unlocked(title: String) -> bool:
	if title.is_empty():
		return true
	for achievement in AchievementCatalogScript.get_all():
		if str(achievement.get("title", "")) == title \
				and is_achievement_unlocked(str(achievement.get("id", ""))):
			return true
	return false


func select_title(title: String) -> bool:
	if not _is_title_unlocked(title):
		return false
	selected_title = title
	save_game()
	meta_changed.emit()
	return true


## Avalia conquistas a partir das métricas atuais. Cada uma paga moedas uma
## única vez e entra na fila de toasts. `persist` grava quando chamado fora
## de um fluxo que já vai salvar (load/migração e DevMode).
func _evaluate_achievements(persist: bool) -> Array:
	var unlocks: Array = []
	for achievement in AchievementCatalogScript.get_all():
		var achievement_id := str(achievement.get("id", ""))
		if achievements.has(achievement_id):
			continue
		var value := achievement_metric_value(str(achievement.get("metric", "")))
		if value < float(achievement.get("target", 1)):
			continue
		var reward := maxi(0, int(achievement.get("reward_coins", 0)))
		achievements[achievement_id] = {
			"unlocked_at": int(Time.get_unix_time_from_system()),
			"reward_coins": reward,
		}
		coins += reward
		var unlock := achievement.duplicate(true)
		unlock["reward_coins"] = reward
		unlocks.append(unlock)
		pending_achievement_toasts.append(unlock.duplicate(true))
	if not unlocks.is_empty():
		if persist:
			save_game()
		achievements_unlocked.emit(unlocks.duplicate(true))
	return unlocks


func evaluate_achievements() -> Array:
	var unlocks := _evaluate_achievements(false)
	if not unlocks.is_empty():
		save_game()
		meta_changed.emit()
	return unlocks


func consume_achievement_toasts() -> Array:
	var result := pending_achievement_toasts.duplicate(true)
	pending_achievement_toasts.clear()
	return result


## DevMode/testes isolados: concede uma conquista sem farmar a recompensa
## em moedas (o toast e o título funcionam para conferir a UI).
func dev_grant_achievement(achievement_id: String) -> bool:
	var achievement := AchievementCatalogScript.get_achievement(achievement_id)
	if achievement.is_empty() or achievements.has(achievement_id):
		return false
	achievements[achievement_id] = {
		"unlocked_at": int(Time.get_unix_time_from_system()),
		"reward_coins": 0,
		"dev_granted": true,
	}
	var unlock := achievement.duplicate(true)
	unlock["reward_coins"] = 0
	unlock["dev_granted"] = true
	pending_achievement_toasts.append(unlock)
	save_game()
	achievements_unlocked.emit([unlock.duplicate(true)])
	meta_changed.emit()
	return true


func dev_grant_next_achievement() -> String:
	for achievement in AchievementCatalogScript.get_all():
		var achievement_id := str(achievement.get("id", ""))
		if not achievements.has(achievement_id):
			return achievement_id if dev_grant_achievement(achievement_id) else ""
	return ""


## DevMode/testes isolados: soma estatística e avalia conquistas. Não deve
## ser usado como recompensa de gameplay; serve para conferir UI/progresso.
func dev_add_stat(stat_id: String, amount: float) -> Array:
	if not default_stats().has(stat_id) or default_stats()[stat_id] is Dictionary:
		return []
	if default_stats()[stat_id] is float:
		stats[stat_id] = maxf(0.0, float(stats.get(stat_id, 0.0)) + amount)
	else:
		stats[stat_id] = maxi(0, int(stats.get(stat_id, 0)) + int(amount))
	var unlocks := _evaluate_achievements(false)
	save_game()
	meta_changed.emit()
	return unlocks


## Estado de uma entrada do códice: desbloqueio por encontrar/derrotar/
## comprar/concluir, mais contadores persistentes.
func codex_entry_state(category: String, entry_id: String) -> Dictionary:
	var unlocked := false
	var counters := ""
	match category:
		"bosses":
			var encounters := _nested_counter("by_boss", entry_id, "encounters")
			var victories := _nested_counter("by_boss", entry_id, "victories")
			var defeats := _nested_counter("by_boss", entry_id, "defeats")
			unlocked = encounters > 0 or victories > 0
			counters = "Encontros %d • Vitórias %d • Derrotas %d" % [encounters, victories, defeats]
		"enemies":
			if entry_id.begins_with("elite_"):
				var modifier := entry_id.trim_prefix("elite_")
				var encounters := _counter_value("elite_encounters_by_modifier", modifier)
				var kills := _counter_value("elite_kills_by_modifier", modifier)
				unlocked = encounters > 0 or kills > 0
				counters = "Encontros %d • Abates %d" % [encounters, kills]
			else:
				var encounters := _counter_value("encounters_by_archetype", entry_id)
				var kills := _counter_value("kills_by_archetype", entry_id)
				unlocked = encounters > 0 or kills > 0
				counters = "Encontros %d • Abates %d" % [encounters, kills]
		"abilities":
			if entry_id.begins_with("synergy_"):
				var synergy_id := entry_id.trim_prefix("synergy_")
				var uses := _counter_value("synergies_used", synergy_id)
				unlocked = uses > 0
				counters = "Runs usando %d" % uses
			else:
				var upgrade := UpgradeCatalogScript.get_upgrade(entry_id)
				var unlock_id := str(upgrade.get("unlock_id", ""))
				var entry: Dictionary = (stats.get("abilities_used", {}) as Dictionary).get(entry_id, {}) \
					if (stats.get("abilities_used", {}) as Dictionary).get(entry_id, {}) is Dictionary else {}
				var uses := maxi(0, int(entry.get("runs", 0)))
				var max_stacks := maxi(0, int(entry.get("max_stacks", 0)))
				unlocked = uses > 0 or (not unlock_id.is_empty() and unlocked_ability_ids().has(unlock_id))
				counters = "Runs usando %d • Maior stack ×%d" % [uses, max_stacks]
		"terrains":
			var runs := _nested_counter("by_terrain", entry_id, "runs")
			var victories := _nested_counter("by_terrain", entry_id, "victories")
			var defeats := _nested_counter("by_terrain", entry_id, "defeats")
			var best_level := _nested_counter("by_terrain", entry_id, "best_level")
			unlocked = is_terrain_unlocked(entry_id) or runs > 0
			counters = "Runs %d • Vitórias %d • Derrotas %d • Melhor nível %d%s" % [
				runs, victories, defeats, best_level,
				" • CONCLUÍDO ✓" if is_terrain_completed(entry_id) else "",
			]
		"characters":
			var runs := _nested_counter("by_character", entry_id, "runs")
			var victories := _nested_counter("by_character", entry_id, "victories")
			var defeats := _nested_counter("by_character", entry_id, "defeats")
			unlocked = is_character_unlocked(entry_id)
			counters = "Runs %d • Vitórias %d • Derrotas %d • Arma equipada: %s" % [
				runs, victories, defeats,
				str(get_selected_weapon(entry_id).get("name", "")) if unlocked else "???",
			]
		"weapons":
			var weapon_runs := _nested_counter("by_weapon", entry_id, "runs")
			var weapon_victories := _nested_counter("by_weapon", entry_id, "victories")
			var weapon_defeats := _nested_counter("by_weapon", entry_id, "defeats")
			var weapon_kills := _nested_counter("by_weapon", entry_id, "kills")
			var weapon_best := _nested_counter("by_weapon", entry_id, "best_level")
			unlocked = is_weapon_unlocked(entry_id)
			counters = "Runs %d • Vitórias %d • Derrotas %d • Abates %d • Melhor nível %d%s" % [
				weapon_runs, weapon_victories, weapon_defeats, weapon_kills, weapon_best,
				" • EQUIPADA" if unlocked and selected_weapon_id() == entry_id else "",
			]
		"amulets":
			var amulet_id := entry_id.trim_prefix("amulet_")
			var entry: Dictionary = (stats.get("amulets_by_id", {}) as Dictionary).get(amulet_id, {}) \
				if (stats.get("amulets_by_id", {}) as Dictionary).get(amulet_id, {}) is Dictionary else {}
			var accepted := maxi(0, int(entry.get("accepted", 0)))
			unlocked = accepted > 0
			counters = "Aceito em %d run(s) • vitórias carregando %d" % [
				accepted, maxi(0, int(entry.get("victories", 0)))]
	return {"unlocked": unlocked, "counters": counters}



# ------------------------------------------------------------- run/progresso

func is_terrain_completed(terrain_id: String) -> bool:
	return completed_terrain_ids.has(terrain_id)


func is_terrain_unlocked(terrain_id: String) -> bool:
	return unlocked_terrain_ids.has(terrain_id)


## Modos (item 16): requisito por terrenos concluídos no save.
func is_mode_unlocked(mode_id: String) -> bool:
	return GameModeCatalogScript.is_mode_unlocked(mode_id, Array(completed_terrain_ids))


func unlocked_character_ids() -> Array:
	var result: Array = []
	for character in ShopCatalogScript.get_characters():
		var character_id := str(character.get("id", ""))
		if is_character_unlocked(character_id):
			result.append(character_id)
	return result


func daily_config_for(date_string: String = "") -> Dictionary:
	var date := date_string if not date_string.is_empty() else GameModeCatalogScript.local_date_string()
	return GameModeCatalogScript.daily_config(
		date, Array(unlocked_terrain_ids), unlocked_character_ids(), unlocked_ability_ids(),
		unlocked_weapon_ids()
	)


func daily_bonus_available(date_string: String = "") -> bool:
	var date := date_string if not date_string.is_empty() else GameModeCatalogScript.local_date_string()
	var daily: Dictionary = mode_records.get("daily", {})
	return str(daily.get("bonus_claimed_date", "")) != date


## Persiste conclusão/desbloqueio vindos de vitória legítima (DevMode chama).
## Retorna o terreno recém-desbloqueado ou "".
func persist_terrain_completion(terrain_id: String) -> String:
	if not TerrainCatalog.has_terrain(terrain_id):
		return ""
	if not completed_terrain_ids.has(terrain_id):
		completed_terrain_ids.append(terrain_id)
	var newly_unlocked := ""
	var next_id := TerrainCatalog.get_next_terrain_id(terrain_id)
	if not next_id.is_empty() \
			and bool(TerrainCatalog.get_terrain(next_id).get("available", true)) \
			and not unlocked_terrain_ids.has(next_id):
		unlocked_terrain_ids.append(next_id)
		newly_unlocked = next_id
	save_game()
	meta_changed.emit()
	return newly_unlocked


## Registra o resultado de uma run encerrada: credita moedas uma única vez
## por run_id (vitória ou derrota parcial), atualiza estatísticas e conclui
## o terreno em vitória legítima. Runs de debug (credit_eligible = false:
## spawn dev, boss manual sem troca comprada, HP manual, god/fly) não
## creditam, não contam estatística e não concluem terreno.
## Retorna {credited_coins, already_credited, newly_unlocked_terrain_id}.
func record_run_result(result: Dictionary) -> Dictionary:
	var outcome := {
		"credited_coins": 0,
		"already_credited": false,
		"newly_unlocked_terrain_id": "",
		"achievement_unlocks": [],
		"achievement_reward_coins": 0,
		"daily_bonus_coins": 0,
		"daily_training_repeat": false,
		"mode_records": mode_records.duplicate(true),
	}
	var run_id := str(result.get("run_id", ""))
	if not run_id.is_empty() and credited_run_ids.has(run_id):
		outcome["already_credited"] = true
		return outcome
	if not bool(result.get("credit_eligible", false)):
		return outcome
	var total_coins := maxi(0, int(result.get("total_coins", 0)))
	# Diário: bônus só na primeira vitória legítima do dia; repetir é
	# treino (recompensa normal, sem bônus). Debug nem chega aqui.
	var mode_id := str(result.get("mode_id", "normal"))
	if mode_id == "daily" and bool(result.get("victory", false)):
		var daily_date := str(result.get("mode_date", ""))
		var daily_record: Dictionary = mode_records.get("daily", {})
		if not daily_date.is_empty() and str(daily_record.get("bonus_claimed_date", "")) != daily_date:
			outcome["daily_bonus_coins"] = GameModeCatalogScript.DAILY_BONUS_COINS
			total_coins += GameModeCatalogScript.DAILY_BONUS_COINS
		else:
			outcome["daily_training_repeat"] = true
	coins += total_coins
	outcome["credited_coins"] = total_coins
	if not run_id.is_empty():
		credited_run_ids.append(run_id)
		while credited_run_ids.size() > MAX_CREDITED_RUN_IDS:
			credited_run_ids.pop_front()
	_record_detailed_stats(result, total_coins)
	_record_mode_result(result, outcome)
	if bool(result.get("victory", false)) and bool(result.get("legitimate", false)):
		outcome["newly_unlocked_terrain_id"] = persist_terrain_completion(
			str(result.get("terrain_id", ""))
		)
	_push_run_history(result, total_coins, int(outcome.get("daily_bonus_coins", 0)))
	outcome["achievement_unlocks"] = _evaluate_achievements(false)
	outcome["achievement_reward_coins"] = 0
	for unlock in outcome["achievement_unlocks"]:
		outcome["achievement_reward_coins"] = int(outcome["achievement_reward_coins"]) \
			+ int(unlock.get("reward_coins", 0))
	outcome["mode_records"] = mode_records.duplicate(true)
	save_game()
	meta_changed.emit()
	return outcome


## Recordes/estatísticas dos modos. Só roda para run creditável.
func _record_mode_result(result: Dictionary, outcome: Dictionary) -> void:
	var mode_id := str(result.get("mode_id", "normal"))
	if mode_id == "normal" or not mode_records.has(mode_id):
		return
	var victory := bool(result.get("victory", false))
	var record: Dictionary = mode_records[mode_id]
	record["attempts"] = int(record.get("attempts", 0)) + 1
	record["last_date"] = str(result.get("mode_date", GameModeCatalogScript.local_date_string()))
	var mode_entry := _nested_entry(stats, "by_mode", mode_id)
	mode_entry["runs"] = int(mode_entry.get("runs", 0)) + 1
	mode_entry["victories" if victory else "defeats"] = \
		int(mode_entry.get("victories" if victory else "defeats", 0)) + 1
	for modifier_id in result.get("modifier_ids", []):
		_add_counter("modifiers_seen", str(modifier_id))
	match mode_id:
		"boss_rush":
			record["best_bosses"] = maxi(
				int(record.get("best_bosses", 0)), int(result.get("bosses_defeated", 0)))
			if victory:
				record["completions"] = int(record.get("completions", 0)) + 1
				stats["boss_rush_completions"] = int(stats.get("boss_rush_completions", 0)) + 1
				var duration := maxf(0.0, float(result.get("duration_seconds", 0.0)))
				var best := float(record.get("best_time_seconds", 0.0))
				if duration > 0.0 and (best <= 0.0 or duration < best):
					record["best_time_seconds"] = duration
		"daily":
			var score := maxi(0, int(result.get("score", 0)))
			if score >= int(record.get("best_score", 0)):
				record["best_score"] = score
				record["best_date"] = str(result.get("mode_date", ""))
				record["best_victory"] = victory
				record["best_duration_seconds"] = maxf(0.0, float(result.get("duration_seconds", 0.0)))
				record["best_kills"] = maxi(0, int(result.get("kills", 0)))
			if victory:
				record["completions"] = int(record.get("completions", 0)) + 1
				stats["daily_completions"] = int(stats.get("daily_completions", 0)) + 1
				if int(outcome.get("daily_bonus_coins", 0)) > 0:
					record["bonus_claimed_date"] = str(result.get("mode_date", ""))
					stats["daily_bonus_claims"] = int(stats.get("daily_bonus_claims", 0)) + 1
		"endless":
			var cycle_reached := maxi(1, int(result.get("cycle", 1)))
			var cycles_completed := maxi(0, int(result.get("bosses_defeated", 0)))
			record["best_cycle_reached"] = maxi(int(record.get("best_cycle_reached", 0)), cycle_reached)
			record["best_cycles_completed"] = maxi(int(record.get("best_cycles_completed", 0)), cycles_completed)
			record["best_time_seconds"] = maxf(float(record.get("best_time_seconds", 0.0)), float(result.get("duration_seconds", 0.0)))
			record["best_kills"] = maxi(int(record.get("best_kills", 0)), int(result.get("kills", 0)))
			stats["endless_best_cycle"] = maxi(int(stats.get("endless_best_cycle", 0)), cycle_reached)
			stats["endless_bosses_defeated"] = int(stats.get("endless_bosses_defeated", 0)) + cycles_completed
	mode_records[mode_id] = record


func _record_detailed_stats(result: Dictionary, total_coins: int) -> void:
	var victory := bool(result.get("victory", false))
	var kills := maxi(0, int(result.get("kills", 0)))
	var level := maxi(0, int(result.get("level", 0)))
	stats["runs"] = int(stats.get("runs", 0)) + 1
	stats["victories" if victory else "defeats"] = \
		int(stats.get("victories" if victory else "defeats", 0)) + 1
	stats["kills"] = int(stats.get("kills", 0)) + kills
	stats["coins_earned"] = int(stats.get("coins_earned", 0)) + total_coins
	stats["objectives_completed"] = int(stats.get("objectives_completed", 0)) \
		+ maxi(0, int(result.get("objectives_completed", 0)))
	stats["gems_collected"] = int(stats.get("gems_collected", 0)) \
		+ maxi(0, int(result.get("gems_collected", 0)))
	stats["xp_collected"] = int(stats.get("xp_collected", 0)) \
		+ maxi(0, int(result.get("xp_collected", 0)))
	stats["items_collected"] = int(stats.get("items_collected", 0)) \
		+ maxi(0, int(result.get("items_collected", 0)))
	stats["elites_defeated"] = int(stats.get("elites_defeated", 0)) \
		+ maxi(0, int(result.get("elites_defeated", 0)))
	stats["events_completed"] = int(stats.get("events_completed", 0)) \
		+ maxi(0, int(result.get("events_completed", 0)))
	if bool(result.get("early_summon", false)):
		stats["early_summons"] = int(stats.get("early_summons", 0)) + 1
	if bool(result.get("expert_mode", false)):
		stats["expert_runs"] = int(stats.get("expert_runs", 0)) + 1
		if victory:
			stats["expert_victories"] = int(stats.get("expert_victories", 0)) + 1
	if bool(result.get("boss_swap", false)):
		stats["boss_swaps"] = int(stats.get("boss_swaps", 0)) + 1
	stats["play_seconds"] = float(stats.get("play_seconds", 0.0)) \
		+ maxf(0.0, float(result.get("duration_seconds", 0.0)))
	stats["preparation_seconds"] = float(stats.get("preparation_seconds", 0.0)) \
		+ maxf(0.0, float(result.get("preparation_elapsed", 0.0)))
	stats["boss_seconds"] = float(stats.get("boss_seconds", 0.0)) \
		+ maxf(0.0, float(result.get("boss_seconds", 0.0)))
	stats["highest_level"] = maxi(int(stats.get("highest_level", 0)), level)
	stats["damage_dealt"] = float(stats.get("damage_dealt", 0.0)) \
		+ maxf(0.0, float(result.get("damage_dealt", 0.0)))
	stats["damage_taken"] = float(stats.get("damage_taken", 0.0)) \
		+ maxf(0.0, float(result.get("damage_taken", 0.0)))
	if victory and bool(result.get("no_boss_damage", false)):
		stats["no_damage_boss_victories"] = \
			int(stats.get("no_damage_boss_victories", 0)) + 1

	var terrain_segments: Dictionary = result.get("terrain_segments_by_id", {}) \
		if result.get("terrain_segments_by_id", {}) is Dictionary else {}
	for segment_terrain_id in terrain_segments:
		var segment_entry := _nested_entry(stats, "by_terrain", str(segment_terrain_id))
		segment_entry["runs"] = int(segment_entry.get("runs", 0)) + maxi(0, int(terrain_segments[segment_terrain_id]))
	var terrain_entry := _nested_entry(stats, "by_terrain", str(result.get("terrain_id", "")))
	if not str(result.get("terrain_id", "")).is_empty() and terrain_segments.is_empty():
		terrain_entry["runs"] = int(terrain_entry.get("runs", 0)) + 1
		terrain_entry["victories" if victory else "defeats"] = \
			int(terrain_entry.get("victories" if victory else "defeats", 0)) + 1
		terrain_entry["kills"] = int(terrain_entry.get("kills", 0)) + kills
		terrain_entry["objectives"] = int(terrain_entry.get("objectives", 0)) \
			+ maxi(0, int(result.get("objectives_completed", 0)))
		terrain_entry["best_level"] = maxi(int(terrain_entry.get("best_level", 0)), level)
		if victory:
			var duration := maxf(0.0, float(result.get("duration_seconds", 0.0)))
			var fastest := float(terrain_entry.get("fastest_victory_seconds", 0.0))
			if duration > 0.0 and (fastest <= 0.0 or duration < fastest):
				terrain_entry["fastest_victory_seconds"] = duration

	var terrain_victories: Dictionary = result.get("terrain_victories_by_id", {}) \
		if result.get("terrain_victories_by_id", {}) is Dictionary else {}
	for victory_terrain_id in terrain_victories:
		var victory_entry := _nested_entry(stats, "by_terrain", str(victory_terrain_id))
		victory_entry["victories"] = int(victory_entry.get("victories", 0)) + maxi(0, int(terrain_victories[victory_terrain_id]))
	var boss_victories: Dictionary = result.get("boss_victories_by_id", {}) \
		if result.get("boss_victories_by_id", {}) is Dictionary else {}
	for victory_boss_id in boss_victories:
		var victory_boss_entry := _nested_entry(stats, "by_boss", str(victory_boss_id))
		victory_boss_entry["encounters"] = int(victory_boss_entry.get("encounters", 0)) + maxi(0, int(boss_victories[victory_boss_id]))
		victory_boss_entry["victories"] = int(victory_boss_entry.get("victories", 0)) + maxi(0, int(boss_victories[victory_boss_id]))
	var boss_id := str(result.get("boss_id", ""))
	if bool(result.get("boss_encountered", false)) and not boss_id.is_empty() and boss_victories.is_empty():
		var boss_entry := _nested_entry(stats, "by_boss", boss_id)
		boss_entry["encounters"] = int(boss_entry.get("encounters", 0)) + 1
		boss_entry["victories" if victory else "defeats"] = \
			int(boss_entry.get("victories" if victory else "defeats", 0)) + 1

	var character_entry := _nested_entry(
		stats, "by_character", str(result.get("character_id", ""))
	)
	if not str(result.get("character_id", "")).is_empty():
		character_entry["runs"] = int(character_entry.get("runs", 0)) + 1
		character_entry["victories" if victory else "defeats"] = \
			int(character_entry.get("victories" if victory else "defeats", 0)) + 1
		character_entry["kills"] = int(character_entry.get("kills", 0)) + kills
		character_entry["best_level"] = maxi(
			int(character_entry.get("best_level", 0)), level
		)

	var weapon_entry := _nested_entry(
		stats, "by_weapon", str(result.get("weapon_id", WeaponCatalogScript.DEFAULT_WEAPON_ID))
	)
	if not str(result.get("weapon_id", "")).is_empty():
		weapon_entry["runs"] = int(weapon_entry.get("runs", 0)) + 1
		weapon_entry["victories" if victory else "defeats"] = \
			int(weapon_entry.get("victories" if victory else "defeats", 0)) + 1
		weapon_entry["kills"] = int(weapon_entry.get("kills", 0)) + kills
		weapon_entry["best_level"] = maxi(int(weapon_entry.get("best_level", 0)), level)

	_merge_counter_map("kills_by_archetype", result.get("kills_by_archetype", {}))
	_merge_counter_map("encounters_by_archetype", result.get("encounters_by_archetype", {}))
	_merge_counter_map("elite_kills_by_modifier", result.get("elite_kills_by_modifier", {}))
	_merge_counter_map(
		"elite_encounters_by_modifier", result.get("elite_encounters_by_modifier", {})
	)
	_merge_counter_map("items_by_id", result.get("items_by_id", {}))
	_merge_events_by_type(result)
	_record_build_usage(result)


func _merge_events_by_type(result: Dictionary) -> void:
	var started: Dictionary = result.get("events_started_by_type", {}) \
		if result.get("events_started_by_type", {}) is Dictionary else {}
	var completed: Dictionary = result.get("events_completed_by_type", {}) \
		if result.get("events_completed_by_type", {}) is Dictionary else {}
	var event_ids: Dictionary = {}
	for event_id in started:
		event_ids[str(event_id)] = true
	for event_id in completed:
		event_ids[str(event_id)] = true
	for event_id in event_ids:
		var entry := _nested_entry(stats, "events_by_type", event_id)
		entry["started"] = int(entry.get("started", 0)) \
			+ maxi(0, int(started.get(event_id, 0)))
		entry["completed"] = int(entry.get("completed", 0)) \
			+ maxi(0, int(completed.get(event_id, 0)))


func _record_build_usage(result: Dictionary) -> void:
	var stacks: Dictionary = result.get("build_stacks", {}) \
		if result.get("build_stacks", {}) is Dictionary else {}
	for upgrade_id in stacks:
		var stack_count := maxi(0, int(stacks[upgrade_id]))
		if stack_count <= 0:
			continue
		var entry := _nested_entry(stats, "abilities_used", str(upgrade_id))
		entry["runs"] = int(entry.get("runs", 0)) + 1
		entry["max_stacks"] = maxi(int(entry.get("max_stacks", 0)), stack_count)
		var upgrade := UpgradeCatalogScript.get_upgrade(str(upgrade_id))
		if str(upgrade.get("category", "")) == "evolução":
			_add_counter("evolutions_used", str(upgrade_id))
	for synergy_id in result.get("synergy_ids", []):
		_add_counter("synergies_used", str(synergy_id))
	for evolution_id in result.get("evolution_ids", []):
		# Evoluções já contam pelos stacks; isto cobre resultados montados
		# sem stack correspondente, sem duplicar quando os dois existem.
		if int(stacks.get(str(evolution_id), 0)) <= 0:
			_add_counter("evolutions_used", str(evolution_id))
	_record_amulet_usage(result)


## Amuletos (etapa 37): meta só registra descoberta/estatística —
## nenhum amuleto atravessa runs normais pelo save.
func _record_amulet_usage(result: Dictionary) -> void:
	var amulets: Dictionary = result.get("amulets", {}) if result.get("amulets", {}) is Dictionary else {}
	stats["amulets_offered"] = int(stats.get("amulets_offered", 0)) + maxi(0, int(amulets.get("offers_seen", 0)))
	stats["amulets_accepted"] = int(stats.get("amulets_accepted", 0)) + maxi(0, int(amulets.get("accepted", 0)))
	stats["amulets_refused"] = int(stats.get("amulets_refused", 0)) + maxi(0, int(amulets.get("refused", 0)))
	stats["amulets_replaced"] = int(stats.get("amulets_replaced", 0)) + maxi(0, int(amulets.get("replaced", 0)))
	stats["amulets_destroyed"] = int(stats.get("amulets_destroyed", 0)) + maxi(0, int(amulets.get("destroyed", 0)))
	if bool(amulets.get("last_coin_used", false)):
		stats["last_coin_uses"] = int(stats.get("last_coin_uses", 0)) + 1
	_merge_counter_map("amulet_offers_by_source", result.get("amulet_offers_by_source", {}))
	# Descoberta = amuleto carregado ao fim da run (aceitos que foram
	# substituídos/destruídos contam nos totais acima).
	for amulet_id in _sanitize_amulet_ids(result.get("amulet_ids", [])):
		var entry := _nested_entry(stats, "amulets_by_id", str(amulet_id))
		entry["accepted"] = int(entry.get("accepted", 0)) + 1
		if bool(result.get("victory", false)):
			entry["victories"] = int(entry.get("victories", 0)) + 1


func _push_run_history(result: Dictionary, total_coins: int, daily_bonus_coins: int = 0) -> void:
	var entry := _sanitize_history_entry({
		"run_id": str(result.get("run_id", "")),
		"date_iso": str(result.get("date_iso", Time.get_datetime_string_from_system())),
		"terrain_id": str(result.get("terrain_id", "")),
		"terrain_name": str(result.get("terrain_name", "")),
		"boss_id": str(result.get("boss_id", "")),
		"boss_name": str(result.get("boss_name", "")),
		"character_id": str(result.get("character_id", "")),
		"character_name": str(result.get("character_name", "")),
		"weapon_id": str(result.get("weapon_id", WeaponCatalogScript.DEFAULT_WEAPON_ID)),
		"weapon_name": str(result.get("weapon_name", "")),
		"victory": bool(result.get("victory", false)),
		"expert_mode": bool(result.get("expert_mode", false)),
		"early_summon": bool(result.get("early_summon", false)),
		"level": int(result.get("level", 0)),
		"kills": int(result.get("kills", 0)),
		"coins": total_coins,
		"duration_seconds": float(result.get("duration_seconds", 0.0)),
		"build_summary": str(result.get("build_summary", "")),
		"build_stacks": result.get("build_stacks", {}),
		"mode_id": str(result.get("mode_id", "normal")),
		"mode_name": str(result.get("mode_name", "Normal")),
		"seed": int(result.get("seed", 0)),
		"mode_date": str(result.get("mode_date", "")),
		"cycle": int(result.get("cycle", 0)),
		"bosses_defeated": int(result.get("bosses_defeated", 0)),
		"modifier_ids": result.get("modifier_ids", []),
		"score": int(result.get("score", 0)),
		"daily_bonus_coins": daily_bonus_coins,
		"amulet_ids": result.get("amulet_ids", []),
		"amulets_accepted": int((result.get("amulets", {}) as Dictionary).get("accepted", 0)) if result.get("amulets", {}) is Dictionary else 0,
		"amulets_refused": int((result.get("amulets", {}) as Dictionary).get("refused", 0)) if result.get("amulets", {}) is Dictionary else 0,
	})
	run_history.push_front(entry)
	while run_history.size() > MAX_RUN_HISTORY:
		run_history.pop_back()
