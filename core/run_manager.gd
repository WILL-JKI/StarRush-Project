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

signal stats_changed
signal phase_changed(phase: String)
signal boss_time_reached
signal boss_warning(seconds_left: int)
signal level_up(new_level: int, pending: int)

const RunEnemyScene := preload("res://enemies/run_enemy.gd")
const XpGemScene := preload("res://pickups/xp_gem.gd")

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
const EARLY_BOSS_HP_BONUS := 0.12
const LEVEL_SCALE_PER_LEVEL := 0.03
const LEVEL_SCALE_MIN := 0.85
const LEVEL_SCALE_MAX := 1.25
## Modo Expert (loja, item 7): horda mais densa/forte, boss +25% HP e
## recompensa +50%. Ativado no hub; a arena lê do save e liga aqui.
const EXPERT_DENSITY_MULTIPLIER := 1.35
const EXPERT_ENEMY_HP_MULTIPLIER := 1.20
const EXPERT_ENEMY_DAMAGE_MULTIPLIER := 1.15
const EXPERT_ENEMY_SPEED_MULTIPLIER := 1.05
const EXPERT_MAX_ENEMIES_BONUS := 20
const EXPERT_BOSS_HP_SCALE := 1.25
const EXPERT_REWARD_BONUS_FRACTION := 0.5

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
var _enemies: Array = []
var _enemy_pool: Array = []
var _gems: Array = []
var _gem_pool: Array = []
var _started: bool = false
var _last_warning_second: int = -1
## Como o boss foi chamado: "timer", "early" (legítimo) ou "dev" (debug).
var summon_mode: String = ""
var expert_mode: bool = false
var preparation_elapsed_at_boss: float = 0.0
var preparation_remaining_at_boss: float = 0.0


func _ready() -> void:
	add_to_group("run_manager")
	_rng.randomize()


func setup(terrain_config: Dictionary, player: Node3D, solid_footprints: Array[Rect2]) -> void:
	terrain = terrain_config
	_player = player
	_footprints = solid_footprints.duplicate()


func start_run() -> void:
	_clear_field()
	phase = Phase.PREPARATION
	duration_seconds = float(maxi(10, int(terrain.get("duration_seconds", 300))))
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
	_started = true
	_last_warning_second = -1
	summon_mode = ""
	preparation_elapsed_at_boss = 0.0
	preparation_remaining_at_boss = duration_seconds
	phase_changed.emit(phase_name())
	stats_changed.emit()


func restart_run() -> void:
	start_run()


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


func progress() -> float:
	if duration_seconds <= 0.0:
		return 1.0
	return clampf(elapsed / duration_seconds, 0.0, 1.0)


func alive_enemy_count() -> int:
	var count := 0
	for enemy in _enemies:
		if is_instance_valid(enemy) and enemy.active and not enemy.dying:
			count += 1
	return count


func active_gem_count() -> int:
	var count := 0
	for gem in _gems:
		if is_instance_valid(gem) and gem.active:
			count += 1
	return count


func max_enemies() -> int:
	var cap := int(terrain.get("max_enemies", 90))
	if expert_mode:
		cap += EXPERT_MAX_ENEMIES_BONUS
	return cap


## Curva de dificuldade exposta para HUD/debug/testes.
func difficulty_snapshot() -> Dictionary:
	var p := progress()
	var density := float(terrain.get("enemy_density", 1.0))
	if expert_mode:
		density *= EXPERT_DENSITY_MULTIPLIER
	return {
		"progress": p,
		"expert_mode": expert_mode,
		"spawn_interval": lerpf(1.15, 0.30, pow(p, 0.85)) / maxf(0.35, density),
		"spawn_batch": 1 + int(floor(p * 3.0)),
		"hp_multiplier": float(terrain.get("enemy_hp_multiplier", 1.0)) * (1.0 + 1.9 * pow(p, 1.15)) * (EXPERT_ENEMY_HP_MULTIPLIER if expert_mode else 1.0),
		"damage_multiplier": float(terrain.get("enemy_damage_multiplier", 1.0)) * (1.0 + 0.75 * p) * (EXPERT_ENEMY_DAMAGE_MULTIPLIER if expert_mode else 1.0),
		"speed_multiplier": float(terrain.get("enemy_speed_multiplier", 1.0)) * (1.0 + 0.28 * p) * (EXPERT_ENEMY_SPEED_MULTIPLIER if expert_mode else 1.0),
		"max_enemies": max_enemies(),
		"alive": alive_enemy_count(),
	}


static func xp_required_for_level(for_level: int) -> int:
	var l := maxi(1, for_level)
	return 5 + (l - 1) * 4 + int(floor(pow(float(l - 1), 1.55)))


func add_xp(amount: int) -> void:
	if amount <= 0 or phase == Phase.DEFEATED:
		return
	var scaled := float(amount) * maxf(0.0, xp_gain_multiplier) + _xp_fraction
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
	stats_changed.emit()


func set_xp_modifiers(gain_multiplier: float, magnet_bonus: float) -> void:
	xp_gain_multiplier = maxf(0.0, gain_multiplier)
	xp_magnet_bonus = maxf(0.0, magnet_bonus)
	var radius := float(terrain.get("xp_magnet_radius", 7.5)) + xp_magnet_bonus
	for gem in _gems:
		if is_instance_valid(gem) and gem.active:
			gem.set_magnet_radius(radius)


func dev_grant_level_up() -> void:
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
	phase_changed.emit(phase_name())
	stats_changed.emit()


func mark_boss_defeated() -> void:
	if phase == Phase.VICTORY:
		return
	phase = Phase.VICTORY
	phase_changed.emit(phase_name())
	stats_changed.emit()


## Spawn imediato de DEBUG (DevMode): não concede bônus de invocação
## antecipada nem escala extra; o resultado registra summon_mode = "dev".
func summon_boss_now() -> void:
	if phase != Phase.PREPARATION:
		return
	_begin_transition("dev")


## Prévia da invocação antecipada legítima para HUD/confirmação.
func early_summon_preview() -> Dictionary:
	var remaining_fraction := 0.0
	if duration_seconds > 0.0:
		remaining_fraction = clampf(time_remaining / duration_seconds, 0.0, 1.0)
	var base_reward := int(terrain.get("base_reward_coins", 100))
	return {
		"available": phase == Phase.PREPARATION and elapsed >= EARLY_SUMMON_MIN_ELAPSED,
		"seconds_until_available": maxf(0.0, EARLY_SUMMON_MIN_ELAPSED - elapsed),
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
	var expected := int(terrain.get("expected_level", 7))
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
		"combined_scale": level_scale * early_scale * expert_scale,
	}


## Recompensa em moedas permanentes (creditada uma vez pelo save).
## Vitória: base do terreno + bônus de invocação antecipada.
## Derrota: parcial de 15% a 50% da base conforme o avanço (tempo de
## preparação ou HP removido do boss). Modo Expert soma +50% sobre o
## subtotal. run_coins do fallback de level up soma por fora, na arena.
func calculate_reward(victory: bool, boss_hp_fraction: float = 1.0) -> Dictionary:
	var base_reward := int(terrain.get("base_reward_coins", 100))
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
	var subtotal := base_coins + bonus
	var expert_bonus := int(round(float(subtotal) * EXPERT_REWARD_BONUS_FRACTION)) if expert_mode else 0
	return {
		"base_coins": base_coins,
		"bonus_coins": bonus,
		"expert_bonus_coins": expert_bonus,
		"total_coins": subtotal + expert_bonus,
	}


func dev_set_time_remaining(seconds: float) -> void:
	if phase != Phase.PREPARATION:
		return
	time_remaining = clampf(seconds, 0.0, duration_seconds)
	elapsed = duration_seconds - time_remaining
	stats_changed.emit()
	if time_remaining <= 0.0:
		_begin_transition("dev")


func dev_clear_enemies() -> int:
	var cleared := 0
	for enemy in _enemies:
		if is_instance_valid(enemy) and enemy.active and not enemy.dying:
			enemy.deactivate()
			cleared += 1
	stats_changed.emit()
	return cleared


func dev_spawn_enemies(count: int) -> int:
	var spawned := 0
	for i in range(count):
		if _spawn_one_enemy():
			spawned += 1
	stats_changed.emit()
	return spawned


func _physics_process(delta: float) -> void:
	if not _started or phase == Phase.DEFEATED:
		return
	if phase == Phase.PREPARATION:
		elapsed += delta
		time_remaining = maxf(0.0, duration_seconds - elapsed)
		_spawn_timer -= delta
		if _spawn_timer <= 0.0:
			var snap := difficulty_snapshot()
			_spawn_timer = float(snap["spawn_interval"])
			for i in range(int(snap["spawn_batch"])):
				_spawn_one_enemy()
			stats_changed.emit()
		if time_remaining <= float(WARNING_SECONDS) and time_remaining > 0.0:
			var seconds_left := int(ceil(time_remaining))
			if seconds_left != _last_warning_second:
				_last_warning_second = seconds_left
				boss_warning.emit(seconds_left)
		if time_remaining <= 0.0:
			_begin_transition("timer")
	_update_separation()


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
	for enemy in _enemies:
		if is_instance_valid(enemy) and enemy.active:
			enemy.deactivate()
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


func _spawn_one_enemy() -> bool:
	if phase != Phase.PREPARATION or _player == null:
		return false
	if alive_enemy_count() >= max_enemies():
		return false
	var pool: Array = terrain.get("enemy_pool", [])
	if pool.is_empty():
		pool = ["forest_slime"]
	var pool_entry := _pick_pool_entry(pool)
	var spawn_pos := _pick_spawn_position()
	if spawn_pos == Vector3.INF:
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
		accent
	)
	return true


func _pick_pool_entry(pool: Array) -> String:
	# Arquétipos pesados/rápidos entram conforme a preparação avança.
	var p := progress()
	var weighted: Array = []
	for entry in pool:
		var entry_id := str(entry)
		var archetype := RunEnemy.archetype_for_pool(entry_id)
		var weight := 1.0
		if archetype == "swift":
			weight = lerpf(0.15, 1.15, clampf(p / 0.35, 0.0, 1.0))
		elif archetype == "tank":
			weight = lerpf(0.0, 0.85, clampf((p - 0.30) / 0.45, 0.0, 1.0))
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
		var dist := _rng.randf_range(25.0, 39.0)
		var candidate := _player.global_position + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
		candidate.x = clampf(candidate.x, -64.0, 64.0)
		candidate.z = clampf(candidate.z, -64.0, 64.0)
		candidate.y = 0.0
		var player_dist := Vector2(candidate.x - _player.global_position.x, candidate.z - _player.global_position.z).length()
		if player_dist < 17.0:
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


func _update_separation() -> void:
	var alive: Array = []
	for enemy in _enemies:
		if is_instance_valid(enemy) and enemy.active and not enemy.dying:
			alive.append(enemy)
	var n := alive.size()
	if n == 0:
		return
	var separations: Array[Vector3] = []
	separations.resize(n)
	for i in range(n):
		separations[i] = Vector3.ZERO
	for i in range(n):
		var a = alive[i]
		for j in range(i + 1, n):
			var b = alive[j]
			var delta: Vector3 = a.global_position - b.global_position
			delta.y = 0.0
			var min_dist: float = a.radius + b.radius + 0.25
			var dist_sq := delta.length_squared()
			if dist_sq > min_dist * min_dist:
				continue
			if dist_sq < 0.0001:
				delta = Vector3(_rng.randf_range(-1.0, 1.0), 0.0, _rng.randf_range(-1.0, 1.0))
				dist_sq = delta.length_squared()
			var dist := sqrt(dist_sq)
			var push := delta / dist * (min_dist - dist) * 2.4
			separations[i] += push
			separations[j] -= push
	for i in range(n):
		var sep := separations[i]
		if sep.length() > 3.2:
			sep = sep.normalized() * 3.2
		alive[i].set_separation(sep)


func _obtain_enemy() -> RunEnemy:
	for enemy in _enemy_pool:
		if is_instance_valid(enemy) and not enemy.active:
			return enemy
	var enemy := RunEnemyScene.new() as RunEnemy
	enemy.died.connect(_on_enemy_died)
	add_child(enemy)
	_enemies.append(enemy)
	_enemy_pool.append(enemy)
	return enemy


func _on_enemy_died(enemy: RunEnemy) -> void:
	kills += 1
	_drop_xp(enemy.xp_value, enemy.global_position)
	stats_changed.emit()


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
	gem.configure(value, pos, _player, float(terrain.get("xp_magnet_radius", 7.5)) + xp_magnet_bonus)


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
	add_xp(gem.value)


func _clear_field() -> void:
	for enemy in _enemies:
		if is_instance_valid(enemy):
			enemy.deactivate()
	for gem in _gems:
		if is_instance_valid(gem):
			gem.deactivate()
