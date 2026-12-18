extends Control
## Tela de título do StarRush (etapa 26). É a cena principal do projeto e do
## exportado; Jogar entra no hub jogável, onde o tutorial contextual começa.

var _play_button: Button
var _overlay_was_open: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = false
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null:
		audio.call("set_music_context", "hub", 0)
	_build_ui()
	_play_button.grab_focus.call_deferred()


func _process(_delta: float) -> void:
	var polish := get_node_or_null("/root/PolishOverlay")
	var overlay_open := polish != null and bool(polish.call("is_overlay_open"))
	if _overlay_was_open and not overlay_open:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _play_button != null:
			_play_button.grab_focus()
	_overlay_was_open = overlay_open


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.name = "MainMenuBackground"
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.color = Color(0.025, 0.045, 0.10)
	add_child(background)

	# Estrelas procedurais determinísticas, sem asset externo.
	for i in range(90):
		var star := ColorRect.new()
		star.name = "MenuStar%d" % i
		var seed := fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)
		var seed2 := fposmod(sin(float(i) * 78.233) * 12543.123, 1.0)
		star.anchor_left = seed
		star.anchor_right = seed
		star.anchor_top = seed2 * 0.82
		star.anchor_bottom = seed2 * 0.82
		var size := 2.0 + float(i % 3)
		star.offset_right = size
		star.offset_bottom = size
		star.color = Color(0.65, 0.88, 1.0, 0.35 + 0.12 * float(i % 4))
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(star)

	var horizon := ColorRect.new()
	horizon.name = "MenuHorizon"
	horizon.anchor_top = 0.78
	horizon.anchor_bottom = 1.0
	horizon.anchor_right = 1.0
	horizon.color = Color(0.05, 0.16, 0.22, 0.92)
	horizon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(horizon)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.name = "MainMenuPanel"
	panel.custom_minimum_size = Vector2(520, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.06, 0.11, 0.94)
	style.border_color = Color(0.40, 0.85, 1.0, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(16)
	style.set_content_margin_all(28.0)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	var title := Label.new()
	title.name = "GameTitle"
	title.text = "STAR RUSH"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.82, 0.97, 1.0))
	title.add_theme_color_override("font_shadow_color", Color(0.05, 0.55, 0.85, 0.9))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 3)
	box.add_child(title)

	var subtitle := Label.new()
	subtitle.name = "GameSubtitle"
	subtitle.text = "Prepare-se. Monte a build. Derrote o boss."
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 17)
	subtitle.add_theme_color_override("font_color", Color(0.72, 0.86, 0.96))
	box.add_child(subtitle)

	_play_button = _menu_button("Jogar", "PlayButton")
	_play_button.pressed.connect(_on_play_pressed)
	box.add_child(_play_button)

	var settings_button := _menu_button("Configurações", "SettingsButton")
	settings_button.pressed.connect(func():
		var polish := get_node_or_null("/root/PolishOverlay")
		if polish != null:
			polish.call("open_settings", false)
	)
	box.add_child(settings_button)

	var help_button := _menu_button("Ajuda e controles", "HelpButton")
	help_button.pressed.connect(func():
		var polish := get_node_or_null("/root/PolishOverlay")
		if polish != null:
			polish.call("open_help", false)
	)
	box.add_child(help_button)

	var quit_button := _menu_button("Sair", "QuitButton")
	quit_button.pressed.connect(_on_quit_pressed)
	box.add_child(quit_button)

	var objective := Label.new()
	objective.name = "MenuObjective"
	objective.text = "Jogar abre o hub: escolha um terreno no portal, prepare-se na horda e enfrente o boss."
	objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective.add_theme_font_size_override("font_size", 13)
	objective.add_theme_color_override("font_color", Color(0.62, 0.76, 0.88))
	box.add_child(objective)

	var version := Label.new()
	version.name = "VersionLabel"
	version.text = "v%s" % str(ProjectSettings.get_setting("application/config/version", "dev"))
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	version.add_theme_font_size_override("font_size", 13)
	version.add_theme_color_override("font_color", Color(0.55, 0.68, 0.80))
	box.add_child(version)


func _menu_button(text: String, button_name: String) -> Button:
	var button := Button.new()
	button.name = button_name
	button.text = text
	button.custom_minimum_size = Vector2(360, 52)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 20)
	return button


func _on_play_pressed() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	get_tree().change_scene_to_file("res://arenas/debug_hub.tscn")


func _on_quit_pressed() -> void:
	# No web/headless não há janela para fechar; o botão continua seguro.
	if OS.has_feature("web") or DisplayServer.get_name() == "headless":
		return
	get_tree().quit()
