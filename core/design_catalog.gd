extends RefCounted
class_name DesignCatalog

## Catálogo de DESIGN (etapa 28): 5 personagens, 7 armas/classes e
## 15 amuletos de `docs/DESIGN_PERSONAGENS_ARMAS_AMULETOS.md`.
##
## Tsuba/Yuna/Bram já são jogáveis pelos catálogos existentes e o
## Chicote de Invocação virou jogável na etapa 32 (loja, 340 moedas,
## exige Floresta 1; `core/summoning_whip.gd`) e os 15 amuletos
## viraram funcionais na etapa 37 (`core/amulet_catalog.gd`, fonte dos
## números finais; ver `docs/AMULETS.md`). Nilo/Sable e as outras
## 6 armas/classes seguem placeholder seguro:
## `available=false`, `playable=false`, `coming_soon=true`, só prévia
## "em breve" no códice, fora de loja/seleção/save/pool/run.
##
## Para implementar um placeholder no futuro: criar o conteúdo real
## no catálogo/sistema dono (loja, armas, run), só então virar
## `available`/`playable` aqui e remover a prévia duplicada do códice.

const MAX_AMULETS_PER_RUN := 3
const AMULET_SOURCE_DESIGN := "elite, objetivo maior, altar ou troca especial; escolher 1 entre 3 ou recusar por moedas/XP"

const CHARACTERS: Array[Dictionary] = [
	{
		"id": "tsuba",
		"name": "Tsuba",
		"title": "A Peregrina Curiosa",
		"summary": "Exploradora adaptável que aprende mais rápido que os outros; equilibrada em vida, dano, velocidade e defesa.",
		"growth_design": "+1% de ganho de XP por nível, acumulativo durante a run (design).",
		"passive_design": "Primeiro upgrade de cada nível concede bônus temporário de magnetismo (design); hoje vale Equilíbrio: +6% velocidade de projétil.",
		"weakness": "Sem especialização ofensiva ou defensiva forte no início.",
		"synergies": "Chicote de Invocação • Espada Longa • builds de marcos cedo",
		"unlock_design": "Inicial (já jogável).",
		"available": true, "playable": true, "coming_soon": false, "status": "playable",
	},
	{
		"id": "yuna",
		"name": "Yuna",
		"title": "A Cometa",
		"summary": "Duelista veloz que entra, bate e sai antes da resposta; cadência alta, vida e defesa baixas.",
		"growth_design": "+0,7% de velocidade de ataque e +0,4% de velocidade de movimento por nível (design).",
		"passive_design": "Dash através de um ataque concede breve aumento de cadência (design); hoje vale Cometa: +12% velocidade, dash −15% recarga, −10% HP.",
		"weakness": "Erros de posicionamento são muito punidos.",
		"synergies": "Ferrão do Eclipse • Adagas Gêmeas • amuletos de risco",
		"unlock_design": "Loja/meta-progressão (já jogável: 300 moedas).",
		"available": true, "playable": true, "coming_soon": false, "status": "playable",
	},
	{
		"id": "bram",
		"name": "Bram",
		"title": "O Baluarte",
		"summary": "Tanque pesado que transforma proximidade em controle de espaço; vida, força e defesa altas.",
		"growth_design": "+1,2% de vida máxima e +0,5% de força por nível (design).",
		"passive_design": "Escudo inicial que gera onda de empurrão ao expirar (design); hoje vale Baluarte: +25% HP, +10% dano, escudo inicial de 25.",
		"weakness": "Perseguir alvos rápidos e fugir de telegraphs grandes.",
		"synergies": "Espada Longa • Martelo Sísmico • Guardião do Chicote • amuletos defensivos",
		"unlock_design": "Loja após concluir a Floresta 2 (já jogável: 450 moedas).",
		"available": true, "playable": true, "coming_soon": false, "status": "playable",
	},
	{
		"id": "nilo",
		"name": "Nilo",
		"title": "O Cartógrafo do Vazio",
		"summary": "Estrategista que marca rotas, controla distância e pune inimigos agrupados; alcance e duração altos, dano direto baixo.",
		"growth_design": "+0,8% de duração de efeitos e +0,5% de área por nível.",
		"passive_design": "Inimigos marcados ou sob controle revelam brevemente a próxima direção de movimento.",
		"weakness": "Dano concentrado fraco contra boss sem preparação.",
		"synergies": "Chicote de Invocação • Cajado de Marés • Arco de Prisma • amuletos de marca/controle",
		"unlock_design": "Completar objetivos secundários em três terrenos diferentes (placeholder).",
		"available": false, "playable": false, "coming_soon": true, "status": "coming_soon",
	},
	{
		"id": "sable",
		"name": "Sable",
		"title": "A Colecionadora de Dívidas",
		"summary": "Caçadora oportunista que fica mais forte quanto mais riscos aceita; crítico e sorte altos, defesa baixa.",
		"growth_design": "+0,6% de chance crítica e +0,8% de dano crítico por nível.",
		"passive_design": "Amuletos têm custo reduzido em pequena proporção, mas cura é menos eficiente.",
		"weakness": "Runs longas sem sustain e custos de amuleto mal escolhidos.",
		"synergies": "Ferrão do Eclipse • Adagas Gêmeas • Clone Imperfeito • Anel do Rei",
		"unlock_design": "Vencer uma run carregando dois amuletos (placeholder).",
		"available": false, "playable": false, "coming_soon": true, "status": "coming_soon",
	},
]

const WEAPONS: Array[Dictionary] = [
	{
		"id": "summoning_whip",
		"name": "Chicote de Invocação",
		"role": "Invocador/comandante",
		"range_label": "Alcance médio",
		"summary": "Chicote de dano baixo que aplica Marca do Condutor: invocações priorizam o alvo marcado e causam dano extra nele. Começa com 2 invocações fracas.",
		"special": "Chamado: reúne as invocações e ordena ataque coordenado ao alvo marcado.",
		"path_a": "Matilha (nível 5): 2 → 4 → 5 → 6 espíritos (níveis 5/9/13), marca se espalha e mordida respinga.",
		"path_b": "Guardião (nível 5): fusão numa criatura grande com vida própria, provocação de monstros e salto sísmico.",
		"weakness": "Invocações morrem em área; sem marca ativa o dano cai bastante.",
		"synergies": "Nilo • Tsuba • amuletos de pacto/marca",
		"complexity": "alta (IA, alvo, colisão, performance)",
		"available": true, "playable": true, "coming_soon": false, "status": "playable",
	},
	{
		"id": "eclipse_sting",
		"name": "Ferrão do Eclipse",
		"role": "Duelista de curtíssimo alcance",
		"range_label": "Curtíssimo alcance, cadência alta",
		"summary": "Lâmina curta, ágil e precisa: cortes rápidos em arco estreito e rebote vertical (pogo) ao acertar no ar sobre um inimigo.",
		"special": "Corte Umbral: avanço curto atravessando inimigos, invulnerabilidade breve e dano maior nas costas.",
		"path_a": "Dança: combos mais longos, rebote renovável e dash ofensivo.",
		"path_b": "Eclipse: golpes mais lentos e pesados, marcas que explodem ao completar o combo.",
		"weakness": "Precisa ficar dentro do perigo; horda densa e área são ameaças constantes.",
		"synergies": "Yuna • Sable • amuletos de risco/crítico",
		"complexity": "média-alta (hitboxes curtas, pogo, leitura do alcance)",
		"available": false, "playable": false, "coming_soon": true, "status": "coming_soon",
	},
	{
		"id": "longsword",
		"name": "Espada Longa",
		"role": "Lutador pesado de área frontal",
		"range_label": "Curto-médio, golpes lentos",
		"summary": "Golpes lentos em arco largo, com knockback e pequeno avanço corporal; cada golpe é um compromisso.",
		"special": "Juramento: ataque carregado que consome movimento para liberar uma onda cortante.",
		"path_a": "Muralha: bloqueios temporários, contra-ataque e controle de espaço.",
		"path_b": "Carrasco: dano concentrado, execução de elites e ondas maiores.",
		"weakness": "Errar deixa o jogador exposto; alvos rápidos escapam entre golpes.",
		"synergies": "Bram • Tsuba • amuletos de força/defesa",
		"complexity": "média",
		"available": false, "playable": false, "coming_soon": true, "status": "coming_soon",
	},
	{
		"id": "prism_bow",
		"name": "Arco de Prisma",
		"role": "Atirador de precisão e ricochete",
		"range_label": "Longo alcance",
		"summary": "Flechas que atravessam o primeiro alvo e ricocheteiam para inimigos próximos; recompensa alinhamento e posicionamento.",
		"special": "Chuva Refratada: marca uma área e dispara uma salva vertical após breve atraso.",
		"path_a": "Refrator: mais ricochetes e dano em cadeia.",
		"path_b": "Perfurador: menos projéteis, dano concentrado e marcas de vulnerabilidade.",
		"weakness": "Pressão corpo a corpo e obstáculos bloqueando linhas de tiro.",
		"synergies": "Nilo • Sable • Clone Imperfeito",
		"complexity": "média",
		"available": false, "playable": false, "coming_soon": true, "status": "coming_soon",
	},
	{
		"id": "tide_staff",
		"name": "Cajado de Marés",
		"role": "Controle de área e posição",
		"range_label": "Médio-longo alcance",
		"summary": "Projéteis lentos que criam poças gravitacionais temporárias; prepara o terreno antes do dano máximo.",
		"special": "Refluxo: puxa inimigos para o centro das poças e depois os repele com dano.",
		"path_a": "Abismo: poças maiores, lentidão e dano contínuo.",
		"path_b": "Tsunami: ondas móveis, empurrões e dano de impacto contra obstáculos.",
		"weakness": "Boss resistente a controle e inimigos rápidos escapam das zonas.",
		"synergies": "Nilo • Bram • amuletos de duração/área",
		"complexity": "média-alta",
		"available": false, "playable": false, "coming_soon": true, "status": "coming_soon",
	},
	{
		"id": "twin_daggers",
		"name": "Adagas Gêmeas",
		"role": "Assassino móvel de dano sustentado",
		"range_label": "Curto alcance, cadência altíssima",
		"summary": "Sequência rápida alternando as lâminas; o terceiro golpe aplica sangramento. Reposicionamento constante.",
		"special": "Passo Fantasma: teleporte curto para trás do alvo marcado, renovável ao derrotar um inimigo.",
		"path_a": "Hemorragia: sangramentos acumuláveis que explodem no limite.",
		"path_b": "Tempestade: velocidade extrema, clones breves e dano por acertos consecutivos.",
		"weakness": "Dano em área limitado e grande exposição a contato.",
		"synergies": "Yuna • Sable • Clone Imperfeito",
		"complexity": "média",
		"available": false, "playable": false, "coming_soon": true, "status": "coming_soon",
	},
	{
		"id": "seismic_hammer",
		"name": "Martelo Sísmico",
		"role": "Controle pesado e atordoamento",
		"range_label": "Curto-médio, impactos lentos",
		"summary": "Impactos lentos que criam fissuras e pequenas ondas no chão; poucos golpes, cada um altera o campo.",
		"special": "Terremoto: salto com impacto amplo; quanto maior a altura, maior a área.",
		"path_a": "Falha: fissuras persistentes, lentidão e dano contínuo.",
		"path_b": "Impacto: atordoamento, dano contra elites/boss e ondas secundárias.",
		"weakness": "Cadência baixa, recuperação longa e dificuldade contra alvos aéreos/rápidos.",
		"synergies": "Bram • amuletos de defesa/força",
		"complexity": "média",
		"available": false, "playable": false, "coming_soon": true, "status": "coming_soon",
	},
]

const AMULETS: Array[Dictionary] = [
	{
		"id": "kings_ring",
		"name": "Anel do Rei",
		"benefit": "+35% de dano causado.",
		"cost": "+25% de dano recebido.",
		"rarity": "raro",
		"synergies": "Bram • Espada Longa • Martelo Sísmico • builds com escudo",
		"balance_risk": "Pode virar escolha obrigatória se defesa/escudo anular o custo.",
		"available": true, "playable": true, "coming_soon": false, "status": "functional",
	},
	{
		"id": "imperfect_clone",
		"name": "Clone Imperfeito",
		"benefit": "Projéteis e invocações ofensivas são duplicados.",
		"cost": "Cada cópia causa 45% do dano original e o jogador perde 15% de velocidade de ataque.",
		"rarity": "épico",
		"synergies": "Arco de Prisma • Chicote de Invocação • procs por acerto",
		"balance_risk": "Performance e explosão de efeitos por acerto; exige caps de proc.",
		"available": true, "playable": true, "coming_soon": false, "status": "functional",
	},
	{
		"id": "blood_pact",
		"name": "Pacto de Sangue",
		"benefit": "Invocações causam +50% de dano e atacam 25% mais rápido.",
		"cost": "Ataques das invocações drenam uma pequena fração da vida do jogador, com teto por segundo.",
		"rarity": "raro",
		"synergies": "Chicote de Invocação • regeneração • escudo • Bram",
		"balance_risk": "Sustain excessivo pode apagar o custo.",
		"available": true, "playable": true, "coming_soon": false, "status": "functional",
	},
	{
		"id": "short_leash",
		"name": "Coleira Curta",
		"benefit": "Invocações ficam próximas, recebem +30% de defesa e nunca perdem o alvo marcado.",
		"cost": "Jogador perde 12% de velocidade de movimento.",
		"rarity": "incomum",
		"synergies": "Guardião do Chicote • builds defensivas",
		"balance_risk": "Combinado com outros custos, pode deixar o jogador lento demais para telegraphs.",
		"available": true, "playable": true, "coming_soon": false, "status": "functional",
	},
	{
		"id": "glass_heart",
		"name": "Coração de Vidro",
		"benefit": "+40% de dano crítico e +15% de chance crítica.",
		"cost": "Vida máxima reduzida em 30%.",
		"rarity": "raro",
		"synergies": "Sable • Ferrão do Eclipse • Adagas Gêmeas",
		"balance_risk": "Crítico alto demais pode derreter boss sem interação.",
		"available": true, "playable": true, "coming_soon": false, "status": "functional",
	},
	{
		"id": "lead_boots",
		"name": "Botas de Chumbo",
		"benefit": "+45% de defesa e imunidade a empurrões comuns.",
		"cost": "−20% de velocidade de movimento e dash recarrega 35% mais devagar.",
		"rarity": "incomum",
		"synergies": "Bram • Martelo Sísmico • Espada Longa defensiva",
		"balance_risk": "Mobilidade baixa pode frustrar mais do que desafiar.",
		"available": true, "playable": true, "coming_soon": false, "status": "functional",
	},
	{
		"id": "cracked_hourglass",
		"name": "Ampulheta Rachada",
		"benefit": "Cooldowns 35% menores.",
		"cost": "Duração de efeitos positivos e zonas reduzida em 30%.",
		"rarity": "raro",
		"synergies": "Especiais frequentes • Ferrão do Eclipse • Adagas Gêmeas • Cajado de Marés agressivo",
		"balance_risk": "Loops de invulnerabilidade/dash precisam de teto.",
		"available": true, "playable": true, "coming_soon": false, "status": "functional",
	},
	{
		"id": "living_magnet",
		"name": "Ímã Vivo",
		"benefit": "Magnetismo de XP triplicado e gemas coletadas concedem breve velocidade.",
		"cost": "Inimigos também são atraídos levemente em direção ao jogador.",
		"rarity": "incomum",
		"synergies": "Tsuba • builds de área • Matilha",
		"balance_risk": "Atração inimiga pode gerar acúmulo e piorar performance.",
		"available": true, "playable": true, "coming_soon": false, "status": "functional",
	},
	{
		"id": "hungry_mirror",
		"name": "Espelho Faminto",
		"benefit": "Parte do dano recebido é refletida aos inimigos próximos.",
		"cost": "Cura recebida reduzida em 50%.",
		"rarity": "raro",
		"synergies": "Bram • escudo • Martelo Sísmico",
		"balance_risk": "Refletir dano de boss precisa de teto para não virar estratégia passiva.",
		"available": true, "playable": true, "coming_soon": false, "status": "functional",
	},
	{
		"id": "executioners_eye",
		"name": "Olho do Carrasco",
		"benefit": "Dano muito maior contra inimigos abaixo de 30% de vida e elites marcados.",
		"cost": "Dano contra inimigos com vida cheia reduzido.",
		"rarity": "incomum",
		"synergies": "Espada Longa Carrasco • Arco Perfurador • Sable",
		"balance_risk": "Pode acelerar demais o fim de lutas de boss; eficácia reduzida em boss.",
		"available": true, "playable": true, "coming_soon": false, "status": "functional",
	},
	{
		"id": "thorn_crown",
		"name": "Coroa de Espinhos",
		"benefit": "Dash atravessando inimigos causa dano e aplica sangramento.",
		"cost": "Dash perde parte da invulnerabilidade.",
		"rarity": "raro",
		"synergies": "Yuna • Adagas Gêmeas • Ferrão do Eclipse",
		"balance_risk": "Custo precisa ser legível para não parecer bug de dano.",
		"available": true, "playable": true, "coming_soon": false, "status": "functional",
	},
	{
		"id": "broken_moon",
		"name": "Lua Partida",
		"benefit": "Alterna periodicamente entre bônus ofensivo e defensivo fortes.",
		"cost": "Na transição, o jogador fica brevemente vulnerável e sem o bônus anterior.",
		"rarity": "épico",
		"synergies": "Jogadores que planejam janelas de ataque/defesa",
		"balance_risk": "Complexidade de leitura; exige ícone e som claros.",
		"available": true, "playable": true, "coming_soon": false, "status": "functional",
	},
	{
		"id": "bottomless_purse",
		"name": "Bolsa Sem Fundo",
		"benefit": "Itens comuns têm chance de vir em dobro e vender itens rende mais.",
		"cost": "Ao aceitar outro amuleto, um item comum aleatório é consumido.",
		"rarity": "raro",
		"synergies": "Economia • troca de itens • runs longas",
		"balance_risk": "Pode quebrar a economia se venda/troca não tiver limites.",
		"available": true, "playable": true, "coming_soon": false, "status": "functional",
	},
	{
		"id": "true_name",
		"name": "Nome Verdadeiro",
		"benefit": "Marcar um inimigo revela fraqueza e aumenta todo dano contra ele.",
		"cost": "Apenas um alvo marcado; trocar de alvo consome cooldown longo.",
		"rarity": "épico",
		"synergies": "Chicote de Invocação • Arco Perfurador • Nilo",
		"balance_risk": "Dano concentrado contra boss precisa de cap e janelas.",
		"available": true, "playable": true, "coming_soon": false, "status": "functional",
	},
	{
		"id": "last_coin",
		"name": "Última Moeda",
		"benefit": "Ao sofrer dano fatal, sobrevive com pouca vida e breve invulnerabilidade (uma vez).",
		"cost": "Perde metade das moedas da run e um amuleto aleatório é destruído.",
		"rarity": "épico",
		"synergies": "Builds de risco • primeira tentativa em terreno novo",
		"balance_risk": "Pode virar item obrigatório; fonte rara e custo real.",
		"available": true, "playable": true, "coming_soon": false, "status": "functional",
	},
]

static func get_characters() -> Array[Dictionary]:
	return CHARACTERS.duplicate(true)


static func get_weapons() -> Array[Dictionary]:
	return WEAPONS.duplicate(true)


static func get_amulets() -> Array[Dictionary]:
	return AMULETS.duplicate(true)


## Desconhecido devolve {} (sem fallback): placeholder nunca vira
## personagem/arma/amuleto válido por acidente.
static func get_character(character_id: String) -> Dictionary:
	for character in CHARACTERS:
		if str(character.get("id", "")) == character_id:
			return character.duplicate(true)
	return {}


static func get_weapon(weapon_id: String) -> Dictionary:
	for weapon in WEAPONS:
		if str(weapon.get("id", "")) == weapon_id:
			return weapon.duplicate(true)
	return {}


static func get_amulet(amulet_id: String) -> Dictionary:
	for amulet in AMULETS:
		if str(amulet.get("id", "")) == amulet_id:
			return amulet.duplicate(true)
	return {}


static func is_playable_character(character_id: String) -> bool:
	var character := get_character(character_id)
	return not character.is_empty() and bool(character.get("playable", false)) \
		and bool(character.get("available", false))


static func coming_soon_characters() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for character in CHARACTERS:
		if bool(character.get("coming_soon", false)):
			result.append(character.duplicate(true))
	return result


## Autochecagem estrutural usada pelo smoke da etapa 28.
static func validate() -> Array[String]:
	var errors: Array[String] = []
	if CHARACTERS.size() != 5:
		errors.append("personagens de design != 5")
	if WEAPONS.size() != 7:
		errors.append("armas/classes de design != 7")
	if AMULETS.size() != 15:
		errors.append("amuletos de design != 15")
	var seen := {}
	for group in [CHARACTERS, WEAPONS, AMULETS]:
		for entry in group:
			var entry_id := str(entry.get("id", ""))
			if entry_id.is_empty() or seen.has(entry_id):
				errors.append("id vazio/duplicado: " + entry_id)
			seen[entry_id] = true
			if str(entry.get("name", "")).is_empty():
				errors.append("sem nome: " + entry_id)
			if bool(entry.get("coming_soon", false)) and \
					(bool(entry.get("available", true)) or bool(entry.get("playable", true))):
				errors.append("placeholder liberado: " + entry_id)
	for amulet in AMULETS:
		if str(amulet.get("benefit", "")).is_empty() \
				or str(amulet.get("cost", "")).is_empty() \
				or str(amulet.get("rarity", "")).is_empty() \
				or str(amulet.get("synergies", "")).is_empty():
			errors.append("amuleto incompleto: " + str(amulet.get("id", "")))
	for character_id in ["tsuba", "yuna", "bram"]:
		if not is_playable_character(character_id):
			errors.append("personagem atual não jogável no design: " + character_id)
	var whip := get_weapon("summoning_whip")
	if whip.is_empty() or not bool(whip.get("playable", false)) \
			or not bool(whip.get("available", false)) \
			or bool(whip.get("coming_soon", true)):
		errors.append("chicote deveria estar jogável (etapa 32)")
	for character_id in ["nilo", "sable"]:
		if is_playable_character(character_id):
			errors.append("placeholder jogável: " + character_id)
	for amulet in AMULETS:
		if not bool(amulet.get("available", false)) or not bool(amulet.get("playable", false)) \
				or bool(amulet.get("coming_soon", true)):
			errors.append("amuleto deveria estar funcional (etapa 37): " + str(amulet.get("id", "")))
	return errors

