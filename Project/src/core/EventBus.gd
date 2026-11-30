extends Node

signal unit_selected(unit_id: String, cell_x: int, cell_y: int, move_range: int)
signal unit_moved(unit_id: String, from_x: int, from_y: int, to_x: int, to_y: int)
## angle: 0 = FRONT, 1 = SIDE, 2 = BACK (GridModel.AttackDirection).
signal attack_preview(attacker_id: String, target_id: String, distance: int, has_los: bool, angle: int)
signal save_status_changed(message: String)
