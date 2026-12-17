extends RefCounted
class_name ShopCatalog

## Catálogo único da loja fora da run (meta-progressão) e dos personagens.
##
## Regras de design (definidas com o Will):
## - A loja fica FORA da run e vende desbloqueios horizontais (personagens,
##   habilidades novas no pool, opções/modos), não status permanente em excesso.
## - Habilidade comprada NÃO é ganha direto: ela entra no pool de cartas do
##   level up (via `unlock_id` do UpgradeCatalog).
## - Troca de boss é item especial e caro: só vale para terreno já concluído
##   e nunca conclui/desbloqueia terreno pela primeira vez.
## - Preços calibrados pelas recompensas: Floresta 1 paga 100, Floresta 2
##   paga 180, Floresta 3 paga 260 (+ bônus de invocação antecipada/expert,
##   e derrota paga parcial). Ou seja: a primeira habilidade sai em ~2 runs
##   da Floresta 1; personagem/expert/estratégia pedem progredir; troca de boss é meta
##   de longo prazo.
##
## Para adicionar item: nova entrada em ITEMS com id único. Para personagem
## novo: entrada em CHARACTERS + item de loja com `character_id`.

const DEFAULT_CHARACTER_ID := "tsuba"

const CHARACTERS: Array[Dictionary] = [
	{
		"id": "tsuba",
		"name": "Tsuba",
		"description": "A exploradora original. Equilibrada em tudo, sem fraqueza clara.",
		"passive": "Passiva: nenhuma (base de comparação).",
		"scene_path": "res://characters/tsuba/tsuba.tscn",
		"price": 0,
		"stat_multipliers": {
			"move_speed": 1.0, "sprint_speed": 1.0, "dash_cooldown": 1.0,
			"attack_damage": 1.0, "attack_cooldown": 1.0, "max_hp": 1.0,
		},
		"outline_color": Color(0.006104508, 0.066965304, 0.0, 1.0),
		"accessory_color": Color(0.45, 0.95, 1.0),
		"accessory": "",
	},
	{
		"id": "yuna",
		"name": "Yuna, a Cometa",
		"description": "Prima veloz da Tsuba que corre atrás de estrelas cadentes. Joga no limite: rápida e frágil.",
		"passive": "Passiva: +12% velocidade, dash recarrega 15% mais rápido, -10% de vida máxima.",
		"scene_path": "res://characters/tsuba/tsuba.tscn",
		"price": 300,
		"stat_multipliers": {
			"move_speed": 1.12, "sprint_speed": 1.12, "dash_cooldown": 0.85,
			"attack_damage": 1.0, "attack_cooldown": 1.0, "max_hp": 0.90,
		},
		"outline_color": Color(0.85, 0.25, 0.75, 1.0),
		"accessory_color": Color(1.0, 0.45, 0.9),
		"accessory": "comet_shard",
	},
	{
		"id": "bram",
		"name": "Bram, o Baluarte",
		"description": "Guardião lento e pesado que transforma posicionamento em sobrevivência. Bate mais forte, mas demora para reposicionar.",
		"passive": "Passiva: +25% vida máxima, +10% dano, começa cada run com escudo de 25; -8% velocidade e disparo 8% mais lento.",
		"passive_id": "bulwark_shield",
		"scene_path": "res://characters/tsuba/tsuba.tscn",
		"price": 450,
		"stat_multipliers": {
			"move_speed": 0.92, "sprint_speed": 0.92, "dash_cooldown": 1.0,
			"attack_damage": 1.10, "attack_cooldown": 1.08, "max_hp": 1.25,
		},
		"outline_color": Color(0.95, 0.55, 0.12, 1.0),
		"accessory_color": Color(1.0, 0.68, 0.22),
		"accessory": "bulwark_shield",
	},
]

const ITEMS: Array[Dictionary] = [
	{
		"id": "character_yuna",
		"category": "personagens",
		"name": "Yuna, a Cometa",
		"description": "Novo personagem jogável: +12% velocidade, dash 15% mais rápido, -10% vida máxima. Selecione na loja depois de comprar.",
		"price": 300,
		"character_id": "yuna",
		"unlock_id": "",
		"requires_completed_terrain": "",
	},
	{
		"id": "ability_chain_lightning",
		"category": "habilidades",
		"name": "Corrente Elétrica",
		"description": "Desbloqueia a habilidade no pool do level up: raios que saltam entre inimigos próximos.",
		"price": 180,
		"character_id": "",
		"unlock_id": "shop_chain_lightning",
		"requires_completed_terrain": "",
	},
	{
		"id": "ability_meteor_rain",
		"category": "habilidades",
		"name": "Chuva de Meteoros",
		"description": "Desbloqueia a habilidade no pool do level up: meteoros telegrafados caem sobre os inimigos.",
		"price": 240,
		"character_id": "",
		"unlock_id": "shop_meteor_rain",
		"requires_completed_terrain": "floresta_1",
	},
	{
		"id": "option_expert_mode",
		"category": "opcoes",
		"name": "Modo Expert",
		"description": "Opção ativável no hub: horda mais densa e forte, boss +25% HP, recompensa +50% de moedas.",
		"price": 250,
		"character_id": "",
		"unlock_id": "expert_mode",
		"requires_completed_terrain": "floresta_1",
	},
	{
		"id": "option_boss_swap",
		"category": "opcoes",
		"name": "Troca de Boss",
		"description": "Item especial: em terreno já concluído, escolha outro boss para enfrentar na run (recompensa normal; não desbloqueia terreno novo).",
		"price": 600,
		"character_id": "",
		"unlock_id": "boss_swap",
		"requires_completed_terrain": "floresta_1",
	},
	{
		"id": "character_bram",
		"category": "personagens",
		"name": "Bram, o Baluarte",
		"description": "Novo personagem tanque: +25% vida, +10% dano e escudo inicial de 25 por run; mais lento. Exige concluir a Floresta 2.",
		"price": 450,
		"character_id": "bram",
		"unlock_id": "",
		"requires_completed_terrain": "floresta_2",
	},
	{
		"id": "ability_drone_companion",
		"category": "habilidades",
		"name": "Drone Companheiro",
		"description": "Desbloqueia a habilidade no pool do level up: drone orbital que atira no inimigo próximo; stacks altos adicionam drones.",
		"price": 260,
		"character_id": "",
		"unlock_id": "shop_drone_companion",
		"requires_completed_terrain": "floresta_1",
	},
	{
		"id": "ability_dash_thorns",
		"category": "habilidades",
		"name": "Espinhos do Dash",
		"description": "Desbloqueia a habilidade no pool do level up: o dash deixa trilha de espinhos que fere e desacelera monstros.",
		"price": 220,
		"character_id": "",
		"unlock_id": "shop_dash_thorns",
		"requires_completed_terrain": "floresta_1",
	},
	{
		"id": "option_strategy_table",
		"category": "opcoes",
		"name": "Mesa de Estratégia",
		"description": "Opção horizontal permanente: em cada run, 2 rerolls de cartas [Q] e 1 banimento de carta no level up. Não concede status.",
		"price": 320,
		"character_id": "",
		"unlock_id": "strategy_table",
		"requires_completed_terrain": "floresta_1",
	},
]

const CATEGORIES: Array[Dictionary] = [
	{"id": "personagens", "name": "Personagens"},
	{"id": "habilidades", "name": "Habilidades"},
	{"id": "opcoes", "name": "Opções"},
]


static func get_characters() -> Array[Dictionary]:
	return CHARACTERS.duplicate(true)


static func get_character(character_id: String) -> Dictionary:
	for character in CHARACTERS:
		if str(character.get("id", "")) == character_id:
			return character.duplicate(true)
	return CHARACTERS[0].duplicate(true)


static func has_character(character_id: String) -> bool:
	for character in CHARACTERS:
		if str(character.get("id", "")) == character_id:
			return true
	return false


static func get_items() -> Array[Dictionary]:
	return ITEMS.duplicate(true)


static func get_item(item_id: String) -> Dictionary:
	for item in ITEMS:
		if str(item.get("id", "")) == item_id:
			return item.duplicate(true)
	return {}


static func items_in_category(category_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item in ITEMS:
		if str(item.get("category", "")) == category_id:
			result.append(item.duplicate(true))
	return result
