extends RefCounted
class_name AchievementCatalog

## Catálogo declarativo de conquistas (item 13).
##
## O MetaProgression interpreta `metric` a partir das estatísticas
## persistentes e do estado da loja/progresso. Recompensas são moedas
## permanentes uma única vez; algumas conquistas também concedem um título
## cosmético equipável no códice. Runs de debug não alimentam as métricas.

const ACHIEVEMENTS: Array[Dictionary] = [
	{"id": "first_steps", "name": "Primeiros Passos", "description": "Conclua 1 run legítima, vencendo ou perdendo.", "metric": "runs", "target": 1, "reward_coins": 20, "title": "Explorador", "icon": "◇"},
	{"id": "first_victory", "name": "Primeira Vitória", "description": "Derrote o boss de um terreno pela primeira vez.", "metric": "victories", "target": 1, "reward_coins": 30, "title": "", "icon": "★"},
	{"id": "slime_down", "name": "A Coroa Caiu", "description": "Derrote o Rei Geleia.", "metric": "boss_victories:slime_king", "target": 1, "reward_coins": 25, "title": "Quebra-Geleia", "icon": "♛"},
	{"id": "destroyer_down", "name": "Sucata Colossal", "description": "Derrote The Destroyer.", "metric": "boss_victories:destroyer_serpent", "target": 1, "reward_coins": 40, "title": "Demolidor", "icon": "⚙"},
	{"id": "sisters_down", "name": "Fim da Dança", "description": "Derrote Aurelia & Serena.", "metric": "boss_victories:dance_sisters", "target": 1, "reward_coins": 50, "title": "Parceiro de Dança", "icon": "♫"},
	{"id": "vesper_down", "name": "Eclipse Desfeito", "description": "Derrote Vesper, a Tecelã do Eclipse.", "metric": "boss_victories:vesper_weaver", "target": 1, "reward_coins": 75, "title": "Tecelão do Amanhecer", "icon": "☾"},
	{"id": "all_terrains", "name": "Cartógrafo das Florestas", "description": "Conclua os 4 terrenos.", "metric": "completed_terrains", "target": 4, "reward_coins": 100, "title": "Cartógrafo", "icon": "✦"},
	{"id": "expert_victory", "name": "Sem Margem para Erro", "description": "Vença uma run no Modo Expert.", "metric": "expert_victories", "target": 1, "reward_coins": 60, "title": "Expert", "icon": "◆"},
	{"id": "early_bird", "name": "Pronto Antes da Hora", "description": "Invoque um boss antecipadamente e conclua a run.", "metric": "early_summons", "target": 1, "reward_coins": 25, "title": "", "icon": "◷"},
	{"id": "early_master", "name": "Impaciente Profissional", "description": "Conclua 5 runs com invocação antecipada.", "metric": "early_summons", "target": 5, "reward_coins": 50, "title": "Impaciente", "icon": "◷"},
	{"id": "elite_hunter", "name": "Caçador de Elites", "description": "Derrote 10 elites.", "metric": "elites_defeated", "target": 10, "reward_coins": 40, "title": "", "icon": "♜"},
	{"id": "elite_legend", "name": "Lenda dos Elites", "description": "Derrote 50 elites.", "metric": "elites_defeated", "target": 50, "reward_coins": 100, "title": "Caçador de Elites", "icon": "♜"},
	{"id": "eventful", "name": "Sempre Acontece Algo", "description": "Complete 10 eventos de preparação.", "metric": "events_completed", "target": 10, "reward_coins": 40, "title": "", "icon": "✧"},
	{"id": "objective_hunter", "name": "Além do Boss", "description": "Complete 10 objetivos secundários.", "metric": "objectives_completed", "target": 10, "reward_coins": 50, "title": "Detalhista", "icon": "◎"},
	{"id": "gem_collector", "name": "Bolso Brilhante", "description": "Colete 500 gemas de XP.", "metric": "gems_collected", "target": 500, "reward_coins": 40, "title": "", "icon": "◆"},
	{"id": "horde_breaker", "name": "Quebra-Hordas", "description": "Derrote 1.000 monstros.", "metric": "kills", "target": 1000, "reward_coins": 50, "title": "", "icon": "⚔"},
	{"id": "exterminator", "name": "Exterminador Estelar", "description": "Derrote 5.000 monstros.", "metric": "kills", "target": 5000, "reward_coins": 120, "title": "Exterminador", "icon": "⚔"},
	{"id": "level_10", "name": "Build em Formação", "description": "Alcance o nível 10 numa run.", "metric": "highest_level", "target": 10, "reward_coins": 30, "title": "", "icon": "⬆"},
	{"id": "level_15", "name": "Build de Outro Mundo", "description": "Alcance o nível 15 numa run.", "metric": "highest_level", "target": 15, "reward_coins": 60, "title": "Arquiteto de Build", "icon": "⬆"},
	{"id": "first_synergy", "name": "Peças que Encaixam", "description": "Use uma sinergia numa run concluída.", "metric": "distinct_synergies", "target": 1, "reward_coins": 30, "title": "", "icon": "∞"},
	{"id": "synergy_master", "name": "Sinergia Total", "description": "Use as 5 sinergias em runs concluídas.", "metric": "distinct_synergies", "target": 5, "reward_coins": 80, "title": "Mestre das Sinergias", "icon": "∞"},
	{"id": "first_evolution", "name": "Forma Final", "description": "Use uma evolução numa run concluída.", "metric": "distinct_evolutions", "target": 1, "reward_coins": 50, "title": "", "icon": "✺"},
	{"id": "evolution_master", "name": "Colecionador de Formas Finais", "description": "Use as 3 evoluções em runs concluídas.", "metric": "distinct_evolutions", "target": 3, "reward_coins": 100, "title": "Evolucionista", "icon": "✺"},
	{"id": "first_purchase", "name": "Primeira Compra", "description": "Compre 1 item na loja fora da run.", "metric": "purchases", "target": 1, "reward_coins": 20, "title": "", "icon": "◉"},
	{"id": "collector", "name": "Colecionador", "description": "Compre 5 itens na loja fora da run.", "metric": "purchases", "target": 5, "reward_coins": 60, "title": "Colecionador", "icon": "◉"},
	{"id": "full_roster", "name": "Elenco Completo", "description": "Desbloqueie os 3 personagens jogáveis.", "metric": "characters_unlocked", "target": 3, "reward_coins": 75, "title": "Líder do Elenco", "icon": "♟"},
	{"id": "rich", "name": "Cofre Cheio", "description": "Ganhe 1.000 moedas em runs.", "metric": "coins_earned", "target": 1000, "reward_coins": 40, "title": "", "icon": "◉"},
	{"id": "tycoon", "name": "Magnata das Florestas", "description": "Ganhe 5.000 moedas em runs.", "metric": "coins_earned", "target": 5000, "reward_coins": 120, "title": "Magnata", "icon": "◉"},
	{"id": "untouchable", "name": "Intocável", "description": "Vença um boss sem tomar dano durante a luta contra ele.", "metric": "no_damage_boss_victories", "target": 1, "reward_coins": 75, "title": "Intocável", "icon": "✦"},
	{"id": "boss_rush_clear", "name": "Quatro Coroas", "description": "Complete o Boss Rush derrotando os 4 bosses em sequência.", "metric": "boss_rush_completions", "target": 1, "reward_coins": 150, "title": "Rei dos Bosses", "icon": "♛"},
	{"id": "daily_clear", "name": "Ritual Diário", "description": "Vença um Desafio Diário.", "metric": "daily_completions", "target": 1, "reward_coins": 60, "title": "", "icon": "☀"},
	{"id": "daily_regular", "name": "Cliente Fiel do Amanhecer", "description": "Resgate o bônus do Desafio Diário em 5 dias diferentes.", "metric": "daily_bonus_claims", "target": 5, "reward_coins": 120, "title": "Madrugador", "icon": "☀"},
	{"id": "endless_cycle_5", "name": "Sem Linha de Chegada", "description": "Alcance o ciclo 5 do Endless.", "metric": "endless_best_cycle", "target": 5, "reward_coins": 120, "title": "Infinito", "icon": "∞"},
	{"id": "first_weapon", "name": "Segunda Opinião", "description": "Desbloqueie uma segunda arma inicial na loja.", "metric": "weapons_unlocked", "target": 2, "reward_coins": 30, "title": "", "icon": "◆"},
	{"id": "full_arsenal", "name": "Arsenal Completo", "description": "Desbloqueie as 6 armas iniciais.", "metric": "weapons_unlocked", "target": 6, "reward_coins": 100, "title": "Arsenal Vivo", "icon": "✦"},
	{"id": "weapon_versatile", "name": "Mão Versátil", "description": "Vença runs com 3 armas iniciais diferentes.", "metric": "distinct_weapon_victories", "target": 3, "reward_coins": 60, "title": "Versátil", "icon": "»"},
	{"id": "weapon_master", "name": "Mestre de Armas", "description": "Vença 10 runs usando qualquer arma inicial.", "metric": "weapon_victories_total", "target": 10, "reward_coins": 80, "title": "Mestre de Armas", "icon": "†"},
	{"id": "first_amulet", "name": "Preço Aceito", "description": "Aceite seu primeiro amuleto num altar.", "metric": "amulets_accepted", "target": 1, "reward_coins": 30, "title": "", "icon": "◇"},
	{"id": "amulet_collector", "name": "Três Dívidas", "description": "Descubra 8 amuletos diferentes em runs legítimas.", "metric": "distinct_amulets", "target": 8, "reward_coins": 80, "title": "Colecionador de Dívidas", "icon": "◇"},
	{"id": "amulet_refusal", "name": "Sem Negócio", "description": "Recuse uma oferta de amuleto e fique com moedas/XP.", "metric": "amulets_refused", "target": 1, "reward_coins": 20, "title": "", "icon": "◇"},
	{"id": "last_coin_survivor", "name": "A Última Moeda", "description": "Sobreviva a um golpe fatal graças à Última Moeda.", "metric": "last_coin_uses", "target": 1, "reward_coins": 75, "title": "Devedor Vivo", "icon": "◉"},
	{"id": "marathon", "name": "Maratonista", "description": "Acumule 1 hora de runs concluídas.", "metric": "play_seconds", "target": 3600, "reward_coins": 60, "title": "Maratonista", "icon": "◷"},
]


static func get_all() -> Array[Dictionary]:
	return ACHIEVEMENTS.duplicate(true)


static func get_achievement(achievement_id: String) -> Dictionary:
	for achievement in ACHIEVEMENTS:
		if str(achievement.get("id", "")) == achievement_id:
			return achievement.duplicate(true)
	return {}


static func has_achievement(achievement_id: String) -> bool:
	return not get_achievement(achievement_id).is_empty()
