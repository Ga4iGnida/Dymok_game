class_name CharacterData
extends Resource

@export var id: String = ""
@export var display_name: String = ""
@export var is_protagonist: bool = false
@export var base_stats: SpecialStats
@export var move_range: int = 3
@export var role: String = ""
@export var passive_id: String = ""
@export var passive_name: String = ""
@export var passive_description: String = ""
@export var weapon_levels: Dictionary = {}
@export var base_skills: Array[SkillData] = []
@export var ultimate: SkillData

func _init(
	p_id: String = "",
	p_display_name: String = "",
	p_is_protagonist: bool = false,
	p_stats: SpecialStats = null,
	p_move_range: int = 3
) -> void:
	id = p_id
	display_name = p_display_name
	is_protagonist = p_is_protagonist
	if p_stats != null:
		base_stats = p_stats
	move_range = maxi(0, p_move_range)
