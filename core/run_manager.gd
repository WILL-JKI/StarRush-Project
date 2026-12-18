extends Node3D
class_name RunManager

## Fundação da run: timer de preparação, spawner com curva de dificuldade,
## XP/nível e abates. A arena escuta os sinais e cuida de HUD/boss; a escolha
## de upgrades consome pending_level_ups e a transição formal (item 6) usa
## boss_warning/boss_time_reached, invocação antecipada e o cálculo de
## recompensa/escala daqui. A recompensa é creditada uma vez pelo save (meta_progression, item 7); expert_mode vem da loja.
##
## Totalmente genérico por terreno: duração, pool, densidade e multiplicadores
## vêm do catálogo de terrenos; nenhum boss é conhecido aqui.
##
## Etapa 29: o spawn comum é governado pelo diretor de pressão
## (core/pressure_director.gd) — orçamento de ameaça viva com ondas de
## pico/respiro, adaptação limitada ao ritmo de abates, teto de entradas
## por segundo e caps duros. Eventos, elites e invocadores também pagam
## orçamento (eventos têm uma folga explícita e pequena).

signal stats_changed
signal phase_changed(phase: String)
signal boss_time_reached
signal boss_warning(seconds_left: int)
signal level_up(new_level: int, pending: int)
signal announcement(text: String, color: Color, seconds: float)
signal event_changed
signal amulet_offer_queued(source: String)

const RunEnemyScene := preload("res://enemies/run_enemy.gd")
const XpGemScene := preload("res://pickups/xp_gem.gd")
const EnemyProjectileScene := preload("res://enemies/enemy_projectile.gd")
const RunItemScene := preload("res://pickups/run_item.gd")
const CommonItemPickupScene := preload("res://pickups/common_item_pickup.gd")
const CommonItemCatalogScript := preload("res://core/common_item_catalog.gd")
const PressureDirectorScript := preload("res://core/pressure_director.gd")

enum Phase { PREPARATION, TRANSITION, BOSS, DEFEATED, VICTORY }

## Regras da transição/invocação (item 6):
## - aviso visual nos últimos WARNING_SECONDS da preparação;
## - invocação antecipada libera após EARLY_SUMMON_MIN_ELAPSED segundos;
## - bônus de moedas = base * EARLY_BONUS_FRACTION * fração de tempo restante;
## - boss ganha até +EARLY_BOSS_HP_BONUS de HP ao ser invocado no início;
## - escala por nível: ±LEVEL_SCALE_PER_LEVEL por nível fora do esperado,
##   limitada a [LEVEL_SCALE_MIN, LEVEL_SCALE_MAX].
const WARNING_SECONDS := 10
const EARLY_SUMMON_MIN_ELAPSED := 45.0
const EARLY_BONUS_FRACTION := 0.8
const EARLY_BOSS_HP_BONUS := 0.06
const LEVEL_SCALE_PER_LEVEL := 0.04
const LEVEL_SCALE_MIN := 0.80
const LEVEL_SCALE_MAX := 1.30
## Modo Expert (loja, item 7): orçamento de ameaça +18%, monstros um
## pouco mais fortes, boss +25% HP e recompensa +50%. O cap de vivos
## sobe só +6 e nunca passa do teto duro de performance (80).
const EXPERT_ENEMY_HP_MULTIPLIER := 1.15
const EXPERT_ENEMY_DAMAGE_MULTIPLIER := 1.12
const EXPERT_ENEMY_SPEED_MULTIPLIER := 1.04
const EXPERT_MAX_ENEMIES_BONUS := 6
const EXPERT_BOSS_HP_SCALE := 1.25
const EXPERT_REWARD_BONUS_FRACTION := 0.5
## Item 9: elites, eventos e itens. Elites são raros, com cap simultâneo;
## eventos acontecem só na preparação e nunca perto da transição.
const ELITE_MODIFIER_IDS := ["swift", "armored", "explosive", "regenerating"]
const ITEM_IDS := ["heal", "magnet", "nova", "shield", "freeze", "coins"]
const MAX_ACTIVE_ITEMS := 12
## Itens comuns acumuláveis (etapa 30): fontes controladas por segmento.
## Elite/baú oferecem escolha entre 2 (coletar um some com o outro);
## evento/objetivo/altar dropam 1; horda é drop raro com cooldown.
## Caps por segmento evitam farm infinito (Endless renova por ciclo,
## junto com a escala crescente). Consumíveis temporários continuam
## caindo da horda e como fallback quando o cap da fonte estoura.
const MAX_ACTIVE_COMMON_ITEMS := 8
const COMMON_SOURCE_CAPS := {
	"elite": 6, "event": 3, "objective": 3, "horde": 2, "chest": 1, "altar": 1,
}
const COMMON_HORDE_COOLDOWN := 40.0
const CHEST_AT_PROGRESS := 0.35
const ALTAR_AT_PROGRESS := 0.70
const ALTAR_UNCOMMON_CHANCE := 0.25
const ARCHETYPE_CAPS := {
	"shooter": 10, "charger": 12, "shieldbearer": 8,
	"summoner": 2, "bomber": 12,
}
const ARCHETYPE_UNLOCK_PROGRESS := {
	"swift": 0.0, "bomber": 0.16, "shooter": 0.20, "charger": 0.30,
	"tank": 0.30, "shieldbearer": 0.40, "summoner": 0.48,
}

var phase: int = Phase.PREPARATION
var terrain: Dictionary = {}
var duration_seconds: float = 300.0
var time_remaining: float = 300.0
var elapsed: float = 0.0
var level: int = 1
var xp: int = 0
var xp_to_next: int = 5
var pending_level_ups: int = 0
var kills: int = 0
var total_xp_collected: int = 0
## Modificadores vindos da build da run (item 5).
var xp_gain_multiplier: float = 1.0
var xp_magnet_bonus: float = 0.0
var _xp_fraction: float = 0.0

var _player: Node3D
var _footprints: Array[Rect2] = []
var _rng := RandomNumberGenerator.new()
var _spawn_timer: float = 0.6
## Estado do diretor de pressão (etapa 29).
var _adaptation: float = 1.0
var _spawn_tokens: float = 1.0
var _kill_timestamps: Array[float] = []
var _last_kill_elapsed: float = 0.0
var _enemies: Array = []
var _enemy_pool: Array = []
var _gems: Array = []
var _gem_pool: Array = []
var _projectiles: Array = []
var _projectile_pool: Array = []
var _items: Array = []
var _item_pool: Array = []
var _common_items: Array = []
var _common_item_pool: Array = []
var common_items_collected: int = 0
var common_items_by_id: Dictionary = {}
var common_items_by_source: Dictionary = {}
var _common_source_counts: Dictionary = {}
var _choice_group_counter: int = 0
var _chest_spawned: bool = false
var _altar_spawned: bool = false
var _next_horde_common_at: float = 0.0
## Amuletos (etapa 37): fila segura de ofertas; arena abre quando não há
## level-up/caminho do Chicote/resultado. Fontes com ritmo/caps.
var pending_amulet_offers: Array[String] = []
var amulet_offers_total: int = 0
var amulet_offers_segment: int = 0
var amulet_offers_by_source: Dictionary = {}
var _next_amulet_offer_at: float = 75.0
var _last_amulet_offer_elapsed: float = -999.0
var item_bonus_coins: int = 0
var items_collected: int = 0
## Objetivos secundários do terreno (item 12): opcionais, pagam moedas bônus
## e às vezes um item; nunca bloqueiam desbloqueio nem conclusão.
var objective_states: Array[Dictionary] = []
var objective_bonus_coins: int = 0
var objectives_completed: int = 0
var gems_collected: int = 0
var hazard_seconds: float = 0.0
var boss_damage_events: int = 0
var dev_objective_used: bool = false
## QA item 15: qualquer intervenção do Modo Dev na run marca debug aqui
## (timer, spawns, XP, eventos, itens, objetivo). Antes só objetivo/spawn
## do boss marcavam, e dava para farmar recompensa/conclusão pelo F1.
var dev_taint_reason: String = ""
var elites_defeated: int = 0
var events_completed: int = 0
## Estatísticas detalhadas da run (item 13), persistidas só se a run for
## legítima/creditável; debug não alimenta conquistas nem códice.
var kills_by_archetype: Dictionary = {}
var encounters_by_archetype: Dictionary = {}
var elite_kills_by_modifier: Dictionary = {}
var elite_encounters_by_modifier: Dictionary = {}
var items_by_id: Dictionary = {}
var events_started_by_type: Dictionary = {}
var events_completed_by_type: Dictionary = {}
var damage_dealt_to_enemies: float = 0.0
var active_event: Dictionary = {}
var _next_event_at: float = 70.0
var _event_spawn_timer: float = 0.0
var _event_kills: int = 0
var _event_gems_collected: int = 0
var _freeze_timer: float = 0.0
var _aura_timer: float = 0.0
## Caches de performance (etapa 31): vivos/ameaça por frame físico com
## invalidação em spawn/morte/limpeza (nunca fura cap/orçamento) e buffers
## reutilizáveis da separação (antes: arrays/dicionário novos por frame).
var _alive_cache_frame: int = -1
var _alive_cache_version: int = 0
var _alive_count_cache: int = 0
var _alive_threat_cache: float = 0.0
var _sep_alive: Array = []
var _sep_positions := PackedVector3Array()
var _sep_radii := PackedFloat32Array()
var _sep_vectors := PackedVector3Array()
var _sep_grid: Dictionary = {}
var _sep_used_keys: Array[int] = []
var _last_elite_announcement: String = ""
var _started: bool = false
var _last_warning_second: int = -1
## Como o boss foi chamado: "timer", "early" (legítimo) ou "dev" (debug).
var summon_mode: String = ""
var expert_mode: bool = false
## Modos (item 16): configuração do segmento atual (Boss Rush/Diário/
## Endless). Normal usa padrões neutros e não muda de comportamento.
var mode_id: String = "normal"
var modifier_effects: Dictionary = {}
var duration_override: float = 0.0
var expected_level_override: int = 0
var reward_base_override: int = -1
var mode_scale: float = 1.0
var early_summon_min_override: float = 0.0
var mode_seed: int = 0
## Baseline dos contadores agregados no início do segmento: objetivos
## secundários medem só o segmento atual, não a run inteira.
var _objective_baseline: Dictionary = {}
var preparation_elapsed_at_boss: float = 0.0
var preparation_remaining_at_boss: float = 0.0


func _ready() -> void:
	add_to_group("run_manager")
	_rng.randomize()


func setup(terrain_config: Dictionary, player: Node3D, solid_footprints: Array[Rect2]) -> void:
	terrain = terrain_config
	_player = player
	_footprints = solid_footprints.duplicate()


## Configura o segmento do modo antes de start_run(). Chaves opcionais:
## mode_id, modifier_effects, duration_seconds, expected_level,
## reward_base_coins, scale (Endless), early_summon_min_seconds, seed.
func configure_mode(config: Dictionary) -> void:
	mode_id = str(config.get("mode_id", "normal"))
	modifier_effects = (config.get("modifier_effects", {}) as Dictionary).duplicate(true) \
		if config.get("modifier_effects", {}) is Dictionary else {}
	duration_override = maxf(0.0, float(config.get("duration_seconds", 0.0)))
	expected_level_override = maxi(0, int(config.get("expected_level", 0)))
	reward_base_override = int(config.get("reward_base_coins", -1))
	mode_scale = clampf(float(config.get("scale", 1.0)), 0.5, 4.0)
	early_summon_min_override = maxf(0.0, float(config.get("early_summon_min_seconds", 0.0)))
	mode_seed = maxi(0, int(config.get("seed", 0)))


func _effect(key: String, fallback: float = 1.0) -> float:
	return float(modifier_effects.get(key, fallback))


## Progresso agregado entre segmentos (build fica no RunBuild).
func export_progress() -> Dictionary:
	return {
		"level": level, "xp": xp, "xp_to_next": xp_to_next,
		"pending_level_ups": pending_level_ups, "kills": kills,
		"total_xp_collected": total_xp_collected,
		"items_collected": items_collected,
		"common_items_collected": common_items_collected,
		"common_items_by_id": common_items_by_id.duplicate(true),
		"common_items_by_source": common_items_by_source.duplicate(true),
		"elites_defeated": elites_defeated,
		"events_completed": events_completed,
		"gems_collected": gems_collected,
		"objectives_completed": objectives_completed,
		"hazard_seconds": hazard_seconds,
		"kills_by_archetype": kills_by_archetype.duplicate(true),
		"encounters_by_archetype": encounters_by_archetype.duplicate(true),
		"elite_kills_by_modifier": elite_kills_by_modifier.duplicate(true),
		"elite_encounters_by_modifier": elite_encounters_by_modifier.duplicate(true),
		"items_by_id": items_by_id.duplicate(true),
		"events_started_by_type": events_started_by_type.duplicate(true),
		"events_completed_by_type": events_completed_by_type.duplicate(true),
		"damage_dealt_to_enemies": damage_dealt_to_enemies,
		"amulet_offers_total": amulet_offers_total,
		"amulet_offers_by_source": amulet_offers_by_source.duplicate(true),
	}


func restore_progress(state: Dictionary) -> void:
	if state.is_empty():
		return
	level = maxi(1, int(state.get("level", level)))
	xp = maxi(0, int(state.get("xp", xp)))
	xp_to_next = maxi(1, int(state.get("xp_to_next", xp_required_for_level(level))))
	pending_level_ups = maxi(0, int(state.get("pending_level_ups", 0)))
	kills = maxi(0, int(state.get("kills", kills)))
	total_xp_collected = maxi(0, int(state.get("total_xp_collected", 0)))
	items_collected = maxi(0, int(state.get("items_collected", 0)))
	common_items_collected = maxi(0, int(state.get("common_items_collected", 0)))
	if state.get("common_items_by_id", {}) is Dictionary:
		common_items_by_id = (state["common_items_by_id"] as Dictionary).duplicate(true)
	if state.get("common_items_by_source", {}) is Dictionary:
		common_items_by_source = (state["common_items_by_source"] as Dictionary).duplicate(true)
	# Novo segmento: caps de fonte/baú/altar renovam (totais persistem).
	_common_source_counts = {}
	_chest_spawned = false
	_altar_spawned = false
	_next_horde_common_at = 0.0
	elites_defeated = maxi(0, int(state.get("elites_defeated", 0)))
	events_completed = maxi(0, int(state.get("events_completed", 0)))
	gems_collected = maxi(0, int(state.get("gems_collected", 0)))
	objectives_completed = maxi(0, int(state.get("objectives_completed", 0)))
	hazard_seconds = maxf(0.0, float(state.get("hazard_seconds", 0.0)))
	for key in ["kills_by_archetype", "encounters_by_archetype",
			"elite_kills_by_modifier", "elite_encounters_by_modifier",
			"items_by_id", "events_started_by_type", "events_completed_by_type"]:
		if state.get(key, {}) is Dictionary:
			set(key, (state[key] as Dictionary).duplicate(true))
	damage_dealt_to_enemies = maxf(0.0, float(state.get("damage_dealt_to_enemies", 0.0)))
	amulet_offers_total = maxi(0, int(state.get("amulet_offers_total", 0)))
	amulet_offers_by_source = (state.get("amulet_offers_by_source", {}) as Dictionary).duplicate(true) \
		if state.get("amulet_offers_by_source", {}) is Dictionary else {}
	pending_amulet_offers.clear()
	amulet_offers_segment = 0
	_last_amulet_offer_elapsed = -999.0
	_next_amulet_offer_at = 60.0 if duration_seconds >= 150.0 else INF
	_objective_baseline = {
		"elites": elites_defeated, "events": events_completed,
		"gems": gems_collected, "kills": kills, "items": items_collected,
		"level": level, "hazard_seconds": hazard_seconds,
	}
	_update_objectives()
	stats_changed.emit()


func start_run() -> void:
	_clear_field()
	phase = Phase.PREPARATION
	duration_seconds = duration_override if duration_override > 0.0 else float(maxi(10, int(terrain.get("duration_seconds", 300))))
	if mode_seed > 0:
		_rng.seed = mode_seed
	time_remaining = duration_seconds
	elapsed = 0.0
	level = 1
	xp = 0
	xp_to_next = xp_required_for_level(1)
	pending_level_ups = 0
	kills = 0
	total_xp_collected = 0
	_xp_fraction = 0.0
	_spawn_timer = 0.45
	_adaptation = 1.0
	_spawn_tokens = 1.0
	_kill_timestamps.clear()
	_last_kill_elapsed = 0.0
	_started = true
	_last_warning_second = -1
	summon_mode = ""
	item_bonus_coins = 0
	items_collected = 0
	common_items_collected = 0
	common_items_by_id = {}
	common_items_by_source = {}
	_common_source_counts = {}
	_chest_spawned = false
	_altar_spawned = false
	_next_horde_common_at = 0.0
	pending_amulet_offers.clear()
	amulet_offers_total = 0
	amulet_offers_segment = 0
	amulet_offers_by_source = {}
	_last_amulet_offer_elapsed = -999.0
	_next_amulet_offer_at = clampf(duration_seconds * 0.25, 60.0, 90.0) if duration_seconds >= 150.0 else INF
	objective_bonus_coins = 0
	objectives_completed = 0
	gems_collected = 0
	hazard_seconds = 0.0
	boss_damage_events = 0
	dev_objective_used = false
	dev_taint_reason = ""
	_objective_baseline = {}
	_reset_objectives()
	elites_defeated = 0
	events_completed = 0
	kills_by_archetype = {}
	encounters_by_archetype = {}
	elite_kills_by_modifier = {}
	elite_encounters_by_modifier = {}
	items_by_id = {}
	events_started_by_type = {}
	events_completed_by_type = {}
	damage_dealt_to_enemies = 0.0
	active_event = {}
	_next_event_at = clampf(duration_seconds * 0.35, 25.0, 70.0) if mode_id != "normal" else maxf(55.0, duration_seconds * 0.22)
	_event_spawn_timer = 0.0
	_event_kills = 0
	_event_gems_collected = 0
	_freeze_timer = 0.0
	_aura_timer = 0.0
	preparation_elapsed_at_boss = 0.0
	preparation_remaining_at_boss = duration_seconds
	phase_changed.emit(phase_name())
	stats_changed.emit()


func restart_run() -> void:
	start_run()


func mark_dev_taint(reason: String) -> void:
	if dev_taint_reason.is_empty():
		dev_taint_reason = reason


func phase_name() -> String:
	match phase:
		Phase.PREPARATION:
			return "preparation"
		Phase.TRANSITION:
			return "transition"
		Phase.BOSS:
			return "boss"
		Phase.DEFEATED:
			return "defeated"
		Phase.VICTORY:
			return "victory"
	return "preparation"


func _count(map: Dictionary, key: String) -> void:
	if not key.is_empty():
		map[key] = int(map.get(key, 0)) + 1


func detailed_stats() -> Dictionary:
	return {
		"kills_by_archetype": kills_by_archetype.duplicate(true),
		"encounters_by_archetype": encounters_by_archetype.duplicate(true),
		"elite_kills_by_modifier": elite_kills_by_modifier.duplicate(true),
		"elite_encounters_by_modifier": elite_encounters_by_modifier.duplicate(true),
		"items_by_id": items_by_id.duplicate(true),
		"common_items_collected": common_items_collected,
		"common_items_by_id": common_items_by_id.duplicate(true),
		"common_items_by_source": common_items_by_source.duplicate(true),
		"events_started_by_type": events_started_by_type.duplicate(true),
		"events_completed_by_type": events_completed_by_type.duplicate(true),
		"damage_dealt_to_enemies": damage_dealt_to_enemies,
		"amulet_offers_total": amulet_offers_total,
		"amulet_offers_by_source": amulet_offers_by_source.duplicate(true),
	}


func progress() -> float:
	if duration_seconds <= 0.0:
		return 1.0
	return clampf(elapsed / duration_seconds, 0.0, 1.0)


func _refresh_alive_cache() -> void:
	var frame := Engine.get_physics_frames()
	if frame == _alive_cache_frame:
		return
	_alive_cache_frame = frame
	_alive_count_cache = 0
	_alive_threat_cache = 0.0
	for enemy in _enemies:
		if is_instance_valid(enemy) and enemy.active and not enemy.dying:
			_alive_count_cache += 1
			_alive_threat_cache += enemy.threat_cost


func _invalidate_alive_cache() -> void:
	_alive_cache_frame = -1
	_alive_cache_version += 1


func alive_enemy_count() -> int:
	_refresh_alive_cache()
	return _alive_count_cache


func active_gem_count() -> int:
	var count := 0
	for gem in _gems:
		if is_instance_valid(gem) and gem.active:
			count += 1
	return count


func max_enemies() -> int:
	var cap := int(terrain.get("max_enemies", 52))
	if expert_mode:
		cap += EXPERT_MAX_ENEMIES_BONUS
	cap += clampi(int(modifier_effects.get("max_enemies_bonus", 0)), 0, 12)
	return mini(cap, PressureDirectorScript.HARD_MAX_ENEMIES)


## Ameaça viva somada (custo de cada monstro no orçamento do diretor).
func alive_threat() -> float:
	_refresh_alive_cache()
	return _alive_threat_cache


func _density_multiplier() -> float:
	return float(terrain.get("enemy_density", 1.0)) * _effect("density_multiplier")


## Orçamento alvo atual do diretor (sem folga de evento).
func pressure_budget() -> float:
	return PressureDirectorScript.target_budget(
		float(terrain.get("pressure_budget_peak", 42.0)), elapsed, duration_seconds,
		_adaptation, expert_mode, _density_multiplier(), mode_scale)


func _kill_rate_20s() -> float:
	var recent := 0
	for stamp in _kill_timestamps:
		if elapsed - stamp <= 20.0:
			recent += 1
	return float(recent) / minf(20.0, maxf(1.0, elapsed))


## Linha de calibração para o Modo Dev/playtest (não vai para o HUD limpo).
func director_status_text() -> String:
	var snap := difficulty_snapshot()
	return "Diretor: onda %s | ameaça %.1f/%.1f | vivos %d/%d | adaptação ×%.2f | entradas ≤%.1f/s" % [
		str(snap["wave_label"]), float(snap["alive_threat"]), float(snap["pressure_budget"]),
		int(snap["alive"]), int(snap["max_enemies"]), float(snap["adaptation"]),
		float(snap["spawn_rate_cap"]),
	]


## Curva de dificuldade + estado do diretor, expostos para HUD/debug/testes.
## Etapa 29: HP sobe ×2,05 no progresso (era ×2,9), dano ×1,5 (era ×1,75)
## e velocidade ×1,18 (era ×1,28); a quantidade é limitada pelo orçamento
## de ameaça e pelo teto de entradas, não por uma torneira de spawn.
func difficulty_snapshot() -> Dictionary:
	var p := progress()
	var wave := PressureDirectorScript.wave_state(elapsed, duration_seconds)
	var rate_cap := PressureDirectorScript.spawn_rate_cap(p, expert_mode, _density_multiplier(), str(wave["id"]))
	return {
		"progress": p,
		"expert_mode": expert_mode,
		"mode_id": mode_id,
		"mode_scale": mode_scale,
		"spawn_interval": 1.0 / maxf(0.1, rate_cap),
		"spawn_batch": 2 if str(wave["id"]) == "peak" else 1,
		"spawn_rate_cap": rate_cap,
		"pressure_budget": pressure_budget(),
		"alive_threat": alive_threat(),
		"wave_id": str(wave["id"]),
		"wave_label": str(wave["label"]),
		"wave_multiplier": float(wave["multiplier"]),
		"adaptation": _adaptation,
		"kill_rate_20s": _kill_rate_20s(),
		"hp_multiplier": float(terrain.get("enemy_hp_multiplier", 1.0)) * (1.0 + 1.05 * pow(p, 1.1)) * (EXPERT_ENEMY_HP_MULTIPLIER if expert_mode else 1.0) * _effect("enemy_hp_multiplier") * mode_scale,
		"damage_multiplier": float(terrain.get("enemy_damage_multiplier", 1.0)) * (1.0 + 0.50 * p) * (EXPERT_ENEMY_DAMAGE_MULTIPLIER if expert_mode else 1.0) * _effect("enemy_damage_multiplier") * (1.0 + (mode_scale - 1.0) * 0.6),
		"speed_multiplier": float(terrain.get("enemy_speed_multiplier", 1.0)) * (1.0 + 0.18 * p) * (EXPERT_ENEMY_SPEED_MULTIPLIER if expert_mode else 1.0) * _effect("enemy_speed_multiplier"),
		"max_enemies": max_enemies(),
		"alive": alive_enemy_count(),
	}


## Curva de XP (etapa 29): mais íngreme que a antiga e combinada com XP
## por abate maior, para o nível esperado (9/14/15/16) ser alcançável sem
## a build explodir de nível no meio da preparação.
static func xp_required_for_level(for_level: int) -> int:
	var l := maxi(1, for_level)
	return 9 + (l - 1) * 7 + int(floor(pow(float(l - 1), 1.6)))


func add_xp(amount: int) -> void:
	if amount <= 0 or phase == Phase.DEFEATED:
		return
	var scaled := float(amount) * maxf(0.0, xp_gain_multiplier) * _effect("xp_multiplier") + _xp_fraction
	var granted := int(floor(scaled))
	_xp_fraction = scaled - float(granted)
	if granted <= 0:
		return
	xp += granted
	total_xp_collected += granted
	while xp >= xp_to_next:
		xp -= xp_to_next
		level += 1
		pending_level_ups += 1
		xp_to_next = xp_required_for_level(level)
		level_up.emit(level, pending_level_ups)
	_update_objectives()
	stats_changed.emit()


var xp_magnet_multiplier: float = 1.0
func set_xp_modifiers(gain_multiplier: float, magnet_bonus: float, magnet_multiplier: float = 1.0) -> void:
	xp_gain_multiplier = maxf(0.0, gain_multiplier)
	xp_magnet_bonus = maxf(0.0, magnet_bonus)
	xp_magnet_multiplier = clampf(magnet_multiplier, 0.25, 4.0)
	var radius := (float(terrain.get("xp_magnet_radius", 7.5)) + xp_magnet_bonus) * xp_magnet_multiplier
	for gem in _gems:
		if is_instance_valid(gem) and gem.active:
			gem.set_magnet_radius(radius)


func dev_grant_level_up() -> void:
	mark_dev_taint("level up concedido pelo Modo Dev")
	level += 1
	pending_level_ups += 1
	xp_to_next = xp_required_for_level(level)
	level_up.emit(level, pending_level_ups)
	stats_changed.emit()


func alive_enemies() -> Array:
	var result: Array = []
	for enemy in _enemies:
		if is_instance_valid(enemy) and enemy.active and not enemy.dying:
			result.append(enemy)
	return result


## Consome uma escolha de upgrade pendente.
func consume_pending_level_up() -> bool:
	if pending_level_ups <= 0:
		return false
	pending_level_ups -= 1
	stats_changed.emit()
	return true


func mark_player_defeated() -> void:
	if phase == Phase.DEFEATED:
		return
	phase = Phase.DEFEATED
	for enemy in _enemies:
		if is_instance_valid(enemy) and enemy.active:
			enemy.set_physics_process(false)
	for projectile in _projectiles:
		if is_instance_valid(projectile) and projectile.active:
			projectile.set_physics_process(false)
	phase_changed.emit(phase_name())
	stats_changed.emit()


func mark_boss_defeated() -> void:
	if phase == Phase.VICTORY:
		return
	phase = Phase.VICTORY
	_update_objectives()
	phase_changed.emit(phase_name())
	stats_changed.emit()


## Spawn imediato de DEBUG (DevMode): não concede bônus de invocação
## antecipada nem escala extra; o resultado registra summon_mode = "dev".
func summon_boss_now() -> void:
	if phase != Phase.PREPARATION:
		return
	mark_dev_taint("boss spawnado pelo Modo Dev")
	_begin_transition("dev")


## Prévia da invocação antecipada legítima para HUD/confirmação.
func early_summon_min_seconds() -> float:
	return early_summon_min_override if early_summon_min_override > 0.0 else EARLY_SUMMON_MIN_ELAPSED


func reward_base_coins() -> int:
	return reward_base_override if reward_base_override >= 0 else int(terrain.get("base_reward_coins", 100))


func early_summon_preview() -> Dictionary:
	var remaining_fraction := 0.0
	if duration_seconds > 0.0:
		remaining_fraction = clampf(time_remaining / duration_seconds, 0.0, 1.0)
	var base_reward := reward_base_coins()
	return {
		"available": phase == Phase.PREPARATION and elapsed >= early_summon_min_seconds(),
		"seconds_until_available": maxf(0.0, early_summon_min_seconds() - elapsed),
		"time_remaining": time_remaining,
		"remaining_fraction": remaining_fraction,
		"bonus_coins": int(round(float(base_reward) * EARLY_BONUS_FRACTION * remaining_fraction)),
		"boss_hp_bonus_fraction": EARLY_BOSS_HP_BONUS * remaining_fraction,
	}


## Invocação antecipada legítima do jogador: encerra a preparação agora,
## com bônus de moedas e boss levemente mais forte (ver constantes).
func request_early_summon() -> bool:
	if not bool(early_summon_preview().get("available", false)):
		return false
	_begin_transition("early")
	return true


## Escala de HP do boss por nível da build vs nível esperado do terreno e
## pela invocação antecipada. Moderada de propósito: build forte não
## trivializa, build fraca não encontra uma parede.
func boss_level_scale() -> Dictionary:
	var expected := expected_level_override if expected_level_override > 0 else int(terrain.get("expected_level", 11))
	var level_scale := clampf(
		1.0 + LEVEL_SCALE_PER_LEVEL * float(level - expected),
		LEVEL_SCALE_MIN, LEVEL_SCALE_MAX
	)
	var early_scale := 1.0
	if summon_mode == "early" and duration_seconds > 0.0:
		early_scale = 1.0 + EARLY_BOSS_HP_BONUS * clampf(
			preparation_remaining_at_boss / duration_seconds, 0.0, 1.0
		)
	var expert_scale := EXPERT_BOSS_HP_SCALE if expert_mode else 1.0
	return {
		"expected_level": expected,
		"level": level,
		"level_scale": level_scale,
		"early_scale": early_scale,
		"expert_scale": expert_scale,
		"mode_scale": mode_scale,
		"combined_scale": level_scale * early_scale * expert_scale * mode_scale,
	}


## Recompensa em moedas permanentes (creditada uma vez pelo save).
## Vitória: base do terreno + bônus de invocação antecipada.
## Derrota: parcial de 15% a 50% da base conforme o avanço (tempo de
## preparação ou HP removido do boss). Modo Expert soma +50% sobre o
## subtotal. run_coins do fallback de level up soma por fora, na arena.
func calculate_reward(victory: bool, boss_hp_fraction: float = 1.0) -> Dictionary:
	var base_reward := reward_base_coins()
	var base_coins := 0
	var bonus := 0
	if victory:
		base_coins = base_reward
		if summon_mode == "early" and duration_seconds > 0.0:
			bonus = int(round(
				float(base_reward) * EARLY_BONUS_FRACTION
				* clampf(preparation_remaining_at_boss / duration_seconds, 0.0, 1.0)
			))
	else:
		var advance := progress()
		if phase == Phase.BOSS or phase == Phase.TRANSITION or summon_mode != "":
			advance = 0.5 + 0.5 * clampf(1.0 - boss_hp_fraction, 0.0, 1.0)
		base_coins = int(round(float(base_reward) * lerpf(0.15, 0.50, clampf(advance, 0.0, 1.0))))
	var subtotal := base_coins + bonus + item_bonus_coins + objective_bonus_coins
	var mode_bonus := int(round(float(subtotal) * clampf(_effect("reward_bonus_fraction", 0.0), 0.0, 0.35)))
	subtotal += mode_bonus
	var expert_bonus := int(round(float(subtotal) * EXPERT_REWARD_BONUS_FRACTION)) if expert_mode else 0
	return {
		"base_coins": base_coins,
		"bonus_coins": bonus,
		"mode_bonus_coins": mode_bonus,
		"expert_bonus_coins": expert_bonus,
		"item_bonus_coins": item_bonus_coins,
		"objective_bonus_coins": objective_bonus_coins,
		"total_coins": subtotal + expert_bonus,
	}


func dev_set_time_remaining(seconds: float) -> void:
	mark_dev_taint("timer alterado pelo Modo Dev")
	if phase != Phase.PREPARATION:
		return
	time_remaining = clampf(seconds, 0.0, duration_seconds)
	elapsed = duration_seconds - time_remaining
	stats_changed.emit()
	if time_remaining <= 0.0:
		_begin_transition("dev")


func dev_clear_enemies() -> int:
	mark_dev_taint("monstros limpos pelo Modo Dev")
	var cleared := 0
	for enemy in _enemies:
		if is_instance_valid(enemy) and enemy.active and not enemy.dying:
			enemy.deactivate()
			cleared += 1
	stats_changed.emit()
	return cleared


func dev_spawn_enemies(count: int) -> int:
	mark_dev_taint("monstros spawnados pelo Modo Dev")
	var spawned := 0
	for i in range(count):
		if _spawn_one_enemy({"ignore_budget": true}):
			spawned += 1
	stats_changed.emit()
	return spawned


## DevMode/testes: spawn direto de arquétipo/elite/evento/item perto do jogador.
func dev_spawn_archetype(archetype: String, elite_modifier: String = "") -> bool:
	mark_dev_taint("inimigo spawnado pelo Modo Dev")
	var pos := _dev_spawn_position()
	return _spawn_enemy_at("forest_slime", pos, {"archetype": archetype, "elite_modifier": elite_modifier, "ignore_budget": true})


func dev_spawn_elite(modifier: String = "") -> bool:
	var chosen: String = modifier if ELITE_MODIFIER_IDS.has(modifier) else ELITE_MODIFIER_IDS[_rng.randi_range(0, ELITE_MODIFIER_IDS.size() - 1)]
	var archetypes := ["chaser", "charger", "shieldbearer", "tank", "bomber"]
	return dev_spawn_archetype(archetypes[_rng.randi_range(0, archetypes.size() - 1)], chosen)


func dev_start_event(event_id: String) -> bool:
	mark_dev_taint("evento iniciado pelo Modo Dev")
	return start_event(event_id, true)


func dev_drop_item(item_id: String) -> bool:
	mark_dev_taint("item dropado pelo Modo Dev")
	return drop_item(item_id, _dev_spawn_position(5.0))


## DevMode: dropa item comum (ou escolha entre 2). Marca taint.
func dev_force_amulet_offer(source: String = "dev") -> bool:
	mark_dev_taint("oferta de amuleto forçada pelo Modo Dev")
	pending_amulet_offers.append(source)
	amulet_offer_queued.emit(source)
	stats_changed.emit()
	return true


func dev_drop_common_item(choice: bool = false) -> bool:
	mark_dev_taint("item comum dropado pelo Modo Dev")
	if choice:
		return drop_common_choice(_dev_spawn_position(6.0), "dev")
	var item := CommonItemCatalogScript.draw("comum", _rng)
	return drop_common_item(str(item.get("id", "")), _dev_spawn_position(5.0), "dev")


func _dev_spawn_position(distance: float = 10.0) -> Vector3:
	if _player == null:
		return Vector3.ZERO
	var angle := _rng.randf() * TAU
	var pos := _player.global_position + Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
	pos.x = clampf(pos.x, -62.0, 62.0)
	pos.z = clampf(pos.z, -62.0, 62.0)
	pos.y = 0.0
	return pos


func active_item_count() -> int:
	var count := 0
	for item in _items:
		if is_instance_valid(item) and item.active:
			count += 1
	return count


func alive_elite_count() -> int:
	var count := 0
	for enemy in _enemies:
		if is_instance_valid(enemy) and enemy.active and not enemy.dying and enemy.is_elite:
			count += 1
	return count


func max_elites() -> int:
	var cap := 3 if expert_mode or str(terrain.get("id", "")) == "floresta_4" else 2
	return mini(4, cap + clampi(int(modifier_effects.get("elite_cap_bonus", 0)), 0, 2))


func event_status_text() -> String:
	if active_event.is_empty():
		return ""
	var id := str(active_event.get("id", ""))
	var left := maxi(0, int(ceil(float(active_event.get("time_left", 0.0)))))
	match id:
		"swarm":
			return "Evento: ENXAME — abates %d/%d (%ds)" % [_event_kills, int(active_event.get("goal", 12)), left]
		"hunt":
			return "Evento: CAÇADA — derrote o elite (%ds)" % left
		"gem_rain":
			return "Evento: CHUVA DE GEMAS — colete %d/%d (%ds)" % [_event_gems_collected, int(active_event.get("goal", 8)), left]
	return ""

## Dados compactos do evento para o HUD limpo (etapa 30).
func event_hud_data() -> Dictionary:
	if active_event.is_empty():
		return {}
	var id := str(active_event.get("id", ""))
	var duration := 20.0
	var label := "EVENTO"
	var progress := 0
	var goal := int(active_event.get("goal", 1))
	match id:
		"swarm":
			label = "ENXAME"
			progress = _event_kills
		"hunt":
			duration = 45.0
			label = "CAÇADA"
			progress = 0
		"gem_rain":
			duration = 14.0
			label = "CHUVA DE GEMAS"
			progress = _event_gems_collected
	return {
		"id": id, "label": label, "progress": progress, "goal": goal,
		"time_left": maxf(0.0, float(active_event.get("time_left", 0.0))),
		"duration": duration,
	}


func _physics_process(delta: float) -> void:
	if not _started or phase == Phase.DEFEATED:
		return
	_freeze_timer = maxf(0.0, _freeze_timer - delta)
	if phase == Phase.PREPARATION:
		elapsed += delta
		_update_amulet_offers()
		_update_common_item_sources()
		_update_events(delta)
		time_remaining = maxf(0.0, duration_seconds - elapsed)
		_update_director(delta)
		_spawn_timer -= delta
		if _spawn_timer <= 0.0:
			_spawn_timer = 0.35
			var wave := PressureDirectorScript.wave_state(elapsed, duration_seconds)
			if bool(wave["spawn_allowed"]):
				var spawned_any := false
				while _spawn_tokens >= 1.0:
					if not _spawn_one_enemy():
						break
					_spawn_tokens -= 1.0
					spawned_any = true
				if spawned_any:
					stats_changed.emit()
		if time_remaining <= float(WARNING_SECONDS) and time_remaining > 0.0:
			var seconds_left := int(ceil(time_remaining))
			if seconds_left != _last_warning_second:
				_last_warning_second = seconds_left
				boss_warning.emit(seconds_left)
		if time_remaining <= 0.0:
			_begin_transition("timer")
	_update_separation()


## Diretor de pressão: suaviza a adaptação rumo ao alvo do ritmo de
## abates e recarrega os tokens de entrada até o teto por segundo.
func _update_director(delta: float) -> void:
	while not _kill_timestamps.is_empty() and elapsed - _kill_timestamps[0] > 25.0:
		_kill_timestamps.pop_front()
	var budget := maxf(1.0, pressure_budget())
	var target := PressureDirectorScript.adaptation_target(
		_kill_rate_20s(), elapsed - _last_kill_elapsed,
		alive_threat() / budget, elapsed)
	_adaptation = move_toward(_adaptation, target, delta * 0.12)
	var rate_cap := PressureDirectorScript.spawn_rate_cap(
		progress(), expert_mode, _density_multiplier(),
		str(PressureDirectorScript.wave_state(elapsed, duration_seconds)["id"]))
	_spawn_tokens = minf(3.0, _spawn_tokens + rate_cap * delta)


## Inicia a transição: monstros somem sem XP, gemas continuam coletáveis e
## a arena spawna o boss com respiro/telegraph antes de ativar a luta.
func _begin_transition(mode: String) -> void:
	if phase != Phase.PREPARATION:
		return
	summon_mode = mode
	preparation_elapsed_at_boss = elapsed
	preparation_remaining_at_boss = time_remaining
	if mode == "timer":
		preparation_elapsed_at_boss = duration_seconds
		preparation_remaining_at_boss = 0.0
	phase = Phase.TRANSITION
	_invalidate_alive_cache()
	active_event = {}
	_freeze_timer = 0.0
	for enemy in _enemies:
		if is_instance_valid(enemy) and enemy.active:
			enemy.deactivate()
	for projectile in _projectiles:
		if is_instance_valid(projectile):
			projectile.deactivate()
	for item in _items:
		if is_instance_valid(item):
			item.deactivate()
	for pickup in _common_items:
		if is_instance_valid(pickup):
			pickup.deactivate()
	_update_objectives()
	event_changed.emit()
	phase_changed.emit(phase_name())
	stats_changed.emit()
	boss_time_reached.emit()


## A arena chama ao fim do respiro da transição: a luta começa de verdade.
func confirm_boss_active() -> void:
	if phase != Phase.TRANSITION:
		return
	phase = Phase.BOSS
	phase_changed.emit(phase_name())
	stats_changed.emit()


func _spawn_one_enemy(options: Dictionary = {}) -> bool:
	if phase != Phase.PREPARATION or _player == null:
		return false
	if alive_enemy_count() >= max_enemies():
		return false
	var pool: Array = terrain.get("enemy_pool", [])
	if pool.is_empty():
		pool = ["forest_slime"]
	var pool_entry := str(options.get("pool_entry", _pick_pool_entry(pool)))
	var spawn_pos: Vector3 = options.get("position", _pick_spawn_position())
	if spawn_pos == Vector3.INF:
		return false
	var spawn_options := options.duplicate()
	spawn_options.erase("pool_entry")
	spawn_options.erase("position")
	# Elite raro no spawn comum; eventos/dev podem forçar via options.
	# Com o jogador atrás (adaptação baixa) nenhum elite novo entra.
	var elite_start := 30.0 if _effect("elite_chance_multiplier") > 1.5 else 55.0
	if not spawn_options.has("elite_modifier") and elapsed >= elite_start \
			and alive_elite_count() < max_elites() and _adaptation >= 0.70:
		var terrain_index := 0
		match str(terrain.get("id", "")):
			"floresta_2": terrain_index = 1
			"floresta_3": terrain_index = 2
			"floresta_4": terrain_index = 3
		var chance := (0.006 + float(terrain_index) * 0.002 + (0.003 if expert_mode else 0.0)) * _effect("elite_chance_multiplier") * (2.0 if _adaptation > 1.05 else 1.0)
		if _rng.randf() < chance:
			var modifier: String = ELITE_MODIFIER_IDS[_rng.randi_range(0, ELITE_MODIFIER_IDS.size() - 1)]
			if _budget_room_for(pool_entry, modifier, spawn_options):
				spawn_options["elite_modifier"] = modifier
	if _spawn_enemy_at(pool_entry, spawn_pos, spawn_options):
		return true
	# Papel sorteado caro demais para o orçamento restante: tenta a
	# entrada mais barata do pool antes de desistir da entrada.
	if bool(spawn_options.get("ignore_budget", false)):
		return false
	var cheapest := _cheapest_pool_entry(pool)
	if cheapest == pool_entry:
		return false
	spawn_options.erase("elite_modifier")
	spawn_options.erase("archetype")
	return _spawn_enemy_at(cheapest, spawn_pos, spawn_options)


func _threat_cost_for(pool_entry: String, elite_modifier: String, archetype_override: String = "") -> float:
	var archetype := archetype_override if not archetype_override.is_empty() \
		else RunEnemy.archetype_for_pool(pool_entry)
	var stats: Dictionary = RunEnemy.ARCHETYPES.get(archetype, RunEnemy.ARCHETYPES["chaser"])
	return PressureDirectorScript.threat_cost(stats, archetype, elite_modifier)


func _budget_room_for(pool_entry: String, elite_modifier: String, options: Dictionary) -> bool:
	if bool(options.get("ignore_budget", false)):
		return true
	var allowance := float(options.get("budget_allowance", 0.0))
	var cost := _threat_cost_for(pool_entry, elite_modifier, str(options.get("archetype", "")))
	return alive_threat() + cost <= pressure_budget() + allowance


func _cheapest_pool_entry(pool: Array) -> String:
	var best := str(pool[0])
	var best_cost := INF
	for entry in pool:
		var cost := _threat_cost_for(str(entry), "")
		if cost < best_cost:
			best_cost = cost
			best = str(entry)
	return best


func _spawn_enemy_at(pool_entry: String, spawn_pos: Vector3, options: Dictionary = {}) -> bool:
	if phase != Phase.PREPARATION or _player == null:
		return false
	if alive_enemy_count() >= max_enemies() and not bool(options.get("ignore_cap", false)):
		return false
	var archetype := str(options.get("archetype", RunEnemy.archetype_for_pool(pool_entry)))
	# Orçamento do diretor: vale para spawn comum, evento (com folga
	# explícita), elite e invocador. Só o Modo Dev ignora (e marca taint).
	if not _budget_room_for(pool_entry, str(options.get("elite_modifier", "")), options):
		return false
	# Caps por arquétipo evitam horda só de atiradores/invocadores/etc.
	if ARCHETYPE_CAPS.has(archetype) and not bool(options.get("ignore_archetype_cap", false)):
		var same := 0
		for enemy in _enemies:
			if is_instance_valid(enemy) and enemy.active and not enemy.dying and enemy.archetype == archetype:
				same += 1
		if same >= int(ARCHETYPE_CAPS[archetype]):
			return false
	var enemy := _obtain_enemy()
	var snap := difficulty_snapshot()
	var accent: Color = terrain.get("theme", {}).get("accent", Color.WHITE)
	enemy.configure(
		pool_entry,
		spawn_pos,
		_player,
		float(snap["hp_multiplier"]),
		float(snap["damage_multiplier"]),
		float(snap["speed_multiplier"]),
		accent,
		options
	)
	enemy.threat_cost = _threat_cost_for(pool_entry, enemy.elite_modifier, enemy.archetype)
	_invalidate_alive_cache()
	if _freeze_timer > 0.0:
		enemy.freeze(_freeze_timer)
	_count(encounters_by_archetype, enemy.archetype)
	if enemy.is_elite:
		_count(elite_encounters_by_modifier, enemy.elite_modifier)
		var text := "★ %s SURGIU!" % enemy.elite_display_name().to_upper()
		_last_elite_announcement = text
		announcement.emit(text, Color(1.0, 0.82, 0.35), 2.2)
	return true


func _pick_pool_entry(pool: Array) -> String:
	# Cada arquétipo entra num ponto da preparação e ganha peso depois;
	# a Floresta 1 apresenta os novos aos poucos, as seguintes misturam tudo.
	var p := progress()
	var weighted: Array = []
	for entry in pool:
		var entry_id := str(entry)
		var archetype := RunEnemy.archetype_for_pool(entry_id)
		var weight := 1.0
		var unlock := float(ARCHETYPE_UNLOCK_PROGRESS.get(archetype, 0.0))
		if p < unlock:
			weight = 0.0
		else:
			match archetype:
				"swift":
					weight = lerpf(0.35, 1.15, clampf(p / 0.35, 0.0, 1.0))
				"tank":
					weight = lerpf(0.25, 0.85, clampf((p - unlock) / 0.45, 0.0, 1.0))
				"shooter":
					weight = lerpf(0.30, 0.80, clampf((p - unlock) / 0.50, 0.0, 1.0))
				"charger":
					weight = lerpf(0.30, 0.90, clampf((p - unlock) / 0.45, 0.0, 1.0))
				"shieldbearer":
					weight = lerpf(0.25, 0.70, clampf((p - unlock) / 0.40, 0.0, 1.0))
				"summoner":
					weight = lerpf(0.18, 0.45, clampf((p - unlock) / 0.35, 0.0, 1.0))
				"bomber":
					weight = lerpf(0.35, 0.95, clampf((p - unlock) / 0.45, 0.0, 1.0))
		# Dominando: dificuldade cresce por composição (papéis especiais),
		# não por quantidade além do orçamento/cap.
		if _adaptation > 1.05 and weight > 0.0:
			weight *= 0.8 if archetype in ["chaser", "swift"] else 1.5
		weighted.append({"id": entry_id, "weight": weight})
	var total := 0.0
	for item in weighted:
		total += float(item["weight"])
	if total <= 0.0:
		return str(pool[0])
	var roll := _rng.randf() * total
	for item in weighted:
		roll -= float(item["weight"])
		if roll <= 0.0:
			return str(item["id"])
	return str(weighted[weighted.size() - 1]["id"])


func _pick_spawn_position() -> Vector3:
	var best := Vector3.INF
	var best_score := -1.0
	for attempt in range(14):
		var angle := _rng.randf() * TAU
		var dist := _rng.randf_range(21.0, 32.0)
		var candidate := _player.global_position + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		candidate.x = clampf(candidate.x, -64.0, 64.0)
		candidate.z = clampf(candidate.z, -64.0, 64.0)
		candidate.y = 0.0
		var player_dist := Vector2(candidate.x - _player.global_position.x, candidate.z - _player.global_position.z).length()
		if player_dist < 16.0:
			continue
		if _is_inside_solid(candidate.x, candidate.z):
			continue
		var score := player_dist + _rng.randf_range(0.0, 4.0)
		if score > best_score:
			best_score = score
			best = candidate
	return best


func _is_inside_solid(x: float, z: float) -> bool:
	var pt := Vector2(x, z)
	for rect in _footprints:
		if rect.has_point(pt):
			return true
	return false


## Separação com grade espacial (célula 4m): só vizinhos das 9 células ao
## redor são comparados, em vez de O(n²) com a horda inteira. A mesma
## passada aplica a aura de velocidade dos invocadores a cada 0,25s.
func _update_separation() -> void:
	# Etapa 31: mesma grade espacial e mesma matemática, mas sem alocar
	# array/dicionário/buckets novos a cada frame físico (~750 µs no cap
	# 80). Buffers são membros reutilizados; chave de célula é int.
	_sep_alive.clear()
	for enemy in _enemies:
		if is_instance_valid(enemy) and enemy.active and not enemy.dying:
			_sep_alive.append(enemy)
	var n := _sep_alive.size()
	if n == 0:
		return
	_sep_positions.resize(n)
	_sep_radii.resize(n)
	_sep_vectors.resize(n)
	for used_key in _sep_used_keys:
		(_sep_grid[used_key] as Array).clear()
	_sep_used_keys.clear()
	var cell_size := 4.0
	for i in range(n):
		var enemy = _sep_alive[i]
		var pos: Vector3 = enemy.global_position
		_sep_positions[i] = pos
		_sep_radii[i] = enemy.radius
		_sep_vectors[i] = Vector3.ZERO
		var key := (floori(pos.x / cell_size) + 512) * 1024 \
			+ (floori(pos.z / cell_size) + 512)
		if not _sep_grid.has(key):
			_sep_grid[key] = []
		var bucket: Array = _sep_grid[key]
		if bucket.is_empty():
			_sep_used_keys.append(key)
		bucket.append(i)
	for i in range(n):
		var pos_a := _sep_positions[i]
		var cell_x := floori(pos_a.x / cell_size)
		var cell_z := floori(pos_a.z / cell_size)
		for cx in range(cell_x - 1, cell_x + 2):
			for cz in range(cell_z - 1, cell_z + 2):
				var neighbor_key := (cx + 512) * 1024 + (cz + 512)
				if not _sep_grid.has(neighbor_key):
					continue
				for j in _sep_grid[neighbor_key]:
					if j <= i:
						continue
					var delta := pos_a - _sep_positions[j]
					delta.y = 0.0
					var min_dist := _sep_radii[i] + _sep_radii[j] + 0.25
					var dist_sq := delta.length_squared()
					if dist_sq > min_dist * min_dist:
						continue
					if dist_sq < 0.0001:
						delta = Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0))
						dist_sq = delta.length_squared()
					var dist := sqrt(dist_sq)
					var push := delta / dist * (min_dist - dist) * 2.4
					_sep_vectors[i] += push
					_sep_vectors[j] -= push
	for i in range(n):
		var sep := _sep_vectors[i]
		if sep.length() > 3.2:
			sep = sep.normalized() * 3.2
		_sep_alive[i].set_separation(sep)
	# Aura do invocador: aliados num raio de 7m ficam mais rápidos.
	_aura_timer -= get_physics_process_delta_time()
	if _aura_timer <= 0.0:
		_aura_timer = 0.25
		for i in range(n):
			if _sep_alive[i].archetype != "summoner":
				continue
			for j in range(n):
				if i == j:
					continue
				if _sep_positions[j].distance_squared_to(_sep_positions[i]) <= 49.0:
					_sep_alive[j].apply_summoner_buff(0.45)


func _obtain_enemy() -> RunEnemy:
	for enemy in _enemy_pool:
		if is_instance_valid(enemy) and not enemy.active:
			return enemy
	var enemy := RunEnemyScene.new() as RunEnemy
	enemy.died.connect(_on_enemy_died)
	enemy.damage_taken.connect(_on_enemy_damage_taken)
	enemy.summon_requested.connect(_on_enemy_summon_requested)
	enemy.projectile_requested.connect(_on_enemy_projectile_requested)
	enemy.exploded.connect(_on_enemy_exploded)
	add_child(enemy)
	_enemies.append(enemy)
	_enemy_pool.append(enemy)
	return enemy


func _on_enemy_damage_taken(_enemy: RunEnemy, amount: float) -> void:
	damage_dealt_to_enemies += maxf(0.0, amount)


func _on_enemy_died(enemy: RunEnemy) -> void:
	_invalidate_alive_cache()
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "enemy_death", 0.72 if enemy.is_elite else randf_range(0.92, 1.12))
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null:
		polish.call("burst", enemy.global_position + Vector3.UP * 0.8,
			Color(1.0, 0.82, 0.30) if enemy.is_elite else Color(0.55, 1.0, 0.65),
			1.5 if enemy.is_elite else 0.8)
		if enemy.is_elite:
			polish.call("hitstop", 0.055, 0.08)
			polish.call("shake", 0.28)
	if enemy.death_awards:
		var build := get_tree().get_first_node_in_group("run_build")
		if build != null and build.has_method("on_enemy_killed"):
			build.call("on_enemy_killed", enemy.global_position)
		kills += 1
		_kill_timestamps.append(elapsed)
		_last_kill_elapsed = elapsed
		_count(kills_by_archetype, enemy.archetype)
		if enemy.is_elite:
			_count(elite_kills_by_modifier, enemy.elite_modifier)
		_drop_xp(enemy.xp_value, enemy.global_position)
		if enemy.event_id != "" and not active_event.is_empty() and enemy.event_id == str(active_event.get("id", "")):
			_event_kills += 1
			if str(active_event.get("id", "")) == "hunt" and enemy.is_elite:
				_complete_event(true)
			elif str(active_event.get("id", "")) == "swarm" and _event_kills >= int(active_event.get("goal", 12)):
				_complete_event(true)
		if enemy.is_elite:
			elites_defeated += 1
			item_bonus_coins += 18
			_maybe_queue_amulet_offer("elite")
			if drop_common_choice(enemy.global_position, "elite"):
				announcement.emit("ELITE DERROTADO! +18 moedas — escolha 1 item comum", Color(1.0, 0.82, 0.35), 2.4)
			else:
				drop_item(_random_item_id(), enemy.global_position)
				announcement.emit("ELITE DERROTADO! +18 moedas e um item", Color(1.0, 0.82, 0.35), 2.0)
		else:
			var drop_chance := 0.010
			if enemy.archetype in ["tank", "shieldbearer", "summoner"]:
				drop_chance = 0.025
			elif enemy.archetype in ["shooter", "charger", "bomber"]:
				drop_chance = 0.016
			if phase == Phase.PREPARATION and _rng.randf() < drop_chance:
				# Drop raro da horda: às vezes vira item comum (cap+cooldown).
				if elapsed >= _next_horde_common_at and _rng.randf() < 0.45 \
						and drop_common_item(
							str(CommonItemCatalogScript.draw("comum", _rng).get("id", "")),
							enemy.global_position, "horde"):
					_next_horde_common_at = elapsed + COMMON_HORDE_COOLDOWN
				else:
					drop_item(_random_item_id(), enemy.global_position)
	_update_objectives()
	stats_changed.emit()


func _on_enemy_summon_requested(enemy: RunEnemy, count: int) -> void:
	if phase != Phase.PREPARATION or not enemy.active or enemy.dying:
		return
	var owned := 0
	for other in _enemies:
		if is_instance_valid(other) and other.active and not other.dying and other.summoner_owner_id == enemy.get_instance_id():
			owned += 1
	var to_spawn := mini(count, maxi(0, 3 - owned))
	for i in range(to_spawn):
		var angle := _rng.randf() * TAU
		var pos := enemy.global_position + Vector3(cos(angle) * 2.2, 0.0, sin(angle) * 2.2)
		_spawn_enemy_at("forest_slime", pos, {
			"archetype": "chaser",
			"summoner_owner_id": enemy.get_instance_id(),
			"event_id": enemy.event_id,
		})


func _on_enemy_projectile_requested(_enemy: RunEnemy, from_pos: Vector3, target_pos: Vector3, damage: float) -> void:
	if phase != Phase.PREPARATION:
		return
	var projectile := _obtain_projectile()
	projectile.configure(from_pos, target_pos, _player, damage, 16.0)
	if _freeze_timer > 0.0:
		projectile.freeze(_freeze_timer)


func _on_enemy_exploded(_enemy: RunEnemy, center: Vector3, radius: float, damage: float, _self_destruct: bool) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var flat := Vector2(center.x - _player.global_position.x, center.z - _player.global_position.z)
	# Pular alto/dash escapam: altura conta e take_damage respeita invulnerabilidade.
	if flat.length() <= radius and _player.global_position.y <= 2.1 and _player.has_method("take_damage"):
		_player.call("take_damage", damage, center)


func _obtain_projectile() -> EnemyProjectile:
	for projectile in _projectile_pool:
		if is_instance_valid(projectile) and not projectile.active:
			return projectile
	var projectile := EnemyProjectileScene.new() as EnemyProjectile
	add_child(projectile)
	_projectiles.append(projectile)
	_projectile_pool.append(projectile)
	return projectile



func _drop_xp(value: int, pos: Vector3) -> void:
	var cap := int(terrain.get("max_xp_gems", 180))
	if active_gem_count() >= cap:
		# Mescla na gema ativa mais próxima para não explodir nós.
		var nearest: XpGem = null
		var best := INF
		for gem in _gems:
			if is_instance_valid(gem) and gem.active:
				var d: float = gem.global_position.distance_squared_to(pos)
				if d < best:
					best = d
					nearest = gem
		if nearest != null:
			nearest.add_value(value)
			return
	var gem := _obtain_gem()
	gem.configure(value, pos, _player, (float(terrain.get("xp_magnet_radius", 7.5)) + xp_magnet_bonus) * xp_magnet_multiplier)


func _obtain_gem() -> XpGem:
	for gem in _gem_pool:
		if is_instance_valid(gem) and not gem.active:
			return gem
	var gem := XpGemScene.new() as XpGem
	gem.collected.connect(_on_gem_collected)
	add_child(gem)
	_gems.append(gem)
	_gem_pool.append(gem)
	return gem


func _on_gem_collected(gem: XpGem) -> void:
	gems_collected += 1
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "xp", clampf(0.92 + float(gem.value) * 0.025, 0.92, 1.35))
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null and _player != null:
		polish.call("burst", _player.global_position + Vector3.UP * 1.0, Color(0.45, 1.0, 0.55), 0.45)
	if not active_event.is_empty() and str(active_event.get("id", "")) == "gem_rain":
		_event_gems_collected += 1
		if _event_gems_collected >= int(active_event.get("goal", 8)):
			_complete_event(true)
	_update_objectives()
	var build := get_tree().get_first_node_in_group("run_build")
	if build != null and build.has_method("on_xp_gem_collected"):
		build.call("on_xp_gem_collected")
	add_xp(gem.value)


func _clear_field() -> void:
	_invalidate_alive_cache()
	for enemy in _enemies:
		if is_instance_valid(enemy):
			enemy.deactivate()
	for gem in _gems:
		if is_instance_valid(gem):
			gem.deactivate()
	for projectile in _projectiles:
		if is_instance_valid(projectile):
			projectile.deactivate()
	for item in _items:
		if is_instance_valid(item):
			item.deactivate()
	for pickup in _common_items:
		if is_instance_valid(pickup):
			pickup.deactivate()
	active_event = {}



# ------------------------------------------------- objetivos secundários (item 12)
func _reset_objectives() -> void:
	objective_states.clear()
	for objective in terrain.get("secondary_objectives", []):
		if objective is Dictionary:
			var state: Dictionary = objective.duplicate(true)
			state["progress"] = 0.0
			state["completed"] = false
			state["failed"] = false
			objective_states.append(state)


func objective_progress_for(objective: Dictionary) -> float:
	match str(objective.get("type", "")):
		"elites": return float(elites_defeated - int(_objective_baseline.get("elites", 0)))
		"events": return float(events_completed - int(_objective_baseline.get("events", 0)))
		"gems": return float(gems_collected - int(_objective_baseline.get("gems", 0)))
		"kills": return float(kills - int(_objective_baseline.get("kills", 0)))
		"items": return float(items_collected - int(_objective_baseline.get("items", 0)))
		"level": return float(level - int(_objective_baseline.get("level", 1)) + 1)
		"hazard_seconds": return hazard_seconds - float(_objective_baseline.get("hazard_seconds", 0.0))
		"early_summon": return 1.0 if summon_mode == "early" else 0.0
		"no_boss_damage": return 1.0 if phase == Phase.VICTORY and boss_damage_events == 0 else 0.0
	return 0.0


func _update_objectives() -> void:
	for state in objective_states:
		if bool(state.get("completed", false)):
			continue
		var target := maxf(1.0, float(state.get("target", 1)))
		var progress := objective_progress_for(state)
		state["progress"] = minf(progress, target)
		if str(state.get("type", "")) == "no_boss_damage" and boss_damage_events > 0:
			state["failed"] = true
		if progress < target:
			continue
		state["completed"] = true
		objectives_completed += 1
		var reward := int(state.get("reward_coins", 0))
		objective_bonus_coins += reward
		var item_text := ""
		if bool(state.get("reward_item", false)) and phase == Phase.PREPARATION and _player != null:
			var reward_pos := _player.global_position + Vector3(-2.5, 0.0, 0.0)
			if drop_common_item(
					str(CommonItemCatalogScript.draw("comum", _rng).get("id", "")),
					reward_pos, "objective") or drop_item(_random_item_id(), reward_pos):
				item_text = " e um item comum"
		_maybe_queue_amulet_offer("objective")
		announcement.emit(
			"✓ Objetivo completo +%d moedas%s" % [reward, item_text],
			Color(0.55, 1.0, 0.72), 2.2
		)
		var audio := get_node_or_null("/root/AudioManager")
		if audio != null:
			audio.call("play_sfx", "choice", 1.12)


func objective_status_text() -> String:
	if objective_states.is_empty():
		return ""
	var lines: Array[String] = ["Objetivos secundários (opcionais):"]
	for state in objective_states:
		var target := float(state.get("target", 1))
		var progress := float(state.get("progress", 0.0))
		var progress_text := "%d/%d" % [int(floor(progress)), int(target)]
		if str(state.get("type", "")) == "hazard_seconds":
			progress_text = "%ds/%ds" % [int(floor(progress)), int(target)]
		var mark := "✓" if bool(state.get("completed", false)) else ("✗" if bool(state.get("failed", false)) else "○")
		lines.append("%s %s (%s) +%d" % [mark, str(state.get("label", "Objetivo")), progress_text, int(state.get("reward_coins", 0))])
	return "\n".join(lines)


func objective_result_data() -> Array:
	var result: Array = []
	for state in objective_states:
		result.append({
			"id": str(state.get("id", "")),
			"label": str(state.get("label", "")),
			"type": str(state.get("type", "")),
			"target": float(state.get("target", 1)),
			"progress": float(state.get("progress", 0.0)),
			"completed": bool(state.get("completed", false)),
			"failed": bool(state.get("failed", false)),
			"reward_coins": int(state.get("reward_coins", 0)),
		})
	return result


func note_hazard_seconds(delta: float) -> void:
	if phase in [Phase.DEFEATED, Phase.VICTORY]:
		return
	hazard_seconds += maxf(0.0, delta)
	_update_objectives()


func note_player_damaged() -> void:
	if phase in [Phase.TRANSITION, Phase.BOSS]:
		boss_damage_events += 1
		_update_objectives()
		stats_changed.emit()


## DevMode: completa o próximo objetivo. Marca a run como debug para não
## farmar recompensa de objetivo pelo F1.
func dev_complete_objective() -> bool:
	for state in objective_states:
		if bool(state.get("completed", false)):
			continue
		dev_objective_used = true
		mark_dev_taint("objetivo completado pelo Modo Dev")
		state["progress"] = float(state.get("target", 1))
		# Força a fonte correspondente quando ela é um contador simples.
		match str(state.get("type", "")):
			"elites": elites_defeated = maxi(elites_defeated, int(state.get("target", 1)))
			"events": events_completed = maxi(events_completed, int(state.get("target", 1)))
			"gems": gems_collected = maxi(gems_collected, int(state.get("target", 1)))
			"kills": kills = maxi(kills, int(state.get("target", 1)))
			"items": items_collected = maxi(items_collected, int(state.get("target", 1)))
			"level": level = maxi(level, int(state.get("target", 1)))
			"hazard_seconds": hazard_seconds = maxf(hazard_seconds, float(state.get("target", 1)))
			"early_summon":
				if summon_mode.is_empty():
					summon_mode = "early"
		_update_objectives()
		stats_changed.emit()
		return true
	return false



# ------------------------------------------------ amuletos funcionais (37)
func amulet_offer_cap_segment() -> int:
	if duration_seconds < 150.0:
		return 0
	return 3 if duration_seconds >= 480.0 else 2


func _update_amulet_offers() -> void:
	if phase != Phase.PREPARATION or duration_seconds < 150.0:
		return
	if elapsed >= _next_amulet_offer_at and time_remaining > 45.0:
		if _queue_amulet_offer("altar"):
			_schedule_next_amulet_offer()
		else:
			_next_amulet_offer_at = INF


func _schedule_next_amulet_offer() -> void:
	if amulet_offers_segment >= amulet_offer_cap_segment():
		_next_amulet_offer_at = INF
		return
	var fraction := 0.55 if amulet_offers_segment == 1 else 0.82
	_next_amulet_offer_at = maxf(elapsed + 90.0, duration_seconds * fraction)


func _maybe_queue_amulet_offer(source: String) -> bool:
	# Elite/objetivo/evento antecipam a próxima oferta, mas nunca antes
	# de 60s nem furando intervalo/cap: fonte muda o ritmo, não o total.
	if elapsed < 60.0 or time_remaining <= 45.0:
		return false
	if elapsed - _last_amulet_offer_elapsed < 90.0:
		return false
	if _queue_amulet_offer(source):
		_schedule_next_amulet_offer()
		return true
	return false


func _queue_amulet_offer(source: String) -> bool:
	if phase != Phase.PREPARATION:
		return false
	if amulet_offers_segment >= amulet_offer_cap_segment():
		return false
	if amulet_offers_total >= 6: # teto anti-farm entre segmentos/Endless
		return false
	if not pending_amulet_offers.is_empty():
		return false
	pending_amulet_offers.append(source)
	amulet_offers_total += 1
	amulet_offers_segment += 1
	_count(amulet_offers_by_source, source)
	_last_amulet_offer_elapsed = elapsed
	announcement.emit("◇ ALTAR DE AMULETOS: escolha 1 entre 3 ou recuse", Color(0.95, 0.78, 0.45), 2.8)
	amulet_offer_queued.emit(source)
	stats_changed.emit()
	return true


func consume_amulet_offer() -> String:
	if pending_amulet_offers.is_empty():
		return ""
	return pending_amulet_offers.pop_front()


func amulet_refusal_reward() -> Dictionary:
	var terrain_id := str(terrain.get("id", ""))
	var terrain_index := maxi(0, int(terrain_id.trim_prefix("floresta")) - 1) if terrain_id.begins_with("floresta") else 0
	return {"coins": 25 + terrain_index * 10, "xp": 10 + level * 2}


func grant_amulet_refusal() -> Dictionary:
	var reward := amulet_refusal_reward()
	item_bonus_coins += int(reward["coins"])
	add_xp(int(reward["xp"]))
	announcement.emit("Amuleto recusado: +%d moedas e +%d XP" % [int(reward["coins"]), int(reward["xp"])], Color(0.75, 0.90, 1.0), 2.4)
	stats_changed.emit()
	return reward


# ------------------------------------------------------------- eventos (item 9)
## Eventos de preparação: enxame direcionado, caçada a elite e chuva de
## gemas. Um por vez, nunca nos últimos 35s, recompensa item + moedas bônus.

func start_event(event_id: String, force: bool = false) -> bool:
	if phase != Phase.PREPARATION or _player == null:
		return false
	if not active_event.is_empty() and not force:
		return false
	if not force and time_remaining <= 35.0:
		return false
	_event_kills = 0
	_event_gems_collected = 0
	_event_spawn_timer = 0.0
	match event_id:
		"swarm":
			active_event = {"id": "swarm", "time_left": 20.0, "goal": 12, "angle": _rng.randf() * TAU}
			announcement.emit("EVENTO: ENXAME!", Color(1.0, 0.55, 0.30), 2.2)
		"hunt":
			active_event = {"id": "hunt", "time_left": 45.0, "goal": 1}
			var modifier: String = ELITE_MODIFIER_IDS[_rng.randi_range(0, ELITE_MODIFIER_IDS.size() - 1)]
			var archetypes := ["charger", "shieldbearer", "tank", "chaser"]
			var pos := _pick_spawn_position()
			if pos == Vector3.INF:
				pos = _dev_spawn_position(22.0)
			# Caçada tem folga de orçamento do tamanho de um elite; depois
			# de entrar, ele conta na ameaça e o diretor segura o resto.
			_spawn_enemy_at("forest_slime", pos, {
				"archetype": archetypes[_rng.randi_range(0, archetypes.size() - 1)],
				"elite_modifier": modifier,
				"event_id": "hunt",
				"ignore_archetype_cap": true,
				"budget_allowance": 14.0,
			})
			announcement.emit("EVENTO: CAÇADA!", Color(1.0, 0.82, 0.35), 2.2)
		"gem_rain":
			active_event = {"id": "gem_rain", "time_left": 14.0, "goal": 8}
			announcement.emit("EVENTO: CHUVA DE GEMAS!", Color(0.45, 0.95, 0.75), 2.2)
		_:
			active_event = {}
			return false
	_count(events_started_by_type, event_id)
	event_changed.emit()
	stats_changed.emit()
	return true


func _update_events(delta: float) -> void:
	if active_event.is_empty():
		if elapsed >= _next_event_at and time_remaining > 40.0:
			var ids := ["swarm", "hunt", "gem_rain"]
			start_event(ids[_rng.randi_range(0, ids.size() - 1)])
		return
	active_event["time_left"] = float(active_event.get("time_left", 0.0)) - delta
	_event_spawn_timer -= delta
	var id := str(active_event.get("id", ""))
	if id == "swarm" and _event_spawn_timer <= 0.0:
		_event_spawn_timer = 1.15
		var base_angle := float(active_event.get("angle", 0.0))
		for i in range(3):
			var angle := base_angle + _rng.randf_range(-0.45, 0.45)
			var dist := _rng.randf_range(24.0, 31.0)
			var pos := _player.global_position + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
			pos.x = clampf(pos.x, -64.0, 64.0)
			pos.z = clampf(pos.z, -64.0, 64.0)
			pos.y = 0.0
			if _is_inside_solid(pos.x, pos.z):
				continue
			_spawn_enemy_at("forest_sprite", pos, {
				"archetype": "swift" if i < 2 else "chaser",
				"event_id": "swarm",
				"budget_allowance": 6.0,
			})
	elif id == "gem_rain" and _event_spawn_timer <= 0.0:
		_event_spawn_timer = 0.7
		var angle := _rng.randf() * TAU
		var dist := _rng.randf_range(3.0, 11.0)
		var pos := _player.global_position + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		_drop_xp(2, pos)
	if float(active_event.get("time_left", 0.0)) <= 0.0:
		# Enxame/chuva também completam por sobreviver/coletar o bastante;
		# caçada sem matar o elite falha sem recompensa.
		var completed := false
		if id == "swarm":
			completed = _event_kills >= int(active_event.get("goal", 12))
		elif id == "gem_rain":
			completed = _event_gems_collected >= int(active_event.get("goal", 8))
		_complete_event(completed)
	else:
		stats_changed.emit()


func _complete_event(success: bool) -> void:
	if active_event.is_empty():
		return
	var id := str(active_event.get("id", ""))
	active_event = {}
	var interval := _rng.randf_range(75.0, 105.0)
	if expert_mode:
		interval *= 0.85
	_next_event_at = elapsed + interval
	if success:
		events_completed += 1
		_count(events_completed_by_type, id)
		var coins := 20 if id == "hunt" else 12
		item_bonus_coins += coins
		var event_pos := _player.global_position + Vector3(2.5, 0.0, 0.0)
		var got_common := drop_common_item(
			str(CommonItemCatalogScript.draw("comum", _rng).get("id", "")),
			event_pos, "event")
		if not got_common:
			drop_item(_random_item_id(), event_pos)
		_maybe_queue_amulet_offer("event")
		announcement.emit("EVENTO COMPLETO! +%d moedas e um item comum" % coins, Color(0.55, 1.0, 0.65), 2.4)
	else:
		announcement.emit("Evento encerrado sem recompensa", Color(0.85, 0.85, 0.9), 1.8)
	_update_objectives()
	event_changed.emit()
	stats_changed.emit()


# --------------------------------------------------------------- itens (item 9)
func _random_item_id() -> String:
	# Cura/magnetismo aparecem mais; nova/relógio são os raros fortes.
	var weighted := ["heal", "heal", "magnet", "magnet", "shield", "coins", "nova", "freeze"]
	return weighted[_rng.randi_range(0, weighted.size() - 1)]


func drop_item(item_id: String, pos: Vector3) -> bool:
	if phase != Phase.PREPARATION:
		return false
	if active_item_count() >= MAX_ACTIVE_ITEMS:
		return false
	var item := _obtain_item()
	item.configure(item_id, pos, _player)
	stats_changed.emit()
	return true


func _obtain_item() -> RunItem:
	for item in _item_pool:
		if is_instance_valid(item) and not item.active:
			return item
	var item := RunItemScene.new() as RunItem
	item.collected.connect(_on_item_collected)
	add_child(item)
	_items.append(item)
	_item_pool.append(item)
	return item


func _on_item_collected(item: RunItem) -> void:
	items_collected += 1
	_count(items_by_id, item.item_id)
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "item")
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null and _player != null:
		polish.call("burst", _player.global_position + Vector3.UP * 1.1, Color(0.55, 0.92, 1.0), 1.0)
		polish.call("flash", Color(0.35, 0.85, 1.0), 0.14)
	var id := item.item_id
	var message := ""
	match id:
		"heal":
			var health: Node = _player.get_node_or_null("Health") if _player != null else null
			if health != null and health.has_method("heal"):
				health.call("heal", 30.0)
			message = "ITEM: Coração (+30 HP)"
		"magnet":
			for gem in _gems:
				if is_instance_valid(gem) and gem.active:
					gem.set_magnet_radius(999.0)
			message = "ITEM: Ímã de XP (todas as gemas!)"
		"nova":
			# Forte contra a horda, mas só existe na preparação: não trivializa boss.
			var center := _player.global_position
			for enemy in alive_enemies():
				if enemy.global_position.distance_to(center) <= 11.0:
					enemy.take_damage(90.0, center)
			message = "ITEM: Nova (90 de dano ao redor)"
		"shield":
			var health2: Node = _player.get_node_or_null("Health") if _player != null else null
			if health2 != null and health2.has_method("grant_shield"):
				health2.call("grant_shield", 35.0, 20.0)
			message = "ITEM: Escudo temporário (+35)"
		"freeze":
			_freeze_timer = 3.0
			for enemy in _enemies:
				if is_instance_valid(enemy) and enemy.active:
					enemy.freeze(3.0)
			for projectile in _projectiles:
				if is_instance_valid(projectile) and projectile.active:
					projectile.freeze(3.0)
			message = "ITEM: Relógio (monstros congelados por 3s)"
		"coins":
			item_bonus_coins += 15
			message = "ITEM: Moedas (+15 no resultado)"
	_update_objectives()
	announcement.emit(message, Color(0.65, 0.95, 1.0), 2.0)
	stats_changed.emit()


# ------------------------------------- itens comuns acumuláveis (etapa 30)
func active_common_item_count() -> int:
	var count := 0
	for pickup in _common_items:
		if is_instance_valid(pickup) and pickup.active:
			count += 1
	return count


func common_source_counts() -> Dictionary:
	return _common_source_counts.duplicate(true)


func _common_source_allowed(source: String) -> bool:
	if source == "dev":
		return true
	var cap := int(COMMON_SOURCE_CAPS.get(source, 0))
	return cap > 0 and int(_common_source_counts.get(source, 0)) < cap


func drop_common_item(item_id: String, pos: Vector3, source: String,
		choice_group: int = 0) -> bool:
	if phase != Phase.PREPARATION or _player == null:
		return false
	if not CommonItemCatalogScript.has_item(item_id):
		return false
	if choice_group == 0 and not _common_source_allowed(source):
		return false
	if active_common_item_count() >= MAX_ACTIVE_COMMON_ITEMS:
		return false
	var pickup := _obtain_common_item()
	if not pickup.configure(item_id, pos, _player, source, choice_group):
		return false
	if choice_group == 0:
		_common_source_counts[source] = int(_common_source_counts.get(source, 0)) + 1
	stats_changed.emit()
	return true


## Escolha entre 2 itens distintos (elite/baú): coletar um remove o outro.
func drop_common_choice(pos: Vector3, source: String, rarity: String = "comum") -> bool:
	if phase != Phase.PREPARATION or _player == null:
		return false
	if not _common_source_allowed(source):
		return false
	if active_common_item_count() + 2 > MAX_ACTIVE_COMMON_ITEMS:
		return false
	var first := CommonItemCatalogScript.draw(rarity, _rng)
	var second := CommonItemCatalogScript.draw(
		rarity, _rng, [str(first.get("id", ""))])
	if first.is_empty() or second.is_empty():
		return false
	_choice_group_counter += 1
	var group := _choice_group_counter
	var side := Vector3(1.7, 0.0, 0.0)
	var ok_first := drop_common_item(str(first.get("id", "")), pos - side, source, group)
	var ok_second := drop_common_item(str(second.get("id", "")), pos + side, source, group)
	if ok_first and ok_second:
		_common_source_counts[source] = int(_common_source_counts.get(source, 0)) + 1
		return true
	# Falha parcial: limpa o que entrou para não dar item de graça.
	for pickup in _common_items:
		if is_instance_valid(pickup) and pickup.active and pickup.choice_group == group:
			pickup.deactivate()
	return false


func _obtain_common_item() -> CommonItemPickup:
	for pickup in _common_item_pool:
		if is_instance_valid(pickup) and not pickup.active:
			return pickup
	var pickup := CommonItemPickupScene.new() as CommonItemPickup
	pickup.collected.connect(_on_common_item_collected)
	add_child(pickup)
	_common_items.append(pickup)
	_common_item_pool.append(pickup)
	return pickup


func _on_common_item_collected(pickup: CommonItemPickup) -> void:
	var item_id := pickup.item_id
	var source := pickup.source
	# Escolha: o outro item do grupo some.
	if pickup.choice_group > 0:
		for other in _common_items:
			if other != pickup and is_instance_valid(other) and other.active \
					and other.choice_group == pickup.choice_group:
				other.deactivate()
	var build := get_tree().get_first_node_in_group("run_build")
	var granted := false
	if build != null and build.has_method("grant_common_item"):
		granted = bool(build.call("grant_common_item", item_id, 1, source))
	if not granted:
		return
	common_items_collected += 1
	_count(common_items_by_id, item_id)
	_count(common_items_by_source, source)
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", "item", 1.15)
	var item := CommonItemCatalogScript.get_item(item_id)
	var color: Color = item.get("color", Color.WHITE)
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null and _player != null:
		polish.call("burst", _player.global_position + Vector3.UP * 1.1, color, 1.0)
	var stacks_now := int(build.call("item_count", item_id)) if build != null else 1
	# Toast em fila (banner da arena): nome PT-fonte traduzido na exibição.
	announcement.emit(
		"ITEM COMUM: %s %s ×%d — %s" % [
			str(item.get("icon", "◆")), str(item.get("name_pt", item_id)), stacks_now,
			CommonItemCatalogScript.current_effect_text(item, stacks_now, "pt")],
		color.lightened(0.25), 2.4)
	_update_objectives()
	stats_changed.emit()


## Baú (35% da preparação, escolha entre 2) e altar (70%, 1 item com
## chance de incomum): 1 de cada por segmento, perto mas não em cima do
## jogador. Não spawnam nos últimos segundos nem fora da preparação.
func _update_common_item_sources() -> void:
	if _player == null or duration_seconds < 60.0 or time_remaining <= 25.0:
		return
	var p := progress()
	if not _chest_spawned and p >= CHEST_AT_PROGRESS:
		_chest_spawned = true
		if drop_common_choice(_common_drop_position(13.0), "chest"):
			announcement.emit("BAÚ DE ITENS: escolha 1 item comum", Color(1.0, 0.85, 0.45), 2.6)
	if not _altar_spawned and p >= ALTAR_AT_PROGRESS:
		_altar_spawned = true
		var rarity := "incomum" if _rng.randf() < ALTAR_UNCOMMON_CHANCE else "comum"
		var item := CommonItemCatalogScript.draw(rarity, _rng)
		if drop_common_item(str(item.get("id", "")), _common_drop_position(13.0), "altar"):
			announcement.emit("ALTAR: um item surgiu por perto", Color(0.80, 0.65, 1.0), 2.6)


func _common_drop_position(distance: float) -> Vector3:
	for attempt in range(12):
		var angle := _rng.randf() * TAU
		var pos := _player.global_position + Vector3(
			cos(angle) * distance, 0.0, sin(angle) * distance)
		pos.x = clampf(pos.x, -60.0, 60.0)
		pos.z = clampf(pos.z, -60.0, 60.0)
		pos.y = 0.0
		if not _is_inside_solid(pos.x, pos.z):
			return pos
	return _player.global_position + Vector3(4.0, 0.0, 0.0)
