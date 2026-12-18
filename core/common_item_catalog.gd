extends RefCounted
class_name CommonItemCatalog

## Itens comuns acumuláveis da run (etapa 30), estilo Risk of Rain 2.
##
## Distintos dos upgrades de level up (cartas, teto baixo) e dos amuletos
## de design (etapa 28, benefício+custo, ainda placeholder): aqui são
## pequenos efeitos que empilham sem teto prático (cap alto de segurança)
## com retorno decrescente hiperbólico por efeito:
##
##     bônus(n) = teto * n / (n + meia_vida)
##
## O 1º stack já é legível, o 10º ainda soma, e nenhum item sozinho
## trivializa a run. Efeitos de itens diferentes com a mesma chave somam
## e depois respeitam o teto global da chave (GLOBAL_CAPS).
##
## Raridades: "comum" (fontes controladas da preparação), "incomum" e
## "raro" (troca 3:1 na pausa e altar). Valor de venda é em moedas da run
## (run_coins, creditadas ao fim como o fallback de level up).

const MAX_STACKS := 999
const TRADE_COST := 3
const REROLL_COST := 2
## Troca 3 comuns: 80% incomum, 20% raro.
const TRADE_RARE_CHANCE := 0.20

const GLOBAL_CAPS := {
	"damage": 0.85,
	"cadence": 0.45,
	"move": 0.45,
	"dash": 0.55,
	"max_hp": 220.0,
	"shield": 140.0,
	"shield_regen": 3.0,
	"regen": 4.0,
	"armor": 0.30,
	"magnet": 22.0,
	"xp_gain": 0.60,
	"crit_chance": 0.60,
	"crit_damage": 1.60,
	"projectile_speed": 0.80,
	"duration": 0.80,
	"area": 0.80,
	"proc_chance": 0.65,
	"proc_damage": 220.0,
	"onkill_chance": 0.80,
	"onkill_damage": 260.0,
	"extra_projectile": 0.85,
	"lifesteal": 0.10,
	"ability_cooldown": 0.55,
}

## Rótulo/formato de cada chave de efeito para UI/códice (PT/EN).
const EFFECT_META := {
	"damage": {"pt": "dano", "en": "damage", "kind": "percent"},
	"cadence": {"pt": "cadência", "en": "fire rate", "kind": "percent"},
	"move": {"pt": "velocidade", "en": "move speed", "kind": "percent"},
	"dash": {"pt": "recarga do dash", "en": "dash recharge", "kind": "percent"},
	"max_hp": {"pt": "vida máxima", "en": "max health", "kind": "flat"},
	"shield": {"pt": "escudo", "en": "shield", "kind": "flat"},
	"shield_regen": {"pt": "regen. de escudo/s", "en": "shield regen/s", "kind": "rate"},
	"regen": {"pt": "regen. de vida/s", "en": "health regen/s", "kind": "rate"},
	"armor": {"pt": "armadura", "en": "armor", "kind": "percent"},
	"magnet": {"pt": "magnetismo (m)", "en": "magnet radius (m)", "kind": "flat"},
	"xp_gain": {"pt": "XP", "en": "XP", "kind": "percent"},
	"crit_chance": {"pt": "chance crítica", "en": "crit chance", "kind": "percent"},
	"crit_damage": {"pt": "dano crítico", "en": "crit damage", "kind": "percent"},
	"projectile_speed": {"pt": "vel. de projétil", "en": "projectile speed", "kind": "percent"},
	"duration": {"pt": "duração", "en": "duration", "kind": "percent"},
	"area": {"pt": "área", "en": "area", "kind": "percent"},
	"proc_chance": {"pt": "chance ao acertar", "en": "on-hit chance", "kind": "percent"},
	"proc_damage": {"pt": "dano ao acertar", "en": "on-hit damage", "kind": "flat"},
	"onkill_chance": {"pt": "chance ao abater", "en": "on-kill chance", "kind": "percent"},
	"onkill_damage": {"pt": "explosão ao abater", "en": "on-kill blast", "kind": "flat"},
	"extra_projectile": {"pt": "projétil extra", "en": "extra projectile", "kind": "percent"},
	"lifesteal": {"pt": "roubo de vida", "en": "lifesteal", "kind": "percent"},
	"ability_cooldown": {"pt": "recarga de habilidades", "en": "ability cooldown", "kind": "percent"},
}

## effects: {chave: [teto, meia_vida]} — bônus = teto*n/(n+meia_vida).
const ITEMS: Array[Dictionary] = [
	# ------------------------------------------------------------- comuns
	{
		"id": "star_shard", "icon": "✦", "color": Color(1.0, 0.62, 0.25),
		"rarity": "comum", "weight": 100.0, "sell_value": 4,
		"name_pt": "Estilhaço Estelar", "name_en": "Star Shard",
		"desc_pt": "Um fragmento quente que afia cada disparo.",
		"desc_en": "A warm fragment that sharpens every shot.",
		"formula_pt": "Dano +40%·n/(n+9) (×1 ≈ +4%, teto +40%).",
		"formula_en": "Damage +40%·n/(n+9) (×1 ≈ +4%, cap +40%).",
		"effects": {"damage": [0.40, 9.0]},
	},
	{
		"id": "comet_gear", "icon": "≫", "color": Color(0.35, 0.85, 1.0),
		"rarity": "comum", "weight": 95.0, "sell_value": 4,
		"name_pt": "Engrenagem Cometa", "name_en": "Comet Gear",
		"desc_pt": "Gira sozinha e puxa o gatilho junto.",
		"desc_en": "Spins on its own and pulls the trigger with you.",
		"formula_pt": "Cadência: recarga −28%·n/(n+13) (×1 ≈ −2%).",
		"formula_en": "Fire rate: cooldown −28%·n/(n+13) (×1 ≈ −2%).",
		"effects": {"cadence": [0.28, 13.0]},
	},
	{
		"id": "wind_ribbon", "icon": "»", "color": Color(0.40, 0.95, 0.80),
		"rarity": "comum", "weight": 95.0, "sell_value": 4,
		"name_pt": "Fita do Vento", "name_en": "Wind Ribbon",
		"desc_pt": "Amarrada no pulso, nunca para de tremular.",
		"desc_en": "Tied to your wrist, it never stops fluttering.",
		"formula_pt": "Velocidade +30%·n/(n+14) (×1 ≈ +2%).",
		"formula_en": "Move speed +30%·n/(n+14) (×1 ≈ +2%).",
		"effects": {"move": [0.30, 14.0]},
	},
	{
		"id": "dash_spark", "icon": "↯", "color": Color(1.0, 0.90, 0.35),
		"rarity": "comum", "weight": 85.0, "sell_value": 4,
		"name_pt": "Faísca do Dash", "name_en": "Dash Spark",
		"desc_pt": "Guarda o impulso do dash para o próximo.",
		"desc_en": "Banks the dash impulse for the next one.",
		"formula_pt": "Recarga do dash −35%·n/(n+11) (×1 ≈ −2,9%).",
		"formula_en": "Dash cooldown −35%·n/(n+11) (×1 ≈ −2.9%).",
		"effects": {"dash": [0.35, 11.0]},
	},
	{
		"id": "nebula_heart", "icon": "♥", "color": Color(1.0, 0.40, 0.55),
		"rarity": "comum", "weight": 100.0, "sell_value": 4,
		"name_pt": "Coração de Nebulosa", "name_en": "Nebula Heart",
		"desc_pt": "Late devagar, mas nunca para.",
		"desc_en": "Beats slowly, but never stops.",
		"formula_pt": "Vida máxima +120·n/(n+11) (×1 = +10, cura o ganho).",
		"formula_en": "Max health +120·n/(n+11) (×1 = +10, heals the gain).",
		"effects": {"max_hp": [120.0, 11.0]},
	},
	{
		"id": "aegis_petal", "icon": "◈", "color": Color(0.45, 0.70, 1.0),
		"rarity": "comum", "weight": 85.0, "sell_value": 4,
		"name_pt": "Pétala Égide", "name_en": "Aegis Petal",
		"desc_pt": "Uma pétala dura que volta a crescer após o golpe.",
		"desc_en": "A hard petal that regrows after taking a hit.",
		"formula_pt": "Escudo +90·n/(n+8) e regen. 1,6·n/(n+7)/s após 5s sem dano.",
		"formula_en": "Shield +90·n/(n+8) and regen 1.6·n/(n+7)/s after 5s without damage.",
		"effects": {"shield": [90.0, 8.0], "shield_regen": [1.6, 7.0]},
	},
	{
		"id": "dew_vial", "icon": "+", "color": Color(0.45, 1.0, 0.55),
		"rarity": "comum", "weight": 90.0, "sell_value": 4,
		"name_pt": "Frasco de Orvalho", "name_en": "Dew Vial",
		"desc_pt": "Orvalho de estrela: fecha feridas aos poucos.",
		"desc_en": "Star dew: closes wounds little by little.",
		"formula_pt": "Regeneração +2,4·n/(n+11)/s (×1 = +0,2/s).",
		"formula_en": "Regeneration +2.4·n/(n+11)/s (×1 = +0.2/s).",
		"effects": {"regen": [2.4, 11.0]},
	},
	{
		"id": "bark_plate", "icon": "⬢", "color": Color(0.65, 0.50, 0.30),
		"rarity": "comum", "weight": 80.0, "sell_value": 4,
		"name_pt": "Placa de Casca", "name_en": "Bark Plate",
		"desc_pt": "Casca de árvore antiga, leve e teimosa.",
		"desc_en": "Ancient bark, light and stubborn.",
		"formula_pt": "Armadura +18%·n/(n+8) (×1 = +2%, soma com upgrades).",
		"formula_en": "Armor +18%·n/(n+8) (×1 = +2%, stacks with upgrades).",
		"effects": {"armor": [0.18, 8.0]},
	},
	{
		"id": "magnet_seed", "icon": "◎", "color": Color(0.30, 0.90, 0.95),
		"rarity": "comum", "weight": 90.0, "sell_value": 4,
		"name_pt": "Semente Ímã", "name_en": "Magnet Seed",
		"desc_pt": "Atrai gemas como se fossem chuva.",
		"desc_en": "Pulls gems in like rain.",
		"formula_pt": "Magnetismo de XP +14·n/(n+13)m (×1 ≈ +0,9m).",
		"formula_en": "XP magnet +14·n/(n+13)m (×1 ≈ +0.9m).",
		"effects": {"magnet": [14.0, 13.0]},
	},
	{
		"id": "curious_lens", "icon": "◆", "color": Color(0.75, 0.95, 0.45),
		"rarity": "comum", "weight": 80.0, "sell_value": 4,
		"name_pt": "Lente Curiosa", "name_en": "Curious Lens",
		"desc_pt": "Quem olha o céu aprende mais rápido.",
		"desc_en": "Those who watch the sky learn faster.",
		"formula_pt": "XP +35%·n/(n+16) (×1 ≈ +2%).",
		"formula_en": "XP +35%·n/(n+16) (×1 ≈ +2%).",
		"effects": {"xp_gain": [0.35, 16.0]},
	},
	{
		"id": "crit_prism", "icon": "◇", "color": Color(0.95, 0.55, 1.0),
		"rarity": "comum", "weight": 85.0, "sell_value": 4,
		"name_pt": "Prisma Crítico", "name_en": "Crit Prism",
		"desc_pt": "Quebra a luz no ponto exato da fraqueza.",
		"desc_en": "Splits light exactly at the weak point.",
		"formula_pt": "Crítico +35%·n/(n+16) de chance e +80%·n/(n+15) de dano (base +75%).",
		"formula_en": "Crit +35%·n/(n+16) chance and +80%·n/(n+15) damage (base +75%).",
		"effects": {"crit_chance": [0.35, 16.0], "crit_damage": [0.80, 15.0]},
	},
	{
		"id": "split_filament", "icon": "➶", "color": Color(0.55, 0.75, 1.0),
		"rarity": "comum", "weight": 80.0, "sell_value": 4,
		"name_pt": "Filamento Veloz", "name_en": "Swift Filament",
		"desc_pt": "Projéteis escorregam pelo ar sem atrito.",
		"desc_en": "Projectiles slip through the air without friction.",
		"formula_pt": "Velocidade de projétil +45%·n/(n+14) (×1 ≈ +3%).",
		"formula_en": "Projectile speed +45%·n/(n+14) (×1 ≈ +3%).",
		"effects": {"projectile_speed": [0.45, 14.0]},
	},
	{
		"id": "long_fuse", "icon": "◷", "color": Color(0.85, 0.80, 0.55),
		"rarity": "comum", "weight": 75.0, "sell_value": 4,
		"name_pt": "Pavio Longo", "name_en": "Long Fuse",
		"desc_pt": "Tudo que você acende dura um pouco mais.",
		"desc_en": "Everything you light lasts a little longer.",
		"formula_pt": "Duração de projéteis/zonas +45%·n/(n+14) (×1 ≈ +3%).",
		"formula_en": "Projectile/zone duration +45%·n/(n+14) (×1 ≈ +3%).",
		"effects": {"duration": [0.45, 14.0]},
	},
	{
		"id": "wide_bloom", "icon": "◉", "color": Color(1.0, 0.55, 0.80),
		"rarity": "comum", "weight": 75.0, "sell_value": 4,
		"name_pt": "Flor Ampla", "name_en": "Wide Bloom",
		"desc_pt": "Abre pétalas maiores a cada estação.",
		"desc_en": "Opens wider petals every season.",
		"formula_pt": "Área de explosões/habilidades +45%·n/(n+14) (×1 ≈ +3%).",
		"formula_en": "Explosion/ability area +45%·n/(n+14) (×1 ≈ +3%).",
		"effects": {"area": [0.45, 14.0]},
	},
	{
		"id": "thorn_bead", "icon": "♧", "color": Color(0.55, 0.95, 0.40),
		"rarity": "comum", "weight": 80.0, "sell_value": 4,
		"name_pt": "Conta de Espinho", "name_en": "Thorn Bead",
		"desc_pt": "Às vezes o acerto volta com um espinho a mais.",
		"desc_en": "Sometimes the hit comes back with an extra thorn.",
		"formula_pt": "Ao acertar: 30%·n/(n+14) de chance de +90·n/(n+9) de dano.",
		"formula_en": "On hit: 30%·n/(n+14) chance for +90·n/(n+9) damage.",
		"effects": {"proc_chance": [0.30, 14.0], "proc_damage": [90.0, 9.0]},
	},
	{
		"id": "ember_moth", "icon": "☄", "color": Color(1.0, 0.50, 0.30),
		"rarity": "comum", "weight": 80.0, "sell_value": 4,
		"name_pt": "Mariposa Brasa", "name_en": "Ember Moth",
		"desc_pt": "Segue você e explode de alegria nos abates.",
		"desc_en": "Follows you and bursts with joy on kills.",
		"formula_pt": "Ao abater: 45%·n/(n+10) de chance de explosão de 110·n/(n+10).",
		"formula_en": "On kill: 45%·n/(n+10) chance for a 110·n/(n+10) blast.",
		"effects": {"onkill_chance": [0.45, 10.0], "onkill_damage": [110.0, 10.0]},
	},
	# ----------------------------------------------------------- incomuns
	{
		"id": "twin_comet", "icon": "☄☄", "color": Color(0.45, 0.90, 1.0),
		"rarity": "incomum", "weight": 24.0, "sell_value": 10,
		"name_pt": "Cometa Gêmeo", "name_en": "Twin Comet",
		"desc_pt": "Um segundo cometa tenta acompanhar o primeiro.",
		"desc_en": "A second comet tries to keep up with the first.",
		"formula_pt": "Chance de projétil extra 65%·n/(n+2) e dano +25%·n/(n+4).",
		"formula_en": "Extra projectile chance 65%·n/(n+2) and damage +25%·n/(n+4).",
		"effects": {"extra_projectile": [0.65, 2.0], "damage": [0.25, 4.0]},
	},
	{
		"id": "phase_boots", "icon": "»»", "color": Color(0.60, 0.55, 1.0),
		"rarity": "incomum", "weight": 24.0, "sell_value": 10,
		"name_pt": "Botas de Fase", "name_en": "Phase Boots",
		"desc_pt": "Um passo aqui, outro meio segundo à frente.",
		"desc_en": "One step here, the next half a second ahead.",
		"formula_pt": "Velocidade +25%·n/(n+3) e dash −30%·n/(n+3).",
		"formula_en": "Move speed +25%·n/(n+3) and dash −30%·n/(n+3).",
		"effects": {"move": [0.25, 3.0], "dash": [0.30, 3.0]},
	},
	{
		"id": "vampiric_seed", "icon": "♥+", "color": Color(0.85, 0.25, 0.40),
		"rarity": "incomum", "weight": 22.0, "sell_value": 10,
		"name_pt": "Semente Vampírica", "name_en": "Vampiric Seed",
		"desc_pt": "Bebe um gole de cada acerto e devolve vida.",
		"desc_en": "Sips from every hit and gives health back.",
		"formula_pt": "Roubo de vida 7%·n/(n+3) do dano (teto de cura/s na run).",
		"formula_en": "Lifesteal 7%·n/(n+3) of damage (heal/s capped in run).",
		"effects": {"lifesteal": [0.07, 3.0]},
	},
	{
		"id": "storm_capacitor", "icon": "ϟ", "color": Color(0.65, 0.90, 1.0),
		"rarity": "incomum", "weight": 22.0, "sell_value": 10,
		"name_pt": "Capacitor de Tempestade", "name_en": "Storm Capacitor",
		"desc_pt": "Acumula raio até o próximo acerto descarregar.",
		"desc_en": "Stores lightning until the next hit discharges it.",
		"formula_pt": "Ao acertar 40%·n/(n+3) p/ +140·n/(n+3); habilidades −25%·n/(n+4).",
		"formula_en": "On hit 40%·n/(n+3) for +140·n/(n+3); abilities −25%·n/(n+4).",
		"effects": {"proc_chance": [0.40, 3.0], "proc_damage": [140.0, 3.0], "ability_cooldown": [0.25, 4.0]},
	},
	# --------------------------------------------------------------- raros
	{
		"id": "eclipse_core", "icon": "◐", "color": Color(1.0, 0.78, 0.30),
		"rarity": "raro", "weight": 8.0, "sell_value": 22,
		"name_pt": "Núcleo do Eclipse", "name_en": "Eclipse Core",
		"desc_pt": "Um sol pequeno guardado atrás da lua.",
		"desc_en": "A small sun kept behind the moon.",
		"formula_pt": "Dano +60%·n/(n+2), dano crítico +120%·n/(n+2), explosão ao abater.",
		"formula_en": "Damage +60%·n/(n+2), crit damage +120%·n/(n+2), on-kill blast.",
		"effects": {"damage": [0.60, 2.0], "crit_damage": [1.20, 2.0], "onkill_chance": [0.50, 2.0], "onkill_damage": [160.0, 2.0]},
	},
	{
		"id": "chrono_heart", "icon": "◷★", "color": Color(0.80, 0.65, 1.0),
		"rarity": "raro", "weight": 8.0, "sell_value": 22,
		"name_pt": "Coração Crono", "name_en": "Chrono Heart",
		"desc_pt": "Bate fora do tempo; tudo ao redor acelera.",
		"desc_en": "Beats outside time; everything around it speeds up.",
		"formula_pt": "Habilidades −45%·n/(n+2), cadência −25%·n/(n+2), duração +40%·n/(n+2).",
		"formula_en": "Abilities −45%·n/(n+2), fire rate −25%·n/(n+2), duration +40%·n/(n+2).",
		"effects": {"ability_cooldown": [0.45, 2.0], "cadence": [0.25, 2.0], "duration": [0.40, 2.0]},
	},
]


static func get_all() -> Array[Dictionary]:
	return ITEMS.duplicate(true)


static func get_item(item_id: String) -> Dictionary:
	for item in ITEMS:
		if str(item.get("id", "")) == item_id:
			return item.duplicate(true)
	return {}


static func has_item(item_id: String) -> bool:
	return not get_item(item_id).is_empty()


static func by_rarity(rarity: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in ITEMS:
		if str(item.get("rarity", "")) == rarity:
			result.append(item.duplicate(true))
	return result


static func rarity_label(rarity: String, locale: String = "pt") -> String:
	if locale == "en":
		return {"comum": "Common", "incomum": "Uncommon", "raro": "Rare"}.get(rarity, rarity)
	return {"comum": "Comum", "incomum": "Incomum", "raro": "Raro"}.get(rarity, rarity)


static func item_name(item: Dictionary, locale: String = "pt") -> String:
	return str(item.get("name_en" if locale == "en" else "name_pt", item.get("id", "")))


static func item_description(item: Dictionary, locale: String = "pt") -> String:
	return str(item.get("desc_en" if locale == "en" else "desc_pt", ""))


static func item_formula(item: Dictionary, locale: String = "pt") -> String:
	return str(item.get("formula_en" if locale == "en" else "formula_pt", ""))


## Bônus hiperbólico de um efeito com n stacks: teto*n/(n+meia_vida).
static func effect_value(item: Dictionary, key: String, stacks: int) -> float:
	if stacks <= 0:
		return 0.0
	var effects: Dictionary = item.get("effects", {})
	if not effects.has(key):
		return 0.0
	var spec: Array = effects[key]
	var cap := float(spec[0])
	var half := maxf(0.01, float(spec[1]))
	return cap * float(stacks) / (float(stacks) + half)


## Agrega todos os stacks {item_id: n} por chave, com teto global.
static func aggregate(item_stacks: Dictionary) -> Dictionary:
	var totals := {}
	for key in GLOBAL_CAPS:
		totals[key] = 0.0
	for item in ITEMS:
		var n := clampi(int(item_stacks.get(str(item.get("id", "")), 0)), 0, MAX_STACKS)
		if n <= 0:
			continue
		var effects: Dictionary = item.get("effects", {})
		for key in effects:
			totals[key] = float(totals.get(key, 0.0)) + effect_value(item, str(key), n)
	for key in GLOBAL_CAPS:
		totals[key] = minf(float(totals[key]), float(GLOBAL_CAPS[key]))
	return totals


static func format_effect(key: String, value: float, locale: String = "pt") -> String:
	var meta: Dictionary = EFFECT_META.get(key, {})
	var label := str(meta.get("en" if locale == "en" else "pt", key))
	match str(meta.get("kind", "percent")):
		"percent":
			return "%s +%s%%" % [label, _trim_number(value * 100.0)]
		"rate":
			return "%s +%s" % [label, _trim_number(value)]
		_:
			return "%s +%s" % [label, _trim_number(value)]


static func _trim_number(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	return "%.1f" % value


## Texto do efeito atual de um item com n stacks (para pausa/códice).
static func current_effect_text(item: Dictionary, stacks: int, locale: String = "pt") -> String:
	if stacks <= 0:
		return item_formula(item, locale)
	var parts: Array[String] = []
	var effects: Dictionary = item.get("effects", {})
	for key in effects:
		parts.append(format_effect(str(key), effect_value(item, str(key), stacks), locale))
	return " • ".join(parts)


## Sorteio ponderado dentro de uma raridade; exclude_ids evita repetir a
## outra opção de uma escolha (baú/elite) quando o pool permite.
static func draw(rarity: String, rng: RandomNumberGenerator, exclude_ids: Array = []) -> Dictionary:
	var pool := by_rarity(rarity)
	if pool.is_empty():
		return {}
	var candidates: Array[Dictionary] = []
	for item in pool:
		if not exclude_ids.has(str(item.get("id", ""))):
			candidates.append(item)
	if candidates.is_empty():
		candidates = pool
	var total := 0.0
	for item in candidates:
		total += maxf(0.01, float(item.get("weight", 1.0)))
	var roll := rng.randf() * total
	for item in candidates:
		roll -= maxf(0.01, float(item.get("weight", 1.0)))
		if roll <= 0.0:
			return item
	return candidates[candidates.size() - 1]


## Resultado da troca 3 comuns: incomum (80%) ou raro (20%).
static func draw_trade_result(rng: RandomNumberGenerator) -> Dictionary:
	var rarity := "raro" if rng.randf() < TRADE_RARE_CHANCE else "incomum"
	return draw(rarity, rng)
