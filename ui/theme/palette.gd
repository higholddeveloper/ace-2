class_name Palette
extends RefCounted
## Единая палитра ACE 2: графитовые поверхности, бирюзовые элементы, цветные предупреждения.
## Её используют тема интерфейса, HUD и дисплеи кабины. Цвета меняются только здесь.

## Уровни важности сообщений и индикаторов: от нормы до опасности.
enum Alert { NORMAL, ADVISORY, CAUTION, WARNING }

# --- Поверхности (графит) ---
const BG_DEEP := Color("#171b1e")
const GRAPHITE := Color("#22272b")
const GRAPHITE_LIGHT := Color("#2e3439")
const PANEL_BORDER := Color("#3c454c")

# --- Основные элементы (бирюза) ---
const TURQUOISE_DIM := Color("#1b7f76")
const TURQUOISE := Color("#2ec4b6")
const TURQUOISE_BRIGHT := Color("#5ff5e6")

# --- Панель кабины: металл оправ, экраны приборов ---
const PANEL_BG := Color("#14191c")
const METAL_LIGHT := Color("#7d878f")
const METAL := Color("#4c555c")
const METAL_DARK := Color("#2a3136")
const SCREEN := Color("#0a1013")
const GAUGE_SKY := Color("#22c3cc")
const GAUGE_GROUND := Color("#474d52")
const NAV_BLUE := Color("#3a9cff")

# --- Метки целей ---
## Маркер цели на стекле и зона мишеней на карте: пурпурный, чтобы не теряться ни на бирюзовом
## небе, ни на земле, и не путаться с цветами предупреждений.
const TARGET := Color("#ff4fd8")
## Тёмная обводка под метками и подписями на стекле: держит контраст на светлом небе.
const OUTLINE := Color("#0b0f11", 0.85)

# --- Текст ---
const TEXT := Color("#d8e6e4")
const TEXT_DIM := Color("#8a9a99")
const TEXT_ON_ACCENT := Color("#0e1214")

# --- Предупреждения ---
const OK := Color("#39d98a")
const CAUTION := Color("#ffb020")
const DANGER := Color("#ff3b30")


## Цвет запаса (топливо, заряды, вспышки): обычный, жёлтый ниже caution_below, красный на нуле.
## fraction — доля от полного запаса, 0…1.
static func stock_color(fraction: float, normal: Color, caution_below: float = 0.2) -> Color:
	if fraction <= 0.0:
		return DANGER
	if fraction < caution_below:
		return CAUTION
	return normal


static func alert_color(level: Alert) -> Color:
	match level:
		Alert.NORMAL:
			return OK
		Alert.CAUTION:
			return CAUTION
		Alert.WARNING:
			return DANGER
		_:
			return TURQUOISE
