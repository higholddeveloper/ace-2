class_name ThemeBuilder
extends RefCounted
## Строит тему интерфейса из палитры. Результат сохраняется в ui/theme/ace_theme.tres
## скриптом tools/build_theme.gd; ace_theme.tres руками не правится — правится этот файл.

const THEME_PATH := "res://ui/theme/ace_theme.tres"


static func build() -> Theme:
	var theme := Theme.new()
	theme.default_font = _make_font(["Bahnschrift", "Segoe UI", "Roboto Condensed", "Arial"])
	theme.default_font_size = 22

	_build_buttons(theme)
	_build_labels(theme)
	_build_panels(theme)
	_build_misc(theme)
	return theme


static func _build_buttons(theme: Theme) -> void:
	theme.set_stylebox(&"normal", &"Button", _box(Palette.GRAPHITE, Palette.TURQUOISE_DIM))
	theme.set_stylebox(&"hover", &"Button", _box(Palette.GRAPHITE_LIGHT, Palette.TURQUOISE))
	theme.set_stylebox(&"pressed", &"Button", _box(Palette.TURQUOISE_DIM, Palette.TURQUOISE_BRIGHT))
	theme.set_stylebox(&"disabled", &"Button", _box(Palette.GRAPHITE, Palette.PANEL_BORDER))
	var focus := _box(Color.TRANSPARENT, Palette.TURQUOISE_BRIGHT, 2)
	focus.draw_center = false
	theme.set_stylebox(&"focus", &"Button", focus)

	theme.set_color(&"font_color", &"Button", Palette.TEXT)
	theme.set_color(&"font_hover_color", &"Button", Palette.TURQUOISE_BRIGHT)
	theme.set_color(&"font_focus_color", &"Button", Palette.TURQUOISE_BRIGHT)
	theme.set_color(&"font_hover_pressed_color", &"Button", Palette.TURQUOISE_BRIGHT)
	theme.set_color(&"font_pressed_color", &"Button", Palette.TURQUOISE_BRIGHT)
	theme.set_color(&"font_disabled_color", &"Button", Palette.TEXT_DIM)

	# Крупная кнопка главного меню.
	theme.set_type_variation(&"MainMenuButton", &"Button")
	theme.set_font_size(&"font_size", &"MainMenuButton", 26)
	theme.set_stylebox(&"normal", &"MainMenuButton", _box(Palette.GRAPHITE, Palette.TURQUOISE_DIM, 1, 28, 14))
	theme.set_stylebox(&"hover", &"MainMenuButton", _box(Palette.GRAPHITE_LIGHT, Palette.TURQUOISE, 1, 28, 14))
	theme.set_stylebox(&"pressed", &"MainMenuButton", _box(Palette.TURQUOISE_DIM, Palette.TURQUOISE_BRIGHT, 1, 28, 14))
	theme.set_stylebox(&"disabled", &"MainMenuButton", _box(Palette.GRAPHITE, Palette.PANEL_BORDER, 1, 28, 14))


static func _build_labels(theme: Theme) -> void:
	theme.set_color(&"font_color", &"Label", Palette.TEXT)

	theme.set_type_variation(&"TitleLabel", &"Label")
	theme.set_font_size(&"font_size", &"TitleLabel", 120)
	theme.set_color(&"font_color", &"TitleLabel", Palette.TURQUOISE_BRIGHT)

	theme.set_type_variation(&"SubtitleLabel", &"Label")
	theme.set_font_size(&"font_size", &"SubtitleLabel", 30)
	theme.set_color(&"font_color", &"SubtitleLabel", Palette.TURQUOISE)

	theme.set_type_variation(&"HeaderLabel", &"Label")
	theme.set_font_size(&"font_size", &"HeaderLabel", 36)
	theme.set_color(&"font_color", &"HeaderLabel", Palette.TURQUOISE_BRIGHT)

	theme.set_type_variation(&"DimLabel", &"Label")
	theme.set_font_size(&"font_size", &"DimLabel", 18)
	theme.set_color(&"font_color", &"DimLabel", Palette.TEXT_DIM)


static func _build_panels(theme: Theme) -> void:
	var panel := _box(Palette.GRAPHITE, Palette.PANEL_BORDER, 1, 32, 28)
	theme.set_stylebox(&"panel", &"Panel", panel)
	theme.set_stylebox(&"panel", &"PanelContainer", panel)

	var tooltip := _box(Palette.BG_DEEP, Palette.TURQUOISE_DIM, 1, 12, 8)
	theme.set_stylebox(&"panel", &"TooltipPanel", tooltip)
	theme.set_color(&"font_color", &"TooltipLabel", Palette.TEXT)


static func _build_misc(theme: Theme) -> void:
	theme.set_stylebox(&"background", &"ProgressBar", _box(Palette.BG_DEEP, Palette.PANEL_BORDER, 1, 0, 0))
	theme.set_stylebox(&"fill", &"ProgressBar", _box(Palette.TURQUOISE_DIM, Palette.TURQUOISE, 1, 0, 0))
	theme.set_color(&"font_color", &"ProgressBar", Palette.TEXT)

	var line := StyleBoxLine.new()
	line.color = Palette.PANEL_BORDER
	line.thickness = 1
	theme.set_stylebox(&"separator", &"HSeparator", line)


static func _box(bg: Color, border: Color, border_width: int = 1, margin_h: float = 20.0, margin_v: float = 10.0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(2)
	box.content_margin_left = margin_h
	box.content_margin_right = margin_h
	box.content_margin_top = margin_v
	box.content_margin_bottom = margin_v
	return box


static func _make_font(names: Array[String]) -> SystemFont:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(names)
	return font
