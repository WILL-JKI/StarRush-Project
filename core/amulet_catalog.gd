extends RefCounted
class_name AmuletCatalog

## Amuletos funcionais (etapa 37): 15 decisões raras de benefício+custo.
## Este catálogo é a fonte de texto/raridade/peso; os efeitos vivem no
## RunBuild (estado da run) e nos hooks de dano/cura/dash. Números finais
## e desvios do design original estão em docs/AMULETS.md.

const MAX_SLOTS := 3
const RARITY_WEIGHTS := {"incomum": 100.0, "raro": 52.0, "épico": 20.0}

const AMULETS: Array[Dictionary] = [
	{"id": "kings_ring", "icon": "♛", "short": "REI", "rarity": "raro", "color": Color(1.0, 0.78, 0.28),
		"name_pt": "Anel do Rei", "name_en": "Ring of the King",
		"benefit_pt": "+35% de dano causado.", "benefit_en": "+35% damage dealt.",
		"cost_pt": "+25% de dano recebido (inclusive através do escudo).", "cost_en": "+25% damage taken (including through shield).",
		"synergies_pt": "Bram • builds com escudo • dano em área", "synergies_en": "Bram • shield builds • area damage"},
	{"id": "imperfect_clone", "icon": "⧉", "short": "CLONE", "rarity": "épico", "color": Color(0.62, 0.86, 1.0),
		"name_pt": "Clone Imperfeito", "name_en": "Imperfect Clone",
		"benefit_pt": "Cada projétil ganha uma cópia a 45% do dano; habilidades ecoam a 45%; Chicote ganha +1 espírito (teto 7) ou eco do Guardião.",
		"benefit_en": "Every projectile gains a 45%-damage copy; abilities echo at 45%; the Whip gains +1 spirit (cap 7) or a Guardian echo.",
		"cost_pt": "−15% de velocidade de ataque da arma principal.", "cost_en": "−15% main-weapon attack speed.",
		"synergies_pt": "Dispersão • Orbe • Chicote • procs com teto", "synergies_en": "Scatter • Orb • Whip • capped procs"},
	{"id": "blood_pact", "icon": "🩸", "short": "PACTO", "rarity": "raro", "color": Color(0.92, 0.28, 0.34),
		"name_pt": "Pacto de Sangue", "name_en": "Blood Pact",
		"benefit_pt": "Invocações e drones: +50% de dano e 25% mais rápidos.",
		"benefit_en": "Summons and drones: +50% damage and 25% faster.",
		"cost_pt": "Os acertos deles drenam sua vida (teto 2,5 HP/s; nunca abaixo de 1 HP).",
		"cost_en": "Their hits drain your health (cap 2.5 HP/s; never below 1 HP).",
		"synergies_pt": "Chicote • Drone • regeneração • Bram", "synergies_en": "Whip • Drone • regeneration • Bram"},
	{"id": "short_leash", "icon": "⛓", "short": "COLEIRA", "rarity": "incomum", "color": Color(0.55, 0.92, 0.82),
		"name_pt": "Coleira Curta", "name_en": "Short Leash",
		"benefit_pt": "Invocações ficam perto do jogador, a Marca dura o dobro e o Guardião recebe −30% de dano.",
		"benefit_en": "Summons stay close to you, the Mark lasts twice as long and the Guardian takes −30% damage.",
		"cost_pt": "−12% de velocidade de movimento.", "cost_en": "−12% movement speed.",
		"synergies_pt": "Guardião • Matilha defensiva", "synergies_en": "Guardian • defensive Pack"},
	{"id": "glass_heart", "icon": "♡", "short": "VIDRO", "rarity": "raro", "color": Color(1.0, 0.55, 0.72),
		"name_pt": "Coração de Vidro", "name_en": "Glass Heart",
		"benefit_pt": "+15% de chance crítica e +40% de dano crítico.",
		"benefit_en": "+15% critical chance and +40% critical damage.",
		"cost_pt": "−30% de vida máxima.", "cost_en": "−30% maximum health.",
		"synergies_pt": "Yuna • Rajada • Lança • itens de crítico", "synergies_en": "Yuna • Rapid • Lance • crit items"},
	{"id": "lead_boots", "icon": "⬢", "short": "CHUMBO", "rarity": "incomum", "color": Color(0.72, 0.76, 0.86),
		"name_pt": "Botas de Chumbo", "name_en": "Lead Boots",
		"benefit_pt": "+45% de defesa efetiva e imunidade a empurrões comuns.",
		"benefit_en": "+45% effective defense and immunity to common knockback.",
		"cost_pt": "−20% de velocidade de movimento; dash recarrega 35% mais devagar.",
		"cost_en": "−20% movement speed; dash recharges 35% slower.",
		"synergies_pt": "Bram • Espelho Faminto • ficar no círculo seguro", "synergies_en": "Bram • Hungry Mirror • holding safe circles"},
	{"id": "cracked_hourglass", "icon": "⧖", "short": "AMPULHETA", "rarity": "raro", "color": Color(0.95, 0.82, 0.45),
		"name_pt": "Ampulheta Rachada", "name_en": "Cracked Hourglass",
		"benefit_pt": "Recargas de habilidades, dash e Chamado 35% menores.",
		"benefit_en": "Ability, dash and Call cooldowns are 35% shorter.",
		"cost_pt": "Duração de zonas, escudo, marca e efeitos positivos −30%.",
		"cost_en": "Zone, shield, mark and positive-effect duration −30%.",
		"synergies_pt": "Habilidades automáticas • dash ofensivo • Chamado", "synergies_en": "Automatic abilities • offensive dash • Call"},
	{"id": "living_magnet", "icon": "🧲", "short": "ÍMÃ", "rarity": "incomum", "color": Color(0.45, 0.95, 0.72),
		"name_pt": "Ímã Vivo", "name_en": "Living Magnet",
		"benefit_pt": "Raio de magnetismo de XP ×3; coletar gemas dá +18% de velocidade por 1,2s.",
		"benefit_en": "XP magnet radius ×3; collecting gems grants +18% speed for 1.2s.",
		"cost_pt": "Monstros próximos são puxados levemente para você.",
		"cost_en": "Nearby monsters are lightly pulled toward you.",
		"synergies_pt": "Tsuba • área • Matilha • coleta rápida", "synergies_en": "Tsuba • area • Pack • fast collection"},
	{"id": "hungry_mirror", "icon": "◐", "short": "ESPELHO", "rarity": "raro", "color": Color(0.78, 0.62, 1.0),
		"name_pt": "Espelho Faminto", "name_en": "Hungry Mirror",
		"benefit_pt": "Reflete 35% do dano sofrido aos monstros próximos (tetos por acerto/segundo).",
		"benefit_en": "Reflects 35% of damage taken to nearby monsters (per-hit/per-second caps).",
		"cost_pt": "Toda cura recebida é reduzida em 50%.", "cost_en": "All healing received is reduced by 50%.",
		"synergies_pt": "Bram • escudo • Botas de Chumbo", "synergies_en": "Bram • shield • Lead Boots"},
	{"id": "executioners_eye", "icon": "👁", "short": "CARRASCO", "rarity": "incomum", "color": Color(1.0, 0.48, 0.36),
		"name_pt": "Olho do Carrasco", "name_en": "Executioner's Eye",
		"benefit_pt": "+60% de dano em alvos abaixo de 30% de vida (+25% em boss).",
		"benefit_en": "+60% damage to targets below 30% health (+25% to bosses).",
		"cost_pt": "−20% de dano em alvos com vida cheia (≥95%).",
		"cost_en": "−20% damage to full-health targets (≥95%).",
		"synergies_pt": "Lança • área que enfraquece a horda • final de boss", "synergies_en": "Lance • horde-softening area • boss finish"},
	{"id": "thorn_crown", "icon": "♕", "short": "ESPINHOS", "rarity": "raro", "color": Color(0.58, 0.95, 0.48),
		"name_pt": "Coroa de Espinhos", "name_en": "Thorn Crown",
		"benefit_pt": "Dash atravessando monstros causa dano e sangramento (teto de alvos/pilhas).",
		"benefit_en": "Dashing through monsters deals damage and bleeding (target/stack caps).",
		"cost_pt": "Só os primeiros 40% do dash são invulneráveis.",
		"cost_en": "Only the first 40% of the dash is invulnerable.",
		"synergies_pt": "Yuna • Espinhos do Dash • Ampulheta", "synergies_en": "Yuna • Dash Thorns • Hourglass"},
	{"id": "broken_moon", "icon": "☾", "short": "LUA", "rarity": "épico", "color": Color(0.72, 0.78, 1.0),
		"name_pt": "Lua Partida", "name_en": "Broken Moon",
		"benefit_pt": "Alterna 5s de +30% de dano e 5s de −35% de dano recebido.",
		"benefit_en": "Alternates 5s of +30% damage and 5s of −35% damage taken.",
		"cost_pt": "Entre fases: 1s vulnerável (+25% de dano recebido, sem bônus).",
		"cost_en": "Between phases: 1s vulnerable (+25% damage taken, no bonus).",
		"synergies_pt": "Planejar janelas • boss com fases legíveis", "synergies_en": "Planning windows • readable boss phases"},
	{"id": "bottomless_purse", "icon": "👛", "short": "BOLSA", "rarity": "raro", "color": Color(1.0, 0.68, 0.42),
		"name_pt": "Bolsa Sem Fundo", "name_en": "Bottomless Purse",
		"benefit_pt": "25% de chance de item comum coletado vir em dobro; vender rende +50%.",
		"benefit_en": "25% chance for a collected common item to come doubled; selling yields +50%.",
		"cost_pt": "Aceitar outro amuleto consome 1 item comum aleatório (ou 15 moedas da run).",
		"cost_en": "Accepting another amulet consumes 1 random common item (or 15 run coins).",
		"synergies_pt": "Economia • troca • runs longas", "synergies_en": "Economy • trading • long runs"},
	{"id": "true_name", "icon": "✦", "short": "NOME", "rarity": "épico", "color": Color(0.95, 0.62, 0.95),
		"name_pt": "Nome Verdadeiro", "name_en": "True Name",
		"benefit_pt": "O primeiro acerto marca um alvo por 8s: +25% de todo dano nele (+12% em boss).",
		"benefit_en": "Your first hit marks one target for 8s: +25% of all damage to it (+12% to bosses).",
		"cost_pt": "Só um alvo; alvos não marcados sofrem −10% e trocar exige esperar a marca acabar + 6s.",
		"cost_en": "One target only; unmarked targets take −10% and switching requires the mark to end + 6s.",
		"synergies_pt": "Chicote • Lança • foco em elite/boss", "synergies_en": "Whip • Lance • elite/boss focus"},
	{"id": "last_coin", "icon": "◎", "short": "MOEDA", "rarity": "épico", "color": Color(1.0, 0.88, 0.38),
		"name_pt": "Última Moeda", "name_en": "Last Coin",
		"benefit_pt": "Dano fatal deixa você com 25% da vida e 2s de invulnerabilidade (uma vez).",
		"benefit_en": "Fatal damage leaves you at 25% health with 2s invulnerability (once).",
		"cost_pt": "Perde metade das moedas da run e um amuleto é destruído (ela mesma conta).",
		"cost_en": "Lose half your run coins and one amulet is destroyed (itself counts).",
		"synergies_pt": "Builds de risco • primeira tentativa em terreno novo", "synergies_en": "Risk builds • first attempt on new terrain"},
]


static func get_all() -> Array[Dictionary]:
	return AMULETS.duplicate(true)


static func has_amulet(amulet_id: String) -> bool:
	return not get_amulet(amulet_id).is_empty()


static func get_amulet(amulet_id: String) -> Dictionary:
	for amulet in AMULETS:
		if str(amulet.get("id", "")) == amulet_id:
			return amulet.duplicate(true)
	return {}


static func localized(amulet: Dictionary, field: String, locale: String = "pt") -> String:
	var suffix := "en" if locale == "en" else "pt"
	return str(amulet.get(field + "_" + suffix, amulet.get(field + "_pt", "")))


static func rarity_label(rarity: String, locale: String = "pt") -> String:
	if locale == "en":
		match rarity:
			"incomum": return "uncommon"
			"raro": return "rare"
			"épico": return "epic"
	return rarity


## Sorteia ofertas distintas sem repetir possuídos. Peso por raridade;
## épicos continuam raros mesmo com 3 cartas.
static func draw_offers(rng: RandomNumberGenerator, excluded_ids: Array = [], count: int = 3) -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	for amulet in AMULETS:
		if not excluded_ids.has(str(amulet.get("id", ""))):
			pool.append(amulet.duplicate(true))
	var offers: Array[Dictionary] = []
	while offers.size() < count and not pool.is_empty():
		var total := 0.0
		for amulet in pool:
			total += float(RARITY_WEIGHTS.get(str(amulet.get("rarity", "raro")), 50.0))
		var roll := rng.randf() * total
		var picked_index := 0
		for i in range(pool.size()):
			roll -= float(RARITY_WEIGHTS.get(str(pool[i].get("rarity", "raro")), 50.0))
			if roll <= 0.0:
				picked_index = i
				break
		offers.append(pool[picked_index])
		pool.remove_at(picked_index)
	return offers


static func validate() -> Array[String]:
	var errors: Array[String] = []
	if AMULETS.size() != 15:
		errors.append("amuletos funcionais != 15")
	var seen := {}
	for amulet in AMULETS:
		var id := str(amulet.get("id", ""))
		if id.is_empty() or seen.has(id):
			errors.append("id vazio/duplicado: " + id)
		seen[id] = true
		for field in ["name_pt", "name_en", "benefit_pt", "benefit_en", "cost_pt", "cost_en", "synergies_pt", "synergies_en", "rarity", "icon", "short"]:
			if str(amulet.get(field, "")).is_empty():
				errors.append("campo vazio %s em %s" % [field, id])
	return errors
