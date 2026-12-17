extends Node

## Meta-progressão persistente (item 7): save versionado em user://, moeda
## permanente, compras da loja, personagem selecionado, opções expert/troca
## de boss, progresso de terrenos e estatísticas.
##
## Autoload "MetaProgression" (carrega antes do DevMode, que sincroniza os
## desbloqueios de terreno a partir daqui).
##
## Formato do save (JSON, `version` atual = 1):
## {
##   "version": 1,
##   "coins": int,
##   "completed_terrain_ids": [String], "unlocked_terrain_ids": [String],
##   "purchases": [item_id], "selected_character_id": String,
##   "expert_enabled": bool, "boss_swap": {terrain_id: boss_id},
##   "stats": {"runs","victories","defeats","kills","coins_earned","objectives_completed"},
##   "credited_run_ids": [String]  # idempotência da recompensa (últimos 50)
## }
##
## Segurança: arquivo ausente = save novo (sem gravar até a primeira
## mudança); JSON corrompido tenta o backup `.bak` e, se falhar, guarda a
## cópia `.corrupt` e começa do zero. Toda gravação copia o save anterior
## para `.bak` antes de substituir. Campos faltando (save antigo) são
## preenchidos com padrões — migração simples por versão.

signal meta_changed

const ShopCatalogScript := preload("res://core/shop_catalog.gd")
const TerrainCatalog := preload("res://arenas/terrain_catalog.gd")
const BossCatalog := preload("res://bosses/boss_catalog.gd")

const SAVE_VERSION := 1
const DEFAULT_SAVE_PATH := "user://starrush_save.json"
const MAX_CREDITED_RUN_IDS := 50

var save_path: String = DEFAULT_SAVE_PATH
var coins: int = 0
var completed_terrain_ids: Array[String] = []
var unlocked_terrain_ids: Array[String] = [TerrainCatalog.DEFAULT_TERRAIN_ID]
var purchases: Array[String] = []
var selected_character_id: String = ShopCatalogScript.DEFAULT_CHARACTER_ID
var expert_enabled: bool = false
var boss_swap: Dictionary = {}
var stats: Dictionary = {"runs": 0, "victories": 0, "defeats": 0, "kills": 0, "coins_earned": 0, "objectives_completed": 0}
var credited_run_ids: Array[String] = []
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


func default_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"coins": 0,
		"completed_terrain_ids": [],
		"unlocked_terrain_ids": [TerrainCatalog.DEFAULT_TERRAIN_ID],
		"purchases": [],
		"selected_character_id": ShopCatalogScript.DEFAULT_CHARACTER_ID,
		"expert_enabled": false,
		"boss_swap": {},
		"stats": {"runs": 0, "victories": 0, "defeats": 0, "kills": 0, "coins_earned": 0, "objectives_completed": 0},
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
		"expert_enabled": expert_enabled,
		"boss_swap": boss_swap.duplicate(true),
		"stats": stats.duplicate(true),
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
	purchases = _string_array(merged.get("purchases", []))
	selected_character_id = str(merged.get("selected_character_id", ShopCatalogScript.DEFAULT_CHARACTER_ID))
	if not ShopCatalogScript.has_character(selected_character_id) or not is_character_unlocked(selected_character_id):
		selected_character_id = ShopCatalogScript.DEFAULT_CHARACTER_ID
	expert_enabled = bool(merged.get("expert_enabled", false)) and has_purchase("option_expert_mode")
	boss_swap = (merged.get("boss_swap", {}) as Dictionary).duplicate(true) if merged.get("boss_swap", {}) is Dictionary else {}
	var raw_stats: Dictionary = merged.get("stats", {}) if merged.get("stats", {}) is Dictionary else {}
	stats = {"runs": 0, "victories": 0, "defeats": 0, "kills": 0, "coins_earned": 0, "objectives_completed": 0}
	for key in stats:
		stats[key] = maxi(0, int(raw_stats.get(key, 0)))
	credited_run_ids = _string_array(merged.get("credited_run_ids", []))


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
			return
		DirAccess.copy_absolute(
			ProjectSettings.globalize_path(save_path),
			ProjectSettings.globalize_path(save_path + ".corrupt")
		)
		_apply_data(default_data())
		return
	_apply_data(data)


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
	save_game()
	meta_changed.emit()
	return {"ok": true, "reason": "ok", "price": price, "coins": coins}


# ------------------------------------------------------------- run/progresso

func is_terrain_completed(terrain_id: String) -> bool:
	return completed_terrain_ids.has(terrain_id)


func is_terrain_unlocked(terrain_id: String) -> bool:
	return unlocked_terrain_ids.has(terrain_id)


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
	}
	var run_id := str(result.get("run_id", ""))
	if not run_id.is_empty() and credited_run_ids.has(run_id):
		outcome["already_credited"] = true
		return outcome
	if not bool(result.get("credit_eligible", false)):
		return outcome
	var total_coins := maxi(0, int(result.get("total_coins", 0)))
	coins += total_coins
	outcome["credited_coins"] = total_coins
	if not run_id.is_empty():
		credited_run_ids.append(run_id)
		while credited_run_ids.size() > MAX_CREDITED_RUN_IDS:
			credited_run_ids.pop_front()
	stats["runs"] = int(stats.get("runs", 0)) + 1
	if bool(result.get("victory", false)):
		stats["victories"] = int(stats.get("victories", 0)) + 1
	else:
		stats["defeats"] = int(stats.get("defeats", 0)) + 1
	stats["kills"] = int(stats.get("kills", 0)) + maxi(0, int(result.get("kills", 0)))
	stats["coins_earned"] = int(stats.get("coins_earned", 0)) + total_coins
	stats["objectives_completed"] = int(stats.get("objectives_completed", 0)) + maxi(0, int(result.get("objectives_completed", 0)))
	if bool(result.get("victory", false)) and bool(result.get("legitimate", false)):
		outcome["newly_unlocked_terrain_id"] = persist_terrain_completion(
			str(result.get("terrain_id", ""))
		)
	save_game()
	meta_changed.emit()
	return outcome
