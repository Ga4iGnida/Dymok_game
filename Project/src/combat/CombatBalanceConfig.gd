class_name CombatBalanceConfig
extends Resource

## WORKING PRESET v2 — GDD v0.19.
## Утверждённые стартовые формулы; логика боя читает числа только отсюда.
## Все неуточнённые числовые коэффициенты — PLACEHOLDER до балансного прохода v0.19.

@export_group("Initiative")
@export var initiative_threshold: float = 100.0
@export var initiative_base: float = 50.0
@export var initiative_per_agility: float = 1.0
@export var enemy_initiative_bonus: float = 0.0
@export var min_initiative_speed: float = 0.5
@export var haste_initiative_bonus_per_point: float = 0.05
@export var slow_initiative_penalty_per_point: float = 0.08
@export var stun_initiative_multiplier: float = 0.5
@export var freeze_initiative_multiplier: float = 0.5
@export var min_initiative_multiplier: float = 0.05
@export var timeline_preview_count: int = 8

@export_group("Turn economy")
@export var base_ap_per_turn: int = 1
@export var move_ap_cost: int = 1
@export var item_ap_cost: int = 1
@export var base_hp: int = 50
@export var hp_per_endurance: int = 5
@export var base_energy: int = 40
@export var energy_per_intelligence: int = 2
@export var item_heal: int = 8
@export var energy_regen_base: int = 10
@export var energy_regen_per_intelligence: float = 0.2
@export var rest_hp_percent: float = 0.20
@export var rest_energy_percent: float = 0.35

@export_group("Ultimate")
## PLACEHOLDER — ожидает балансного прохода GDD v0.19.
@export var ultimate_max_charge: float = 100.0
@export var ultimate_gain_attack: float = 18.0
@export var ultimate_gain_skill: float = 22.0
@export var ultimate_gain_item: float = 15.0
@export var ultimate_gain_rest: float = 15.0
@export var ultimate_gain_move: float = 5.0
@export var ultimate_gain_damage_taken: float = 12.0

@export_group("Signature passives")
## PLACEHOLDER — ожидает балансного прохода GDD v0.19.
@export var tanya_debuff_damage_bonus_per_effect: float = 0.08
@export var tanya_debuff_initiative_bonus_per_effect: float = 0.04
@export var liza_control_charge_per_attempt: float = 25.0
@export var liza_charge_max: float = 100.0
@export var liza_charge_heal_bonus: float = 0.01
@export var margo_close_threat_distance: int = 1
@export var margo_evasion_bonus: float = 0.15
@export var zhenya_gambler_stack_crit_bonus: float = 0.03
@export var zhenya_gambler_max_stacks: int = 5
@export var zhenya_bad_roll_threshold: float = 0.7
@export var zhenya_jackpot_ult_refund: float = 50.0
@export var artem_drink_shield: float = 8.0
@export var artem_drink_extra_duration: int = 1
@export var ruslan_advanced_initiative_bonus: float = 20.0
@export var ruslan_team_combo_haste: float = 0.08

@export_group("Actions")
@export var basic_attack_damage: int = 10
@export var ability_damage: int = 8
@export var ability_energy_cost: int = 5
@export var attack_range: int = 6
@export var skill_burn_damage: int = 3
@export var default_status_duration: int = 2

@export_group("Enemy AI")
@export var ai_ko_target_bonus: float = 30.0
@export var ai_finish_target_bonus: float = 5.0
@export var ai_distance_penalty_per_cell: float = 1.0
@export var ai_angle_front_score: float = 1.0
@export var ai_angle_side_score: float = 2.0
@export var ai_angle_back_score: float = 3.0
@export var ai_angle_score_multiplier: float = 10.0

@export_group("Skills")
@export var skill_poison_amount: float = 25.0
@export var skill_bleed_weight: float = 25.0
@export var skill_heal_amount: int = 18
@export var skill_shield_amount: int = 15
@export var skill_stun_duration: int = 1
@export var skill_slow_duration: int = 2

@export_group("Flanking and resistance")
@export var flank_side_damage_bonus: float = 0.15
@export var flank_back_damage_bonus: float = 0.30
@export var resistance_cap: float = 0.95
@export var accuracy_cap: float = 0.95
@export var evasion_cap: float = 0.95

@export_group("Linear SPECIAL model")
@export var attack_base: float = 0.0
@export var attack_per_strength: float = 1.0
@export var attack_per_agility: float = 0.0
@export var accuracy_base: float = 0.75
@export var accuracy_per_perception: float = 0.004
@export var evasion_base: float = 0.05
@export var evasion_per_agility: float = 0.0035
@export var crit_chance_base: float = 0.05
@export var crit_chance_per_luck: float = 0.004
@export var crit_damage_base: float = 1.5
@export var crit_damage_per_luck: float = 0.0
@export var penetration_base: float = 0.0
@export var penetration_per_perception: float = 0.0
@export var move_range_base: int = 2
@export var move_range_per_agility: float = 0.0
@export var heal_power_base: float = 1.0
@export var heal_power_per_charisma: float = 0.005
@export var resistance_base_per_endurance: float = 0.0025
@export var enchant_attack_per_level: float = 1.0
@export var enchant_resistance_per_level: float = 0.005
@export var enchant_hp_per_level: int = 1

@export_group("Damage over time")
@export var burn_charge_limit: int = 5
@export var toxicity_cap: int = 100
@export var bleed_cap: int = 100
@export var dot_thresholds: Array[int] = [25, 50, 75, 100]
@export var poison_decay_per_turn: int = 10
@export var poison_damage_per_toxicity: float = 0.1
@export var bleed_damage_per_weight: float = 0.1
@export var heal_bleed_reduction_ratio: float = 0.5

@export_group("DoT threshold penalties")
@export var poison_25_attack_penalty: float = 0.10
@export var poison_50_accuracy_penalty: float = 0.10
@export var poison_75_heal_penalty: float = 0.25
@export var poison_100_incoming_bonus: float = 0.20
@export var bleed_25_move_penalty: int = 1
@export var bleed_50_initiative_penalty: float = 0.15
@export var bleed_75_resistance_penalty: float = 0.10
@export var bleed_100_incoming_bonus: float = 0.25

@export_group("Control adaptation")
@export var control_adaptation_step: float = 0.1
@export var control_adaptation_cap: float = 0.9
@export var control_adaptation_decay_turns: int = 3
@export var control_adaptation_decay_step: float = 0.05

@export_group("Incoming damage and healing")
@export var freeze_incoming_bonus: float = 0.25
@export var vulnerability_per_strength: float = 0.01
@export var heal_reduction_per_strength: float = 0.01
@export var heal_power_per_strength: float = 0.01

@export_group("Shields and specials")
@export var shield_suppression_per_strength: float = 0.01
@export var buff_suppression_per_strength: float = 0.01
@export var energy_drain_amount: int = 10
@export var energy_overload_multiplier: float = 1.5
@export var shield_break_amount: int = 10
@export var shield_default_duration: int = 2

@export_group("Knockout")
@export var knockout_bar_max: int = 3
@export var knockout_revive_hp: int = 1
@export var knockout_ai_pause_sec: float = 0.35

@export_group("Weapon proficiency")
@export var proficiency_neutral: int = 50
@export var proficiency_max: int = 100
@export var proficiency_min_multiplier: float = 0.5
@export var proficiency_penalty_per_point: float = 0.01
@export var proficiency_bonus_per_point: float = 0.01
@export var newcomer_start_proficiency: int = 60

@export_group("Level progression")
@export var level_xp_base: int = 100
@export var level_xp_growth: float = 1.25
@export var special_points_per_level: int = 5
@export var passive_points_per_level: int = 1
@export var enemy_xp_bonus_per_level: float = 0.25
@export var enemy_xp_penalty_per_level: float = 0.15
@export var enemy_xp_min_multiplier: float = 0.05

@export_group("Slot enchanting")
@export var enchant_base_chance: float = 0.90
@export var enchant_chance_decay_per_level: float = 0.08
@export var enchant_fail_bonus: float = 0.05
@export var enchant_min_chance: float = 0.05
@export var enchant_max_level: int = 10

@export_group("Progression reset")
@export var reset_base_cost_zhizha: int = 10
@export var reset_cost_step_zhizha: int = 5

@export_group("Lounge hub v0.19")
## PLACEHOLDER — экономика хаба до отдельного балансного прохода.
@export var hub_max_building_level: int = 10
@export var hub_upgrade_base_tugriki: int = 40
@export var hub_upgrade_step_tugriki: int = 35
@export var hub_upgrade_wood_base: int = 2
@export var hub_upgrade_wood_step: int = 1
@export var hub_upgrade_materials_base: int = 1
@export var hub_upgrade_materials_step: int = 1
@export var hub_upgrade_stone_base: int = 0
@export var hub_upgrade_stone_step: int = 2
@export var hub_shop_income_per_level: int = 8
@export var hub_lounge_xp_per_level: int = 6
@export var hub_npc_speed_per_point: float = 0.01
@export var hub_npc_quality_per_point: float = 0.01
@export var hub_npc_quantity_per_point: float = 0.02
@export var hub_npc_boost_cap: float = 0.75
@export var hub_wanted_runs: int = 3
@export var hub_vanjilov_cycle: int = 7
@export var hub_prison_fine_tugriki: int = 300
@export var hub_prison_cycles: int = 2
@export var hub_wanted_bribe_tugriki: int = 450
@export var hub_prison_bail_tugriki: int = 500
@export var hub_prison_debuff_runs: int = 2
@export var hub_prison_debuff_accuracy: float = -0.08
@export var hub_prison_debuff_initiative: int = -8
@export var expedition_event_phone_tugriki: int = 12
@export var expedition_event_phone_wood: int = 1
@export var expedition_event_phone_drop_tugriki: int = 5
@export var expedition_event_phone_drop_stone: int = 1
@export var expedition_event_dzen_zhizha: int = 1
@export var expedition_event_dzen_stone: int = 1
@export var expedition_event_dzen_tugriki: int = 8
@export var expedition_event_buff_runs: int = 2
@export var hub_new_game_tugriki: int = 240
@export var hub_new_game_wood: int = 4
@export var hub_new_game_materials: int = 3
@export var hub_new_game_stone: int = 1
@export var hub_expedition_enemy_xp: int = 30
@export var hub_expedition_loot_tugriki: int = 25
@export var hub_expedition_wood: int = 2
@export var hub_expedition_materials: int = 1
@export var hub_expedition_stone: int = 0
