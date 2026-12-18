extends Node3D
class_name SummoningWhip

## Chicote de Invocação (etapa 32): primeira arma/classe de design jogável.
##
## Vive como filho top-level do PlayerWeapon: no hub funciona com stats
## base (2 espíritos, marca, Chamado) e na run o RunBuild alimenta stats
## (dano/cadência/duração/área/magnetismo/itens) e o caminho da run.
## Invocações são procedurais, pooled (6 espíritos + 1 Guardião criados
## uma vez, sem colisão: não bloqueiam jogador nem projéteis) e com IA
## simples escalonada: varredura de alvos a cada 0,12s, retarget por
## invocação a cada ~0,15s, sem raycast por frame (cobertura só no
## ataque). Sem Marca do Condutor o dano/ritmo caem muito — a classe
## não joga sozinha; o jogador precisa entrar no alcance médio, marcar
## e renovar a ordem. Números e caps em docs/SUMMONING_WHIP.md.

signal special_used
signal path_changed(path: String)

const WEAPON_ID := "summoning_whip"
const PATH_PACK := "pack"
const PATH_GUARDIAN := "guardian"
const PATH_CHOICE_LEVEL := 5

# --- Chicote (ataque principal) ---
const WHIP_DAMAGE := 14.0
const WHIP_COOLDOWN := 0.42
const WHIP_RANGE := 9.0
const WHIP_HALF_ANGLE_DEG := 55.0
const WHIP_MAX_TARGETS := 10
const MARK_DURATION := 5.0
const MARK_MAX := 16
const MARK_VISUAL_POOL := 12

# --- Espíritos (Matilha) ---
const SUMMON_DAMAGE := 48.0
const SUMMON_INTERVAL := 0.85
const SUMMON_ATTACK_RANGE := 2.35
const SUMMON_SPEED := 9.6
const UNMARKED_DAMAGE_FACTOR := 0.40
const UNMARKED_INTERVAL_FACTOR := 1.70
const PACK_MAX := 6
## Clone Imperfeito pode passar do teto normal em +1 (pool tem 7).
## Fator por espírito conforme a matilha cresce (total não explode linear).
const PACK_DAMAGE_FACTOR := {2: 1.0, 3: 0.80, 4: 0.62, 5: 0.56, 6: 0.50}
const PACK_SPLASH_LEVEL := 9
const PACK_SPLASH_FACTOR := 0.35
const PACK_SPLASH_RADIUS := 2.6

# --- Guardião ---
const GUARDIAN_DAMAGE := 105.0
const GUARDIAN_INTERVAL := 1.15
const GUARDIAN_ATTACK_RANGE := 3.4
const GUARDIAN_SPEED := 7.6
const GUARDIAN_HP_BASE := 420.0
const GUARDIAN_HP_PER_LEVEL := 25.0
const GUARDIAN_TAUNT_RADIUS := 12.0
const GUARDIAN_RESPAWN_SECONDS := 9.0
const GUARDIAN_LEAP_DAMAGE := 150.0
const GUARDIAN_LEAP_RADIUS := 4.2
const GUARDIAN_LEAP_COOLDOWN := 6.5

# --- Especial: Chamado ---
const SPECIAL_COOLDOWN := 16.0
const SPECIAL_COORDINATED_SECONDS := 3.5
const SPECIAL_DAMAGE_FACTOR := 1.20
const SPECIAL_INTERVAL_FACTOR := 0.70
const SPECIAL_FEED_PER_TARGET := 0.25
const SPECIAL_FEED_CAP_PER_SWING := 0.90

var player: CharacterBody3D
var build: Node
var active: bool = false
var path: String = ""
var last_swing_hits: int = 0
var swing_count: int = 0
var swings: int = 0
var marks_applied: int = 0
var special_uses: int = 0

var _stats: Dictionary = {
	"damage_mult": 1.0, "cadence_ratio": 1.0, "duration_mult": 1.0,
	"area_mult": 1.0, "magnet_bonus": 0.0, "projectile_mult": 1.0,
	"ability_cooldown_reduction": 0.0, "extra_projectile_chance": 0.0,
	"guardian_hp_bonus": 0.0, "level": 1,
	"amulet_summon_damage_mult": 1.0, "amulet_summon_interval_mult": 1.0,
	"amulet_clone_spirit": false, "amulet_leash_mult": 1.0,
	"amulet_guardian_defense_mult": 1.0, "amulet_special_cooldown_mult": 1.0,
}
var _level_override: int = 0
var _time: float = 0.0
var _marks: Dictionary = {}
var _primary_key: String = ""
var _summons: Array[Dictionary] = []
var _candidates: Array[Dictionary] = []
var _scan_timer: float = 0.0
var _special_cooldown: float = 0.0
var _coordinated_timer: float = 0.0
var _arc_visual: MeshInstance3D
var _arc_material: StandardMaterial3D
var _arc_timer: float = 0.0
var _lash_visual: MeshInstance3D
var _lash_material: StandardMaterial3D
var _ring_visual: MeshInstance3D
var _ring_material: StandardMaterial3D
var _ring_timer: float = 0.0
var _mark_visuals: Array[Dictionary] = []
var _guardian_label_timer: float = 0.0
var _rng := RandomNumberGenerator.new()


static func pack_count_for_level(level: int) -> int:
	if level >= 13:
		return 6
	if level >= 9:
		return 5
	if level >= PATH_CHOICE_LEVEL:
		return 4
	return 2


static func pack_damage_factor(count: int) -> float:
	return float(PACK_DAMAGE_FACTOR.get(clampi(count, 2, PACK_MAX), 0.50))


## DPS teórico do kit em alvo único (personagem base, sem upgrades).
## Marcado pressupõe chicote acertando e renovando a marca; sem marca só
## os espíritos batem (fraco de propósito). Especial amortizado no CD cheio.
static func kit_dps(for_path: String = "", level: int = 1, marked: bool = true) -> Dictionary:
	var whip := WHIP_DAMAGE / WHIP_COOLDOWN if marked else 0.0
	var bite := 0.0
	var leap := 0.0
	if for_path == PATH_GUARDIAN:
		var growth := 1.0 + minf(0.32, 0.04 * float(maxi(0, level - PATH_CHOICE_LEVEL)))
		bite = GUARDIAN_DAMAGE * growth / GUARDIAN_INTERVAL
		leap = GUARDIAN_LEAP_DAMAGE * growth / GUARDIAN_LEAP_COOLDOWN if marked else 0.0
		if not marked:
			bite *= UNMARKED_DAMAGE_FACTOR / UNMARKED_INTERVAL_FACTOR
	else:
		var count := pack_count_for_level(level) if for_path == PATH_PACK else 2
		bite = SUMMON_DAMAGE / SUMMON_INTERVAL * float(count) * pack_damage_factor(count)
		if not marked:
			bite *= UNMARKED_DAMAGE_FACTOR / UNMARKED_INTERVAL_FACTOR
	var special := 0.0
	if marked:
		var during := SPECIAL_DAMAGE_FACTOR / SPECIAL_INTERVAL_FACTOR
		special = bite * (during - 1.0) * SPECIAL_COORDINATED_SECONDS / SPECIAL_COOLDOWN
	return {
		"whip": whip, "summons": bite, "leap": leap, "special": special,
		"total": whip + bite + leap + special,
	}


func _ready() -> void:
	top_level = true
	add_to_group("summoning_whip")
	_rng.randomize()
	if player == null:
		player = get_parent().get_parent() as CharacterBody3D \
			if get_parent() != null else null
	_build_pool()
	_build_arc_visuals()
	set_active(false)


func setup(owner_player: CharacterBody3D) -> void:
	player = owner_player


## Stats efetivos vindos do RunBuild (hub usa os defaults base).
func configure_stats(stats: Dictionary, owner_build: Node = null) -> void:
	for key in stats:
		_stats[key] = stats[key]
	if owner_build != null:
		build = owner_build
	_refresh_guardian_max_hp(false)


func set_active(value: bool) -> void:
	active = value
	if not active:
		clear_marks()
		_coordinated_timer = 0.0
		for entry in _summons:
			entry["alive"] = false
			(entry["node"] as Node3D).visible = false
		_clear_taunt()
		if _arc_visual != null:
			_arc_visual.visible = false
			_lash_visual.visible = false
	else:
		_sync_desired_summons(true)


func is_active() -> bool:
	return active


func run_level() -> int:
	if _level_override > 0:
		return _level_override
	if build != null and is_instance_valid(build) and build.has_method("run_level"):
		return maxi(1, int(build.call("run_level")))
	return maxi(1, int(_stats.get("level", 1)))


## Escolha de caminho: irreversível na run (reset limpa). Retorna false
## se já havia caminho ou id inválido.
func set_path(new_path: String) -> bool:
	if new_path not in [PATH_PACK, PATH_GUARDIAN]:
		return false
	if not path.is_empty() and path != new_path:
		return false
	if path == new_path:
		return true
	path = new_path
	_sync_desired_summons(true)
	_refresh_guardian_max_hp(true)
	path_changed.emit(path)
	return true


## DevMode/smoke: força caminho e nível de teste (taint é do chamador).
func dev_force_path(new_path: String, test_level: int = 13) -> bool:
	_level_override = maxi(1, test_level)
	path = ""
	var ok := set_path(new_path)
	_sync_desired_summons(true)
	return ok


func desired_summon_count() -> int:
	if not active:
		return 0
	if path == PATH_GUARDIAN:
		return 1
	var base_count := pack_count_for_level(run_level()) if path == PATH_PACK else 2
	if bool(_stats.get("amulet_clone_spirit", false)):
		base_count += 1
	return mini(7, base_count)


func _desired_summon_count_legacy() -> int:
	if not active:
		return 0
	if path == PATH_GUARDIAN:
		return 1
	if path == PATH_PACK:
		return pack_count_for_level(run_level())
	return 2


func active_summon_count() -> int:
	var count := 0
	for entry in _summons:
		if bool(entry.get("alive", false)):
			count += 1
	return count


func pool_size() -> int:
	return _summons.size()


func mark_count() -> int:
	return _marks.size()


func primary_mark_remaining() -> float:
	if _primary_key.is_empty() or not _marks.has(_primary_key):
		return 0.0
	return maxf(0.0, float(_marks[_primary_key].get("expires", 0.0)) - _time)


func has_primary_mark() -> bool:
	return primary_mark_remaining() > 0.0 \
		and _mark_target_valid(_marks.get(_primary_key, {}))


func special_max_cooldown() -> float:
	var reduction := clampf(float(_stats.get("ability_cooldown_reduction", 0.0)), 0.0, 0.35)
	return SPECIAL_COOLDOWN * (1.0 - reduction) * clampf(float(_stats.get("amulet_special_cooldown_mult", 1.0)), 0.35, 1.0)


func set_special_cooldown(value: float) -> void:
	_special_cooldown = clampf(value, 0.0, SPECIAL_COOLDOWN)


func special_cooldown_remaining() -> float:
	return maxf(0.0, _special_cooldown)


func guardian_state() -> Dictionary:
	var entry := _guardian_entry()
	if entry.is_empty():
		return {}
	return {
		"alive": bool(entry.get("alive", false)),
		"hp": float(entry.get("hp", 0.0)),
		"max_hp": float(entry.get("max_hp", 1.0)),
		"respawn": float(entry.get("respawn_timer", 0.0)),
	}


func hud_status() -> Dictionary:
	var guardian := guardian_state()
	return {
		"active": active,
		"path": path,
		"level": run_level(),
		"count": active_summon_count(),
		"desired": desired_summon_count(),
		"marks": mark_count(),
		"mark_remaining": primary_mark_remaining(),
		"special_remaining": special_cooldown_remaining(),
		"special_max": special_max_cooldown(),
		"coordinated": _coordinated_timer > 0.0,
		"guardian_hp": float(guardian.get("hp", 0.0)),
		"guardian_max_hp": float(guardian.get("max_hp", 0.0)),
		"guardian_respawn": float(guardian.get("respawn", 0.0)),
		"path_choice_due": active and path.is_empty() \
			and run_level() >= PATH_CHOICE_LEVEL,
	}


func debug_state() -> Dictionary:
	var status := hud_status()
	status["pool"] = pool_size()
	status["swings"] = swings
	status["last_swing_hits"] = last_swing_hits
	status["marks_applied"] = marks_applied
	status["special_uses"] = special_uses
	status["kit_dps_marked"] = kit_dps(path, run_level(), true)
	status["kit_dps_unmarked"] = kit_dps(path, run_level(), false)
	return status


## Reset de run/segmento: caminho limpo só em run nova; entre segmentos
## o caminho persiste e as invocações voltam para perto do jogador.
func reset_run(clear_path: bool = true) -> void:
	clear_marks()
	_special_cooldown = 0.0
	_coordinated_timer = 0.0
	_level_override = 0
	if clear_path:
		path = ""
	for entry in _summons:
		entry["attack_timer"] = randf_range(0.15, 0.45)
		entry["target"] = null
		entry["leap_t"] = -1.0
		entry["respawn_timer"] = 0.0
		if bool(entry.get("guardian", false)):
			_refresh_guardian_max_hp(true)
	_sync_desired_summons(true)
	recall_all(true)


func export_state() -> Dictionary:
	var guardian := guardian_state()
	var ratio := 1.0
	if float(guardian.get("max_hp", 0.0)) > 0.0:
		ratio = clampf(float(guardian["hp"]) / float(guardian["max_hp"]), 0.0, 1.0)
	return {
		"path": path,
		"special_cooldown": _special_cooldown,
		"guardian_hp_ratio": ratio,
	}


func restore_state(state: Dictionary) -> void:
	var saved_path := str(state.get("path", ""))
	if saved_path in [PATH_PACK, PATH_GUARDIAN]:
		path = saved_path
	_special_cooldown = clampf(float(state.get("special_cooldown", 0.0)), 0.0, SPECIAL_COOLDOWN)
	_sync_desired_summons(true)
	_refresh_guardian_max_hp(true)
	var entry := _guardian_entry()
	if not entry.is_empty() and path == PATH_GUARDIAN:
		entry["hp"] = maxf(1.0, float(entry["max_hp"]) \
			* clampf(float(state.get("guardian_hp_ratio", 1.0)), 0.05, 1.0))
	recall_all(true)


func clear_marks() -> void:
	_marks.clear()
	_primary_key = ""
	for visual in _mark_visuals:
		(visual["node"] as Node3D).visible = false
		visual["key"] = ""


## Transição para o boss / troca de segmento: reúne e limpa marcas de
## monstros (o boss ainda não existe; marca nova é decisão do jogador).
func recall_all(teleport: bool = false) -> void:
	if player == null or not is_instance_valid(player):
		return
	for entry in _summons:
		if not bool(entry.get("alive", false)):
			continue
		var node := entry["node"] as Node3D
		var home := _formation_position(int(entry.get("slot", 0)), bool(entry.get("guardian", false)))
		if teleport or node.global_position.distance_to(player.global_position) > 7.0:
			node.global_position = home
		entry["target"] = null
		entry["stuck_time"] = 0.0


# ------------------------------------------------------------------ chicote

## Ataque principal: arco legível na direção da câmera (mira assistida
## leve no gamepad), cobertura respeitada por alvo, marca em todos os
## atingidos e primária no mais central. Retorna nº de alvos atingidos.
func swing(camera: Camera3D, whip_damage: float) -> int:
	last_swing_hits = 0
	swing_count += 1
	if not active or player == null or not is_instance_valid(player) or camera == null:
		return 0
	swings += 1
	var origin := player.global_position + Vector3(0.0, 1.15, 0.0)
	var cam_dir := -camera.global_transform.basis.z
	var aim := Vector3(cam_dir.x, 0.0, cam_dir.z)
	if aim.length_squared() < 0.001:
		aim = Vector3(sin(player.rotation.y), 0.0, cos(player.rotation.y))
	aim = aim.normalized()
	aim = _gamepad_aim_assist(camera, aim)
	var area_mult := clampf(float(_stats.get("area_mult", 1.0)), 1.0, 1.45)
	var range_m := WHIP_RANGE * (1.0 + (area_mult - 1.0) * 0.55)
	var half_angle := deg_to_rad(minf(68.0, WHIP_HALF_ANGLE_DEG * (1.0 + (area_mult - 1.0) * 0.35)))
	_scan_candidates()
	var hits: Array[Dictionary] = []
	for candidate in _candidates:
		var area := candidate["area"] as Area3D
		var target_pos := area.global_position
		var flat := Vector3(target_pos.x - origin.x, 0.0, target_pos.z - origin.z)
		var dist := flat.length()
		if dist > range_m + 0.8 or absf(target_pos.y - origin.y) > 5.5:
			continue
		var angle := 0.0
		if dist > 0.05:
			angle = aim.angle_to(flat / dist)
		if angle > half_angle:
			continue
		if _blocked_by_cover(origin, target_pos + Vector3.UP * 0.3):
			continue
		var hit := candidate.duplicate()
		hit["angle"] = angle
		hit["dist"] = dist
		hits.append(hit)
	hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["angle"]) + float(a["dist"]) * 0.01 \
			< float(b["angle"]) + float(b["dist"]) * 0.01)
	if hits.size() > WHIP_MAX_TARGETS:
		hits.resize(WHIP_MAX_TARGETS)
	_show_arc(origin, aim, range_m, half_angle, hits)
	if hits.is_empty():
		_play_sfx("shoot", 1.45, -8.0)
		return 0
	var feed := 0.0
	for i in range(hits.size()):
		var hit := hits[i]
		var edge := clampf(float(hit["angle"]) / maxf(0.01, half_angle), 0.0, 1.0)
		var damage := whip_damage * (1.0 - 0.35 * edge)
		_apply_mark(hit, i == 0, 1.0)
		_deal_damage(hit["target"], damage, origin, hit.get("segment"))
		feed += SPECIAL_FEED_PER_TARGET
	# Cometa Gêmeo: chance de segunda chicotada no alvo primário.
	var extra_chance := clampf(float(_stats.get("extra_projectile_chance", 0.0)), 0.0, 0.65)
	if extra_chance > 0.0 and _rng.randf() < extra_chance and not hits.is_empty():
		_apply_mark(hits[0], true, 1.0)
		_deal_damage(hits[0]["target"], whip_damage * 0.5, origin, hits[0].get("segment"))
	# Matilha: a marca se espalha para vizinhos do primário (sem dano).
	if path == PATH_PACK and not hits.is_empty():
		_spread_mark_from(hits[0], 2 if run_level() >= 13 else 1)
	_special_cooldown = maxf(0.0, _special_cooldown - minf(SPECIAL_FEED_CAP_PER_SWING, feed))
	last_swing_hits = hits.size()
	_play_sfx("shoot", 1.30, -5.0)
	return hits.size()


func _gamepad_aim_assist(camera: Camera3D, aim: Vector3) -> Vector3:
	var input_manager := get_node_or_null("/root/InputManager")
	var settings := get_node_or_null("/root/GameSettings")
	if input_manager == null or settings == null:
		return aim
	if not bool(input_manager.call("is_gamepad_active")):
		return aim
	var strength := float(settings.call("get_float", "aim_assist"))
	if strength <= 0.001 or player == null:
		return aim
	var cam_dir := -camera.global_transform.basis.z
	var best_dir := Vector3.ZERO
	var best_angle := deg_to_rad(14.0)
	for candidate in _candidates:
		var area := candidate["area"] as Area3D
		var to_target := area.global_position - player.global_position
		to_target.y = 0.0
		var dist := to_target.length()
		if dist < 1.0 or dist > WHIP_RANGE + 2.0:
			continue
		var dir := to_target / dist
		var angle := aim.angle_to(dir)
		if angle < best_angle:
			best_angle = angle
			best_dir = dir
	if best_dir == Vector3.ZERO:
		return aim
	return aim.lerp(best_dir, clampf(strength, 0.0, 1.0) * 0.8).normalized()


func _apply_mark(hit: Dictionary, primary: bool, duration_factor: float) -> void:
	var key := str(hit.get("key", ""))
	if key.is_empty():
		return
	var duration := minf(12.0, MARK_DURATION \
		* clampf(float(_stats.get("duration_mult", 1.0)), 0.35, 2.2)) * duration_factor
	if primary:
		for other_key in _marks:
			_marks[other_key]["primary"] = false
		_primary_key = key
	if not _marks.has(key) and _marks.size() >= MARK_MAX:
		# Expulsa a marca secundária mais antiga; primária nunca sai assim.
		var oldest_key := ""
		var oldest := INF
		for other_key in _marks:
			if other_key == _primary_key:
				continue
			if float(_marks[other_key].get("expires", 0.0)) < oldest:
				oldest = float(_marks[other_key].get("expires", 0.0))
				oldest_key = other_key
		if not oldest_key.is_empty():
			_marks.erase(oldest_key)
	_marks[key] = {
		"target": hit["target"], "segment": hit.get("segment"),
		"area": hit["area"], "expires": _time + duration,
		"primary": primary or key == _primary_key,
		"last_pos": (hit["area"] as Area3D).global_position,
	}
	marks_applied += 1


func _spread_mark_from(source_hit: Dictionary, amount: int) -> void:
	var source_pos := (source_hit["area"] as Area3D).global_position
	var near: Array[Dictionary] = []
	for candidate in _candidates:
		if _marks.has(str(candidate.get("key", ""))):
			continue
		var pos := (candidate["area"] as Area3D).global_position
		var dist := source_pos.distance_to(pos)
		if dist <= 7.5 and not _blocked_by_cover(source_pos + Vector3.UP * 0.3, pos + Vector3.UP * 0.3):
			var entry := candidate.duplicate()
			entry["dist"] = dist
			near.append(entry)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist"]) < float(b["dist"]))
	for i in range(mini(amount, near.size())):
		_apply_mark(near[i], false, 0.6)


# ------------------------------------------------------------------ especial

## Chamado: reúne as invocações, ordena ataque coordenado ao marcado
## (lunge/leap) e concede escudo curto. Sem marca, vira reagrupar+escudo.
func try_special() -> bool:
	if not active or player == null or not is_instance_valid(player):
		return false
	if _special_cooldown > 0.0 or active_summon_count() <= 0:
		return false
	_special_cooldown = special_max_cooldown()
	_coordinated_timer = SPECIAL_COORDINATED_SECONDS \
		* clampf(float(_stats.get("duration_mult", 1.0)), 0.35, 1.4)
	special_uses += 1
	var primary := _primary_mark_data()
	recall_all(false)
	if not primary.is_empty():
		var target_pos := (primary["area"] as Area3D).global_position
		var slot := 0
		for entry in _summons:
			if not bool(entry.get("alive", false)):
				continue
			entry["target"] = primary["target"]
			entry["segment"] = primary.get("segment")
			entry["area"] = primary["area"]
			entry["attack_timer"] = minf(float(entry.get("attack_timer", 0.3)), 0.12)
			if bool(entry.get("guardian", false)):
				_begin_guardian_leap(entry, target_pos, true)
			else:
				var angle := TAU * float(slot) / float(maxi(1, active_summon_count()))
				var ring_pos := target_pos + Vector3(sin(angle), 0.0, cos(angle)) * 1.9
				ring_pos.y = _summon_hover_y(entry)
				(entry["node"] as Node3D).global_position = ring_pos
			slot += 1
	var health := player.get_node_or_null("Health")
	if health != null and health.has_method("grant_shield"):
		var shield := 30.0 if path == PATH_GUARDIAN else 14.0 + 2.0 * float(active_summon_count())
		if primary.is_empty():
			shield += 10.0
		health.call("grant_shield", shield,
			4.0 * clampf(float(_stats.get("duration_mult", 1.0)), 0.35, 1.5))
	_show_ring(player.global_position, Color(0.45, 0.95, 0.85, 0.85))
	_play_sfx("choice", 0.85, -4.0)
	special_used.emit()
	return true


# ------------------------------------------------------------------ tick/IA

func _physics_process(delta: float) -> void:
	if not active or player == null or not is_instance_valid(player):
		return
	_time += delta
	_special_cooldown = maxf(0.0, _special_cooldown - delta)
	_coordinated_timer = maxf(0.0, _coordinated_timer - delta)
	_arc_timer = maxf(0.0, _arc_timer - delta)
	_ring_timer = maxf(0.0, _ring_timer - delta)
	_update_visual_fades()
	_scan_timer -= delta
	if _scan_timer <= 0.0:
		_scan_timer = 0.12
		_scan_candidates()
	_tick_marks()
	_sync_desired_summons(false)
	var ended := _run_ended()
	for entry in _summons:
		_tick_summon(entry, delta, ended)
	_sync_mark_visuals()
	_sync_taunt()


func _run_ended() -> bool:
	if float(player.get("current_hp")) <= 0.0:
		return true
	if build != null and is_instance_valid(build) and build.has_method("run_phase_name"):
		return str(build.call("run_phase_name")) in ["defeated", "victory"]
	return false


func _tick_marks() -> void:
	var expired: Array[String] = []
	for key in _marks:
		var mark: Dictionary = _marks[key]
		var area := mark.get("area") as Area3D
		if area != null and is_instance_valid(area):
			mark["last_pos"] = area.global_position
		if _time >= float(mark.get("expires", 0.0)) or not _mark_target_valid(mark):
			expired.append(key)
	for key in expired:
		var mark: Dictionary = _marks[key]
		var was_primary: bool = key == _primary_key
		var last_pos: Vector3 = mark.get("last_pos", Vector3.ZERO)
		_marks.erase(key)
		if was_primary:
			_primary_key = ""
			# Matilha: primário caiu, a marca pula para o vizinho mais perto.
			if path == PATH_PACK and _time < float(mark.get("expires", 0.0)):
				_spread_mark_from_position(last_pos)


func _spread_mark_from_position(from_pos: Vector3) -> void:
	var best: Dictionary = {}
	var best_dist := 9.0
	for candidate in _candidates:
		if _marks.has(str(candidate.get("key", ""))):
			continue
		var pos := (candidate["area"] as Area3D).global_position
		var dist := from_pos.distance_to(pos)
		if dist < best_dist:
			best_dist = dist
			best = candidate
	if not best.is_empty():
		_apply_mark(best, true, 0.7)


func _mark_target_valid(mark: Dictionary) -> bool:
	if mark.is_empty():
		return false
	var target: Node = mark.get("target")
	var area := mark.get("area") as Area3D
	if target == null or not is_instance_valid(target) or area == null \
			or not is_instance_valid(area) or not area.monitorable:
		return false
	if "active" in target and not bool(target.get("active")):
		return false
	if "dying" in target and bool(target.get("dying")):
		return false
	return true


func _primary_mark_data() -> Dictionary:
	if _primary_key.is_empty():
		return {}
	var mark: Dictionary = _marks.get(_primary_key, {})
	return mark if _mark_target_valid(mark) else {}


func _is_marked_key(key: String) -> bool:
	return _marks.has(key) and _time < float(_marks[key].get("expires", 0.0))


func _scan_candidates() -> void:
	_candidates.clear()
	if not is_inside_tree():
		return
	var seen: Dictionary = {}
	for group_name in ["damageable", "boss_hurtbox"]:
		for node in get_tree().get_nodes_in_group(group_name):
			var area := node as Area3D
			if area == null or not is_instance_valid(area) or not area.monitorable:
				continue
			var target: Node = null
			if area.is_in_group("boss_hurtbox"):
				target = area.get_meta("boss_ref", null)
			elif area.is_in_group("damageable"):
				target = area.get_meta("damageable_ref", null)
			if target == null or not is_instance_valid(target) \
					or not target.has_method("take_damage"):
				continue
			if "active" in target and not bool(target.get("active")):
				continue
			if "dying" in target and bool(target.get("dying")):
				continue
			var segment: Node = area.get_meta("segment_node", null)
			var segment_id := segment.get_instance_id() \
				if segment != null and is_instance_valid(segment) else 0
			var key := "%d:%d" % [target.get_instance_id(), segment_id]
			if seen.has(key):
				continue
			seen[key] = true
			_candidates.append({
				"key": key, "target": target, "segment": segment, "area": area,
			})


func _sync_desired_summons(place_new: bool) -> void:
	if player == null or not is_instance_valid(player):
		return
	var desired := desired_summon_count()
	var pack_slot := 0
	for entry in _summons:
		var guardian := bool(entry.get("guardian", false))
		var should_live := false
		if active:
			if guardian:
				should_live = path == PATH_GUARDIAN \
					and float(entry.get("respawn_timer", 0.0)) <= 0.0
			else:
				should_live = path != PATH_GUARDIAN and pack_slot < desired
				pack_slot += 1
		var node := entry["node"] as Node3D
		if should_live and not bool(entry.get("alive", false)):
			entry["alive"] = true
			node.visible = true
			if place_new or node.global_position.distance_to(player.global_position) > 20.0:
				node.global_position = _formation_position(
					int(entry.get("slot", 0)), guardian)
			if guardian and float(entry.get("hp", 0.0)) <= 0.0:
				_refresh_guardian_max_hp(true)
		elif not should_live and bool(entry.get("alive", false)):
			entry["alive"] = false
			node.visible = false
			entry["target"] = null


func _formation_position(slot: int, guardian: bool) -> Vector3:
	var back := Vector3(sin(player.rotation.y), 0.0, cos(player.rotation.y))
	var side := Vector3(back.z, 0.0, -back.x)
	if guardian:
		return player.global_position - back * 2.6 + side * 2.2
	var angle := TAU * float(slot) / float(maxi(2, desired_summon_count())) + 0.6
	var offset := Vector3(sin(angle), 0.0, cos(angle)) * 2.7
	return player.global_position + offset + Vector3(0.0, 0.85, 0.0)


func _summon_hover_y(entry: Dictionary) -> float:
	return 0.0 if bool(entry.get("guardian", false)) else 0.85


func _leash_radius() -> float:
	return (17.0 + minf(7.0, float(_stats.get("magnet_bonus", 0.0)) * 0.35)) \
		* clampf(float(_stats.get("amulet_leash_mult", 1.0)), 0.35, 1.0)


func _tick_summon(entry: Dictionary, delta: float, ended: bool) -> void:
	var guardian := bool(entry.get("guardian", false))
	if guardian and float(entry.get("respawn_timer", 0.0)) > 0.0:
		entry["respawn_timer"] = maxf(0.0, float(entry["respawn_timer"]) - delta)
		if float(entry["respawn_timer"]) <= 0.0 and path == PATH_GUARDIAN and active:
			_refresh_guardian_max_hp(true)
			entry["alive"] = true
			var node := entry["node"] as Node3D
			node.visible = true
			node.global_position = _formation_position(0, true)
			_show_ring(node.global_position, Color(1.0, 0.75, 0.35, 0.9))
		return
	if not bool(entry.get("alive", false)):
		return
	var node := entry["node"] as Node3D
	entry["attack_timer"] = maxf(0.0, float(entry.get("attack_timer", 0.0)) - delta)
	entry["leap_cooldown"] = maxf(0.0, float(entry.get("leap_cooldown", 0.0)) - delta)
	entry["since_damage"] = float(entry.get("since_damage", 99.0)) + delta
	if guardian:
		_tick_guardian_regen(entry, delta)
	# Salto do Guardião em curso.
	if float(entry.get("leap_t", -1.0)) >= 0.0:
		_tick_guardian_leap(entry, delta)
		return
	# Retarget escalonado.
	entry["retarget_timer"] = float(entry.get("retarget_timer", 0.0)) - delta
	if float(entry["retarget_timer"]) <= 0.0:
		entry["retarget_timer"] = 0.15
		if not ended:
			_retarget(entry)
	if ended:
		entry["target"] = null
	var target_data := _entry_target_data(entry)
	var desired_pos := _formation_position(int(entry.get("slot", 0)), guardian)
	var attack_range := GUARDIAN_ATTACK_RANGE if guardian else SUMMON_ATTACK_RANGE
	var target_pos := Vector3.ZERO
	var dist_to_target := INF
	if not target_data.is_empty():
		target_pos = (target_data["area"] as Area3D).global_position
		var flat := Vector3(target_pos.x - node.global_position.x, 0.0,
			target_pos.z - node.global_position.z)
		dist_to_target = flat.length()
		var slot_angle := TAU * float(int(entry.get("slot", 0))) \
			/ float(maxi(1, desired_summon_count())) + _time * 0.35
		desired_pos = target_pos + Vector3(sin(slot_angle), 0.0, cos(slot_angle)) \
			* (attack_range * 0.72)
		desired_pos.y = _summon_hover_y(entry)
	# Recall de segurança: longe demais do jogador ou preso.
	var dist_to_player := node.global_position.distance_to(player.global_position)
	if dist_to_player > _leash_radius() + 16.0 or dist_to_player > 36.0:
		node.global_position = _formation_position(int(entry.get("slot", 0)), guardian)
		entry["stuck_time"] = 0.0
		return
	var speed := (GUARDIAN_SPEED if guardian else SUMMON_SPEED) \
		* clampf(float(_stats.get("projectile_mult", 1.0)), 1.0, 1.35)
	if _coordinated_timer > 0.0:
		speed *= 1.25
	var before := node.global_position
	var to_desired := desired_pos - node.global_position
	if to_desired.length() > 0.12:
		node.global_position += to_desired.normalized() \
			* minf(to_desired.length(), speed * delta)
	# Bob/hover e orientação.
	var bob := sin(_time * 3.1 + float(int(entry.get("slot", 0))) * 1.7) * 0.09
	if not guardian:
		node.global_position.y = _summon_hover_y(entry) + bob
	else:
		node.global_position.y = 0.0
	var face_pos := target_pos if not target_data.is_empty() else player.global_position
	var face_flat := Vector3(face_pos.x - node.global_position.x, 0.0,
		face_pos.z - node.global_position.z)
	if face_flat.length_squared() > 0.04:
		node.rotation.y = lerp_angle(node.rotation.y,
			atan2(face_flat.x, face_flat.z), minf(1.0, delta * 9.0))
	# Preso: queria andar e quase não andou longe do destino.
	if to_desired.length() > 2.5 \
			and before.distance_to(node.global_position) < speed * delta * 0.25:
		entry["stuck_time"] = float(entry.get("stuck_time", 0.0)) + delta
		if float(entry["stuck_time"]) > 1.2:
			node.global_position = _formation_position(int(entry.get("slot", 0)), guardian)
			entry["stuck_time"] = 0.0
			return
	else:
		entry["stuck_time"] = 0.0
	# Guardião salta no marcado quando está na janela certa.
	if guardian and not ended and not target_data.is_empty() \
			and _is_marked_key(str(target_data.get("key", ""))) \
			and float(entry.get("leap_cooldown", 0.0)) <= 0.0 \
			and dist_to_target >= 4.5 and dist_to_target <= 16.0:
		_begin_guardian_leap(entry, target_pos, false)
		return
	# Ataque.
	if ended or target_data.is_empty() or float(entry.get("attack_timer", 0.0)) > 0.0:
		return
	if dist_to_target > attack_range + 0.45:
		return
	if _blocked_by_cover(node.global_position + Vector3.UP * 0.8,
			target_pos + Vector3.UP * 0.3):
		return
	_summon_attack(entry, target_data)


func _entry_target_data(entry: Dictionary) -> Dictionary:
	var target: Node = entry.get("target")
	var area := entry.get("area") as Area3D
	if target == null or area == null:
		return {}
	var mark := {"target": target, "area": area}
	if not _mark_target_valid(mark):
		entry["target"] = null
		return {}
	var segment: Node = entry.get("segment")
	var segment_id := segment.get_instance_id() \
		if segment != null and is_instance_valid(segment) else 0
	return {
		"key": "%d:%d" % [target.get_instance_id(), segment_id],
		"target": target, "segment": segment, "area": area,
	}


func _retarget(entry: Dictionary) -> void:
	var node := entry["node"] as Node3D
	var primary := _primary_mark_data()
	if not primary.is_empty():
		var pos := (primary["area"] as Area3D).global_position
		if pos.distance_to(player.global_position) <= _leash_radius() + 14.0 \
				or _coordinated_timer > 0.0:
			entry["target"] = primary["target"]
			entry["segment"] = primary.get("segment")
			entry["area"] = primary["area"]
			return
	var aggro := 12.0 + minf(5.0, float(_stats.get("magnet_bonus", 0.0)) * 0.25)
	var guardian := bool(entry.get("guardian", false))
	var best: Dictionary = {}
	var best_score := INF
	for candidate in _candidates:
		var pos := (candidate["area"] as Area3D).global_position
		var dist_player := pos.distance_to(player.global_position)
		var marked := _is_marked_key(str(candidate.get("key", "")))
		if marked:
			if dist_player > _leash_radius() + 8.0:
				continue
		elif guardian:
			# Guardião engaja quem ele provocou, mesmo sem marca.
			if pos.distance_to(node.global_position) > GUARDIAN_TAUNT_RADIUS + 3.0 \
					or dist_player > _leash_radius() + 8.0:
				continue
		elif dist_player > aggro:
			continue
		var score := node.global_position.distance_to(pos) - (14.0 if marked else 0.0)
		if score < best_score:
			best_score = score
			best = candidate
	if best.is_empty():
		entry["target"] = null
		entry["area"] = null
		entry["segment"] = null
	else:
		entry["target"] = best["target"]
		entry["segment"] = best.get("segment")
		entry["area"] = best["area"]


func _summon_attack(entry: Dictionary, target_data: Dictionary) -> void:
	var guardian := bool(entry.get("guardian", false))
	var marked := _is_marked_key(str(target_data.get("key", "")))
	var damage_mult := clampf(float(_stats.get("damage_mult", 1.0)), 0.2, 6.0)
	var cadence := clampf(float(_stats.get("cadence_ratio", 1.0)), 0.35, 1.2)
	var interval: float
	var damage: float
	if guardian:
		var growth := 1.0 + minf(0.32, 0.04 * float(maxi(0, run_level() - PATH_CHOICE_LEVEL)))
		damage = GUARDIAN_DAMAGE * growth * damage_mult
		interval = maxf(0.62, GUARDIAN_INTERVAL * pow(cadence, 0.7))
	else:
		damage = SUMMON_DAMAGE * pack_damage_factor(desired_summon_count()) * damage_mult
		interval = maxf(0.50, SUMMON_INTERVAL * pow(cadence, 0.7))
	if not marked:
		damage *= UNMARKED_DAMAGE_FACTOR
		interval *= UNMARKED_INTERVAL_FACTOR
	if _coordinated_timer > 0.0:
		damage *= SPECIAL_DAMAGE_FACTOR
		interval *= SPECIAL_INTERVAL_FACTOR
	damage *= clampf(float(_stats.get("amulet_summon_damage_mult", 1.0)), 0.35, 2.0)
	interval *= clampf(float(_stats.get("amulet_summon_interval_mult", 1.0)), 0.35, 1.5)
	entry["attack_timer"] = interval
	var node := entry["node"] as Node3D
	var target_pos := (target_data["area"] as Area3D).global_position
	_deal_damage(target_data["target"], damage, node.global_position,
		target_data.get("segment"))
	# Clone + Guardião: eco espectral a 45% (Matilha ganha espírito extra).
	if guardian and bool(_stats.get("amulet_clone_spirit", false)):
		_deal_damage(target_data["target"], damage * 0.45, node.global_position,
			target_data.get("segment"))
	_burst(target_pos, Color(0.50, 0.95, 0.85) if marked else Color(0.65, 0.75, 0.85),
		0.65 if guardian else 0.38)
	# Matilha avançada: mordida no marcado respinga nos vizinhos.
	if not guardian and marked and path == PATH_PACK and run_level() >= PACK_SPLASH_LEVEL:
		var radius := PACK_SPLASH_RADIUS \
			* clampf(float(_stats.get("area_mult", 1.0)), 1.0, 1.45)
		var splashed := 0
		for candidate in _candidates:
			if splashed >= 3 or str(candidate.get("key", "")) == str(target_data.get("key", "")):
				continue
			var pos := (candidate["area"] as Area3D).global_position
			if pos.distance_to(target_pos) > radius:
				continue
			if _blocked_by_cover(target_pos + Vector3.UP * 0.3, pos + Vector3.UP * 0.3):
				continue
			_deal_damage(candidate["target"], damage * PACK_SPLASH_FACTOR,
				target_pos, candidate.get("segment"))
			splashed += 1


# ------------------------------------------------------------------ guardião

func _guardian_entry() -> Dictionary:
	for entry in _summons:
		if bool(entry.get("guardian", false)):
			return entry
	return {}


func _refresh_guardian_max_hp(full: bool) -> void:
	var entry := _guardian_entry()
	if entry.is_empty():
		return
	var old_max := float(entry.get("max_hp", 0.0))
	var new_max := GUARDIAN_HP_BASE + GUARDIAN_HP_PER_LEVEL * float(run_level()) \
		+ maxf(0.0, float(_stats.get("guardian_hp_bonus", 0.0)))
	entry["max_hp"] = new_max
	if full or old_max <= 0.0:
		entry["hp"] = new_max
	else:
		entry["hp"] = clampf(float(entry.get("hp", new_max)) / old_max, 0.0, 1.0) * new_max
	_update_guardian_label(entry)


func _tick_guardian_regen(entry: Dictionary, delta: float) -> void:
	if float(entry.get("since_damage", 0.0)) > 5.0 \
			and float(entry.get("hp", 0.0)) > 0.0:
		entry["hp"] = minf(float(entry["max_hp"]),
			float(entry["hp"]) + float(entry["max_hp"]) * 0.012 * delta)
	_guardian_label_timer -= delta
	if _guardian_label_timer <= 0.0:
		_guardian_label_timer = 0.25
		_update_guardian_label(entry)


func _update_guardian_label(entry: Dictionary) -> void:
	var label := entry.get("label") as Label3D
	if label == null:
		return
	label.text = "GUARDIÃO %d/%d" % [ceili(float(entry.get("hp", 0.0))),
		ceili(float(entry.get("max_hp", 1.0)))]


## Provocação: monstros perto do Guardião miram nele (run_enemy lê o
## alvo estático). Bosses ignoram provocação de propósito.
func _sync_taunt() -> void:
	var entry := _guardian_entry()
	var node := entry.get("node") as Node3D if not entry.is_empty() else null
	if active and path == PATH_GUARDIAN and node != null \
			and bool(entry.get("alive", false)):
		RunEnemy.set_taunt(self, node.global_position, GUARDIAN_TAUNT_RADIUS)
		global_position = node.global_position
	else:
		_clear_taunt()


func _clear_taunt() -> void:
	RunEnemy.clear_taunt(self)


## Dano de contato dos monstros provocados (contrato do run_enemy).
func take_damage(amount: float, _source_pos: Vector3 = Vector3.ZERO) -> void:
	var entry := _guardian_entry()
	if entry.is_empty() or not bool(entry.get("alive", false)) or amount <= 0.0:
		return
	entry["hp"] = float(entry.get("hp", 0.0)) - amount \
		* clampf(float(_stats.get("amulet_guardian_defense_mult", 1.0)), 0.35, 1.0)
	entry["since_damage"] = 0.0
	_update_guardian_label(entry)
	if float(entry["hp"]) <= 0.0:
		entry["hp"] = 0.0
		entry["alive"] = false
		entry["respawn_timer"] = GUARDIAN_RESPAWN_SECONDS
		entry["leap_t"] = -1.0
		(entry["node"] as Node3D).visible = false
		_clear_taunt()
		_burst((entry["node"] as Node3D).global_position + Vector3.UP,
			Color(1.0, 0.70, 0.35), 1.4)
		_play_sfx("shield_hit", 0.7, -4.0)


func _begin_guardian_leap(entry: Dictionary, target_pos: Vector3, from_special: bool) -> void:
	var node := entry["node"] as Node3D
	entry["leap_t"] = 0.0
	entry["leap_from"] = node.global_position
	var landing := Vector3(target_pos.x, 0.0, target_pos.z)
	entry["leap_to"] = landing
	entry["leap_cooldown"] = GUARDIAN_LEAP_COOLDOWN * (0.55 if from_special else 1.0)
	_show_ring(landing, Color(1.0, 0.72, 0.30, 0.9))


func _tick_guardian_leap(entry: Dictionary, delta: float) -> void:
	var node := entry["node"] as Node3D
	entry["leap_t"] = float(entry["leap_t"]) + delta / 0.55
	var t := clampf(float(entry["leap_t"]), 0.0, 1.0)
	var from_pos: Vector3 = entry.get("leap_from", node.global_position)
	var to_pos: Vector3 = entry.get("leap_to", node.global_position)
	node.global_position = from_pos.lerp(to_pos, t) \
		+ Vector3.UP * sin(t * PI) * 3.2
	if t < 1.0:
		return
	entry["leap_t"] = -1.0
	node.global_position = to_pos
	var growth := 1.0 + minf(0.32, 0.04 * float(maxi(0, run_level() - PATH_CHOICE_LEVEL)))
	var damage := GUARDIAN_LEAP_DAMAGE * growth \
		* clampf(float(_stats.get("damage_mult", 1.0)), 0.2, 6.0) \
		* clampf(float(_stats.get("amulet_summon_damage_mult", 1.0)), 0.35, 2.0)
	if _coordinated_timer > 0.0:
		damage *= SPECIAL_DAMAGE_FACTOR
	var radius := GUARDIAN_LEAP_RADIUS \
		* clampf(float(_stats.get("area_mult", 1.0)), 1.0, 1.45)
	var center := to_pos + Vector3.UP * 0.4
	var applied := 0
	_scan_candidates()
	for candidate in _candidates:
		if applied >= 8:
			break
		var pos := (candidate["area"] as Area3D).global_position
		if Vector2(pos.x - to_pos.x, pos.z - to_pos.z).length() > radius + 0.5:
			continue
		if _blocked_by_cover(center, pos + Vector3.UP * 0.3):
			continue
		_deal_damage(candidate["target"], damage, center, candidate.get("segment"))
		applied += 1
	_show_ring(to_pos, Color(1.0, 0.72, 0.30, 0.95))
	_burst(center, Color(1.0, 0.75, 0.35), 1.2)
	_play_sfx("hit", 0.62, -3.0)


# ------------------------------------------------------------------ dano/util

func _deal_damage(target: Node, amount: float, hit_pos: Vector3, segment: Variant) -> void:
	if target == null or not is_instance_valid(target) or amount <= 0.0:
		return
	if build != null and is_instance_valid(build) and build.has_method("apply_whip_damage"):
		build.call("apply_whip_damage", target, amount, hit_pos, segment)
	elif target.has_method("take_damage"):
		target.call("take_damage", amount, hit_pos, segment)


func _blocked_by_cover(from_pos: Vector3, to_pos: Vector3) -> bool:
	if from_pos.distance_to(to_pos) < 0.75 or player == null:
		return false
	var query := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	query.exclude = [player.get_rid()]
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	return hit.get("collider") is StaticBody3D \
		and from_pos.distance_to(hit["position"]) < from_pos.distance_to(to_pos) - 0.55


func _play_sfx(sfx_name: String, pitch: float, volume_db: float = 0.0) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("play_sfx", sfx_name, pitch, volume_db)


func _burst(pos: Vector3, color: Color, scale_value: float) -> void:
	var polish := get_node_or_null("/root/PolishOverlay")
	if polish != null:
		polish.call("burst", pos, color, scale_value)


# ------------------------------------------------------------------ visuais

func _material(color: Color, energy: float = 1.6, alpha: float = 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.35
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material,
		part_scale: Vector3 = Vector3.ONE, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = pos
	part.scale = part_scale
	part.rotation = rot
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part


func _sphere(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return mesh


func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _prism(size: Vector3) -> PrismMesh:
	var mesh := PrismMesh.new()
	mesh.size = size
	return mesh


func _torus(inner: float, outer: float) -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 24
	mesh.ring_segments = 6
	return mesh


func _build_pool() -> void:
	var body_mat := _material(Color(0.08, 0.42, 0.45), 0.75)
	var glow_mat := _material(Color(0.45, 0.98, 0.88), 2.6)
	var dark_mat := _material(Color(0.10, 0.22, 0.30), 0.7)
	var amber_mat := _material(Color(1.0, 0.72, 0.30), 2.0)
	for slot in range(PACK_MAX + 1): # +1 = espírito do Clone Imperfeito
		var node := Node3D.new()
		node.name = "WhipSpirit%d" % slot
		node.top_level = true
		node.visible = false
		add_child(node)
		# Espírito-lobo flutuante: corpo, cabeça, orelhas, cauda, núcleo, anel.
		_part(node, _sphere(0.42), Vector3(0.0, 0.0, -0.10), body_mat,
			Vector3(0.82, 0.78, 1.25))
		_part(node, _sphere(0.30), Vector3(0.0, 0.16, 0.48), body_mat)
		_part(node, _prism(Vector3(0.16, 0.34, 0.16)), Vector3(-0.16, 0.48, 0.42),
			dark_mat, Vector3.ONE, Vector3(0.0, 0.0, 0.25))
		_part(node, _prism(Vector3(0.16, 0.34, 0.16)), Vector3(0.16, 0.48, 0.42),
			dark_mat, Vector3.ONE, Vector3(0.0, 0.0, -0.25))
		_part(node, _sphere(0.09), Vector3(-0.12, 0.22, 0.72), glow_mat)
		_part(node, _sphere(0.09), Vector3(0.12, 0.22, 0.72), glow_mat)
		_part(node, _box(Vector3(0.16, 0.16, 0.62)), Vector3(0.0, 0.18, -0.72),
			dark_mat, Vector3.ONE, Vector3(-0.55, 0.0, 0.0))
		_part(node, _sphere(0.17), Vector3(0.0, -0.05, 0.18), glow_mat)
		var ring := _part(node, _torus(0.52, 0.62), Vector3(0.0, -0.72, 0.0),
			_material(Color(0.45, 0.98, 0.88), 1.8, 0.55))
		ring.rotation.x = PI * 0.5
		_summons.append({
			"node": node, "slot": slot, "guardian": false, "alive": false,
			"attack_timer": 0.3, "retarget_timer": 0.05 * float(slot),
			"target": null, "segment": null, "area": null,
			"stuck_time": 0.0, "leap_t": -1.0, "leap_cooldown": 0.0,
			"hp": 0.0, "max_hp": 0.0, "respawn_timer": 0.0, "since_damage": 99.0,
		})
	# Guardião: criatura grande corpórea (HP/provocação), sem colisão.
	var gnode := Node3D.new()
	gnode.name = "WhipGuardian"
	gnode.top_level = true
	gnode.visible = false
	add_child(gnode)
	var gbody := _material(Color(0.13, 0.30, 0.36), 0.55)
	_part(gnode, _sphere(1.05), Vector3(0.0, 1.55, -0.15), gbody,
		Vector3(1.05, 1.15, 1.25))
	_part(gnode, _sphere(0.62), Vector3(0.0, 2.75, 0.55), gbody)
	_part(gnode, _prism(Vector3(0.30, 0.95, 0.30)), Vector3(-0.52, 3.45, 0.40),
		amber_mat, Vector3.ONE, Vector3(0.0, 0.0, 0.55))
	_part(gnode, _prism(Vector3(0.30, 0.95, 0.30)), Vector3(0.52, 3.45, 0.40),
		amber_mat, Vector3.ONE, Vector3(0.0, 0.0, -0.55))
	_part(gnode, _sphere(0.15), Vector3(-0.24, 2.85, 1.08), amber_mat)
	_part(gnode, _sphere(0.15), Vector3(0.24, 2.85, 1.08), amber_mat)
	_part(gnode, _sphere(0.34), Vector3(0.0, 1.75, 0.95), amber_mat)
	_part(gnode, _box(Vector3(0.52, 1.70, 0.52)), Vector3(-1.25, 1.45, 0.25),
		dark_mat, Vector3.ONE, Vector3(0.25, 0.0, 0.18))
	_part(gnode, _box(Vector3(0.52, 1.70, 0.52)), Vector3(1.25, 1.45, 0.25),
		dark_mat, Vector3.ONE, Vector3(0.25, 0.0, -0.18))
	_part(gnode, _box(Vector3(0.58, 1.05, 0.58)), Vector3(-0.55, 0.52, 0.0), dark_mat)
	_part(gnode, _box(Vector3(0.58, 1.05, 0.58)), Vector3(0.55, 0.52, 0.0), dark_mat)
	var gring := _part(gnode, _torus(1.55, 1.72), Vector3(0.0, 0.10, 0.0),
		_material(Color(1.0, 0.72, 0.30), 1.8, 0.60))
	gring.rotation.x = PI * 0.5
	var label := Label3D.new()
	label.name = "GuardianHpLabel"
	label.position = Vector3(0.0, 4.35, 0.0)
	label.font_size = 48
	label.pixel_size = 0.0055
	label.modulate = Color(1.0, 0.85, 0.55)
	label.outline_size = 12
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	gnode.add_child(label)
	_summons.append({
		"node": gnode, "slot": 0, "guardian": true, "alive": false,
		"attack_timer": 0.4, "retarget_timer": 0.0,
		"target": null, "segment": null, "area": null,
		"stuck_time": 0.0, "leap_t": -1.0, "leap_cooldown": 0.0,
		"leap_from": Vector3.ZERO, "leap_to": Vector3.ZERO,
		"hp": GUARDIAN_HP_BASE, "max_hp": GUARDIAN_HP_BASE,
		"respawn_timer": 0.0, "since_damage": 99.0, "label": label,
	})
	# Visuais de marca pooled.
	for i in range(MARK_VISUAL_POOL):
		var mnode := Node3D.new()
		mnode.name = "ConductorMark%d" % i
		mnode.top_level = true
		mnode.visible = false
		add_child(mnode)
		var ring := _part(mnode, _torus(0.85, 1.0), Vector3.ZERO,
			_material(Color(1.0, 0.72, 0.30), 2.2, 0.85))
		ring.rotation.x = PI * 0.5
		var diamond := _part(mnode, _prism(Vector3(0.42, 0.72, 0.42)),
			Vector3(0.0, 1.55, 0.0), _material(Color(1.0, 0.80, 0.35), 2.8, 0.95),
			Vector3.ONE, Vector3(PI, 0.0, 0.0))
		_mark_visuals.append({"node": mnode, "ring": ring, "diamond": diamond, "key": ""})


func _build_arc_visuals() -> void:
	_arc_material = _material(Color(0.45, 0.98, 0.88), 2.4, 0.30)
	_arc_visual = MeshInstance3D.new()
	_arc_visual.name = "WhipArc"
	_arc_visual.top_level = true
	_arc_visual.material_override = _arc_material
	_arc_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc_visual.visible = false
	add_child(_arc_visual)
	_lash_material = _material(Color(0.85, 1.0, 0.95), 3.2, 0.9)
	_lash_visual = MeshInstance3D.new()
	_lash_visual.name = "WhipLash"
	_lash_visual.top_level = true
	_lash_visual.mesh = _box(Vector3(0.09, 0.09, 1.0))
	_lash_visual.material_override = _lash_material
	_lash_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lash_visual.visible = false
	add_child(_lash_visual)
	_ring_material = _material(Color(0.45, 0.95, 0.85), 2.4, 0.8)
	_ring_visual = MeshInstance3D.new()
	_ring_visual.name = "WhipCallRing"
	_ring_visual.top_level = true
	_ring_visual.mesh = _torus(2.6, 2.85)
	_ring_visual.rotation.x = PI * 0.5
	_ring_visual.material_override = _ring_material
	_ring_visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_visual.visible = false
	add_child(_ring_visual)


func _show_arc(origin: Vector3, aim: Vector3, range_m: float,
		half_angle: float, hits: Array[Dictionary]) -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var segments := 14
	var base_yaw := atan2(aim.x, aim.z)
	for i in range(segments):
		var a0 := base_yaw - half_angle + 2.0 * half_angle * float(i) / float(segments)
		var a1 := base_yaw - half_angle + 2.0 * half_angle * float(i + 1) / float(segments)
		mesh.surface_add_vertex(Vector3.ZERO)
		mesh.surface_add_vertex(Vector3(sin(a0), 0.0, cos(a0)) * range_m)
		mesh.surface_add_vertex(Vector3(sin(a1), 0.0, cos(a1)) * range_m)
	mesh.surface_end()
	_arc_visual.mesh = mesh
	_arc_visual.global_position = Vector3(origin.x, player.global_position.y + 0.55, origin.z)
	_arc_visual.rotation = Vector3.ZERO
	_arc_visual.visible = true
	_arc_timer = 0.22
	# Linha do chicote até o primário (ou fim do arco se errou tudo).
	var end_pos := origin + aim * range_m
	if not hits.is_empty():
		end_pos = (hits[0]["area"] as Area3D).global_position + Vector3.UP * 0.4
	var mid := (origin + end_pos) * 0.5
	_lash_visual.global_position = mid
	_lash_visual.scale = Vector3(1.0, 1.0, maxf(0.1, origin.distance_to(end_pos)))
	if mid.distance_squared_to(end_pos) > 0.001:
		var up := Vector3.UP
		if absf((end_pos - mid).normalized().dot(Vector3.UP)) > 0.95:
			up = Vector3.FORWARD
		_lash_visual.look_at(end_pos, up)
	_lash_visual.visible = true


func _show_ring(pos: Vector3, color: Color) -> void:
	_ring_material.albedo_color = color
	_ring_material.emission = Color(color.r, color.g, color.b)
	_ring_visual.global_position = Vector3(pos.x, maxf(0.15, pos.y + 0.15), pos.z)
	_ring_visual.scale = Vector3.ONE * 0.6
	_ring_visual.visible = true
	_ring_timer = 0.55


func _update_visual_fades() -> void:
	if _arc_visual != null:
		var show := _arc_timer > 0.0
		_arc_visual.visible = show
		_lash_visual.visible = show
		if show:
			var alpha := clampf(_arc_timer / 0.22, 0.0, 1.0)
			_arc_material.albedo_color.a = 0.30 * alpha
			_lash_material.albedo_color.a = 0.9 * alpha
	if _ring_visual != null:
		_ring_visual.visible = _ring_timer > 0.0
		if _ring_timer > 0.0:
			var t := 1.0 - clampf(_ring_timer / 0.55, 0.0, 1.0)
			_ring_visual.scale = Vector3.ONE * lerpf(0.6, 1.9, t)
			_ring_material.albedo_color.a = 0.8 * (1.0 - t)


func _sync_mark_visuals() -> void:
	var used: Dictionary = {}
	var index := 0
	for key in _marks:
		if index >= _mark_visuals.size():
			break
		var mark: Dictionary = _marks[key]
		if not _mark_target_valid(mark):
			continue
		var visual: Dictionary = _mark_visuals[index]
		index += 1
		used[visual["node"].get_instance_id()] = true
		var node := visual["node"] as Node3D
		var area := mark["area"] as Area3D
		var primary: bool = key == _primary_key
		node.visible = true
		node.global_position = Vector3(area.global_position.x,
			maxf(0.12, area.global_position.y - 0.55), area.global_position.z)
		var pulse := 1.0 + 0.10 * sin(_time * 7.0)
		node.scale = Vector3.ONE * (1.45 if primary else 0.95) * pulse
		(visual["diamond"] as MeshInstance3D).rotation.y = _time * 3.5
		var ring_mat := (visual["ring"] as MeshInstance3D).material_override as StandardMaterial3D
		var color := Color(1.0, 0.72, 0.30) if primary else Color(0.45, 0.95, 0.85)
		ring_mat.albedo_color = Color(color.r, color.g, color.b, 0.9 if primary else 0.6)
		ring_mat.emission = color
	for visual in _mark_visuals:
		if not used.has((visual["node"] as Node3D).get_instance_id()):
			(visual["node"] as Node3D).visible = false
