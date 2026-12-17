extends RefCounted
## Catálogo central dos bosses disponíveis no hub e na Boss Arena.
##
## Para adicionar um boss:
## 1. Crie a cena do boss seguindo o contrato mínimo documentado no AGENTS.md.
## 2. Adicione uma entrada em BOSSES com um id único.
## 3. O debug_hub e a boss_arena passam a enxergar o boss sem código específico.

const DEFAULT_BOSS_ID := "slime_king"

const BOSSES: Array[Dictionary] = [
	{
		"id": "slime_king",
		"display_name": "Rei Geleia (Soberano Gelatinoso)",
		"scene_path": "res://bosses/slime_king/slime_king.tscn",
		"spawn_position": Vector3(0.0, 0.0, -26.0),
		"hud_title": "REI GELEIA",
		"phase2_hud_title": "REI GELEIA  //  A COROA TREME",
		"phase2_banner": "FASE FINAL!\nO REI GELEIA FICOU MAIS RÁPIDO!",
		"defeated_banner": "REI GELEIA DERROTADO!\nPressione [R] para enfrentar novamente",
		"initial_state_label": "Saltitando",
	},
	{
		"id": "destroyer_serpent",
		"display_name": "The Destroyer (Serpente Metálica)",
		"scene_path": "res://bosses/destroyer_serpent/destroyer_serpent.tscn",
		"spawn_position": Vector3.ZERO,
		"hud_title": "THE DESTROYER  //  SERPENTE METÁLICA",
		"phase2_hud_title": "THE DESTROYER  //  FASE 2: COLOSSAL",
		"phase2_banner": "FASE 2!\nO DESTROYER DOBROU DE TAMANHO!",
		"defeated_banner": "DESTROYER DERROTADO!\nPressione [R] para enfrentar novamente",
		"initial_state_label": "Aproximação Subterrânea",
	},
	{
		"id": "dance_sisters",
		"display_name": "Aurelia & Serena (Irmãs da Dança)",
		"scene_path": "res://bosses/dance_sisters/dance_sisters.tscn",
		"spawn_position": Vector3.ZERO,
		"hud_title": "IRMÃS DA DANÇA",
		"phase2_hud_title": "DANÇA A DOIS",
		"phase2_banner": "FASE 2!\nSERENA ENTRA — SEGUNDA BARRA DE VIDA!",
		"defeated_banner": "IRMÃS DA DANÇA DERROTADAS!\nPressione [R] para enfrentar novamente",
		"initial_state_label": "Reverência Inicial",
	},
	{
		"id": "vesper_weaver",
		"display_name": "Vesper (Tecelã do Eclipse)",
		"scene_path": "res://bosses/vesper_weaver/vesper_weaver.tscn",
		"spawn_position": Vector3(0.0, 0.0, -24.0),
		"hud_title": "VESPER  //  TECELÃ DO ECLIPSE",
		"phase2_hud_title": "VESPER  //  ECLIPSE TOTAL",
		"phase2_banner": "FASE 2!\nO ECLIPSE COMEÇA — FIQUE NA LUZ!",
		"defeated_banner": "VESPER DERROTADA!\nPressione [R] para enfrentar novamente",
		"initial_state_label": "Tecendo a Teia",
	},
]


static func get_all() -> Array[Dictionary]:
	return BOSSES


static func has_boss(boss_id: String) -> bool:
	for boss in BOSSES:
		if str(boss.get("id", "")) == boss_id:
			return true
	return false


static func get_boss(boss_id: String) -> Dictionary:
	for boss in BOSSES:
		if str(boss.get("id", "")) == boss_id:
			return boss
	if BOSSES.is_empty():
		return {}
	return BOSSES[0]
