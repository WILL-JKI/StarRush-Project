extends Node3D
class_name RunBuild

## Estado da build de uma run: stacks de upgrades, stats derivados e
## habilidades automáticas. Vive na arena (não no jogador) para o reset da
## run limpar tudo sem vazar upgrades para hub/próxima run.
##
## Stats são sempre recalculados de base + stacks, então personagens e loja
## futuros só precisam fornecer outra base/desbloqueios.

signal build_changed

const UpgradeCatalogScript := preload("res://core/upgrade_catalog.gd")
const WeaponCatalogScript := preload("res://core/weapon_catalog.gd")
const CommonItemCatalogScript := preload("res://core/common_item_catalog.gd")

## Venda/troca de itens comuns (etapa 30): limites anti-farm por segmento.
## Vender paga moedas da run (run_coins, creditadas no resultado); trocar
## consome 3 comuns por 1 incomum/raro; reroll consome 2 comuns por 1 comum.
const MAX_ITEM_SALES_PER_SEGMENT := 8
const MAX_ITEM_TRADES_PER_SEGMENT := 4
const MAX_ITEM_REROLLS_PER_SEGMENT := 4
const LIFESTEAL_HEAL_CAP_PER_SECOND := 6.0

var stacks: Dictionary = {}
## Itens comuns acumuláveis (etapa 30): {item_id: stacks}, só na run.
## Persistem entre segmentos de Boss Rush/Endless via export/restore da
## build; reset_build limpa (nova run/hub não herdam).
var item_stacks: Dictionary = {}
var item_sales: int = 0
var item_sale_coins: int = 0
var item_trades: int = 0
var item_rerolls: int = 0
var _segment_sales: int = 0
var _segment_trades: int = 0
var _segment_rerolls: int = 0
var _item_effects: Dictionary = {}
## Caches de performance (etapa 31): chips/sinergias só mudam quando a
## build muda; alvos só mudam entre frames físicos.
var _hud_chips_cache: Array[Dictionary] = []
var _hud_chips_key: int = -1
var _synergies_cache: Array[Dictionary] = []
var _synergies_key: int = -1
var _target_areas_cache: Array[Area3D] = []
var _target_areas_frame: int = -1
var _lifesteal_budget: float = LIFESTEAL_HEAL_CAP_PER_SECOND
var _shield_regen_delay: float = 0.0
var _proc_guard: bool = false
var run_coins: int = 0
var unlocked_upgrade_ids: Array = []
var rng := RandomNumberGenerator.new()

var _player: CharacterBody3D
var _run_manager: Node
var _base: Dictionary = {}
var _scene_base: Dictionary = {}
var character_config: Dictionary = {}
## Chicote de Invocação (etapa 32): caminho escolhido no nível 5,
## irreversível na run, persiste entre segmentos, limpa em run nova.
var whip_path: String = ""
var weapon_config: Dictionary = WeaponCatalogScript.get_weapon(WeaponCatalogScript.DEFAULT_WEAPON_ID)
var _orbit_angle: float = 0.0
var _orbit_blades: Array[Dictionary] = []
var _orbit_hit_cooldowns: Dictionary = {}
var _nova_timer: float = 1.2
var _nova_visual: MeshInstance3D
var _nova_visual_age: float = 999.0
var _missile_timer: float = 1.0
var _missiles: Array[Dictionary] = []
var _chain_timer: float = 1.4
var _chain_visuals: Array[Dictionary] = []
var _meteor_timer: float = 2.0
var _meteors: Array[Dictionary] = []
# Item 10: novas habilidades, sinergias/evoluções e Mesa de Estratégia.
## Efeitos agregados dos modificadores do modo (item 16).
var modifier_effects: Dictionary = {}
var strategy_unlocked: bool = false
var rerolls_left: int = 0
var bans_left: int = 0
var banned_upgrade_ids: Array = []
var _frost_timer: float = 1.0
var _frost_zones: Array[Dictionary] = []
var _drone_timer: float = 0.8
var _drones: Array[Dictionary] = []
var _drone_angle: float = 0.0
var _thorn_patches: Array[Dictionary] = []
var _last_thorn_pos: Vector3 = Vector3(9999.0, 0.0, 9999.0)


func _ready() -> void:
	add_to_group("run_build")
	rng.randomize()
	_build_nova_visual()


## `character` é a entrada do ShopCatalog do personagem selecionado: os
## multiplicadores dele viram a base da run (upgrades somam por cima e o
## reset volta para essa base, sem vazar para a próxima run/personagem).
func setup(player: CharacterBody3D, run_manager: Node, character: Dictionary = {}, weapon: Dictionary = {}) -> void:
	_player = player
	_run_manager = run_manager
	if not character.is_empty():
		character_config = character.duplicate(true)
	if not weapon.is_empty():
		weapon_config = WeaponCatalogScript.get_weapon(str(weapon.get("id", WeaponCatalogScript.DEFAULT_WEAPON_ID)))
	if _scene_base.is_empty():
		_capture_base_stats()
	_recompute_base_from_character()
	_apply_stats(false)
	_refresh_orbit_blades()
	_sync_whip()


## Troca a arma inicial da run. O uso legítimo é no setup (seleção salva/
## Diário/modo); o F1 chama com `dev=true` e a run perde o crédito.
func set_weapon(weapon: Dictionary, dev: bool = false) -> bool:
	if weapon.is_empty() or not WeaponCatalogScript.has_weapon(str(weapon.get("id", ""))):
		return false
	if dev:
		_mark_dev_taint("arma trocada pelo Modo Dev")
	weapon_config = WeaponCatalogScript.get_weapon(str(weapon.get("id", "")))
	_recompute_base_from_character()
	_apply_stats(true)
	_sync_whip()
	build_changed.emit()
	return true


func weapon_id() -> String:
	return str(weapon_config.get("id", WeaponCatalogScript.DEFAULT_WEAPON_ID))


func set_modifier_effects(effects: Dictionary) -> void:
	modifier_effects = effects.duplicate(true)
	_apply_stats(true)


## Snapshot/restauração da build entre segmentos de Boss Rush/Endless
## (a cena recarrega para trocar terreno/hazard sem perder a build).
func export_build_state() -> Dictionary:
	return {
		"stacks": stacks.duplicate(true),
		"item_stacks": item_stacks.duplicate(true),
		"item_sales": item_sales,
		"item_sale_coins": item_sale_coins,
		"item_trades": item_trades,
		"item_rerolls": item_rerolls,
		"run_coins": run_coins,
		"rerolls_left": rerolls_left,
		"bans_left": bans_left,
		"banned_upgrade_ids": banned_upgrade_ids.duplicate(),
		"weapon_id": weapon_id(),
		"whip_path": whip_path,
		"whip_state": summoning_whip().export_state() if summoning_whip() != null else {},
	}


func restore_build_state(state: Dictionary) -> void:
	stacks = (state.get("stacks", {}) as Dictionary).duplicate(true) \
		if state.get("stacks", {}) is Dictionary else {}
	item_stacks = _sanitize_item_stacks(state.get("item_stacks", {}))
	item_sales = maxi(0, int(state.get("item_sales", 0)))
	item_sale_coins = maxi(0, int(state.get("item_sale_coins", 0)))
	item_trades = maxi(0, int(state.get("item_trades", 0)))
	item_rerolls = maxi(0, int(state.get("item_rerolls", 0)))
	# Novo segmento: limites anti-farm de venda/troca renovam.
	_segment_sales = 0
	_segment_trades = 0
	_segment_rerolls = 0
	run_coins = maxi(0, int(state.get("run_coins", 0)))
	rerolls_left = maxi(0, int(state.get("rerolls_left", rerolls_left)))
	bans_left = maxi(0, int(state.get("bans_left", bans_left)))
	banned_upgrade_ids = (state.get("banned_upgrade_ids", []) as Array).duplicate() \
		if state.get("banned_upgrade_ids", []) is Array else []
	var restored_weapon_id := str(state.get("weapon_id", ""))
	if WeaponCatalogScript.has_weapon(restored_weapon_id):
		weapon_config = WeaponCatalogScript.get_weapon(restored_weapon_id)
		_recompute_base_from_character()
	whip_path = str(state.get("whip_path", "")) \
		if str(state.get("whip_path", "")) in ["pack", "guardian"] else ""
	_apply_stats(true)
	_refresh_orbit_blades()
	_refresh_drones()
	_sync_whip()
	var whip := summoning_whip()
	if whip != null and state.get("whip_state", {}) is Dictionary:
		whip.restore_state(state.get("whip_state", {}))
	build_changed.emit()


func set_strategy_options(unlocked: bool) -> void:
	strategy_unlocked = unlocked
	rerolls_left = 2 if unlocked else 0
	bans_left = 1 if unlocked else 0
	banned_upgrade_ids.clear()


func reset_build() -> void:
	whip_path = ""
	stacks.clear()
	item_stacks.clear()
	item_sales = 0
	item_sale_coins = 0
	item_trades = 0
	item_rerolls = 0
	_segment_sales = 0
	_segment_trades = 0
	_segment_rerolls = 0
	_lifesteal_budget = LIFESTEAL_HEAL_CAP_PER_SECOND
	_shield_regen_delay = 0.0
	run_coins = 0
	rerolls_left = 2 if strategy_unlocked else 0
	bans_left = 1 if strategy_unlocked else 0
	banned_upgrade_ids.clear()
	_orbit_hit_cooldowns.clear()
	_nova_timer = 1.2
	_missile_timer = 1.0
	_chain_timer = 1.4
	_meteor_timer = 2.0
	_frost_timer = 1.0
	_drone_timer = 0.8
	_last_thorn_pos = Vector3(9999.0, 0.0, 9999.0)
	_clear_missiles()
	_clear_chain_visuals()
	_clear_meteors()
	_clear_frost_zones()
	_clear_thorn_patches()
	if _nova_visual != null:
		_nova_visual.visible = false
	_apply_stats(false)
	_refresh_orbit_blades()
	_refresh_drones()
	_apply_character_passive()
	_sync_whip()
	var whip := summoning_whip()
	if whip != null:
		whip.reset_run(true)
	build_changed.emit()


func _apply_character_passive() -> void:
	if str(character_config.get("passive_id", "")) != "bulwark_shield" or _player == null:
		return
	var health := _player.get_node_or_null("Health")
	if health != null and health.has_method("grant_shield"):
		# Escudo inicial do Bram: dura a run até ser consumido. Idempotente
		# para reset de teste não empilhar escudo além dos 25 iniciais.
		var missing := maxf(0.0, 25.0 - float(health.get("shield_hp")))
		if missing > 0.0:
			health.call("grant_shield", missing, 9999.0)


func stack_count(upgrade_id: String) -> int:
	return int(stacks.get(upgrade_id, 0))


# ------------------------------------------- itens comuns (etapa 30)
## Inventário da run: stacks sem teto prático (cap de segurança 999),
## efeitos agregados com retorno decrescente (CommonItemCatalog).
## Venda/troca/reroll são chamados pela pausa (PolishOverlay) e sempre
## recalculam stats; confirmação em dois cliques fica na UI.

func _sanitize_item_stacks(raw: Variant) -> Dictionary:
	var clean := {}
	if raw is Dictionary:
		for item_id in raw:
			var id := str(item_id)
			if CommonItemCatalogScript.has_item(id):
				var n := clampi(int(raw[item_id]), 0, CommonItemCatalogScript.MAX_STACKS)
				if n > 0:
					clean[id] = n
	return clean


func item_count(item_id: String) -> int:
	return int(item_stacks.get(item_id, 0))


func total_item_stacks() -> int:
	var total := 0
	for item_id in item_stacks:
		total += int(item_stacks[item_id])
	return total


func common_item_stacks() -> int:
	var total := 0
	for item in CommonItemCatalogScript.by_rarity("comum"):
		total += item_count(str(item.get("id", "")))
	return total


## Efeitos agregados atuais (cache recalculado em _apply_stats).
func item_effects() -> Dictionary:
	if _item_effects.is_empty():
		_item_effects = CommonItemCatalogScript.aggregate(item_stacks)
	return _item_effects.duplicate(true)


func item_effect(key: String) -> float:
	# Etapa 31: lê o cache direto. Antes item_effects() duplicava o
	# dicionário inteiro a cada chamada — e isto é chamado várias vezes
	# por frame físico (regen, escudo, cooldowns, raios das habilidades).
	if _item_effects.is_empty():
		_item_effects = CommonItemCatalogScript.aggregate(item_stacks)
	return float(_item_effects.get(key, 0.0))


func grant_common_item(item_id: String, count: int = 1) -> bool:
	if not CommonItemCatalogScript.has_item(item_id) or count <= 0:
		return false
	var before_hp_bonus := item_effect("max_hp")
	var before_shield_bonus := item_effect("shield")
	item_stacks[item_id] = mini(
		CommonItemCatalogScript.MAX_STACKS, item_count(item_id) + count)
	_apply_stats(true)
	# Coração de Nebulosa cura o ganho de vida máxima; Pétala Égide
	# concede o escudo novo na hora (não só o teto).
	var hp_gain := item_effect("max_hp") - before_hp_bonus
	if hp_gain > 0.0:
		_heal_player(hp_gain)
	var shield_gain := item_effect("shield") - before_shield_bonus
	if shield_gain > 0.0 and _player != null:
		var health := _player.get_node_or_null("Health")
		if health != null and health.has_method("grant_shield"):
			health.call("grant_shield", shield_gain, 9999.0)
	build_changed.emit()
	return true


func dev_grant_common_item(item_id: String = "") -> String:
	_mark_dev_taint("item comum concedido pelo Modo Dev")
	var id := item_id
	if id.is_empty() or not CommonItemCatalogScript.has_item(id):
		id = str(CommonItemCatalogScript.draw("comum", rng).get("id", ""))
	return id if grant_common_item(id) else ""


## Valor de venda atual de 1 stack (moedas da run). Após 6 vendas no
## segmento o valor cai pela metade (anti-farm; teto de vendas abaixo).
func item_sell_value(item_id: String) -> int:
	var item := CommonItemCatalogScript.get_item(item_id)
	if item.is_empty():
		return 0
	var value := int(item.get("sell_value", 0))
	if _segment_sales >= 6:
		value = maxi(1, value / 2)
	return value


func can_sell_item(item_id: String) -> bool:
	return item_count(item_id) > 0 and _segment_sales < MAX_ITEM_SALES_PER_SEGMENT


func sell_common_item(item_id: String) -> Dictionary:
	if not can_sell_item(item_id):
		return {"ok": false, "reason": "limit" if item_count(item_id) > 0 else "empty"}
	var value := item_sell_value(item_id)
	_remove_item_stacks(item_id, 1)
	run_coins += value
	item_sales += 1
	item_sale_coins += value
	_segment_sales += 1
	_apply_stats(true)
	build_changed.emit()
	return {"ok": true, "item_id": item_id, "coins": value, "run_coins": run_coins}


func can_trade_items() -> bool:
	return common_item_stacks() >= CommonItemCatalogScript.TRADE_COST \
		and _segment_trades < MAX_ITEM_TRADES_PER_SEGMENT


## Prévia determinística da troca mista: consome dos comuns mais
## abundantes (desempate pela ordem do catálogo).
func trade_preview() -> Array:
	var owned: Array = []
	for item in CommonItemCatalogScript.by_rarity("comum"):
		var id := str(item.get("id", ""))
		if item_count(id) > 0:
			owned.append({"id": id, "count": item_count(id)})
	owned.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["count"]) > int(b["count"]))
	var picks: Array = []
	var remaining := CommonItemCatalogScript.TRADE_COST
	for entry in owned:
		if remaining <= 0:
			break
		var take := mini(remaining, int(entry["count"]))
		picks.append({"id": str(entry["id"]), "count": take})
		remaining -= take
	return picks if remaining == 0 else []


## Troca 3 comuns (mista ou 3 do mesmo item) por 1 incomum/raro.
func trade_common_items(same_item_id: String = "") -> Dictionary:
	if _segment_trades >= MAX_ITEM_TRADES_PER_SEGMENT:
		return {"ok": false, "reason": "limit"}
	var picks: Array = []
	if not same_item_id.is_empty():
		var item := CommonItemCatalogScript.get_item(same_item_id)
		if str(item.get("rarity", "")) != "comum" \
				or item_count(same_item_id) < CommonItemCatalogScript.TRADE_COST:
			return {"ok": false, "reason": "empty"}
		picks = [{"id": same_item_id, "count": CommonItemCatalogScript.TRADE_COST}]
	else:
		picks = trade_preview()
		if picks.is_empty():
			return {"ok": false, "reason": "empty"}
	for pick in picks:
		_remove_item_stacks(str(pick["id"]), int(pick["count"]))
	var result := CommonItemCatalogScript.draw_trade_result(rng)
	var result_id := str(result.get("id", ""))
	_segment_trades += 1
	item_trades += 1
	grant_common_item(result_id)
	return {"ok": true, "consumed": picks, "item_id": result_id,
		"rarity": str(result.get("rarity", ""))}


func can_reroll_items() -> bool:
	return common_item_stacks() >= CommonItemCatalogScript.REROLL_COST \
		and _segment_rerolls < MAX_ITEM_REROLLS_PER_SEGMENT


## Reroll: 2 comuns viram 1 comum novo (evita repetir os consumidos).
func reroll_common_items() -> Dictionary:
	if _segment_rerolls >= MAX_ITEM_REROLLS_PER_SEGMENT:
		return {"ok": false, "reason": "limit"}
	var picks := _most_abundant_commons(CommonItemCatalogScript.REROLL_COST)
	if picks.is_empty():
		return {"ok": false, "reason": "empty"}
	var consumed_ids: Array = []
	for pick in picks:
		_remove_item_stacks(str(pick["id"]), int(pick["count"]))
		consumed_ids.append(str(pick["id"]))
	var result := CommonItemCatalogScript.draw("comum", rng, consumed_ids)
	var result_id := str(result.get("id", ""))
	_segment_rerolls += 1
	item_rerolls += 1
	grant_common_item(result_id)
	return {"ok": true, "consumed": picks, "item_id": result_id}


func _most_abundant_commons(amount: int) -> Array:
	var owned: Array = []
	for item in CommonItemCatalogScript.by_rarity("comum"):
		var id := str(item.get("id", ""))
		if item_count(id) > 0:
			owned.append({"id": id, "count": item_count(id)})
	owned.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["count"]) > int(b["count"]))
	var picks: Array = []
	var remaining := amount
	for entry in owned:
		if remaining <= 0:
			break
		var take := mini(remaining, int(entry["count"]))
		picks.append({"id": str(entry["id"]), "count": take})
		remaining -= take
	return picks if remaining == 0 else []


func _remove_item_stacks(item_id: String, count: int) -> void:
	var left := maxi(0, item_count(item_id) - count)
	if left <= 0:
		item_stacks.erase(item_id)
	else:
		item_stacks[item_id] = left


## Inventário detalhado p/ pausa/resultado: item + stacks + efeito atual.
func common_item_inventory(locale: String = "pt") -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for item in CommonItemCatalogScript.get_all():
		var id := str(item.get("id", ""))
		var n := item_count(id)
		if n <= 0:
			continue
		rows.append({
			"id": id, "count": n,
			"icon": str(item.get("icon", "◆")),
			"color": item.get("color", Color.WHITE),
			"rarity": str(item.get("rarity", "comum")),
			"name": CommonItemCatalogScript.item_name(item, locale),
			"description": CommonItemCatalogScript.item_description(item, locale),
			"effect_text": CommonItemCatalogScript.current_effect_text(item, n, locale),
			"formula": CommonItemCatalogScript.item_formula(item, locale),
			"sell_value": item_sell_value(id),
		})
	return rows


func common_items_result() -> Dictionary:
	return {
		"item_stacks": item_stacks.duplicate(true),
		"total_stacks": total_item_stacks(),
		"sales": item_sales, "sale_coins": item_sale_coins,
		"trades": item_trades, "rerolls": item_rerolls,
	}


## Crítico de itens: chance/dano agregados (base +75% sem item).
func roll_crit() -> Dictionary:
	var chance := item_effect("crit_chance")
	if chance <= 0.0 or rng.randf() >= chance:
		return {"crit": false, "multiplier": 1.0}
	return {"crit": true, "multiplier": 1.75 + item_effect("crit_damage")}


## Proc ao acertar (Conta de Espinho/Capacitor) + roubo de vida.
## Chamado pelo PlayerBolt e por _apply_ability_damage; guarda anti-
## recursão impede proc de proc. Dano do proc escala com damage_multiplier.
func on_player_hit(target: Node, amount: float, hit_pos: Vector3, segment: Variant = null) -> void:
	if _proc_guard or target == null or not is_instance_valid(target):
		return
	var lifesteal := item_effect("lifesteal")
	if lifesteal > 0.0 and amount > 0.0 and _lifesteal_budget > 0.0:
		var heal := minf(_lifesteal_budget, amount * lifesteal)
		_lifesteal_budget -= heal
		_heal_player(heal)
	var chance := item_effect("proc_chance")
	if chance <= 0.0 or rng.randf() >= chance:
		return
	if not target.has_method("take_damage"):
		return
	_proc_guard = true
	var proc_damage := item_effect("proc_damage") * damage_multiplier()
	target.call("take_damage", proc_damage, hit_pos, segment)
	_proc_guard = false
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null:
		polish.call("damage_number", hit_pos, proc_damage, Color(0.65, 0.95, 0.45), false)
		polish.call("burst", hit_pos, Color(0.55, 0.95, 0.40), 0.55)


## Explosão ao abater (Mariposa Brasa/Núcleo do Eclipse): área curta,
## teto de alvos e cobertura respeitada como as habilidades.
func on_enemy_killed(pos: Vector3) -> void:
	var chance := item_effect("onkill_chance")
	if chance <= 0.0 or rng.randf() >= chance:
		return
	var damage := item_effect("onkill_damage") * damage_multiplier()
	var radius := 3.4 * (1.0 + item_effect("area"))
	var applied := 0
	var seen: Dictionary = {}
	for area in _target_areas():
		if applied >= 8:
			break
		if _flat_distance(area.global_position, pos) > radius:
			continue
		var data := _damage_data_for_area(area)
		if data.is_empty():
			continue
		var target: Node = data["target"]
		var key := target.get_instance_id()
		if seen.has(key):
			continue
		seen[key] = true
		_proc_guard = true
		target.call("take_damage", damage, pos, data["segment"])
		_proc_guard = false
		applied += 1
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null:
		polish.call("burst", pos + Vector3.UP * 0.8, Color(1.0, 0.55, 0.30), 1.1)


func draw_offers(count: int = 3, excluded_ids: Array = []) -> Array[Dictionary]:
	var excluded: Array = banned_upgrade_ids.duplicate()
	for upgrade_id in excluded_ids:
		if not excluded.has(upgrade_id):
			excluded.append(upgrade_id)
	var offers := UpgradeCatalogScript.draw_offers(
		stacks, count, rng, unlocked_upgrade_ids, excluded,
		float(modifier_effects.get("rare_weight_multiplier", 1.0))
	)
	for offer in offers:
		offer["synergy_hint"] = UpgradeCatalogScript.synergy_hint_for(
			str(offer.get("id", "")), stacks
		)
	return offers


func can_apply(upgrade_id: String) -> bool:
	var upgrade := UpgradeCatalogScript.get_upgrade(upgrade_id)
	return not upgrade.is_empty() and UpgradeCatalogScript.is_available(
		upgrade, stacks, unlocked_upgrade_ids, banned_upgrade_ids
	)


func active_synergies() -> Array[Dictionary]:
	# Cache por conteúdo dos stacks: has_synergy() é chamado nos ticks das
	# habilidades e hud_chips() a cada frame de HUD.
	var key := stacks.hash()
	if key != _synergies_key:
		_synergies_key = key
		_synergies_cache = UpgradeCatalogScript.active_synergies(stacks)
	return _synergies_cache


func has_synergy(synergy_id: String) -> bool:
	for synergy in active_synergies():
		if str(synergy.get("id", "")) == synergy_id:
			return true
	return false


func synergy_names() -> Array[String]:
	var names: Array[String] = []
	for synergy in active_synergies():
		names.append(str(synergy.get("name", "")))
	return names


## Mesa de Estratégia: troca as 3 cartas, evitando repetir as atuais quando
## o pool permite. Não consome level up pendente.
func reroll_offers(current_offers: Array[Dictionary]) -> Dictionary:
	if rerolls_left <= 0:
		return {"ok": false, "offers": current_offers, "rerolls_left": rerolls_left, "bans_left": bans_left}
	var current_ids: Array = []
	for offer in current_offers:
		current_ids.append(str(offer.get("id", "")))
	rerolls_left -= 1
	var offers := draw_offers(3, current_ids)
	build_changed.emit()
	return {"ok": true, "offers": offers, "rerolls_left": rerolls_left, "bans_left": bans_left}


## Bane uma carta pelo resto da run e sorteia uma substituta para o slot.
func ban_offer(upgrade_id: String, current_offers: Array[Dictionary]) -> Dictionary:
	if bans_left <= 0 or upgrade_id.is_empty() or banned_upgrade_ids.has(upgrade_id):
		return {"ok": false, "offers": current_offers, "rerolls_left": rerolls_left, "bans_left": bans_left}
	var found := false
	var remaining_ids: Array = []
	for offer in current_offers:
		if str(offer.get("id", "")) == upgrade_id:
			found = true
		else:
			remaining_ids.append(str(offer.get("id", "")))
	if not found:
		return {"ok": false, "offers": current_offers, "rerolls_left": rerolls_left, "bans_left": bans_left}
	bans_left -= 1
	banned_upgrade_ids.append(upgrade_id)
	var replacement := draw_offers(1, remaining_ids)
	var offers: Array[Dictionary] = []
	var replacement_index := 0
	for offer in current_offers:
		if str(offer.get("id", "")) == upgrade_id:
			if replacement_index < replacement.size():
				offers.append(replacement[replacement_index])
				replacement_index += 1
		else:
			offers.append(offer)
	build_changed.emit()
	return {"ok": true, "offers": offers, "rerolls_left": rerolls_left, "bans_left": bans_left}


func apply_upgrade(upgrade_id: String) -> bool:
	if not can_apply(upgrade_id):
		return false
	var upgrade := UpgradeCatalogScript.get_upgrade(upgrade_id)
	stacks[upgrade_id] = stack_count(upgrade_id) + 1
	_apply_stats(true)
	if upgrade_id == "vitality":
		_heal_player(float(upgrade.get("value", 15.0)))
	elif upgrade_id == "fallback_heal":
		_heal_player(float(upgrade.get("value", 35.0)))
	elif upgrade_id == "fallback_coins":
		run_coins += int(upgrade.get("value", 10.0))
	_refresh_orbit_blades()
	_refresh_drones()
	build_changed.emit()
	return true


func _mark_dev_taint(reason: String) -> void:
	if _run_manager != null and _run_manager.has_method("mark_dev_taint"):
		_run_manager.call("mark_dev_taint", reason)

func dev_apply_random_upgrade() -> String:
	_mark_dev_taint("upgrade aplicado pelo Modo Dev")
	var offers := draw_offers(1)
	if offers.is_empty():
		return ""
	var upgrade_id := str(offers[0].get("id", ""))
	return upgrade_id if apply_upgrade(upgrade_id) else ""


## Aplica um stack de cada upgrade disponível (teste de build completa).
func dev_apply_all_upgrades() -> int:
	_mark_dev_taint("upgrades aplicados pelo Modo Dev")
	var applied := 0
	for upgrade in UpgradeCatalogScript.get_all():
		if apply_upgrade(str(upgrade.get("id", ""))):
			applied += 1
	return applied


func _dev_grant_upgrade_stacks(upgrade_id: String, target_stacks: int) -> int:
	var upgrade := UpgradeCatalogScript.get_upgrade(upgrade_id)
	if upgrade.is_empty():
		return 0
	var unlock_id := str(upgrade.get("unlock_id", ""))
	if not unlock_id.is_empty() and not unlocked_upgrade_ids.has(unlock_id):
		unlocked_upgrade_ids.append(unlock_id)
	if banned_upgrade_ids.has(upgrade_id):
		banned_upgrade_ids.erase(upgrade_id)
	var applied := 0
	while stack_count(upgrade_id) < target_stacks and apply_upgrade(upgrade_id):
		applied += 1
	return applied


## F1: monta os requisitos de uma sinergia (desbloqueio só na sessão).
func dev_apply_synergy(synergy_id: String) -> bool:
	_mark_dev_taint("sinergia montada pelo Modo Dev")
	var synergy := UpgradeCatalogScript.get_synergy(synergy_id)
	if synergy.is_empty():
		return false
	var requirements: Dictionary = synergy.get("requirements", {})
	for required_id in requirements:
		_dev_grant_upgrade_stacks(str(required_id), int(requirements[required_id]))
	var any_of: Array = synergy.get("any_of", [])
	if not any_of.is_empty():
		var has_any := false
		for candidate in any_of:
			if stack_count(str(candidate)) > 0:
				has_any = true
		if not has_any:
			_dev_grant_upgrade_stacks(str(any_of[0]), 1)
	return has_synergy(synergy_id)


## F1: deixa uma evolução elegível para aparecer na próxima escolha.
func dev_prepare_evolution(evolution_id: String) -> bool:
	_mark_dev_taint("evolução preparada pelo Modo Dev")
	var evolution := UpgradeCatalogScript.get_upgrade(evolution_id)
	if evolution.is_empty() or str(evolution.get("category", "")) != "evolução":
		return false
	var prerequisites: Dictionary = evolution.get("prerequisites", {})
	for required_id in prerequisites:
		_dev_grant_upgrade_stacks(str(required_id), int(prerequisites[required_id]))
	return can_apply(evolution_id)


func summary_text() -> String:
	var weapon_text := "%s • %s" % [
		str(character_config.get("name", "Tsuba")),
		str(weapon_config.get("name", "Bolt Equilibrado")),
	]
	if weapon_id() == "summoning_whip":
		weapon_text += "\n" + whip_summary_text()
	if stacks.is_empty() and item_stacks.is_empty():
		var empty_text := weapon_text + "\nBuild: nenhuma melhoria ainda"
		if strategy_unlocked:
			empty_text += "\nEstratégia: %d rerolls • %d banimento" % [rerolls_left, bans_left]
		return empty_text
	var parts: Array[String] = []
	for upgrade in UpgradeCatalogScript.get_all():
		var count := stack_count(str(upgrade.get("id", "")))
		if count > 0:
			parts.append("%s ×%d" % [str(upgrade.get("name", "")), count])
	if run_coins > 0:
		parts.append("Moedas ×%d" % run_coins)
	var text := weapon_text + "\nBuild: " + " • ".join(parts)
	var item_parts: Array[String] = []
	for item in CommonItemCatalogScript.get_all():
		var n := item_count(str(item.get("id", "")))
		if n > 0:
			item_parts.append("%s %s ×%d" % [str(item.get("icon", "◆")),
				str(item.get("name_pt", "")), n])
	if not item_parts.is_empty():
		text += "\nItens comuns: " + " • ".join(item_parts)
	if item_sales > 0 or item_trades > 0 or item_rerolls > 0:
		text += "\nItens: %d venda(s) (+%d moedas) • %d troca(s) • %d reroll(s)" % [
			item_sales, item_sale_coins, item_trades, item_rerolls]
	var names := synergy_names()
	if not names.is_empty():
		text += "\nSinergias: " + " • ".join(names)
	if strategy_unlocked:
		text += "\nEstratégia: %d rerolls • %d banimento" % [rerolls_left, bans_left]
	return text

## Chips compactos do HUD (etapa 30): ícone + sigla + stacks. O texto
## completo continua em summary_text() para pausa/histórico/resultado.
func hud_chips() -> Array[Dictionary]:
	# Etapa 31: montar chips custava ~0,57 ms com build cheia e era feito
	# a cada frame de HUD. Cache invalidado pelo conteúdo da build.
	var key := stacks.hash() ^ (item_stacks.hash() * 31) \
		^ (rerolls_left * 131) ^ (bans_left * 137) \
		^ (1 if strategy_unlocked else 0) \
		^ (whip_path.hash() * 139) ^ (run_level() * 149)
	if key == _hud_chips_key:
		return _hud_chips_cache
	_hud_chips_key = key
	_hud_chips_cache = _build_hud_chips()
	return _hud_chips_cache


func _build_hud_chips() -> Array[Dictionary]:
	var chips: Array[Dictionary] = []
	if weapon_id() == "summoning_whip":
		var whip := summoning_whip()
		var count := whip.desired_summon_count() if whip != null else 2
		var label := "≋ CHICOTE ×%d" % count
		if whip_path == "pack":
			label = "≋ MATILHA ×%d" % count
		elif whip_path == "guardian":
			label = "≋ GUARDIÃO"
		chips.append({
			"id": "summoning_whip", "text": label,
			"tooltip": whip_summary_text(), "category": "habilidade",
			"color": Color(0.45, 0.98, 0.88),
		})
	for upgrade in UpgradeCatalogScript.get_all():
		var count := stack_count(str(upgrade.get("id", "")))
		if count <= 0:
			continue
		chips.append({
			"id": str(upgrade.get("id", "")),
			"text": "%s %s ×%d" % [str(upgrade.get("icon", "◆")), str(upgrade.get("short_name", "BUILD")), count],
			"tooltip": "%s ×%d" % [str(upgrade.get("name", "")), count],
			"category": str(upgrade.get("category", "status")),
		})
	for item in CommonItemCatalogScript.get_all():
		var n := item_count(str(item.get("id", "")))
		if n <= 0:
			continue
		chips.append({
			"id": "item_" + str(item.get("id", "")),
			"text": "%s ×%d" % [str(item.get("icon", "◆")), n],
			"tooltip": "%s ×%d — %s" % [str(item.get("name_pt", "")), n,
				CommonItemCatalogScript.current_effect_text(item, n, "pt")],
			"category": "item_" + str(item.get("rarity", "comum")),
			"color": item.get("color", Color.WHITE),
		})
	for synergy in active_synergies():
		chips.append({
			"id": "synergy_" + str(synergy.get("id", "")),
			"text": "%s %s" % [str(synergy.get("icon", "★")), str(synergy.get("short_name", "SINERGIA"))],
			"tooltip": "Sinergia: " + str(synergy.get("name", "")),
			"category": "sinergia",
		})
	if strategy_unlocked and (rerolls_left > 0 or bans_left > 0):
		chips.append({
			"id": "strategy",
			"text": "↻ %d  ⊘ %d" % [rerolls_left, bans_left],
			"tooltip": "Mesa de Estratégia: %d rerolls • %d banimento" % [rerolls_left, bans_left],
			"category": "estratégia",
		})
	return chips


func damage_multiplier() -> float:
	return (1.0 + 0.12 * float(stack_count("damage")) + item_effect("damage")) \
		* float(modifier_effects.get("player_damage_multiplier", 1.0))


## Multiplicador total de uma habilidade: dano da build × sinergias × evolução.
func ability_damage_multiplier(ability_id: String) -> float:
	var multiplier := damage_multiplier()
	match ability_id:
		"orbit_blades":
			if has_synergy("orbital_squadron"):
				multiplier *= 1.20
			if stack_count("evolution_orbit_blades") > 0:
				multiplier *= 1.60
		"nova_pulse":
			if has_synergy("hostile_terrain"):
				multiplier *= 1.20
		"seeker_missile":
			if has_synergy("bombardment"):
				multiplier *= 1.25
		"chain_lightning":
			if has_synergy("closed_circuit"):
				multiplier *= 1.25
			if stack_count("evolution_chain_lightning") > 0:
				multiplier *= 1.50
		"meteor_rain":
			if has_synergy("hostile_terrain"):
				multiplier *= 1.20
			if has_synergy("bombardment"):
				multiplier *= 1.25
		"frost_field":
			if has_synergy("hostile_terrain"):
				multiplier *= 1.20
			if stack_count("evolution_frost_field") > 0:
				multiplier *= 1.70
		"drone_companion":
			if has_synergy("orbital_squadron"):
				multiplier *= 1.20
		"dash_thorns":
			if has_synergy("cutting_step"):
				multiplier *= 1.40
	return multiplier


func _capture_base_stats() -> void:
	if _player == null:
		return
	var weapon := _player.get_node_or_null("Weapon")
	var health := _player.get_node_or_null("Health")
	_scene_base = {
		"move_speed": float(_player.get("move_speed")),
		"sprint_speed": float(_player.get("sprint_speed")),
		"dash_cooldown": float(_player.get("dash_cooldown")),
		"attack_damage": float(weapon.get("attack_damage")) if weapon != null else 35.0,
		"attack_cooldown": float(weapon.get("attack_cooldown")) if weapon != null else 0.2,
		"projectile_speed": float(weapon.get("projectile_speed")) if weapon != null else 48.0,
		"max_hp": float(health.get("max_hp")) if health != null else 100.0,
	}


func _recompute_base_from_character() -> void:
	if _scene_base.is_empty():
		return
	var mult: Dictionary = character_config.get("stat_multipliers", {})
	_base = {
		"move_speed": float(_scene_base["move_speed"]) * float(mult.get("move_speed", 1.0)),
		"sprint_speed": float(_scene_base["sprint_speed"]) * float(mult.get("sprint_speed", 1.0)),
		"dash_cooldown": float(_scene_base["dash_cooldown"]) * float(mult.get("dash_cooldown", 1.0)),
		"attack_damage": float(weapon_config.get("damage", _scene_base["attack_damage"])) * float(mult.get("attack_damage", 1.0)),
		"attack_cooldown": float(weapon_config.get("cooldown", _scene_base["attack_cooldown"])) * float(mult.get("attack_cooldown", 1.0)),
		"projectile_speed": float(weapon_config.get("projectile_speed", _scene_base["projectile_speed"])) * float(mult.get("projectile_speed", 1.0)),
		"max_hp": float(_scene_base["max_hp"]) * float(mult.get("max_hp", 1.0)),
	}


func _apply_stats(preserve_hp_ratio: bool) -> void:
	_item_effects = CommonItemCatalogScript.aggregate(item_stacks)
	if _player == null or _base.is_empty():
		return
	var hp_ratio := 1.0
	if preserve_hp_ratio and float(_player.get("max_hp")) > 0.0:
		hp_ratio = clampf(float(_player.get("current_hp")) / float(_player.get("max_hp")), 0.0, 1.0)
	var move_mult := 1.0 + 0.06 * float(stack_count("move_speed")) + item_effect("move")
	_player.set("move_speed", float(_base["move_speed"]) * move_mult)
	_player.set("sprint_speed", float(_base["sprint_speed"]) * move_mult)
	var dash_synergy := 0.90 if has_synergy("cutting_step") else 1.0
	_player.set(
		"dash_cooldown",
		maxf(0.10, float(_base["dash_cooldown"]) * pow(0.88, float(stack_count("dash_recharge"))) * dash_synergy
			* (1.0 - item_effect("dash"))
			* float(modifier_effects.get("dash_cooldown_multiplier", 1.0)))
	)
	var weapon := _player.get_node_or_null("Weapon")
	if weapon != null:
		if weapon.has_method("set_weapon_config"):
			weapon.call("set_weapon_config", weapon_config)
		weapon.set("attack_damage", float(_base["attack_damage"]) * damage_multiplier())
		weapon.set(
			"attack_cooldown",
			maxf(0.03, float(_base["attack_cooldown"]) * pow(0.92, float(stack_count("cadence")))
				* (1.0 - item_effect("cadence")))
		)
		weapon.set(
			"projectile_speed",
			float(_base["projectile_speed"]) * (1.0 + 0.15 * float(stack_count("projectile_speed"))
				+ item_effect("projectile_speed"))
		)
		# Itens comuns lidos pelo PlayerWeapon/PlayerBolt (etapa 30).
		weapon.set("item_crit_chance", item_effect("crit_chance"))
		weapon.set("item_crit_damage", item_effect("crit_damage"))
		weapon.set("item_extra_projectile_chance", item_effect("extra_projectile"))
		weapon.set("item_duration_multiplier", 1.0 + item_effect("duration"))
		weapon.set("item_area_multiplier", 1.0 + item_effect("area"))
	var health := _player.get_node_or_null("Health")
	if health != null:
		var new_max := float(_base["max_hp"]) + 15.0 * float(stack_count("vitality")) \
			+ item_effect("max_hp")
		health.set("max_hp", new_max)
		health.set("armor_percent", minf(0.45,
			0.04 * float(stack_count("armor")) + item_effect("armor")))
		# Capacidade de escudo: base 60 (consumível/Bram) + Pétala Égide.
		health.set("shield_capacity", 60.0 + item_effect("shield"))
		if float(health.get("shield_hp")) > float(health.get("shield_capacity")):
			health.set("shield_hp", float(health.get("shield_capacity")))
		health.set("damage_taken_multiplier", float(modifier_effects.get("damage_taken_multiplier", 1.0)))
		if preserve_hp_ratio:
			health.set("current_hp", minf(new_max, maxf(1.0, new_max * hp_ratio)))
		else:
			health.set("current_hp", minf(new_max, float(health.get("current_hp"))))
		if health.has_signal("hp_changed"):
			health.hp_changed.emit(float(health.get("current_hp")), new_max)
	if _run_manager != null and _run_manager.has_method("set_xp_modifiers"):
		_run_manager.call(
			"set_xp_modifiers",
			1.0 + 0.12 * float(stack_count("xp_gain")) + item_effect("xp_gain"),
			2.5 * float(stack_count("magnet")) + item_effect("magnet")
		)
	_sync_whip()


# ------------------------------------------------ Chicote de Invocação (32)

func summoning_whip() -> SummoningWhip:
	if _player == null or not is_instance_valid(_player):
		return null
	var weapon := _player.get_node_or_null("Weapon")
	if weapon != null and weapon.has_method("summoning_whip"):
		return weapon.call("summoning_whip") as SummoningWhip
	return null


func run_level() -> int:
	if _run_manager != null and is_instance_valid(_run_manager):
		return maxi(1, int(_run_manager.get("level")))
	return 1


func run_phase_name() -> String:
	if _run_manager != null and is_instance_valid(_run_manager) \
			and _run_manager.has_method("phase_name"):
		return str(_run_manager.call("phase_name"))
	return ""


## Alimenta o kit com stats efetivos: dano/cadência da arma já incluem
## personagem+upgrades+itens; duração/área/magnetismo/projétil/recarga
## de habilidade vêm dos itens/upgrades com caps documentados.
func _sync_whip() -> void:
	var whip := summoning_whip()
	if whip == null:
		return
	var weapon := _player.get_node_or_null("Weapon") if _player != null else null
	var effective_damage := float(weapon.get("attack_damage")) if weapon != null else 14.0
	var effective_cooldown := float(weapon.get("attack_cooldown")) if weapon != null else 0.42
	whip.configure_stats({
		"damage_mult": effective_damage / 14.0,
		"cadence_ratio": effective_cooldown / 0.42,
		"duration_mult": 1.0 + minf(0.60, item_effect("duration")),
		"area_mult": 1.0 + minf(0.45, item_effect("area")),
		"magnet_bonus": 2.5 * float(stack_count("magnet")) + item_effect("magnet"),
		"projectile_mult": 1.0 + 0.15 * float(stack_count("projectile_speed")) \
			+ item_effect("projectile_speed"),
		"ability_cooldown_reduction": minf(0.35, item_effect("ability_cooldown")),
		"extra_projectile_chance": item_effect("extra_projectile"),
		"guardian_hp_bonus": item_effect("max_hp") * 0.5 \
			+ 15.0 * float(stack_count("vitality")) * 0.5,
		"level": run_level(),
	}, self)
	if not whip_path.is_empty() and whip.path.is_empty():
		whip.set_path(whip_path)


func whip_path_choice_due() -> bool:
	return weapon_id() == "summoning_whip" and whip_path.is_empty() \
		and run_level() >= SummoningWhip.PATH_CHOICE_LEVEL


## Escolha legítima no marco do nível 5 (UI na arena). Irreversível.
func choose_whip_path(new_path: String) -> bool:
	if not whip_path_choice_due() or new_path not in ["pack", "guardian"]:
		return false
	whip_path = new_path
	var whip := summoning_whip()
	if whip != null:
		whip.set_path(new_path)
	_sync_whip()
	build_changed.emit()
	return true


## DevMode: força caminho/nível de teste e marca a run como debug.
func dev_set_whip_path(new_path: String) -> bool:
	if weapon_id() != "summoning_whip" or new_path not in ["pack", "guardian"]:
		return false
	_mark_dev_taint("caminho do Chicote forçado pelo Modo Dev")
	whip_path = new_path
	var whip := summoning_whip()
	if whip != null:
		whip.dev_force_path(new_path, 13)
	_sync_whip()
	build_changed.emit()
	return true


func dev_whip_special_ready() -> bool:
	var whip := summoning_whip()
	if whip == null or weapon_id() != "summoning_whip":
		return false
	_mark_dev_taint("Chamado liberado pelo Modo Dev")
	whip.set_special_cooldown(0.0)
	return true


func whip_summary_text() -> String:
	if whip_path == "pack":
		return "Chicote: Matilha (4→5→6 espíritos nos níveis 5/9/13, marca se espalha)"
	if whip_path == "guardian":
		return "Chicote: Guardião (HP próprio, provoca monstros, salto sísmico)"
	return "Chicote: 2 espíritos; no nível 5 escolha Matilha ou Guardião"


func whip_hud_status() -> Dictionary:
	var whip := summoning_whip()
	return whip.hud_status() if whip != null else {}


## Dano do chicote/espíritos com crítico/proc/lifesteal dos itens.
func apply_whip_damage(target: Node, amount: float, hit_pos: Vector3, segment: Variant) -> void:
	_apply_ability_damage(target, amount, hit_pos, segment)


func _heal_player(amount: float) -> void:
	if _player == null:
		return
	var health := _player.get_node_or_null("Health")
	if health != null and health.has_method("heal"):
		health.call("heal", amount)


func _physics_process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if float(_player.get("current_hp")) <= 0.0:
		return
	if _run_manager != null:
		var phase_name := str(_run_manager.call("phase_name"))
		if phase_name == "defeated" or phase_name == "victory":
			return
	var regen := 0.6 * float(stack_count("regen")) + item_effect("regen")
	if regen > 0.0:
		_heal_player(regen * delta)
	_lifesteal_budget = minf(LIFESTEAL_HEAL_CAP_PER_SECOND,
		_lifesteal_budget + LIFESTEAL_HEAL_CAP_PER_SECOND * delta)
	_tick_item_shield(delta)
	_tick_orbit_blades(delta)
	_tick_nova(delta)
	_tick_missiles(delta)
	_tick_chain_lightning(delta)
	_tick_meteors(delta)
	_tick_frost_field(delta)
	_tick_drones(delta)
	_tick_dash_thorns(delta)


## Escudo de item regenera após 5s sem tomar dano (Pétala Égide).
## Dano é detectado pela queda de HP+escudo entre frames.
var _last_hp_shield_total: float = -1.0
func _tick_item_shield(delta: float) -> void:
	if _player == null:
		return
	var health := _player.get_node_or_null("Health")
	if health == null:
		return
	var total := float(health.get("current_hp")) + float(health.get("shield_hp"))
	if _last_hp_shield_total >= 0.0 and total < _last_hp_shield_total - 0.01:
		_shield_regen_delay = 5.0
	_last_hp_shield_total = total
	_shield_regen_delay = maxf(0.0, _shield_regen_delay - delta)
	var shield_cap := item_effect("shield")
	var shield_regen := item_effect("shield_regen")
	if shield_cap <= 0.0 or shield_regen <= 0.0 or _shield_regen_delay > 0.0:
		return
	var current_shield := float(health.get("shield_hp"))
	if current_shield < shield_cap:
		health.set("shield_hp", minf(shield_cap, current_shield + shield_regen * delta))
		health.set("shield_timer", maxf(float(health.get("shield_timer")), 9999.0))


## Recarga de habilidade automática com itens (Capacitor/Crono).
func _ability_cooldown(base: float) -> float:
	return maxf(0.35, base * (1.0 - item_effect("ability_cooldown")))


# ---------------------------------------------------------------- habilidades

func _refresh_orbit_blades() -> void:
	var wanted := _orbit_blade_count()
	while _orbit_blades.size() < wanted:
		var area := Area3D.new()
		area.name = "OrbitBlade"
		area.collision_layer = 0
		area.collision_mask = 1
		var shape_node := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.62
		shape_node.shape = sphere
		area.add_child(shape_node)
		var visual := MeshInstance3D.new()
		var blade_mesh := BoxMesh.new()
		blade_mesh.size = Vector3(0.16, 0.08, 1.05)
		visual.mesh = blade_mesh
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.55, 0.95, 1.0)
		mat.emission_enabled = true
		mat.emission = Color(0.3, 0.85, 1.0)
		mat.emission_energy_multiplier = 2.6
		visual.material_override = mat
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		area.add_child(visual)
		add_child(area)
		area.area_entered.connect(_on_orbit_blade_area_entered)
		_orbit_blades.append({"area": area, "visual": visual, "material": mat})
	var evolved := stack_count("evolution_orbit_blades") > 0
	for i in range(_orbit_blades.size()):
		var area: Area3D = _orbit_blades[i]["area"]
		var active := i < wanted
		area.visible = active
		area.set_deferred("monitoring", active)
		var visual: MeshInstance3D = _orbit_blades[i].get("visual")
		if visual != null:
			visual.scale = Vector3.ONE * (1.45 if evolved else 1.0)
		var mat: StandardMaterial3D = _orbit_blades[i].get("material")
		if mat != null:
			mat.albedo_color = Color(1.0, 0.78, 0.25) if evolved else Color(0.55, 0.95, 1.0)
			mat.emission = Color(1.0, 0.62, 0.12) if evolved else Color(0.3, 0.85, 1.0)


func _orbit_blade_count() -> int:
	if stack_count("orbit_blades") <= 0:
		return 0
	var count := mini(6, 1 + stack_count("orbit_blades"))
	if stack_count("evolution_orbit_blades") > 0:
		count += 2
	return count


func _orbit_radius() -> float:
	var base := 3.35 if stack_count("evolution_orbit_blades") > 0 else 2.65
	return base * (1.0 + item_effect("area") * 0.5)


func _tick_orbit_blades(delta: float) -> void:
	if stack_count("orbit_blades") <= 0:
		return
	_orbit_angle += delta * (3.5 if has_synergy("orbital_squadron") else 2.9)
	for key in _orbit_hit_cooldowns.keys():
		_orbit_hit_cooldowns[key] = float(_orbit_hit_cooldowns[key]) - delta
		if float(_orbit_hit_cooldowns[key]) <= 0.0:
			_orbit_hit_cooldowns.erase(key)
	var center := _player.global_position + Vector3(0.0, 1.0, 0.0)
	var active_count := _orbit_blade_count()
	for i in range(active_count):
		var angle := _orbit_angle + TAU * float(i) / float(active_count)
		var area: Area3D = _orbit_blades[i]["area"]
		area.global_position = center + Vector3(cos(angle) * _orbit_radius(), sin(_orbit_angle * 2.0 + float(i)) * 0.12, sin(angle) * _orbit_radius())
		area.rotation.y = -angle


func _on_orbit_blade_area_entered(area: Area3D) -> void:
	var target_data := _damage_data_for_area(area)
	if target_data.is_empty():
		return
	var target: Node = target_data["target"]
	var key := target.get_instance_id()
	if _orbit_hit_cooldowns.has(key):
		return
	_orbit_hit_cooldowns[key] = 0.45
	var damage := (18.0 + 8.0 * float(stack_count("orbit_blades") - 1)) * ability_damage_multiplier("orbit_blades")
	_apply_ability_damage(target, damage, area.global_position, target_data["segment"])


func _build_nova_visual() -> void:
	_nova_visual = MeshInstance3D.new()
	_nova_visual.name = "NovaPulseVisual"
	var torus := TorusMesh.new()
	torus.inner_radius = 0.92
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 8
	_nova_visual.mesh = torus
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.65, 0.45, 1.0, 0.75)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = Color(0.55, 0.3, 1.0)
	mat.emission_energy_multiplier = 2.4
	_nova_visual.material_override = mat
	_nova_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_nova_visual.visible = false
	add_child(_nova_visual)
	var nova_inner := MeshInstance3D.new()
	nova_inner.name = "NovaInnerRing"
	var inner_torus := TorusMesh.new()
	inner_torus.inner_radius = 0.80
	inner_torus.outer_radius = 0.86
	inner_torus.rings = 48
	inner_torus.ring_segments = 6
	nova_inner.mesh = inner_torus
	var inner_mat := StandardMaterial3D.new()
	inner_mat.albedo_color = Color(0.85, 0.98, 1.0, 0.9)
	inner_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inner_mat.emission_enabled = true
	inner_mat.emission = Color(0.55, 0.92, 1.0)
	inner_mat.emission_energy_multiplier = 2.0
	nova_inner.material_override = inner_mat
	nova_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_nova_visual.add_child(nova_inner)


func _tick_nova(delta: float) -> void:
	if _nova_visual_age < 0.45:
		_nova_visual_age += delta
		var t := clampf(_nova_visual_age / 0.45, 0.0, 1.0)
		var radius := lerpf(0.5, _nova_radius(), t)
		_nova_visual.scale = Vector3(radius, 1.0, radius)
		_nova_visual.visible = t < 1.0
	if stack_count("nova_pulse") <= 0:
		return
	_nova_timer -= delta
	if _nova_timer > 0.0:
		return
	_nova_timer = _ability_cooldown(maxf(2.6, 4.5 - 0.35 * float(stack_count("nova_pulse") - 1)))
	_fire_nova()


func _nova_radius() -> float:
	return (5.0 + 0.7 * float(maxi(0, stack_count("nova_pulse") - 1))) \
		* (1.0 + item_effect("area"))


func _fire_nova() -> void:
	var center := _player.global_position + Vector3(0.0, 0.9, 0.0)
	_nova_visual.global_position = Vector3(center.x, 0.18, center.z)
	_nova_visual_age = 0.0
	_nova_visual.visible = true
	var damage := (28.0 + 14.0 * float(stack_count("nova_pulse") - 1)) * ability_damage_multiplier("nova_pulse")
	var damaged_refs: Dictionary = {}
	for area in _target_areas():
		if area.global_position.distance_to(center) > _nova_radius() + 0.8:
			continue
		var data := _damage_data_for_area(area)
		if data.is_empty():
			continue
		var target: Node = data["target"]
		var key := target.get_instance_id()
		if damaged_refs.has(key):
			continue
		if _is_blocked_by_cover(center, area.global_position):
			continue
		damaged_refs[key] = true
		_apply_ability_damage(target, damage, area.global_position, data["segment"])


func _tick_missiles(delta: float) -> void:
	_update_missiles(delta)
	if stack_count("seeker_missile") <= 0:
		return
	_missile_timer -= delta
	if _missile_timer > 0.0:
		return
	_missile_timer = _ability_cooldown(maxf(1.6, 2.8 - 0.25 * float(stack_count("seeker_missile") - 1)))
	_launch_missile()


func _launch_missile() -> bool:
	var target_area := _nearest_target_area(30.0)
	if target_area == null:
		return false
	var area := Area3D.new()
	area.name = "SeekerMissile"
	area.collision_layer = 0
	area.collision_mask = 1
	var shape_node := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.42
	shape_node.shape = sphere
	area.add_child(shape_node)
	var visual := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.24
	cone.height = 0.85
	cone.radial_segments = 10
	visual.mesh = cone
	visual.rotation_degrees.x = 90.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.62, 0.25)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.42, 0.12)
	mat.emission_energy_multiplier = 2.8
	visual.material_override = mat
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	area.add_child(visual)
	# Aletas ciano = míssil amigo (não agulha hostil âmbar).
	for side in [-1.0, 1.0]:
		var fin := MeshInstance3D.new()
		var fin_mesh := BoxMesh.new()
		fin_mesh.size = Vector3(0.34, 0.05, 0.30)
		fin.mesh = fin_mesh
		var fin_mat := StandardMaterial3D.new()
		fin_mat.albedo_color = Color(0.45, 0.95, 1.0)
		fin_mat.emission_enabled = true
		fin_mat.emission = Color(0.25, 0.85, 1.0)
		fin_mat.emission_energy_multiplier = 2.2
		fin.material_override = fin_mat
		fin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fin.position = Vector3(side * 0.26, 0.0, 0.30)
		area.add_child(fin)
	add_child(area)
	area.global_position = _player.global_position + Vector3(0.0, 1.65, 0.0)
	var missile := {
		"area": area,
		"target_area": target_area,
		"velocity": Vector3.UP * 7.0,
		"age": 0.0,
	}
	_missiles.append(missile)
	area.body_entered.connect(_on_missile_body_entered.bind(area))
	return true


func _update_missiles(delta: float) -> void:
	for i in range(_missiles.size() - 1, -1, -1):
		var missile := _missiles[i]
		var area: Area3D = missile["area"]
		if not is_instance_valid(area):
			_missiles.remove_at(i)
			continue
		missile["age"] = float(missile["age"]) + delta
		var target_area: Area3D = missile["target_area"]
		if target_area == null or not is_instance_valid(target_area) or not target_area.monitorable:
			target_area = _nearest_target_area(32.0)
			missile["target_area"] = target_area
		if target_area == null or float(missile["age"]) > 4.0:
			_explode_missile(i, false)
			continue
		var target_pos := target_area.global_position
		# Hurtboxes de monstros ficam na origem (y=0); mirar um pouco acima
		# evita o míssil bater no chão antes de chegar ao alvo.
		target_pos.y = maxf(target_pos.y, 0.85)
		var to_target := target_pos - area.global_position
		if to_target.length() <= 0.95:
			_explode_missile(i, true)
			continue
		var desired := to_target.normalized() * 24.0
		var velocity: Vector3 = missile["velocity"]
		velocity = velocity.move_toward(desired, delta * 46.0)
		missile["velocity"] = velocity
		area.global_position += velocity * delta
		if velocity.length_squared() > 0.01:
			area.look_at(area.global_position + velocity, Vector3.UP)


func _on_missile_body_entered(body: Node3D, missile_area: Area3D) -> void:
	if not (body is StaticBody3D):
		return
	for i in range(_missiles.size()):
		if _missiles[i]["area"] == missile_area:
			_explode_missile(i, false)
			return


func _explode_missile(index: int, apply_damage: bool) -> void:
	if index < 0 or index >= _missiles.size():
		return
	var missile := _missiles[index]
	var area: Area3D = missile["area"]
	var center := area.global_position
	_missiles.remove_at(index)
	area.queue_free()
	if not apply_damage:
		return
	var damage := (42.0 + 20.0 * float(stack_count("seeker_missile") - 1)) * ability_damage_multiplier("seeker_missile")
	var damaged_refs: Dictionary = {}
	for target_area in _target_areas():
		if target_area.global_position.distance_to(center) > 2.4:
			continue
		var data := _damage_data_for_area(target_area)
		if data.is_empty():
			continue
		var target: Node = data["target"]
		var key := target.get_instance_id()
		if damaged_refs.has(key):
			continue
		if _is_blocked_by_cover(center, target_area.global_position):
			continue
		damaged_refs[key] = true
		_apply_ability_damage(target, damage, center, data["segment"])


func _clear_missiles() -> void:
	for missile in _missiles:
		var area: Area3D = missile["area"]
		if is_instance_valid(area):
			area.queue_free()
	_missiles.clear()


# ------------------------------------------- habilidades da loja (item 7)
# Compradas fora da run; só aparecem nas cartas após a compra (unlock_id).

func _tick_chain_lightning(delta: float) -> void:
	_update_chain_visuals(delta)
	if stack_count("chain_lightning") <= 0:
		return
	_chain_timer -= delta
	if _chain_timer > 0.0:
		return
	_chain_timer = _ability_cooldown(maxf(1.5, 3.2 - 0.25 * float(stack_count("chain_lightning") - 1))) * (0.85 if has_synergy("closed_circuit") else 1.0) * (0.80 if stack_count("evolution_chain_lightning") > 0 else 1.0)
	_fire_chain_lightning()


## Raio no alvo mais próximo (até 16m) saltando para vizinhos a até 8m do
## alvo anterior. Dano cai 15% por salto. Retorna quantos alvos atingiu.
func _fire_chain_lightning() -> int:
	var first := _nearest_target_area(16.0)
	if first == null:
		return 0
	var max_targets := mini(8, 2 + stack_count("chain_lightning") + (2 if stack_count("evolution_chain_lightning") > 0 else 0))
	var base_damage := (30.0 + 12.0 * float(stack_count("chain_lightning") - 1)) * ability_damage_multiplier("chain_lightning")
	var hit_refs: Dictionary = {}
	var from_pos := _player.global_position + Vector3(0.0, 1.5, 0.0)
	var current: Area3D = first
	var hits := 0
	while current != null and hits < max_targets:
		var data := _damage_data_for_area(current)
		if data.is_empty():
			break
		var target: Node = data["target"]
		var key := target.get_instance_id()
		if hit_refs.has(key):
			break
		hit_refs[key] = true
		var hit_pos := current.global_position
		hit_pos.y = maxf(hit_pos.y, 0.9)
		var chain_color := Color(1.0, 0.85, 0.35, 0.95) if stack_count("evolution_chain_lightning") > 0 else Color(0.65, 0.9, 1.0, 0.9)
		_spawn_chain_visual(from_pos, hit_pos, chain_color)
		var falloff := 1.0 if stack_count("evolution_chain_lightning") > 0 else pow(0.85, float(hits))
		_apply_ability_damage(target, base_damage * falloff, hit_pos, data["segment"])
		hits += 1
		from_pos = hit_pos
		current = _nearest_target_area_from(hit_pos, 8.5, hit_refs)
	return hits


func _nearest_target_area_from(origin: Vector3, max_distance: float, exclude_refs: Dictionary) -> Area3D:
	var best: Area3D = null
	var best_dist := max_distance
	for area in _target_areas():
		var data := _damage_data_for_area(area)
		if data.is_empty():
			continue
		if exclude_refs.has((data["target"] as Node).get_instance_id()):
			continue
		var dist := origin.distance_to(area.global_position)
		if dist < best_dist:
			best_dist = dist
			best = area
	return best


func _spawn_chain_visual(from_pos: Vector3, to_pos: Vector3, color: Color = Color(0.65, 0.9, 1.0, 0.9)) -> void:
	var length := from_pos.distance_to(to_pos)
	if length < 0.1:
		return
	var visual := MeshInstance3D.new()
	visual.name = "ChainLightningVisual"
	var box := BoxMesh.new()
	box.size = Vector3(0.10, 0.10, length)
	visual.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = Color(color.r, color.g, color.b)
	mat.emission_energy_multiplier = 3.0
	visual.material_override = mat
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	visual.global_position = (from_pos + to_pos) * 0.5
	visual.look_at(to_pos, Vector3.UP)
	_chain_visuals.append({"node": visual, "age": 0.0})


func _update_chain_visuals(delta: float) -> void:
	for i in range(_chain_visuals.size() - 1, -1, -1):
		var entry := _chain_visuals[i]
		entry["age"] = float(entry["age"]) + delta
		var node: MeshInstance3D = entry["node"]
		if float(entry["age"]) >= 0.16 or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_chain_visuals.remove_at(i)


func _clear_chain_visuals() -> void:
	for entry in _chain_visuals:
		var node: Node = entry["node"]
		if is_instance_valid(node):
			node.queue_free()
	_chain_visuals.clear()


func _tick_meteors(delta: float) -> void:
	_update_meteors(delta)
	if stack_count("meteor_rain") <= 0:
		return
	_meteor_timer -= delta
	if _meteor_timer > 0.0:
		return
	_meteor_timer = _ability_cooldown(maxf(3.0, 5.0 - 0.4 * float(stack_count("meteor_rain") - 1)))
	_launch_meteor_rain()


## 1 meteoro (+1 a cada 2 stacks extras, máx. 3) telegrafado sobre alvos
## próximos; cai após 0,9s e explode em área respeitando cobertura.
func _launch_meteor_rain() -> int:
	var count := mini(3, 1 + int(stack_count("meteor_rain") / 2))
	var launched := 0
	var used_positions: Array[Vector3] = []
	for i in range(count):
		var target_area := _nearest_target_area(34.0)
		if target_area == null:
			break
		var center := target_area.global_position
		center.y = 0.0
		# Espalha meteoros extras ao redor para não empilhar no mesmo ponto.
		if i > 0:
			var angle := rng.randf() * TAU
			center += Vector3(cos(angle), 0.0, sin(angle)) * rng.randf_range(2.5, 5.0)
		center.x = clampf(center.x, -64.0, 64.0)
		center.z = clampf(center.z, -64.0, 64.0)
		used_positions.append(center)
		_spawn_meteor(center)
		launched += 1
	return launched


func _spawn_meteor(center: Vector3) -> void:
	var ring := MeshInstance3D.new()
	ring.name = "MeteorMarkerFriendly" # amigo: fora do alto contraste de perigo
	var torus := TorusMesh.new()
	torus.inner_radius = 3.7
	torus.outer_radius = 4.0
	torus.rings = 40
	torus.ring_segments = 6
	ring.mesh = torus
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.45, 0.2, 0.85)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.35, 0.1)
	ring_mat.emission_energy_multiplier = 2.2
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	var meteor_inner := MeshInstance3D.new()
	meteor_inner.name = "MeteorInnerRing"
	var meteor_torus := TorusMesh.new()
	meteor_torus.inner_radius = 3.30
	meteor_torus.outer_radius = 3.48
	meteor_torus.rings = 40
	meteor_torus.ring_segments = 6
	meteor_inner.mesh = meteor_torus
	var meteor_inner_mat := StandardMaterial3D.new()
	meteor_inner_mat.albedo_color = Color(0.55, 0.95, 1.0, 0.9)
	meteor_inner_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	meteor_inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	meteor_inner_mat.emission_enabled = true
	meteor_inner_mat.emission = Color(0.35, 0.88, 1.0)
	meteor_inner_mat.emission_energy_multiplier = 2.0
	meteor_inner.material_override = meteor_inner_mat
	meteor_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.add_child(meteor_inner)
	ring.global_position = center + Vector3(0.0, 0.15, 0.0)

	var rock := MeshInstance3D.new()
	rock.name = "MeteorRock"
	var sphere := SphereMesh.new()
	sphere.radius = 0.85
	sphere.height = 1.7
	sphere.radial_segments = 10
	sphere.rings = 6
	rock.mesh = sphere
	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(1.0, 0.55, 0.2)
	rock_mat.emission_enabled = true
	rock_mat.emission = Color(1.0, 0.4, 0.1)
	rock_mat.emission_energy_multiplier = 2.6
	rock.material_override = rock_mat
	rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rock)
	var start := center + Vector3(6.0, 22.0, -4.0)
	rock.global_position = start
	_meteors.append({
		"center": center, "ring": ring, "rock": rock,
		"start": start, "age": 0.0, "fall_time": 0.9,
	})


func _update_meteors(delta: float) -> void:
	for i in range(_meteors.size() - 1, -1, -1):
		var meteor := _meteors[i]
		meteor["age"] = float(meteor["age"]) + delta
		var t := clampf(float(meteor["age"]) / float(meteor["fall_time"]), 0.0, 1.0)
		var rock: MeshInstance3D = meteor["rock"]
		var center: Vector3 = meteor["center"]
		if is_instance_valid(rock):
			rock.global_position = (meteor["start"] as Vector3).lerp(center + Vector3(0.0, 0.6, 0.0), t * t)
		if t >= 1.0:
			_impact_meteor(i)


func _impact_meteor(index: int) -> void:
	if index < 0 or index >= _meteors.size():
		return
	var meteor := _meteors[index]
	var center: Vector3 = meteor["center"]
	for key in ["ring", "rock"]:
		var node: Node = meteor[key]
		if is_instance_valid(node):
			node.queue_free()
	_meteors.remove_at(index)
	var damage := (55.0 + 22.0 * float(stack_count("meteor_rain") - 1)) * ability_damage_multiplier("meteor_rain")
	var blast_center := center + Vector3(0.0, 0.8, 0.0)
	var damaged_refs: Dictionary = {}
	for target_area in _target_areas():
		var flat := Vector2(target_area.global_position.x - center.x, target_area.global_position.z - center.z)
		if flat.length() > 4.2:
			continue
		var data := _damage_data_for_area(target_area)
		if data.is_empty():
			continue
		var target: Node = data["target"]
		var key := target.get_instance_id()
		if damaged_refs.has(key):
			continue
		if _is_blocked_by_cover(blast_center, target_area.global_position):
			continue
		damaged_refs[key] = true
		_apply_ability_damage(target, damage, blast_center, data["segment"])


func _clear_meteors() -> void:
	for meteor in _meteors:
		for key in ["ring", "rock"]:
			var node: Node = meteor[key]
			if is_instance_valid(node):
				node.queue_free()
	_meteors.clear()



# -------------------------------------- novas habilidades (item 10)
# Campo Glacial é do pool base; Drone/Espinhos são comprados na loja.
# Zonas usam hit_pos no centro do alvo: são dano em área, então o escudeiro
# não bloqueia pela frente. O drone atira de uma posição, logo cobertura e
# escudo frontal importam.

func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _damage_targets_in_radius(
	center: Vector3,
	radius: float,
	damage: float,
	slow_factor: float = 0.0,
	slow_duration: float = 0.0,
	freeze_once_ids: Dictionary = {}
) -> int:
	var damaged: Dictionary = {}
	var hits := 0
	for area in _target_areas():
		if _flat_distance(area.global_position, center) > radius + 0.45:
			continue
		var data := _damage_data_for_area(area)
		if data.is_empty():
			continue
		var target: Node = data["target"]
		var segment: Node = data["segment"]
		var key := "%d:%d" % [
			target.get_instance_id(),
			segment.get_instance_id() if segment != null else 0,
		]
		if damaged.has(key):
			continue
		damaged[key] = true
		var hit_pos := area.global_position
		hit_pos.y = maxf(hit_pos.y, 0.85)
		_apply_ability_damage(target, damage, hit_pos, segment)
		if slow_factor > 0.0 and target.has_method("apply_slow"):
			target.call("apply_slow", slow_factor, slow_duration)
		if not freeze_once_ids.is_empty() and target.has_method("freeze"):
			var target_key := target.get_instance_id()
			if not freeze_once_ids.has(target_key):
				freeze_once_ids[target_key] = true
				target.call("freeze", 0.35)
		hits += 1
	return hits


func _make_disc_visual(radius: float, color: Color, name: String) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.name = name
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = 0.08
	cylinder.radial_segments = 36
	visual.mesh = cylinder
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = Color(color.r, color.g, color.b)
	mat.emission_energy_multiplier = 1.7
	visual.material_override = mat
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	return visual


func _tick_frost_field(delta: float) -> void:
	_update_frost_zones(delta)
	if stack_count("frost_field") <= 0:
		return
	_frost_timer -= delta
	if _frost_timer > 0.0:
		return
	_frost_timer = _ability_cooldown(maxf(2.2, 3.6 - 0.28 * float(stack_count("frost_field") - 1)))
	_spawn_frost_zone()


func _frost_radius() -> float:
	var radius := 3.2 + 0.35 * float(maxi(0, stack_count("frost_field") - 1))
	if stack_count("evolution_frost_field") > 0:
		radius += 1.2
	return radius * (1.0 + item_effect("area"))


func _spawn_frost_zone() -> bool:
	if stack_count("frost_field") <= 0:
		return false
	var center := _player.global_position
	var target_area := _nearest_target_area(30.0)
	if target_area != null:
		center = target_area.global_position
	center.y = 0.0
	center.x = clampf(center.x, -64.0, 64.0)
	center.z = clampf(center.z, -64.0, 64.0)
	while _frost_zones.size() >= 4:
		var oldest: Dictionary = _frost_zones.pop_front()
		var old_node: Node = oldest.get("node")
		if is_instance_valid(old_node):
			old_node.queue_free()
	var evolved := stack_count("evolution_frost_field") > 0
	var radius := _frost_radius()
	var visual := _make_disc_visual(
		radius,
		Color(0.45, 0.9, 1.0, 0.42 if not evolved else 0.54),
		"FrostFieldZone"
	)
	visual.global_position = center + Vector3(0.0, 0.10, 0.0)
	# Cristais simples marcam a borda e diferenciam a evolução.
	for i in range(6):
		var crystal := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(0.28, 0.95 if evolved else 0.65, 0.28)
		crystal.mesh = prism
		var crystal_mat := StandardMaterial3D.new()
		crystal_mat.albedo_color = Color(0.75, 0.97, 1.0)
		crystal_mat.emission_enabled = true
		crystal_mat.emission = Color(0.35, 0.85, 1.0)
		crystal_mat.emission_energy_multiplier = 2.2
		crystal.material_override = crystal_mat
		crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var angle := TAU * float(i) / 6.0
		crystal.position = Vector3(cos(angle) * radius * 0.82, 0.42, sin(angle) * radius * 0.82)
		crystal.rotation.z = 0.25
		visual.add_child(crystal)
	_frost_zones.append({
		"node": visual,
		"center": center,
		"radius": radius,
		"age": 0.0,
		"duration": (4.0 + 0.5 * float(stack_count("frost_field") - 1)) * (1.0 + item_effect("duration")),
		"tick_timer": 0.0,
		"frozen_ids": {},
	})
	return true


func _update_frost_zones(delta: float) -> void:
	for i in range(_frost_zones.size() - 1, -1, -1):
		var zone := _frost_zones[i]
		zone["age"] = float(zone["age"]) + delta
		zone["tick_timer"] = float(zone["tick_timer"]) - delta
		var node: MeshInstance3D = zone["node"]
		if is_instance_valid(node):
			node.rotation.y += delta * 0.35
		if float(zone["tick_timer"]) <= 0.0:
			zone["tick_timer"] = 0.5
			var evolved := stack_count("evolution_frost_field") > 0
			var damage := (9.0 + 5.0 * float(stack_count("frost_field") - 1)) \
				* ability_damage_multiplier("frost_field")
			var slow := 0.65 if evolved else minf(0.55, 0.32 + 0.05 * float(stack_count("frost_field") - 1))
			_damage_targets_in_radius(
				zone["center"],
				float(zone["radius"]),
				damage,
				slow,
				0.75,
				zone["frozen_ids"] if evolved else {}
			)
		if float(zone["age"]) >= float(zone["duration"]):
			if is_instance_valid(node):
				node.queue_free()
			_frost_zones.remove_at(i)


func _clear_frost_zones() -> void:
	for zone in _frost_zones:
		var node: Node = zone.get("node")
		if is_instance_valid(node):
			node.queue_free()
	_frost_zones.clear()


func _drone_count() -> int:
	if stack_count("drone_companion") <= 0:
		return 0
	return 1 + (1 if stack_count("drone_companion") >= 3 else 0) \
		+ (1 if stack_count("drone_companion") >= 5 else 0)


func _refresh_drones() -> void:
	var wanted := _drone_count()
	while _drones.size() < wanted:
		var root := Node3D.new()
		root.name = "DroneCompanion"
		var body := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.34
		sphere.height = 0.68
		sphere.radial_segments = 12
		sphere.rings = 6
		body.mesh = sphere
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.25, 0.85, 0.95)
		mat.emission_enabled = true
		mat.emission = Color(0.1, 0.75, 0.9)
		mat.emission_energy_multiplier = 2.4
		body.material_override = mat
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(body)
		for side in [-1.0, 1.0]:
			var rotor := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(0.72, 0.05, 0.14)
			rotor.mesh = box
			rotor.material_override = mat
			rotor.position = Vector3(side * 0.48, 0.34, 0.0)
			rotor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(rotor)
		var eye := MeshInstance3D.new()
		var eye_sphere := SphereMesh.new()
		eye_sphere.radius = 0.13
		eye_sphere.height = 0.26
		eye.mesh = eye_sphere
		var eye_mat := StandardMaterial3D.new()
		eye_mat.albedo_color = Color(1.0, 0.75, 0.25)
		eye_mat.emission_enabled = true
		eye_mat.emission = Color(1.0, 0.62, 0.1)
		eye_mat.emission_energy_multiplier = 3.0
		eye.material_override = eye_mat
		eye.position = Vector3(0.0, 0.02, 0.31)
		root.add_child(eye)
		add_child(root)
		_drones.append({"node": root})
	for i in range(_drones.size()):
		(_drones[i]["node"] as Node3D).visible = i < wanted


func _tick_drones(delta: float) -> void:
	if stack_count("drone_companion") <= 0:
		return
	_refresh_drones()
	_drone_angle += delta * 1.7
	var count := _drone_count()
	for i in range(count):
		var angle := _drone_angle + TAU * float(i) / float(maxi(1, count))
		var node: Node3D = _drones[i]["node"]
		node.global_position = _player.global_position + Vector3(
			cos(angle) * 2.1,
			2.25 + sin(_drone_angle * 2.0 + float(i)) * 0.16,
			sin(angle) * 2.1
		)
		node.rotation.y = -angle
	_drone_timer -= delta
	if _drone_timer > 0.0:
		return
	_drone_timer = _ability_cooldown(maxf(0.65, 1.15 - 0.10 * float(stack_count("drone_companion") - 1)))
	for i in range(count):
		_fire_drone(i)


func _fire_drone(index: int) -> bool:
	if index < 0 or index >= _drones.size():
		return false
	var node: Node3D = _drones[index]["node"]
	var origin := node.global_position
	var best: Area3D = null
	var best_dist := 24.0
	for area in _target_areas():
		if _damage_data_for_area(area).is_empty():
			continue
		var target_pos := area.global_position
		target_pos.y = maxf(target_pos.y, 0.85)
		var dist := origin.distance_to(target_pos)
		if dist < best_dist and not _is_blocked_by_cover(origin, target_pos):
			best_dist = dist
			best = area
	if best == null:
		return false
	var data := _damage_data_for_area(best)
	var hit_pos := best.global_position
	hit_pos.y = maxf(hit_pos.y, 0.85)
	_spawn_chain_visual(origin, hit_pos, Color(0.35, 0.95, 1.0, 0.9))
	var damage := (16.0 + 7.0 * float(stack_count("drone_companion") - 1)) \
		* ability_damage_multiplier("drone_companion")
	_apply_ability_damage(data["target"] as Node, damage, origin, data["segment"])
	return true


func _tick_dash_thorns(delta: float) -> void:
	_update_thorn_patches(delta)
	if stack_count("dash_thorns") <= 0 or _player == null:
		return
	var dashing := false
	if _player.has_method("is_dashing"):
		dashing = bool(_player.call("is_dashing"))
	if not dashing:
		_last_thorn_pos = Vector3(9999.0, 0.0, 9999.0)
		return
	var pos := _player.global_position
	pos.y = 0.0
	if _flat_distance(pos, _last_thorn_pos) >= 1.15:
		_spawn_thorn_patch(pos)


func _spawn_thorn_patch(center: Vector3) -> bool:
	if stack_count("dash_thorns") <= 0:
		return false
	center.y = 0.0
	center.x = clampf(center.x, -64.0, 64.0)
	center.z = clampf(center.z, -64.0, 64.0)
	while _thorn_patches.size() >= 24:
		var oldest: Dictionary = _thorn_patches.pop_front()
		var old_node: Node = oldest.get("node")
		if is_instance_valid(old_node):
			old_node.queue_free()
	var visual := _make_disc_visual(1.35, Color(0.35, 0.95, 0.35, 0.40), "DashThornPatch")
	visual.global_position = center + Vector3(0.0, 0.09, 0.0)
	for i in range(5):
		var spike := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 0.16
		cone.height = 0.85
		cone.radial_segments = 7
		spike.mesh = cone
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 1.0, 0.42)
		mat.emission_enabled = true
		mat.emission = Color(0.2, 0.9, 0.25)
		mat.emission_energy_multiplier = 1.9
		spike.material_override = mat
		spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var angle := TAU * float(i) / 5.0
		spike.position = Vector3(cos(angle) * 0.72, 0.42, sin(angle) * 0.72)
		spike.rotation.z = cos(angle) * 0.35
		spike.rotation.x = -sin(angle) * 0.35
		visual.add_child(spike)
	var duration := 2.8 + 0.4 * float(stack_count("dash_thorns") - 1)
	if has_synergy("cutting_step"):
		duration *= 1.35
	duration *= 1.0 + item_effect("duration")
	_thorn_patches.append({
		"node": visual,
		"center": center,
		"age": 0.0,
		"duration": duration,
		"tick_timer": 0.0,
	})
	_last_thorn_pos = center
	return true


func _update_thorn_patches(delta: float) -> void:
	for i in range(_thorn_patches.size() - 1, -1, -1):
		var patch := _thorn_patches[i]
		patch["age"] = float(patch["age"]) + delta
		patch["tick_timer"] = float(patch["tick_timer"]) - delta
		if float(patch["tick_timer"]) <= 0.0:
			patch["tick_timer"] = 0.45
			var damage := (14.0 + 7.0 * float(stack_count("dash_thorns") - 1)) \
				* ability_damage_multiplier("dash_thorns")
			_damage_targets_in_radius(patch["center"], 1.35, damage, 0.20, 0.55)
		if float(patch["age"]) >= float(patch["duration"]):
			var node: Node = patch.get("node")
			if is_instance_valid(node):
				node.queue_free()
			_thorn_patches.remove_at(i)


func _clear_thorn_patches() -> void:
	for patch in _thorn_patches:
		var node: Node = patch.get("node")
		if is_instance_valid(node):
			node.queue_free()
	_thorn_patches.clear()


# ------------------------------------------------------------------- alvos

## Dano de habilidade com feedback centralizado (item 11): número agregado
## com cap e som anti-spam no PolishOverlay/AudioManager.
func _apply_ability_damage(target: Node, damage: float, hit_pos: Vector3, segment: Variant) -> void:
	if target == null or not is_instance_valid(target) or not target.has_method("take_damage"):
		return
	var crit := roll_crit()
	var final_damage := damage * float(crit["multiplier"])
	target.call("take_damage", final_damage, hit_pos, segment)
	on_player_hit(target, final_damage, hit_pos, segment)
	damage = final_damage
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "hit", randf_range(0.90, 1.10), -6.0)
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null:
		var is_boss := target.is_in_group("boss")
		polish.call("damage_number", hit_pos, damage,
			Color(1.0, 0.82, 0.35) if is_boss else Color(0.75, 0.94, 1.0), is_boss)


func _target_areas() -> Array[Area3D]:
	# Etapa 31: várias habilidades varrem os grupos no mesmo frame físico
	# (~145 µs por varredura no cap 80). Cache válido por frame físico;
	# quem chama só itera, nunca muta o array.
	var frame := Engine.get_physics_frames()
	if frame == _target_areas_frame:
		return _target_areas_cache
	_target_areas_frame = frame
	var result: Array[Area3D] = []
	for group_name in ["damageable", "boss_hurtbox"]:
		for node in get_tree().get_nodes_in_group(group_name):
			var area := node as Area3D
			if area != null and area.monitorable and not result.has(area):
				result.append(area)
	_target_areas_cache = result
	return result


func _damage_data_for_area(area: Area3D) -> Dictionary:
	if area == null or not area.monitorable:
		return {}
	var target: Node = null
	if area.is_in_group("boss_hurtbox"):
		target = area.get_meta("boss_ref", null)
	elif area.is_in_group("damageable"):
		target = area.get_meta("damageable_ref", null)
	if target == null or not is_instance_valid(target) or not target.has_method("take_damage"):
		return {}
	if "active" in target and not bool(target.get("active")):
		return {}
	if "dying" in target and bool(target.get("dying")):
		return {}
	return {"target": target, "segment": area.get_meta("segment_node", null)}


func _nearest_target_area(max_distance: float) -> Area3D:
	var best: Area3D = null
	var best_dist := max_distance
	var origin := _player.global_position + Vector3(0.0, 1.0, 0.0)
	for area in _target_areas():
		if _damage_data_for_area(area).is_empty():
			continue
		var dist := origin.distance_to(area.global_position)
		if dist < best_dist:
			best_dist = dist
			best = area
	return best


func _is_blocked_by_cover(from_pos: Vector3, to_pos: Vector3) -> bool:
	if from_pos.distance_to(to_pos) < 0.75:
		return false
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	query.exclude = [_player.get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	return hit.get("collider") is StaticBody3D and from_pos.distance_to(hit["position"]) < from_pos.distance_to(to_pos) - 0.55
