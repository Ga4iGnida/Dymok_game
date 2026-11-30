class_name StatusEffectData
extends Resource

## Пять категорий статусов по GDD v0.11, разд. 6.6.
enum Category { BUFF, DEBUFF, CONTROL, DOT, SPECIAL_DEBUFF }

@export var id: String = ""
@export var display_name: String = ""
@export var category: Category = Category.BUFF
@export var is_dispellable: bool = true

## Цвет категории для UI: зелёный / красный / синий / оранжевый / фиолетовый.
static func category_color(value: int) -> Color:
	match value:
		Category.BUFF:
			return Color(0.20, 0.78, 0.35)
		Category.DEBUFF:
			return Color(0.90, 0.22, 0.22)
		Category.CONTROL:
			return Color(0.25, 0.55, 0.95)
		Category.DOT:
			return Color(1.00, 0.55, 0.15)
		Category.SPECIAL_DEBUFF:
			return Color(0.65, 0.30, 0.90)
		_:
			return Color.WHITE

func get_category_color() -> Color:
	return category_color(int(category))
