extends RefCounted
class_name CodexCatalog

## Códice (item 13): descrições/dicas complementares derivadas dos
## catálogos existentes de bosses, terrenos, upgrades, loja e inimigos.
## Contadores e desbloqueios vivem no MetaProgression; aqui fica só o
## conteúdo editorial que não pertence aos catálogos de gameplay.

const BossCatalog := preload("res://bosses/boss_catalog.gd")
const TerrainCatalog := preload("res://arenas/terrain_catalog.gd")
const UpgradeCatalogScript := preload("res://core/upgrade_catalog.gd")
const ShopCatalogScript := preload("res://core/shop_catalog.gd")
const RunEnemyScript := preload("res://enemies/run_enemy.gd")
const WeaponCatalogScript := preload("res://core/weapon_catalog.gd")
const DesignCatalogScript := preload("res://core/design_catalog.gd")
const AmuletCatalogScript := preload("res://core/amulet_catalog.gd")
const CommonItemCatalogScript := preload("res://core/common_item_catalog.gd")

const BOSS_DETAILS := {
	"slime_king": {
		"base_hp": "1550 HP base",
		"description": "Soberano gelatinoso da Clareira. Grande, coroado e feito para ser o primeiro exame da build.",
		"tip": "Pule a onda dos saltos curtos, saia do círculo do slam e limpe as geleinhas antes que cercem você.",
	},
	"destroyer_serpent": {
		"base_hp": "2400 HP base (recarrega na fase 2)",
		"description": "Serpente metálica segmentada da Fundição Abandonada. Controla a arena com mergulhos, arcos, laser e barragens.",
		"tip": "Aos 10% de HP ela recarrega e dobra de tamanho: guarde mobilidade e não gaste tudo na primeira barra.",
	},
	"dance_sisters": {
		"base_hp": "Aurelia 1500 HP + Serena 1300 HP",
		"description": "Duelistas do Palco do Compasso. Aurelia luta corpo a corpo; Serena entra aos 50% dela como maga à distância.",
		"tip": "Na Prisão de Runas, aperte dash/pulo/movimento 3x para soltar antes da investida de Aurelia.",
	},
	"vesper_weaver": {
		"base_hp": "3300 HP base",
		"description": "Mariposa-aranha celestial do Jardim do Eclipse. Controla posicionamento com âncoras, fios, anéis e círculos de luz.",
		"tip": "Quebrar âncoras expõe o núcleo e aumenta o dano recebido; no Eclipse, respeite os círculos de luz segura.",
	},
}

const ENEMY_DETAILS := {
	"chaser": {"name": "Perseguidor", "description": "Monstro básico que corre direto para você.", "tip": "Ande em círculo e deixe as habilidades de área trabalharem."},
	"swift": {"name": "Veloz", "description": "Frágil, mas rápido o bastante para fechar rotas de fuga.", "tip": "Priorize quando ele cortar seu caminho; pouca vida, muita pressão."},
	"tank": {"name": "Tanque", "description": "Lento e resistente, com contato pesado e bastante XP.", "tip": "Não fique encurralado: kite em volta de cobertura e foque dano sustentado."},
	"shooter": {"name": "Atirador", "description": "Mantém distância, telegrafa a linha e dispara projétil.", "tip": "Cobertura bloqueia o tiro. Quebre a linha ou avance entre disparos."},
	"charger": {"name": "Investidor", "description": "Telegrafa uma linha e avança em alta velocidade.", "tip": "Saia da linha no último instante; ele fica vulnerável na recuperação."},
	"shieldbearer": {"name": "Escudeiro", "description": "Quase não toma dano de frente graças à placa do escudo.", "tip": "Flanqueie, ataque por trás ou use dano em área centrado nele."},
	"summoner": {"name": "Invocador", "description": "Fica atrás, gera perseguidores e acelera aliados próximos.", "tip": "Corte o invocador cedo para a horda não virar bola de neve."},
	"bomber": {"name": "Explosivo", "description": "Aproxima, acende o pavio e detona em área.", "tip": "Mate antes do pavio para ganhar XP, ou pule/dash para fora do raio."},
}

const ELITE_DETAILS := {
	"swift": {"name": "Elite Veloz", "description": "Elite mais rápido e com contato mais forte.", "tip": "Guarde dash para quando ele fechar a distância."},
	"armored": {"name": "Elite Blindado", "description": "Elite que recebe dano reduzido.", "tip": "Dano sustentado e sinergias vencem a blindagem; não persiga sem saída."},
	"explosive": {"name": "Elite Explosivo", "description": "Elite que detona ao morrer.", "tip": "Finalize de longe ou saia do raio assim que ele cair."},
	"regenerating": {"name": "Elite Regenerador", "description": "Elite que recupera vida se ficar sem tomar dano.", "tip": "Mantenha pressão constante para desligar a regeneração."},
}


static func boss_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for boss in BossCatalog.get_all():
		var boss_id := str(boss.get("id", ""))
		var details: Dictionary = BOSS_DETAILS.get(boss_id, {})
		var terrain_name := ""
		for terrain in TerrainCatalog.get_all():
			if str(terrain.get("boss_id", "")) == boss_id:
				terrain_name = "%s — %s" % [
					str(terrain.get("display_name", "")),
					str(terrain.get("identity_name", "")),
				]
				break
		result.append({
			"category": "bosses",
			"id": boss_id,
			"name": str(boss.get("display_name", boss_id)),
			"subtitle": terrain_name,
			"description": str(details.get("description", "")),
			"tip": str(details.get("tip", "")),
			"stats": str(details.get("base_hp", "")),
		})
	return result


static func enemy_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for archetype_id in RunEnemyScript.ARCHETYPES:
		var cfg: Dictionary = RunEnemyScript.ARCHETYPES[archetype_id]
		var details: Dictionary = ENEMY_DETAILS.get(archetype_id, {})
		result.append({
			"category": "enemies",
			"id": str(archetype_id),
			"name": str(details.get("name", archetype_id)),
			"subtitle": "Arquétipo da preparação",
			"description": str(details.get("description", "")),
			"tip": str(details.get("tip", "")),
			"stats": "%.0f HP base • velocidade %.2f • contato %.0f • %d XP" % [
				float(cfg.get("max_hp", 0.0)),
				float(cfg.get("speed", 0.0)),
				float(cfg.get("contact_damage", 0.0)),
				int(cfg.get("xp_value", 0)),
			],
		})
	for modifier_id in RunEnemyScript.ELITE_MODIFIERS:
		var details: Dictionary = ELITE_DETAILS.get(modifier_id, {})
		result.append({
			"category": "enemies",
			"id": "elite_" + str(modifier_id),
			"name": str(details.get("name", modifier_id)),
			"subtitle": "Modificador de elite (HP ×7, dano ×1,6, XP ×8+10)",
			"description": str(details.get("description", "")),
			"tip": str(details.get("tip", "")),
			"stats": "Recompensa: item + 12 moedas bônus",
		})
	return result


static func ability_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for upgrade in UpgradeCatalogScript.get_all():
		var category := str(upgrade.get("category", ""))
		if category not in ["habilidade", "evolução"]:
			continue
		var tags: Array = upgrade.get("tags", [])
		var tag_text := " • ".join(tags) if not tags.is_empty() else ""
		var requirement := str(upgrade.get("requirement_text", ""))
		if requirement.is_empty() and not str(upgrade.get("unlock_id", "")).is_empty():
			requirement = "Desbloqueie na loja para entrar no pool do level up."
		result.append({
			"category": "abilities",
			"id": str(upgrade.get("id", "")),
			"name": str(upgrade.get("name", "")),
			"subtitle": "%s • %s • máx. ×%d%s" % [
				category.capitalize(),
				str(upgrade.get("rarity", "")),
				int(upgrade.get("max_stacks", 1)),
				" • " + tag_text if not tag_text.is_empty() else "",
			],
			"description": str(upgrade.get("description", "")),
			"tip": requirement,
			"stats": "Carta do level up; escala com stacks e dano da build.",
			"unlock_id": str(upgrade.get("unlock_id", "")),
		})
	for synergy in UpgradeCatalogScript.get_synergies():
		result.append({
			"category": "abilities",
			"id": "synergy_" + str(synergy.get("id", "")),
			"name": "Sinergia: " + str(synergy.get("name", "")),
			"subtitle": "Bônus de conjunto da build",
			"description": str(synergy.get("description", "")),
			"tip": "Monte os requisitos na mesma run; as cartas mostram a dica de sinergia.",
			"stats": "Tags: " + " • ".join(synergy.get("tags", [])),
			"synergy_id": str(synergy.get("id", "")),
		})
	return result


static func terrain_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for terrain in TerrainCatalog.get_all():
		result.append({
			"category": "terrains",
			"id": str(terrain.get("id", "")),
			"name": "%s — %s" % [
				str(terrain.get("display_name", "")),
				str(terrain.get("identity_name", "")),
			],
			"subtitle": "%s • preparação de %s • boss: %s" % [
				str(terrain.get("difficulty_label", "")),
				TerrainCatalog.format_duration(int(terrain.get("duration_seconds", 0))),
				str(terrain.get("boss_label", "")),
			],
			"description": str(terrain.get("description", "")),
			"tip": "◆ %s: %s" % [
				str(terrain.get("hazard_name", "")),
				str(terrain.get("hazard_description", "")),
			],
			"stats": "Recompensa base %d moedas • nível esperado %d • objetivos: %s" % [
				int(terrain.get("base_reward_coins", 0)),
				int(terrain.get("expected_level", 0)),
				TerrainCatalog.secondary_objective_summary(terrain),
			],
		})
	return result


static func weapon_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for weapon in WeaponCatalogScript.get_all():
		var price := int(weapon.get("price", 0))
		var requirement := str(weapon.get("requires_completed_terrain", ""))
		var subtitle := "Arma inicial desbloqueada" if price <= 0 else "Arma da loja (%d moedas%s)" % [
			price,
			", exige concluir " + str(TerrainCatalog.get_terrain(requirement).get("display_name", requirement)) if not requirement.is_empty() else "",
		]
		result.append({
			"category": "weapons",
			"id": str(weapon.get("id", "")),
			"name": "%s %s" % [str(weapon.get("icon", "◆")), str(weapon.get("name", ""))],
			"subtitle": "%s • %s" % [subtitle, str(weapon.get("style", ""))],
			"description": str(weapon.get("description", "")),
			"tip": str(weapon.get("tip", "")),
			"stats": WeaponCatalogScript.summary_text(weapon) + " • seleção salva por personagem",
		})
	# Prévia de design (etapa 28): armas/classes futuras. O Chicote
	# (etapa 32) já é jogável e aparece acima pelo WeaponCatalog.
	for weapon in DesignCatalogScript.get_weapons():
		if bool(weapon.get("playable", false)):
			continue
		result.append({
			"category": "weapons",
			"id": "design_" + str(weapon.get("id", "")),
			"name": "◇ %s (em breve)" % str(weapon.get("name", "")),
			"subtitle": "Arma/classe de design • %s • %s • ainda não jogável nem comprável" % [
				str(weapon.get("role", "")), str(weapon.get("range_label", "")),
			],
			"description": str(weapon.get("summary", "")),
			"tip": "Especial — %s Caminhos: %s / %s" % [
				str(weapon.get("special", "")),
				str(weapon.get("path_a", "")), str(weapon.get("path_b", "")),
			],
			"stats": "Fraqueza: %s • Sinergias: %s • Complexidade: %s" % [
				str(weapon.get("weakness", "")),
				str(weapon.get("synergies", "")),
				str(weapon.get("complexity", "")),
			],
			"coming_soon": true,
		})
	return result


static func character_entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for character in ShopCatalogScript.get_characters():
		var price := int(character.get("price", 0))
		result.append({
			"category": "characters",
			"id": str(character.get("id", "")),
			"name": str(character.get("name", "")),
			"subtitle": "Personagem inicial" if price <= 0 else "Personagem da loja (%d moedas)" % price,
			"description": str(character.get("description", "")),
			"tip": str(character.get("passive", "")),
			"stats": "Arma recomendada: %s • seleção de arma salva separadamente para este personagem." % str(WeaponCatalogScript.get_weapon(str(character.get("recommended_weapon_id", "bolt"))).get("name", "")),
		})
	# Prévia de design (etapa 28): Nilo/Sable ainda não jogáveis/compráveis.
	for character in DesignCatalogScript.coming_soon_characters():
		result.append({
			"category": "characters",
			"id": "design_" + str(character.get("id", "")),
			"name": "◇ %s — %s (em breve)" % [
				str(character.get("name", "")), str(character.get("title", "")),
			],
			"subtitle": "Personagem de design • ainda não jogável nem comprável",
			"description": str(character.get("summary", "")),
			"tip": "Crescimento: %s Passiva de design: %s" % [
				str(character.get("growth_design", "")),
				str(character.get("passive_design", "")),
			],
			"stats": "Fraqueza: %s • Sinergias: %s • Desbloqueio (design): %s" % [
				str(character.get("weakness", "")),
				str(character.get("synergies", "")),
				str(character.get("unlock_design", "")),
			],
			"coming_soon": true,
		})
	return result


## Itens comuns acumuláveis (etapa 30): referência completa no códice
## (não é desbloqueio: fórmula/fonte/venda visíveis para planejar a run).
static func common_item_entries() -> Array[Dictionary]:
	var locale := "en" if TranslationServer.get_locale().begins_with("en") else "pt"
	var result: Array[Dictionary] = []
	for item in CommonItemCatalogScript.get_all():
		var rarity := str(item.get("rarity", "comum"))
		result.append({
			"category": "items",
			"id": "item_" + str(item.get("id", "")),
			"name": "%s %s" % [str(item.get("icon", "◆")),
				CommonItemCatalogScript.item_name(item, locale)],
			"subtitle": "%s • %s %d" % [
				CommonItemCatalogScript.rarity_label(rarity, locale),
				"sell" if locale == "en" else "venda",
				int(item.get("sell_value", 0))],
			"description": CommonItemCatalogScript.item_description(item, locale),
			"tip": CommonItemCatalogScript.item_formula(item, locale),
			"stats": ("Stacks without a practical cap, diminishing returns; trade 3 commons for 1 uncommon/rare in pause."
				if locale == "en" else
				"Stacks sem teto prático, retorno decrescente; troque 3 comuns por 1 incomum/raro na pausa."),
			"reference": true,
		})
	return result


## Amuletos funcionais (etapa 37): referência completa + descoberta no
## meta save (aceitar um amuleto numa run legítima revela a entrada;
## a referência de benefício/custo aparece após descobrir).
static func amulet_entries() -> Array[Dictionary]:
	var locale := "en" if TranslationServer.get_locale().begins_with("en") else "pt"
	var result: Array[Dictionary] = []
	for amulet in AmuletCatalogScript.get_all():
		result.append({
			"category": "amulets",
			"id": "amulet_" + str(amulet.get("id", "")),
			"name": "%s %s" % [str(amulet.get("icon", "◇")),
				AmuletCatalogScript.localized(amulet, "name", locale)],
			"subtitle": "%s • %s" % [
				AmuletCatalogScript.rarity_label(str(amulet.get("rarity", "")), locale),
				"3 slots per run; choose 1 of 3 or refuse" if locale == "en"
					else "3 slots por run; escolha 1 entre 3 ou recuse",
			],
			"description": ("Benefit: %s Cost: %s" if locale == "en" else "Benefício: %s Custo: %s") % [
				AmuletCatalogScript.localized(amulet, "benefit", locale),
				AmuletCatalogScript.localized(amulet, "cost", locale),
			],
			"tip": AmuletCatalogScript.localized(amulet, "synergies", locale),
			"stats": ("Altar offers during preparation (~60–90s first, ~2 in Floresta 1); elites/objectives/events can advance them."
				if locale == "en" else
				"Altares durante a preparação (1º ~60–90s, ~2 na Floresta 1); elites/objetivos/eventos podem antecipar."),
		})
	return result

static func entries_for_category(category: String) -> Array[Dictionary]:
	match category:
		"bosses": return boss_entries()
		"enemies": return enemy_entries()
		"abilities": return ability_entries()
		"terrains": return terrain_entries()
		"characters": return character_entries()
		"weapons": return weapon_entries()
		"items": return common_item_entries()
		"amulets": return amulet_entries()
	return []
