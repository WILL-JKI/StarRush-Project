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
		"id": "damage", "name": "Potência Estelar", "category": "status",
		"rarity": "comum", "max_stacks": 8, "stat": "damage_multiplier", "value": 0.12,
		"description": "+12% de dano do disparo e das habilidades.",
		"tags": ["dano"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "cadence", "name": "Cadência Orbital", "category": "status",
		"rarity": "comum", "max_stacks": 6, "stat": "attack_cooldown_multiplier", "value": 0.92,
		"description": "Dispara 8% mais rápido.",
		"tags": ["dano", "cadência"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "move_speed", "name": "Passos de Cometa", "category": "status",
		"rarity": "comum", "max_stacks": 5, "stat": "move_speed_multiplier", "value": 0.06,
		"description": "+6% de velocidade de movimento e corrida.",
		"tags": ["mobilidade"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "vitality", "name": "Coração de Nebulosa", "category": "status",
		"rarity": "comum", "max_stacks": 6, "stat": "max_hp_bonus", "value": 15.0,
		"description": "+15 de vida máxima e cura 15 agora.",
		"tags": ["vida"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "projectile_speed", "name": "Projéteis Velozes", "category": "status",
		"rarity": "incomum", "max_stacks": 5, "stat": "projectile_speed_multiplier", "value": 0.15,
		"description": "+15% de velocidade dos projéteis.",
		"tags": ["dano", "projétil"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "magnet", "name": "Ímã de Poeira Estelar", "category": "status",
		"rarity": "comum", "max_stacks": 5, "stat": "magnet_bonus", "value": 2.5,
		"description": "+2,5m de raio de magnetismo de XP.",
		"tags": ["xp", "coleta"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "dash_recharge", "name": "Dash Recarregado", "category": "status",
		"rarity": "incomum", "max_stacks": 5, "stat": "dash_cooldown_multiplier", "value": 0.88,
		"description": "Recarga do dash 12% mais rápida.",
		"tags": ["mobilidade", "dash"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "regen", "name": "Regeneração Lenta", "category": "status",
		"rarity": "incomum", "max_stacks": 5, "stat": "regen_per_second", "value": 0.6,
		"description": "Recupera 0,6 de vida por segundo.",
		"tags": ["vida", "sustentação"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "armor", "name": "Placas de Asteroide", "category": "status",
		"rarity": "raro", "max_stacks": 5, "stat": "armor_percent", "value": 0.04,
		"description": "Reduz todo dano recebido em 4%.",
		"tags": ["vida", "defesa"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "xp_gain", "name": "Mente Curiosa", "category": "status",
		"rarity": "incomum", "max_stacks": 5, "stat": "xp_gain_multiplier", "value": 0.12,
		"description": "+12% de XP coletado.",
		"tags": ["xp"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "orbit_blades", "name": "Lâminas Orbitais", "category": "habilidade",
		"rarity": "raro", "max_stacks": 5, "ability": "orbit_blades",
		"description": "Lâminas giram ao redor da Tsuba e cortam quem encostar. Mais stacks = mais lâminas e dano.",
		"tags": ["habilidade", "área", "dano"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "nova_pulse", "name": "Pulso Nova", "category": "habilidade",
		"rarity": "raro", "max_stacks": 5, "ability": "nova_pulse",
		"description": "Uma onda periódica empurra o dano para todos os inimigos próximos.",
		"tags": ["habilidade", "área", "dano"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "seeker_missile", "name": "Míssil Buscador", "category": "habilidade",
		"rarity": "épico", "max_stacks": 5, "ability": "seeker_missile",
		"description": "Lança periodicamente um míssil que persegue o inimigo mais próximo e explode.",
		"tags": ["habilidade", "projétil", "dano"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "chain_lightning", "name": "Corrente Elétrica", "category": "habilidade",
		"rarity": "épico", "max_stacks": 5, "ability": "chain_lightning",
		"description": "Um raio atinge o inimigo próximo e salta para os vizinhos. Mais stacks = mais saltos e dano. (Desbloqueada na loja.)",
		"tags": ["habilidade", "raio", "dano", "loja"], "unlock_id": "shop_chain_lightning", "prerequisites": {},
	},
	{
		"id": "meteor_rain", "name": "Chuva de Meteoros", "category": "habilidade",
		"rarity": "épico", "max_stacks": 5, "ability": "meteor_rain",
		"description": "Meteoros telegrafados caem sobre os inimigos em área. Mais stacks = mais meteoros e dano. (Desbloqueada na loja.)",
		"tags": ["habilidade", "área", "dano", "loja"], "unlock_id": "shop_meteor_rain", "prerequisites": {},
	},
]

const FALLBACKS: Array[Dictionary] = [
	{
		"id": "fallback_heal", "name": "Banquete de Emergência", "category": "especial",
		"rarity": "especial", "max_stacks": 999, "stat": "instant_heal", "value": 35.0,
		"description": "Cura 35 de vida agora.",
		"tags": ["vida", "fallback"], "unlock_id": "", "prerequisites": {},
	},
	{
		"id": "fallback_coins", "name": "Bolsa de Moedas", "category": "especial",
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
	unlocked_ids: Array = []
) -> bool:
	var upgrade_id := str(upgrade.get("id", ""))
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


## Sorteia até `count` cartas distintas, ponderadas por raridade e
## respeitando max_stacks/pré-requisitos/desbloqueios. Se o pool acabar,
## completa com fallbacks repetíveis (cura/moedas).
static func draw_offers(
	stacks: Dictionary,
	count: int = 3,
	rng: RandomNumberGenerator = null,
	unlocked_ids: Array = []
) -> Array[Dictionary]:
	var random := rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		random.randomize()
	var pool: Array[Dictionary] = []
	for upgrade in UPGRADES:
		if is_available(upgrade, stacks, unlocked_ids):
			pool.append(upgrade.duplicate(true))
	var offers: Array[Dictionary] = []
	while offers.size() < count and not pool.is_empty():
		var total := 0.0
		for upgrade in pool:
			total += float(RARITY_WEIGHTS.get(str(upgrade.get("rarity", "comum")), 50.0))
		var roll := random.randf() * total
		var chosen_index := pool.size() - 1
		for i in range(pool.size()):
			roll -= float(RARITY_WEIGHTS.get(str(pool[i].get("rarity", "comum")), 50.0))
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
