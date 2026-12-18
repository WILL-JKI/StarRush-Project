extends RefCounted
class_name PressureDirector

## Diretor de pressão da preparação (etapa 29).
##
## Substitui a "torneira" de spawn contínuo por um orçamento de ameaça:
## cada monstro vivo custa pontos conforme HP, velocidade, dano e papel;
## o diretor só autoriza entradas enquanto a ameaça viva + custo couber no
## orçamento alvo (progresso × onda × adaptação × terreno/modo/expert) e
## nos caps duros de vivos. Ondas de 75s têm pico e respiro legíveis.
##
## Funções puras/estáticas de propósito: o RunManager guarda o estado
## (abates recentes, adaptação suavizada, tokens de entrada) e os smokes
## simulam 5/10 min sem instanciar a cena. Números e modelo de DPS/TTK em
## docs/BALANCE_PRESSURE_DIRECTOR.md.

## Cap duro de performance: nenhum modo/expert/modificador passa daqui.
const HARD_MAX_ENEMIES := 80
const EXPERT_CAP_BONUS := 6
const EXPERT_BUDGET_MULTIPLIER := 1.18
const WAVE_CYCLE_SECONDS := 75.0
## Adaptação limitada: nunca zera a pressão nem estoura os caps.
const ADAPTATION_MIN := 0.40
const ADAPTATION_MAX := 1.25

## Peso do papel além dos stats crus: atirador/invocador/escudeiro cobram
## posicionamento mesmo com HP médio; perseguidor é a unidade de referência.
const ROLE_WEIGHT := {
	"chaser": 0.0, "swift": 0.25, "bomber": 0.55, "shooter": 0.80,
	"charger": 0.70, "shieldbearer": 0.90, "tank": 0.90, "summoner": 1.40,
}
## Elite: HP ×4,5 e dano ×1,6 no RunEnemy; custo acompanha sem ser só HP.
const ELITE_COST_MULTIPLIER := 3.2
const ELITE_COST_FLAT := 1.0
const ELITE_MODIFIER_COST := {
	"swift": 1.10, "armored": 1.15, "explosive": 1.05, "regenerating": 1.15,
}


## Custo de ameaça de um arquétipo a partir dos stats base do RunEnemy.
## Referência: perseguidor ≈ 1,2; tanque/invocador ≈ 2,8–2,9; elite de
## tanque ≈ 10,3 (ocupa ~1/4 do orçamento de pico da Floresta 1).
static func threat_cost(stats: Dictionary, archetype: String, elite_modifier: String = "") -> float:
	var hp_term := 0.55 * sqrt(maxf(1.0, float(stats.get("max_hp", 58.0))) / 58.0)
	var speed_term := 0.30 * (float(stats.get("speed", 3.7)) / 3.7)
	var damage_term := 0.35 * (float(stats.get("contact_damage", 8.0)) / 8.0)
	var cost := hp_term + speed_term + damage_term + float(ROLE_WEIGHT.get(archetype, 0.0))
	if not elite_modifier.is_empty():
		cost = cost * ELITE_COST_MULTIPLIER * float(ELITE_MODIFIER_COST.get(elite_modifier, 1.0)) \
			+ ELITE_COST_FLAT
	return cost


## Estado da onda no instante da preparação. Ciclo de 75s:
## construção (0–35s) → pico (35–50s) → respiro (50–65s) → reagrupar
## (65–75s). Abertura de 25s é rampa suave; os últimos 25s esvaziam para
## a transição do boss e os últimos 6s não recebem spawn comum.
static func wave_state(elapsed: float, duration: float) -> Dictionary:
	var remaining := maxf(0.0, duration - elapsed)
	if remaining <= 6.0:
		return {"id": "finale", "label": "Transição", "multiplier": 0.35, "spawn_allowed": false}
	var multiplier := 1.0
	var id := "build"
	var label := "Construção"
	if elapsed < 25.0:
		id = "opening"
		label = "Abertura"
		multiplier = lerpf(0.50, 0.90, clampf(elapsed / 25.0, 0.0, 1.0))
	else:
		var cycle := fmod(elapsed, WAVE_CYCLE_SECONDS)
		if cycle < 35.0:
			id = "build"
			label = "Construção"
			multiplier = lerpf(0.85, 1.00, cycle / 35.0)
		elif cycle < 50.0:
			id = "peak"
			label = "Pico"
			multiplier = 1.18
		elif cycle < 65.0:
			id = "breather"
			label = "Respiro"
			multiplier = 0.52
		else:
			id = "regroup"
			label = "Reagrupar"
			multiplier = lerpf(0.72, 0.85, (cycle - 65.0) / 10.0)
	if remaining < 25.0:
		multiplier *= lerpf(0.55, 1.0, remaining / 25.0)
	return {"id": id, "label": label, "multiplier": multiplier, "spawn_allowed": true}


## Orçamento alvo de ameaça viva. Cresce com o progresso (30% → 100% do
## pico do terreno), respira com a onda e é modulado pela adaptação
## limitada, expert, densidade de modo (clampada) e escala do Endless
## (raiz quadrada: dificuldade sobe mais por HP/dano que por quantidade).
static func target_budget(
		peak_budget: float, elapsed: float, duration: float,
		adaptation: float, expert: bool, density_multiplier: float,
		mode_scale: float = 1.0) -> float:
	var progress := clampf(elapsed / maxf(1.0, duration), 0.0, 1.0)
	var base := peak_budget * (0.30 + 0.70 * pow(progress, 0.75))
	var wave := float(wave_state(elapsed, duration)["multiplier"])
	var density := clampf(density_multiplier, 0.60, 1.35)
	var expert_mult := EXPERT_BUDGET_MULTIPLIER if expert else 1.0
	var scale_mult := sqrt(clampf(mode_scale, 0.5, 4.0))
	return base * wave * clampf(adaptation, ADAPTATION_MIN, ADAPTATION_MAX) \
		* density * expert_mult * scale_mult


## Teto de entradas por segundo (token bucket no RunManager). Mesmo
## dominando, a reposição é limitada: o campo pode limpar no respiro.
## Antes: até ~13/s no fim da Floresta 1; agora ≤ ~2,8/s (expert/modo).
static func spawn_rate_cap(progress: float, expert: bool, density_multiplier: float, wave_id: String = "") -> float:
	var rate := lerpf(1.1, 2.3, clampf(progress, 0.0, 1.0))
	# O respiro também corta a reposição (não só o orçamento): é a janela
	# legível de recuperação/coleta. O pico repõe um pouco mais rápido.
	match wave_id:
		"peak": rate *= 1.15
		"breather": rate *= 0.45
		"opening": rate *= 0.80
	if expert:
		rate *= 1.12
	rate *= clampf(density_multiplier, 0.70, 1.20)
	return minf(rate, 2.8)


## Alvo de adaptação a partir do ritmo real do jogador:
## - atrás (sem abate há >6s com campo cheio, ou ritmo <0,25/s):
##   reduz novas entradas para abrir janela de recuperação;
## - dominando (ritmo alto e campo vazio): sobe orçamento/composição,
##   sem ultrapassar caps (o clamp final é do orçamento/cap).
static func adaptation_target(
		kill_rate_20s: float, seconds_since_kill: float,
		threat_ratio: float, elapsed: float) -> float:
	if elapsed < 20.0:
		return 1.0
	if seconds_since_kill >= 10.0 and threat_ratio > 0.60:
		return 0.40
	if seconds_since_kill >= 6.0 and threat_ratio > 0.70:
		return 0.55
	if kill_rate_20s < 0.25 and threat_ratio > 0.80:
		return 0.70
	if kill_rate_20s >= 1.8 and threat_ratio < 0.45:
		return 1.25
	if kill_rate_20s >= 1.2 and threat_ratio < 0.55:
		return 1.15
	return 1.0


## Modelo de DPS esperado da build (docs/BALANCE_PRESSURE_DIRECTOR.md):
## arma base ~175 de DPS teórico (catálogo de armas) crescendo ~9%/nível
## em escolhas ofensivas médias + habilidades automáticas ~5% da base por
## nível em alvo único. É o denominador do TTK de boss, não uma promessa.
static func expected_dps(level: int) -> float:
	var picks := maxi(0, level - 1)
	return 175.0 * pow(1.09, float(picks)) + 175.0 * 0.05 * float(picks)


## Fração do DPS teórico que vira dano no boss (mira manual, esquiva,
## reposicionamento, minions/âncoras distraindo). Alvo grande e lento
## (Rei Geleia) rende mais; serpente móvel rende menos.
static func boss_uptime(boss_id: String) -> float:
	match boss_id:
		"slime_king": return 0.66
		"destroyer_serpent": return 0.58
		"dance_sisters": return 0.62
		"vesper_weaver": return 0.60
	return 0.60
