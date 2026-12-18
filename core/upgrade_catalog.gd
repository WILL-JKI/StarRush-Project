extends RefCounted
class_name UpgradeCatalog

## Catálogo único de upgrades da run.
##
## Cada entrada é um dicionário declarativo para a loja futura poder
## desbloquear habilidades no pool sem mudar a tela de level up:
## - `unlock_id`: "" = sempre disponível; outro valor exige que o id esteja
##   no conjunto de desbloqueios passado para `draw_offers()`.
## - `prerequisites`: {upgrade_id: stacks_minimos}.
## - `tags`: agrupamento livre para sinergias/loja/personagens.
## - `stat`/`value`: efeito numérico interpretado pelo RunBuild; habilidades
##   usam `ability` e a escala fica no RunBuild.

const RARITY_WEIGHTS := {
	"comum": 100.0,
	"incomum": 55.0,
	"raro": 28.0,
	"épico": 14.0,
	"especial": 1.0,
}

const UPGRADES: Array[Dictionary] = [
	{
		"id": "damage", "name": "Potência Estelar", "icon": "✦", "short_name": "DANO", "category": "status",
		"rarity": "comum", "max_stacks": 8, "stat": "damage_multiplier", "value": 0.12,
		"description": "+12% de dano do disparo e das habilidades.",
		"tags": ["dano"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "cadence", "name": "Cadência Orbital", "icon": "≫", "short_name": "CAD", "category": "status",
		"rarity": "comum", "max_stacks": 6, "stat": "attack_cooldown_multiplier", "value": 0.92,
		"description": "Dispara 8% mais rápido.",
		"tags": ["dano", "cadência"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "move_speed", "name": "Passos de Cometa", "icon": "»", "short_name": "VEL", "category": "status",
		"rarity": "comum", "max_stacks": 5, "stat": "move_speed_multiplier", "value": 0.06,
		"description": "+6% de velocidade de movimento e corrida.",
		"tags": ["mobilidade"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "vitality", "name": "Coração de Nebulosa", "icon": "♥", "short_name": "HP", "category": "status",
		"rarity": "comum", "max_stacks": 6, "stat": "max_hp_bonus", "value": 15.0,
		"description": "+15 de vida máxima e cura 15 agora.",
		"tags": ["vida"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "projectile_speed", "name": "Projéteis Velozes", "icon": "➶", "short_name": "PROJ", "category": "status",
		"rarity": "incomum", "max_stacks": 5, "stat": "projectile_speed_multiplier", "value": 0.15,
		"description": "+15% de velocidade dos projéteis.",
		"tags": ["dano", "projétil"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "magnet", "name": "Ímã de Poeira Estelar", "icon": "◎", "short_name": "XP", "category": "status",
		"rarity": "comum", "max_stacks": 5, "stat": "magnet_bonus", "value": 2.5,
		"description": "+2,5m de raio de magnetismo de XP.",
		"tags": ["xp", "coleta"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "dash_recharge", "name": "Dash Recarregado", "icon": "↯", "short_name": "DASH", "category": "status",
		"rarity": "incomum", "max_stacks": 5, "stat": "dash_cooldown_multiplier", "value": 0.88,
		"description": "Recarga do dash 12% mais rápida.",
		"tags": ["mobilidade", "dash"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "regen", "name": "Regeneração Lenta", "icon": "+", "short_name": "REGEN", "category": "status",
		"rarity": "incomum", "max_stacks": 5, "stat": "regen_per_second", "value": 0.6,
		"description": "Recupera 0,6 de vida por segundo.",
		"tags": ["vida", "sustentação"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "armor", "name": "Placas de Asteroide", "icon": "⬢", "short_name": "ARM", "category": "status",
		"rarity": "raro", "max_stacks": 5, "stat": "armor_percent", "value": 0.04,
		"description": "Reduz todo dano recebido em 4%.",
		"tags": ["vida", "defesa"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "xp_gain", "name": "Mente Curiosa", "icon": "◆", "short_name": "XP+", "category": "status",
		"rarity": "incomum", "max_stacks": 5, "stat": "xp_gain_multiplier", "value": 0.12,
		"description": "+12% de XP coletado.",
		"tags": ["xp"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "orbit_blades", "name": "Lâminas Orbitais", "icon": "✕", "short_name": "LÂM", "category": "habilidade",
		"rarity": "raro", "max_stacks": 5, "ability": "orbit_blades",
		"description": "Lâminas giram ao redor da Tsuba e cortam quem encostar. Mais stacks = mais lâminas e dano.",
		"tags": ["habilidade", "área", "dano"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "nova_pulse", "name": "Pulso Nova", "icon": "◉", "short_name": "NOVA", "category": "habilidade",
		"rarity": "raro", "max_stacks": 5, "ability": "nova_pulse",
		"description": "Uma onda periódica empurra o dano para todos os inimigos próximos.",
		"tags": ["habilidade", "área", "dano"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "seeker_missile", "name": "Míssil Buscador", "icon": "➤", "short_name": "MÍS", "category": "habilidade",
		"rarity": "épico", "max_stacks": 5, "ability": "seeker_missile",
		"description": "Lança periodicamente um míssil que persegue o inimigo mais próximo e explode.",
		"tags": ["habilidade", "fogo", "projétil", "dano"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "chain_lightning", "name": "Corrente Elétrica", "icon": "ϟ", "short_name": "RAIO", "category": "habilidade",
		"rarity": "épico", "max_stacks": 5, "ability": "chain_lightning",
		"description": "Um raio atinge o inimigo próximo e salta para os vizinhos. Mais stacks = mais saltos e dano. (Desbloqueada na loja.)",
		"tags": ["habilidade", "elétrico", "raio", "dano", "loja"], "unlock_id": "shop_chain_lightning", "prerequisites": {},
	},
	{
		"id": "meteor_rain", "name": "Chuva de Meteoros", "icon": "☄", "short_name": "MET", "category": "habilidade",
		"rarity": "épico", "max_stacks": 5, "ability": "meteor_rain",
		"description": "Meteoros telegrafados caem sobre os inimigos em área. Mais stacks = mais meteoros e dano. (Desbloqueada na loja.)",
		"tags": ["habilidade", "fogo", "área", "dano", "loja"], "unlock_id": "shop_meteor_rain", "prerequisites": {},
	},
	{
		"id": "frost_field", "name": "Campo Glacial", "icon": "❄", "short_name": "GELO", "category": "habilidade",
		"rarity": "raro", "max_stacks": 5, "ability": "frost_field",
		"description": "Zonas de gelo surgem sob os inimigos, causando dano periódico e desacelerando monstros. Bosses tomam o dano, mas não são desacelerados.",
		"tags": ["habilidade", "gelo", "área", "controle"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "drone_companion", "name": "Drone Companheiro", "icon": "⬣", "short_name": "DRONE", "category": "habilidade",
		"rarity": "épico", "max_stacks": 5, "ability": "drone_companion",
		"description": "Um drone orbita você e atira no inimigo próximo. Stacks 3 e 5 adicionam drones. (Desbloqueada na loja.)",
		"tags": ["habilidade", "tecnologia", "projétil", "dano", "loja"], "unlock_id": "shop_drone_companion", "prerequisites": {},
	},
	{
		"id": "dash_thorns", "name": "Espinhos do Dash", "icon": "♧", "short_name": "ESP", "category": "habilidade",
		"rarity": "raro", "max_stacks": 5, "ability": "dash_thorns",
		"description": "Seu dash deixa uma trilha de espinhos que fere e desacelera monstros. (Desbloqueada na loja.)",
		"tags": ["habilidade", "natureza", "mobilidade", "dash", "controle", "loja"], "unlock_id": "shop_dash_thorns", "prerequisites": {},
	},
	{
		"id": "evolution_orbit_blades", "name": "EVOLUÇÃO: Corona de Lâminas", "icon": "★", "short_name": "CORONA", "category": "evolução",
		"rarity": "especial", "max_stacks": 1, "ability": "orbit_blades", "evolution_of": "orbit_blades",
		"description": "Lâminas Orbitais evoluem: +2 lâminas, raio maior e +60% de dano.",
		"requirement_text": "Requer Lâminas Orbitais ×5 + Dash Recarregado ×3",
		"tags": ["evolução", "lâmina", "área", "mobilidade"], "unlock_id": "", "prerequisites": {"orbit_blades": 5, "dash_recharge": 3},
	},
	{
		"id": "evolution_chain_lightning", "name": "EVOLUÇÃO: Tempestade Perfeita", "icon": "★", "short_name": "TEMPEST", "category": "evolução",
		"rarity": "especial", "max_stacks": 1, "ability": "chain_lightning", "evolution_of": "chain_lightning",
		"description": "Corrente Elétrica evolui: +2 saltos, sem perda de dano por salto e +50% de dano.",
		"requirement_text": "Requer Corrente Elétrica ×5 + Cadência Orbital ×3",
		"tags": ["evolução", "elétrico", "raio", "cadência"], "unlock_id": "", "prerequisites": {"chain_lightning": 5, "cadence": 3},
	},
	{
		"id": "evolution_frost_field", "name": "EVOLUÇÃO: Zero Absoluto", "icon": "★", "short_name": "ZERO", "category": "evolução",
		"rarity": "especial", "max_stacks": 1, "ability": "frost_field", "evolution_of": "frost_field",
		"description": "Campo Glacial evolui: zonas maiores, +70% de dano, lentidão mais forte e congelamento breve de monstros.",
		"requirement_text": "Requer Campo Glacial ×5 + Ímã de Poeira Estelar ×3",
		"tags": ["evolução", "gelo", "área", "controle"], "unlock_id": "", "prerequisites": {"frost_field": 5, "magnet": 3},
	},
]

## Sinergias são bônus de conjunto legíveis. `requirements` aceita stacks
## mínimos; `any_of` exige pelo menos um dos ids com stack >= 1. O RunBuild
## aplica os multiplicadores e o HUD/cartas mostram nome e progresso.
const SYNERGIES: Array[Dictionary] = [
	{
		"id": "closed_circuit", "name": "Circuito Fechado", "icon": "★", "short_name": "CIRCUITO", "tags": ["elétrico", "cadência"],
		"description": "Corrente Elétrica causa +25% de dano e recarrega 15% mais rápido.",
		"requirements": {"chain_lightning": 1, "cadence": 2}, "any_of": [],
	},
	{
		"id": "hostile_terrain", "name": "Terreno Hostil", "icon": "★", "short_name": "TERRENO", "tags": ["área", "controle"],
		"description": "Campo Glacial, Pulso Nova e Chuva de Meteoros causam +20% de dano.",
		"requirements": {"frost_field": 1}, "any_of": ["nova_pulse", "meteor_rain"],
	},
	{
		"id": "cutting_step", "name": "Passo Cortante", "icon": "★", "short_name": "PASSO", "tags": ["mobilidade", "dash"],
		"description": "Espinhos do Dash causam +40% de dano, duram mais e o dash recarrega 10% mais rápido.",
		"requirements": {"dash_thorns": 1, "dash_recharge": 2}, "any_of": [],
	},
	{
		"id": "orbital_squadron", "name": "Esquadrão Orbital", "icon": "★", "short_name": "ESQUADRÃO", "tags": ["tecnologia", "área"],
		"description": "Drone Companheiro e Lâminas Orbitais causam +20% de dano; lâminas giram mais rápido.",
		"requirements": {"drone_companion": 1, "orbit_blades": 1}, "any_of": [],
	},
	{
		"id": "bombardment", "name": "Bombardeio Coordenado", "icon": "★", "short_name": "BOMBARDEIO", "tags": ["fogo", "projétil", "área"],
		"description": "Míssil Buscador e Chuva de Meteoros causam +25% de dano.",
		"requirements": {"seeker_missile": 1, "meteor_rain": 1}, "any_of": [],
	},
]

const FALLBACKS: Array[Dictionary] = [
	{
		"id": "fallback_heal", "name": "Banquete de Emergência", "icon": "♥", "short_name": "CURA", "category": "especial",
		"rarity": "especial", "max_stacks": 999, "stat": "instant_heal", "value": 35.0,
		"description": "Cura 35 de vida agora.",
		"tags": ["vida", "fallback"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "fallback_coins", "name": "Bolsa de Moedas", "icon": "●", "short_name": "MOEDA", "category": "especial",
		"rarity": "especial", "max_stacks": 999, "stat": "run_coins", "value": 10.0,
		"description": "+10 moedas permanentes ao fim da run (para a loja fora da run).",
		"tags": ["moeda", "fallback"], "unlock_id": "", "prerequisites": {},
	},
]


static func get_all() -> Array[Dictionary]:
	return UPGRADES.duplicate(true)


static func get_upgrade(upgrade_id: String) -> Dictionary:
	for upgrade in UPGRADES:
		if str(upgrade.get("id", "")) == upgrade_id:
			return upgrade.duplicate(true)
	for upgrade in FALLBACKS:
		if str(upgrade.get("id", "")) == upgrade_id:
			return upgrade.duplicate(true)
	return {}


static func has_upgrade(upgrade_id: String) -> bool:
	return not get_upgrade(upgrade_id).is_empty()


static func is_available(
	upgrade: Dictionary,
	stacks: Dictionary,
	unlocked_ids: Array = [],
	excluded_ids: Array = []
) -> bool:
	var upgrade_id := str(upgrade.get("id", ""))
	if excluded_ids.has(upgrade_id):
		return false
	if int(stacks.get(upgrade_id, 0)) >= int(upgrade.get("max_stacks", 1)):
		return false
	var unlock_id := str(upgrade.get("unlock_id", ""))
	if not unlock_id.is_empty() and not unlocked_ids.has(unlock_id):
		return false
	var prerequisites: Dictionary = upgrade.get("prerequisites", {})
	for required_id in prerequisites:
		if int(stacks.get(str(required_id), 0)) < int(prerequisites[required_id]):
			return false
	return true


static func get_synergies() -> Array[Dictionary]:
	return SYNERGIES.duplicate(true)


static func get_synergy(synergy_id: String) -> Dictionary:
	for synergy in SYNERGIES:
		if str(synergy.get("id", "")) == synergy_id:
			return synergy.duplicate(true)
	return {}


static func is_synergy_active(synergy: Dictionary, stacks: Dictionary) -> bool:
	var requirements: Dictionary = synergy.get("requirements", {})
	for required_id in requirements:
		if int(stacks.get(str(required_id), 0)) < int(requirements[required_id]):
			return false
	var any_of: Array = synergy.get("any_of", [])
	if not any_of.is_empty():
		var found := false
		for candidate in any_of:
			if int(stacks.get(str(candidate), 0)) > 0:
				found = true
				break
		if not found:
			return false
	return true


static func active_synergies(stacks: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for synergy in SYNERGIES:
		if is_synergy_active(synergy, stacks):
			result.append(synergy.duplicate(true))
	return result


## Texto curto para a carta: sinergia que esta escolha ativa ou aproxima.
static func synergy_hint_for(upgrade_id: String, stacks: Dictionary) -> String:
	var before: Array[String] = []
	for synergy in active_synergies(stacks):
		before.append(str(synergy.get("id", "")))
	var after_stacks := stacks.duplicate(true)
	after_stacks[upgrade_id] = int(after_stacks.get(upgrade_id, 0)) + 1
	for synergy in active_synergies(after_stacks):
		if not before.has(str(synergy.get("id", ""))):
			return "Ativa sinergia: %s" % str(synergy.get("name", ""))
	for synergy in SYNERGIES:
		if before.has(str(synergy.get("id", ""))):
			continue
		var requirements: Dictionary = synergy.get("requirements", {})
		var any_of: Array = synergy.get("any_of", [])
		if requirements.has(upgrade_id) or any_of.has(upgrade_id):
			return "Sinergia: %s" % str(synergy.get("name", ""))
	return ""


## Peso de oferta (QA item 15): raridade pura tornava habilidade ×5 +
## parceiro ×3 (evolução) praticamente inalcançável em 12-13 escolhas
## (0 ofertas em 60 builds aleatórias simuladas). Habilidades pesam ×2,
## habilidade já possuída ×8 no total (foco de build) e o parceiro de
## evolução de uma habilidade com 2+ stacks pesa ×2.
static func offer_weight(
	upgrade: Dictionary, stacks: Dictionary, rare_weight_multiplier: float = 1.0
) -> float:
	var weight := float(RARITY_WEIGHTS.get(str(upgrade.get("rarity", "comum")), 50.0))
	# Modificador Cartas Raras (item 16): só raridades altas ganham peso.
	if str(upgrade.get("rarity", "")) in ["raro", "épico"]:
		weight *= clampf(rare_weight_multiplier, 0.5, 3.0)
	var upgrade_id := str(upgrade.get("id", ""))
	if str(upgrade.get("category", "")) == "habilidade":
		weight *= 2.0
		if int(stacks.get(upgrade_id, 0)) > 0:
			weight *= 4.0
	for candidate in UPGRADES:
		if str(candidate.get("category", "")) != "evolução":
			continue
		var prerequisites: Dictionary = candidate.get("prerequisites", {})
		var ability_id := str(candidate.get("evolution_of", ""))
		if prerequisites.has(upgrade_id) and upgrade_id != ability_id \
				and int(stacks.get(ability_id, 0)) >= 2:
			weight *= 2.0
			break
	return weight

## Sorteia até `count` cartas distintas, ponderadas por raridade e
## respeitando max_stacks/pré-requisitos/desbloqueios. Se o pool acabar,
## completa com fallbacks repetíveis (cura/moedas).
static func draw_offers(
	stacks: Dictionary,
	count: int = 3,
	rng: RandomNumberGenerator = null,
	unlocked_ids: Array = [],
	excluded_ids: Array = [],
	rare_weight_multiplier: float = 1.0
) -> Array[Dictionary]:
	var random := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		random.randomize()
	var pool: Array[Dictionary] = []
	for upgrade in UPGRADES:
		if is_available(upgrade, stacks, unlocked_ids, excluded_ids):
			pool.append(upgrade.duplicate(true))
	var offers: Array[Dictionary] = []
	# Evolução elegível é recompensa de build montada: entra garantida como
	# uma das cartas (uma por oferta), em vez de depender de sorteio raro.
	var evolutions: Array[Dictionary] = []
	for upgrade in pool:
		if str(upgrade.get("category", "")) == "evolução":
			evolutions.append(upgrade)
	if count > 0 and not evolutions.is_empty():
		var evolution: Dictionary = evolutions[random.randi_range(0, evolutions.size() - 1)]
		offers.append(evolution)
		pool.erase(evolution)
		# Outras evoluções esperam a próxima escolha para não monopolizar a tela.
		for other in evolutions:
			pool.erase(other)
	while offers.size() < count and not pool.is_empty():
		var total := 0.0
		for upgrade in pool:
			total += offer_weight(upgrade, stacks, rare_weight_multiplier)
		var roll := random.randf() * total
		var chosen_index := pool.size() - 1
		for i in range(pool.size()):
			roll -= offer_weight(pool[i], stacks, rare_weight_multiplier)
			if roll <= 0.0:
				chosen_index = i
				break
		offers.append(pool[chosen_index])
		pool.remove_at(chosen_index)
	var fallback_index := 0
	while offers.size() < count:
		offers.append(FALLBACKS[fallback_index % FALLBACKS.size()].duplicate(true))
		fallback_index += 1
	return offers
