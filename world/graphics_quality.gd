class_name GraphicsQuality
extends RefCounted
## Качество графики: три уровня (low, medium, high), выбираются настройкой video/quality.
## Всё, что дорого для слабой видеокарты, берёт числа отсюда: частиц в эффектах, дальность и
## каскады теней солнца, свечение, дальность деревьев. По умолчанию low (для встроенной
## видеокарты); выбор в меню настроек появится на этапе 8, пока уровень можно поменять в
## user://settings.cfg, секция [video], quality="high".

const LOW := "low"
const MEDIUM := "medium"
const HIGH := "high"
const LEVELS: Array[String] = [LOW, MEDIUM, HIGH]

const TABLE: Dictionary = {
	LOW: {
		"particles": 0.4,  ## доля частиц от задуманного числа
		"shadow_distance": 350.0,  ## м, тени солнца
		"shadow_splits": 2,
		"glow": false,
		"tree_radius": 3000.0,  ## м, лес вокруг камеры
	},
	MEDIUM: {
		"particles": 0.7,
		"shadow_distance": 900.0,
		"shadow_splits": 4,
		"glow": true,
		"tree_radius": 4500.0,
	},
	HIGH: {
		"particles": 1.0,
		"shadow_distance": 1500.0,
		"shadow_splits": 4,
		"glow": true,
		"tree_radius": 6000.0,
	},
}

## Подмена уровня (проверки и снимки); пусто — берётся из настроек.
static var override: String = ""


static func level() -> String:
	if not override.is_empty():
		return override
	var value: Variant = Settings.get_value("video", "quality")
	return value if value is String and TABLE.has(value) else LOW


static func value(key: String) -> Variant:
	return (TABLE[level()] as Dictionary)[key]


## Сколько частиц оставить из задуманных: не меньше одной, одиночные вспышки не режутся.
static func scaled_amount(amount: int) -> int:
	if amount <= 1:
		return amount
	return maxi(2, roundi(amount * float(value("particles"))))
