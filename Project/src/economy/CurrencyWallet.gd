class_name CurrencyWallet
extends RefCounted

## Три валюты и линейная стоимость раздельного сброса (GDD v0.17, 8.5 и 9.1).

enum ResetCategory { SPECIAL, PASSIVES }

var config: CombatBalanceConfig
var tugriki: int = 0
var zhizha: int = 0
var premii: int = 0
## Счётчики сбросов по категориям: "SPECIAL" / "PASSIVES".
var reset_counts: Dictionary = {"SPECIAL": 0, "PASSIVES": 0}

func _init(p_config: CombatBalanceConfig = null) -> void:
	config = p_config if p_config != null else CombatBalanceConfig.new()

func add(currency: String, amount: int) -> void:
	if amount <= 0:
		return
	match currency:
		"tugriki":
			tugriki += amount
		"zhizha":
			zhizha += amount
		"premii":
			premii += amount

func can_afford(currency: String, amount: int) -> bool:
	match currency:
		"tugriki":
			return tugriki >= amount
		"zhizha":
			return zhizha >= amount
		"premii":
			return premii >= amount
	return false

func spend(currency: String, amount: int) -> bool:
	if amount < 0 or not can_afford(currency, amount):
		return false
	match currency:
		"tugriki":
			tugriki -= amount
		"zhizha":
			zhizha -= amount
		"premii":
			premii -= amount
	return true

func _category_key(category: int) -> String:
	return "SPECIAL" if category == int(ResetCategory.SPECIAL) else "PASSIVES"

## Первый сброс категории бесплатный, далее base + (n-1)*step в Жиже.
func get_reset_cost(category: int) -> int:
	var count := int(reset_counts.get(_category_key(category), 0))
	if count == 0:
		return 0
	return config.reset_base_cost_zhizha + (count - 1) * config.reset_cost_step_zhizha

func perform_reset(category: int) -> bool:
	var cost := get_reset_cost(category)
	if cost > 0 and not spend("zhizha", cost):
		return false
	var key := _category_key(category)
	reset_counts[key] = int(reset_counts.get(key, 0)) + 1
	return true

func to_dict() -> Dictionary:
	return {
		"tugriki": tugriki,
		"zhizha": zhizha,
		"premii": premii,
		"reset_counts": reset_counts.duplicate(true),
	}

func from_dict(data: Dictionary) -> void:
	tugriki = int(data.get("tugriki", 0))
	zhizha = int(data.get("zhizha", 0))
	premii = int(data.get("premii", 0))
	reset_counts = {"SPECIAL": 0, "PASSIVES": 0}
	var stored: Variant = data.get("reset_counts", {})
	if typeof(stored) == TYPE_DICTIONARY:
		for key in stored:
			reset_counts[String(key)] = int(stored[key])
