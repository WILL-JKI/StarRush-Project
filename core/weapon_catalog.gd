extends RefCounted
class_name WeaponCatalog

## Armas iniciais (item 17): escolha horizontal fora da run.
##
## O Chicote de Invocação (etapa 32) é a primeira arma/classe de design
## jogável: o DPS teórico dele é o do kit inteiro (chicote + 2 espíritos
## + Chamado amortizado) contra alvo marcado; sem marca cai para ~27.
## O DPS teórico abaixo usa personagem base, sem upgrades, hazard,
## modificadores ou tempo de mira. Dispersão pressupõe os 3 projéteis
## acertando; Lança/Orbe mostram o alvo único (perfurar/área podem somar
## mais contra grupos, com falloff/teto). Os estilos trocam alcance,
## precisão e forma de dano, não uma escada simples de poder.

const DEFAULT_WEAPON_ID := "bolt"

const WEAPONS: Array[Dictionary] = [
	{
		"id": "bolt",
		"name": "Bolt Equilibrado",
		"icon": "◆",
		"style": "Preciso e versátil",
		"description": "O disparo original: um projétil rápido, alcance longo e dano consistente contra monstros e bosses.",
		"tip": "A referência segura para aprender um terreno ou boss novo.",
		"damage": 35.0,
		"cooldown": 0.20,
		"projectile_speed": 48.0,
		"projectile_count": 1,
		"spread_degrees": 0.0,
		"lifetime": 2.0,
		"pierce": 0,
		"pierce_falloff": 1.0,
		"explosion_radius": 0.0,
		"explosion_max_targets": 1,
		"projectile_radius": 0.35,
		"color": Color(0.35, 0.90, 1.0),
		"visual": "bolt",
		"price": 0,
		"requires_completed_terrain": "",
	},
	{
		"id": "scatter",
		"name": "Dispersão Tripla",
		"icon": "✦",
		"style": "Curto alcance, 3 projéteis",
		"description": "Três fragmentos em leque. Devastadora quando a horda encosta, mas perde força rápido com a distância.",
		"tip": "Entre, apague o grupo e saia com dash; não tente sniper com ela.",
		"damage": 15.0,
		"cooldown": 0.27,
		"projectile_speed": 38.0,
		"projectile_count": 3,
		"spread_degrees": 7.0,
		"lifetime": 0.62,
		"pierce": 0,
		"pierce_falloff": 1.0,
		"explosion_radius": 0.0,
		"explosion_max_targets": 1,
		"projectile_radius": 0.30,
		"color": Color(1.0, 0.62, 0.22),
		"visual": "scatter",
		"price": 160,
		"requires_completed_terrain": "",
	},
	{
		"id": "rapid",
		"name": "Rajada Cometa",
		"icon": "»",
		"style": "Cadência extrema, dano baixo",
		"description": "Um fluxo quase contínuo de tiros fracos com leve dispersão. Excelente para manter pressão e corrigir a mira.",
		"tip": "Segure o gatilho e acompanhe o alvo; cada erro custa pouco, mas a dispersão cobra distância.",
		"damage": 10.0,
		"cooldown": 0.055,
		"projectile_speed": 52.0,
		"projectile_count": 1,
		"spread_degrees": 1.3,
		"lifetime": 1.35,
		"pierce": 0,
		"pierce_falloff": 1.0,
		"explosion_radius": 0.0,
		"explosion_max_targets": 1,
		"projectile_radius": 0.26,
		"color": Color(1.0, 0.38, 0.82),
		"visual": "rapid",
		"price": 220,
		"requires_completed_terrain": "floresta_1",
	},
	{
		"id": "lance",
		"name": "Lança Perfurante",
		"icon": "†",
		"style": "Lenta, pesada e perfurante",
		"description": "Uma lança de luz que atravessa até 4 alvos/segmentos extras, perdendo 22% de dano a cada perfuração.",
		"tip": "Alinhe a horda — ou os segmentos do Destroyer — antes de soltar o tiro.",
		"damage": 105.0,
		"cooldown": 0.62,
		"projectile_speed": 34.0,
		"projectile_count": 1,
		"spread_degrees": 0.0,
		"lifetime": 2.4,
		"pierce": 4,
		"pierce_falloff": 0.78,
		"explosion_radius": 0.0,
		"explosion_max_targets": 1,
		"projectile_radius": 0.38,
		"color": Color(0.72, 0.52, 1.0),
		"visual": "lance",
		"price": 300,
		"requires_completed_terrain": "floresta_1",
	},
	{
		"id": "orb",
		"name": "Orbe do Eclipse",
		"icon": "●",
		"style": "Projétil lento, explosão em área",
		"description": "Um orbe pesado que explode ao acertar alvo, cobertura ou fim de alcance, atingindo até 8 alvos com falloff na borda.",
		"tip": "Mire no chão do grupo ou atrás do escudeiro; cobertura entre o centro da explosão e o alvo protege.",
		"damage": 78.0,
		"cooldown": 0.46,
		"projectile_speed": 27.0,
		"projectile_count": 1,
		"spread_degrees": 0.0,
		"lifetime": 2.2,
		"pierce": 0,
		"pierce_falloff": 1.0,
		"explosion_radius": 3.6,
		"explosion_max_targets": 8,
		"projectile_radius": 0.48,
		"color": Color(1.0, 0.78, 0.24),
		"visual": "orb",
		"price": 380,
		"requires_completed_terrain": "floresta_2",
	},
	{
		"id": "summoning_whip",
		"name": "Chicote de Invocação",
		"icon": "≋",
		"style": "Invocador/comandante, alcance médio",
		"description": "Chicote em arco de 9m e dano baixo que aplica a Marca do Condutor. Dois espíritos priorizam o marcado e causam dano extra nele; sem marca, batem fraco e devagar.",
		"tip": "Marque, reposicione e renove a ordem. Chamado [F] reúne os espíritos, ordena ataque coordenado e dá escudo curto. No nível 5 escolha Matilha ou Guardião.",
		"damage": 14.0,
		"cooldown": 0.42,
		"projectile_speed": 30.0,
		"projectile_count": 1,
		"spread_degrees": 0.0,
		"lifetime": 0.30,
		"pierce": 0,
		"pierce_falloff": 1.0,
		"explosion_radius": 0.0,
		"explosion_max_targets": 1,
		"projectile_radius": 0.35,
		"color": Color(0.45, 0.98, 0.88),
		"visual": "summoning_whip",
		"price": 340,
		"requires_completed_terrain": "floresta_1",
	},
]


static func get_all() -> Array[Dictionary]:
	return WEAPONS.duplicate(true)


static func get_weapon(weapon_id: String) -> Dictionary:
	for weapon in WEAPONS:
		if str(weapon.get("id", "")) == weapon_id:
			return weapon.duplicate(true)
	return WEAPONS[0].duplicate(true)


static func has_weapon(weapon_id: String) -> bool:
	for weapon in WEAPONS:
		if str(weapon.get("id", "")) == weapon_id:
			return true
	return false


static func theoretical_dps(weapon: Dictionary) -> float:
	if str(weapon.get("id", "")) == "summoning_whip":
		# Kit inteiro marcado: chicote 33 + espíritos 113 + Chamado ~18.
		return 164.0
	var cooldown := maxf(0.001, float(weapon.get("cooldown", 0.2)))
	return float(weapon.get("damage", 0.0)) \
		* float(maxi(1, int(weapon.get("projectile_count", 1)))) / cooldown


static func range_meters(weapon: Dictionary) -> float:
	return float(weapon.get("projectile_speed", 0.0)) \
		* float(weapon.get("lifetime", 0.0))


static func summary_text(weapon: Dictionary) -> String:
	var count := maxi(1, int(weapon.get("projectile_count", 1)))
	var damage_text := "%.0f" % float(weapon.get("damage", 0.0))
	if count > 1:
		damage_text = "%d×%s" % [count, damage_text]
	var extra := ""
	if str(weapon.get("id", "")) == "summoning_whip":
		return "%s dano • %.2fs • arco 9m/110° • 2 espíritos • DPS do kit marcado %.0f (sem marca ~27)" % [
			damage_text, float(weapon.get("cooldown", 0.0)), theoretical_dps(weapon)]
	if int(weapon.get("pierce", 0)) > 0:
		extra = " • perfura +%d" % int(weapon.get("pierce", 0))
	elif float(weapon.get("explosion_radius", 0.0)) > 0.0:
		extra = " • explosão %.1fm" % float(weapon.get("explosion_radius", 0.0))
	return "%s dano • %.2fs • vel. %.0f • alcance ~%.0fm%s • DPS teórico %.0f" % [
		damage_text,
		float(weapon.get("cooldown", 0.0)),
		float(weapon.get("projectile_speed", 0.0)),
		range_meters(weapon),
		extra,
		theoretical_dps(weapon),
	]
