extends Node

## Localização PT/EN (etapa 20).
##
## Autoload depois de GameSettings e antes dos demais consumidores de UI.
## A preferência (`language_mode`: auto/pt/en) vive nas configurações, não no
## save de progresso. "auto" resolve pelo locale do sistema: português -> pt,
## inglês -> en, qualquer outro -> en (fallback internacional); texto sem
## tradução cai para o português-fonte.
##
## API para código novo:
##   Localization.t("settings.language")
##   Localization.t("common.level", {"level": 7})
##   Localization.plural("common.coins", 3)
##   Localization.translate_source("Configurações") # compatibilidade PT->EN
##
## A UI existente nasceu com strings PT inline nos catálogos/telas. Para não
## reescrever todos os produtores (e não tocar em ids/save), este autoload
## mantém um registro dos nós com texto (Label/Button/CheckBox/OptionButton/
## RichTextLabel/Label3D), guarda o texto-fonte PT em metadata e reaplica a
## tradução quando o idioma muda ou quando o produtor atualiza o texto. O
## painel DevMode (F1) é propositalmente ignorado e permanece em português.

signal language_changed(locale: String)

const Catalog := preload("res://core/localization_catalog.gd")
const SCAN_INTERVAL := 0.0 # a cada frame; cache torna o custo baixo
const META_SOURCE := "localization_source"
const META_APPLIED := "localization_applied"
const META_OPTION_SOURCES := "localization_option_sources"
const META_OPTION_APPLIED := "localization_option_applied"
const META_SKIP := "localization_skip"

var language_mode: String = "auto"
var locale: String = Catalog.FALLBACK_LOCALE

var _scan_timer: float = 0.0
var _text_nodes: Array[WeakRef] = []
var _known_ids: Dictionary = {}
var _patterns: Array[Dictionary] = []
var _phrase_pairs: Array = [] # [pt, en] ordenado por tamanho desc
var _translate_cache: Dictionary = {}
var _force_hidden_refresh: bool = false
var _system_locale_override: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Depois das cenas: produtores de HUD escrevem PT no _process deles e a
	# tradução precisa ser a última escrita antes do render.
	process_priority = 10000
	_build_patterns()
	_build_phrase_pairs()
	var settings := get_node_or_null("/root/GameSettings")
	if settings != null:
		language_mode = _sanitize_mode(str(settings.call("get_value", "language_mode")))
		if settings.has_signal("settings_changed"):
			settings.settings_changed.connect(_on_settings_changed)
	locale = resolve_locale(language_mode, _system_locale())
	TranslationServer.set_locale(locale)
	if get_tree() != null:
		get_tree().node_added.connect(_on_node_added)
	refresh_tree.call_deferred()


func _process(delta: float) -> void:
	# Etapa 31: em PT (fonte) não há o que traduzir por frame — o texto
	# exibido já é a fonte, e nós novos entram pelo node_added. A varredura
	# de ~1200 nós custava ~1,8-2,6 ms/frame no cap 80. Em EN ela continua
	# (produtores escrevem PT e a tradução é a última escrita do frame),
	# com caminho rápido para texto inalterado/escondido.
	if locale == Catalog.FALLBACK_LOCALE:
		return
	_scan_timer -= delta
	if _scan_timer > 0.0:
		return
	_scan_timer = SCAN_INTERVAL
	refresh_registered()


# ------------------------------------------------------------------- idioma

static func _sanitize_mode(mode: String) -> String:
	return mode if mode in Catalog.LANGUAGE_MODES else "auto"


func _system_locale() -> String:
	if not _system_locale_override.is_empty():
		return _system_locale_override
	var os_locale := OS.get_locale_language()
	if os_locale.is_empty():
		os_locale = OS.get_locale()
	return os_locale


## Resolve o modo para um locale suportado. `system_locale` é injetável para
## testes (ex.: "pt_BR", "en_US", "es_ES").
func resolve_locale(mode: String, system_locale: String) -> String:
	match _sanitize_mode(mode):
		"pt":
			return "pt"
		"en":
			return "en"
	var language := system_locale.to_lower().replace("-", "_").split("_")[0]
	if language == "pt":
		return "pt"
	return "en"


func set_language_mode(mode: String, persist: bool = true) -> void:
	var clean := _sanitize_mode(mode)
	language_mode = clean
	if persist:
		var settings := get_node_or_null("/root/GameSettings")
		if settings != null and str(settings.call("get_value", "language_mode")) != clean:
			# set_value emite settings_changed, que reaplica aqui; o guard de
			# igualdade evita recursão/escrita dupla.
			settings.call("set_value", "language_mode", clean)
			return
	_apply_locale(resolve_locale(clean, _system_locale()))


## Só para smoke/teste: força o locale do sistema usado pelo modo auto.
func set_system_locale_override(system_locale: String) -> void:
	_system_locale_override = system_locale
	if language_mode == "auto":
		_apply_locale(resolve_locale(language_mode, _system_locale()))


func _on_settings_changed(key: String) -> void:
	if key != "" and key != "language_mode":
		return
	var settings := get_node_or_null("/root/GameSettings")
	if settings == null:
		return
	language_mode = _sanitize_mode(str(settings.call("get_value", "language_mode")))
	_apply_locale(resolve_locale(language_mode, _system_locale()))


func _apply_locale(new_locale: String) -> void:
	var changed := new_locale != locale
	var previous_locale := locale
	locale = new_locale
	_translate_cache.clear()
	TranslationServer.set_locale(locale)
	if changed:
		# Invalida o caminho rápido de _refresh_node: tudo retraduz uma vez.
		# Saindo do PT, o texto exibido É a fonte atual (a varredura por
		# frame fica desligada em PT), então a fonte é recapturada agora.
		for ref in _text_nodes:
			var node := ref.get_ref() as Node
			if node == null:
				continue
			if previous_locale == Catalog.FALLBACK_LOCALE \
					and not (node is OptionButton):
				node.set_meta(META_SOURCE, str(node.get("text")))
			if node.has_meta(META_APPLIED):
				node.remove_meta(META_APPLIED)
			# OptionButton: manter META_OPTION_APPLIED — é ele que impede
			# o texto traduzido de virar "fonte" na próxima retradução.
	# Troca de idioma retraduz tudo, inclusive UI escondida (menus fechados
	# já abrem no idioma certo); no frame a frame, escondido é pulado.
	_force_hidden_refresh = true
	refresh_tree()
	_force_hidden_refresh = false
	if changed:
		language_changed.emit(locale)


func is_english() -> bool:
	return locale == "en"


# ------------------------------------------------------------- API de texto

## Traduz uma chave estável de KEYED_TEXT com interpolação `{nome}`.
## Chave ausente devolve a própria chave (visível em teste, nunca quebra).
func t(key: String, params: Dictionary = {}) -> String:
	var entry: Dictionary = Catalog.KEYED_TEXT.get(key, {})
	if entry.is_empty():
		return key
	var text := str(entry.get(locale, entry.get(Catalog.FALLBACK_LOCALE, key)))
	return _interpolate(text, params)


## Plural simples: usa `<base>.one` para 1 e `<base>.other` nos demais.
func plural(base_key: String, count: int, params: Dictionary = {}) -> String:
	var merged := params.duplicate()
	if not merged.has("count"):
		merged["count"] = count
	return t(base_key + (".one" if count == 1 else ".other"), merged)


func _interpolate(text: String, params: Dictionary) -> String:
	var result := text
	for key in params:
		result = result.replace("{%s}" % str(key), str(params[key]))
	return result


## Traduz um texto-fonte em português para o locale atual. Em pt devolve o
## original; em en usa o mapa exato, depois linha a linha, depois padrões
## dinâmicos e frases conhecidas. Sem tradução, devolve o PT (fallback).
func translate_source(source: String) -> String:
	if locale == Catalog.FALLBACK_LOCALE or source.is_empty():
		return source
	if _translate_cache.has(source):
		return str(_translate_cache[source])
	var translated := _translate_source_uncached(source)
	if _translate_cache.size() > 4000:
		_translate_cache.clear()
	_translate_cache[source] = translated
	return translated


func _translate_source_uncached(source: String) -> String:
	if Catalog.SOURCE_EN.has(source):
		return str(Catalog.SOURCE_EN[source])
	if source.contains("\n"):
		var lines: Array[String] = []
		for line in source.split("\n"):
			lines.append(translate_source(line))
		return "\n".join(lines)
	return _apply_phrases(_apply_patterns(source))


func has_source_translation(source: String) -> bool:
	return Catalog.SOURCE_EN.has(source)


## Cobertura do catálogo: chaves com pt+en e total do mapa de compatibilidade.
func coverage_report() -> Dictionary:
	var missing: Array[String] = []
	for key in Catalog.KEYED_TEXT:
		var entry: Dictionary = Catalog.KEYED_TEXT[key]
		for supported in Catalog.SUPPORTED_LOCALES:
			if str(entry.get(supported, "")).is_empty():
				missing.append("%s:%s" % [key, supported])
	return {
		"keyed": Catalog.KEYED_TEXT.size(),
		"keyed_missing": missing,
		"source_en": Catalog.SOURCE_EN.size(),
		"locale": locale,
		"mode": language_mode,
	}


# ------------------------------------------------- padrões e frases dinâmicas

func _pattern(regex: String, replacement: String) -> void:
	var compiled := RegEx.new()
	if compiled.compile(regex) == OK:
		_patterns.append({"regex": compiled, "replacement": replacement})


func _build_patterns() -> void:
	# Padrões para textos montados em runtime (números/nomes variáveis).
	# A ordem importa: do mais específico para o mais genérico.
	_pattern("^Nível (\\d+)$", "Level $1")
	_pattern("^NÍVEL (\\d+)$", "LEVEL $1")
	_pattern("^(\\d+) moedas$", "$1 coins")
	_pattern("^(\\d+) moeda$", "$1 coin")
	_pattern("^\\+(\\d+) moedas$", "+$1 coins")
	_pattern("^\\+(\\d+) moeda$", "+$1 coin")
	_pattern("^(\\d+) abates$", "$1 kills")
	_pattern("^(\\d+) abate$", "$1 kill")
	_pattern("^Floresta (\\d+)$", "Forest $1")
	_pattern("^FLORESTA (\\d+)$", "FOREST $1")
	_pattern("^Dificuldade (I|II|III|IV|V)$", "Difficulty $1")
	# Textos dinâmicos frequentes (HUD/resultado/loja/códice).
	_pattern("Saldo: (\\d+) moedas", "Balance: $1 coins")
	_pattern("Conquistas: (\\d+)", "Achievements: $1")
	_pattern("Nível (\\d+)", "Level $1")
	_pattern("Abates (\\d+)", "Kills $1")
	_pattern("Monstros (\\d+)", "Monsters $1")
	_pattern("Recompensa: \\+(\\d+) moedas", "Reward: +$1 coins")
	_pattern("\\+(\\d+) moedas", "+$1 coins")
	_pattern("(\\d+) moedas", "$1 coins")
	_pattern("Fase: ", "Phase: ")
	_pattern("Preparação: ", "Preparation: ")
	_pattern("Objetivos opcionais: ", "Optional objectives: ")
	_pattern("Terrenos concluídos: (\\d+)", "Terrains completed: $1")
	_pattern("Progresso: ", "Progress: ")
	_pattern("Recompensa: (\\d+) moedas", "Reward: $1 coins")
	_pattern("Ciclo (\\d+)", "Cycle $1")
	_pattern("Floresta (\\d+)", "Forest $1")
	_pattern("Rei Geleia", "Slime King")
	_pattern("Irmãs da Dança", "Dance Sisters")
	_pattern("Tecelã do Eclipse", "Eclipse Weaver")
	_pattern("Desafio Diário", "Daily Challenge")
	_pattern("Modo Expert", "Expert Mode")
	_pattern("Troca de Boss", "Boss Swap")
	_pattern("^(\\d+) amuletos funcionais: benefício sempre com custo explícito; limite de 3 por run, escolha 1 entre 3 ou recuse\\. Descobertos: (\\d+)/(\\d+)\\.$",
		"$1 functional amulets: every benefit has an explicit cost; limit of 3 per run, choose 1 of 3 or refuse. Discovered: $2/$3.")
	_pattern("^Entradas desbloqueadas: (\\d+)/(\\d+)\\. Encontre, derrote, compre ou conclua para revelar\\.$",
		"Entries unlocked: $1/$2. Encounter, defeat, buy, or complete to reveal.")
	_pattern("^Nv (\\d+)$", "Lv $1")
	_pattern("Tempo (\\d+:\\d+)", "Time $1")
	_pattern("Objetivos (\\d+)/(\\d+)", "Objectives $1/$2")


func _build_phrase_pairs() -> void:
	# Frases/fragmentos conhecidos para textos concatenados em runtime.
	# Só entram fragmentos longos o bastante para não colidir com ids/nomes.
	for source in Catalog.SOURCE_EN:
		var text := str(source)
		if text.length() >= 4 and not text.contains("\n") and not text.contains("%"):
			_phrase_pairs.append([text, str(Catalog.SOURCE_EN[source])])
	_phrase_pairs.sort_custom(func(a: Array, b: Array) -> bool:
		return str(a[0]).length() > str(b[0]).length())


func _apply_patterns(source: String) -> String:
	var result := source
	for entry in _patterns:
		var regex: RegEx = entry["regex"]
		if regex.search(result) != null:
			result = regex.sub(result, str(entry["replacement"]), true)
	return result


func _apply_phrases(source: String) -> String:
	var result := source
	for pair in _phrase_pairs:
		var pt := str(pair[0])
		if result.contains(pt):
			result = result.replace(pt, str(pair[1]))
	return result


# ------------------------------------------------------- registro de nós UI

func _on_node_added(node: Node) -> void:
	_register(node)
	# Filhos criados junto (cenas instanciadas) chegam em seguida; o scan
	# periódico cobre qualquer atraso sem custo por frame.
	_scan_timer = minf(_scan_timer, 0.03)


func _is_text_node(node: Node) -> bool:
	return node is Label or node is Button or node is RichTextLabel \
		or node is Label3D or node is OptionButton


func _is_skipped(node: Node) -> bool:
	if node.has_meta("localization_skip_resolved"):
		return bool(node.get_meta("localization_skip_resolved"))
	var result := _compute_skipped(node)
	node.set_meta("localization_skip_resolved", result)
	return result


func _compute_skipped(node: Node) -> bool:
	# Exceção: o hint "[F1] Modo Dev" é filho direto do autoload e aparece
	# para o jogador; só o painel interno permanece em português.
	var parent := node.get_parent()
	if node is Label and parent != null and parent.name == "DevMode" \
			and parent.get_parent() == get_tree().root:
		return false
	var current: Node = node
	while current != null:
		if current.has_meta(META_SKIP) and bool(current.get_meta(META_SKIP)):
			return true
		# DevMode (F1) permanece em português por decisão documentada.
		if current.name == "DevMode" and current.get_parent() == get_tree().root:
			return true
		current = current.get_parent()
	return false


func _register(node: Node) -> void:
	if node == null or not _is_text_node(node):
		return
	var id := node.get_instance_id()
	if _known_ids.has(id):
		return
	_known_ids[id] = true
	if _is_skipped(node):
		return # DevMode/overlay de desempenho: fora da varredura por frame
	_text_nodes.append(weakref(node))
	_refresh_node(node)


func refresh_tree() -> void:
	if get_tree() == null or get_tree().root == null:
		return
	_register_recursive(get_tree().root)
	refresh_registered()


func _register_recursive(node: Node) -> void:
	_register(node)
	for child in node.get_children():
		_register_recursive(child)


func refresh_registered() -> void:
	# Etapa 31: isto roda todo frame (process_priority alta, para traduzir
	# depois dos produtores de HUD). Antes reconstruía o array de vivos e
	# fazia set_meta em todo nó a cada frame (~2,6 ms/frame no cap 80).
	# Agora só reconstrói quando algo morreu de fato e _refresh_node tem
	# caminho rápido para texto inalterado.
	var any_dead := false
	for ref in _text_nodes:
		var node := ref.get_ref() as Node
		if node == null or not is_instance_valid(node):
			any_dead = true
			continue
		_refresh_node(node)
	if any_dead:
		var alive: Array[WeakRef] = []
		for ref in _text_nodes:
			if ref.get_ref() != null:
				alive.append(ref)
		_text_nodes = alive
		_known_ids.clear()
		for ref in alive:
			var node := ref.get_ref() as Node
			if node != null:
				_known_ids[node.get_instance_id()] = true


func _refresh_node(node: Node) -> void:
	# Nós pulados (DevMode/overlay) nem entram em _text_nodes (_register).
	if node is OptionButton:
		if _force_hidden_refresh or not node.is_inside_tree() \
				or node.is_visible_in_tree():
			_refresh_option_button(node as OptionButton)
		return
	var current := str(node.get("text"))
	# Caminho rápido: produtor não escreveu nada novo desde a última
	# aplicação — sem traduzir, sem set_meta.
	if node.has_meta(META_APPLIED) and current == str(node.get_meta(META_APPLIED)):
		return
	# Etapa 31: UI escondida (configurações/códice/loja/pausa fechados,
	# labels de elite/dano invisíveis) não precisa retraduzir por frame.
	# Ao ficar visível, o refresh deste mesmo frame (prioridade alta, roda
	# por último) traduz antes do render. Troca de idioma força tudo.
	if not _force_hidden_refresh and node.is_inside_tree() \
			and not node.is_visible_in_tree():
		return
	if not node.has_meta(META_SOURCE):
		node.set_meta(META_SOURCE, current)
		node.set_meta(META_APPLIED, current)
	elif node.has_meta(META_APPLIED) and current != str(node.get_meta(META_APPLIED)):
		# O produtor escreveu um texto novo (sempre em PT-fonte). Sem
		# META_APPLIED é retradução por troca de idioma: a fonte PT fica.
		node.set_meta(META_SOURCE, current)
	var source := str(node.get_meta(META_SOURCE))
	var translated := translate_source(source)
	node.set_meta(META_APPLIED, translated)
	if current != translated:
		node.set("text", translated)


func _refresh_option_button(option: OptionButton) -> void:
	var count := option.item_count
	var sources: Array = option.get_meta(META_OPTION_SOURCES) \
		if option.has_meta(META_OPTION_SOURCES) else []
	var applied: Array = option.get_meta(META_OPTION_APPLIED) \
		if option.has_meta(META_OPTION_APPLIED) else []
	if sources.size() != count:
		sources = []
		for i in range(count):
			sources.append(option.get_item_text(i))
	else:
		for i in range(count):
			var current := option.get_item_text(i)
			var last_applied := str(applied[i]) if i < applied.size() else ""
			if current != last_applied:
				sources[i] = current
	var new_applied: Array = []
	for i in range(count):
		var translated := translate_source(str(sources[i]))
		new_applied.append(translated)
		if option.get_item_text(i) != translated:
			option.set_item_text(i, translated)
	option.set_meta(META_OPTION_SOURCES, sources)
	option.set_meta(META_OPTION_APPLIED, new_applied)
