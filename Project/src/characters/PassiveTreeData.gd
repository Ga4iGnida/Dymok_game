class_name PassiveTreeData
extends RefCounted

## Процедурное, но детерминированное дерево пассивок в духе PoE1/PoE2.
## 72 узла на героя: корень, 5 кластеров с кольцами, перемычки и 5 Keystone.

const TARGET_NODES: int = 72
const ROOT_ID := "root"
const CLUSTER_COUNT: int = 5

const NODE_SMALL := "small"
const NODE_NOTABLE := "notable"
const NODE_KEYSTONE := "keystone"

const KEYSTONE_NAMES: Array[String] = [
	"Стеклянный дым",
	"Кровавый долг",
	"Без тормозов",
	"Последний стакан",
	"Холодный расчёт",
	"Ночной режим",
	"Двойной дым",
]

const CLUSTER_NAMES: Dictionary = {
	"newcomer": ["Универсал", "Дым", "Крафт", "Стойкость", "Импровизация"],
	"tanya": ["Ярость", "Похмелье", "Стул", "Скорость", "Боль"],
	"liza": ["Забота", "Контроль", "Суслик", "Чистота", "Натиск"],
	"rita": ["Точность", "Фланг", "Страх", "Крит", "Тараканы"],
	"zhenya": ["Азарт", "Рулетка", "Удача", "Блеф", "Джекпот"],
	"artem": ["Стойкость", "Дым", "Щит", "Тяга", "Пять литров"],
	"ruslan": ["Команда", "Темп", "Зал", "Приказ", "Инвентаризация"],
}

var character_id: String = ""
var nodes: Array[Dictionary] = []
var edges: Array = []
var adjacency: Dictionary = {}
var root_id: String = ROOT_ID
var cluster_names: Array[String] = []

static func build_all() -> Dictionary:
	var result: Dictionary = {}
	for id in ["newcomer", "tanya", "liza", "rita", "zhenya", "artem", "ruslan"]:
		result[id] = build(id)
	return result

static func build(p_character_id: String) -> PassiveTreeData:
	var tree := PassiveTreeData.new()
	tree.character_id = p_character_id
	tree.cluster_names.assign(
		CLUSTER_NAMES.get(p_character_id, CLUSTER_NAMES["newcomer"])
	)
	tree._build_graph()
	return tree

func _build_graph() -> void:
	nodes.clear()
	edges.clear()
	adjacency.clear()
	nodes.append(_make_node(ROOT_ID, NODE_SMALL, "Начало пути", "+1 к свободному выбору ветки", Vector2.ZERO, -1))
	adjacency[ROOT_ID] = []
	var cluster_centers: Array[Vector2] = []
	var cluster_last_ring: Array[String] = []
	for cluster_index in range(CLUSTER_COUNT):
		var angle := -PI * 0.5 + float(cluster_index) * TAU / float(CLUSTER_COUNT)
		var center := Vector2(cos(angle), sin(angle)) * 250.0
		cluster_centers.append(center)
		var anchor_id := "c%d_0" % cluster_index
		var anchor_type := NODE_NOTABLE
		nodes.append(_make_node(
			anchor_id, anchor_type, "%s: опора" % cluster_names[cluster_index],
			"+8%% к эффектам ветки «%s»" % cluster_names[cluster_index], center, cluster_index
		))
		_add_edge(ROOT_ID, anchor_id)
		var ring_one: Array[String] = []
		for ring_index in range(4):
			var a := angle + float(ring_index) * TAU / 4.0
			var id := "c%d_r1_%d" % [cluster_index, ring_index]
			nodes.append(_make_node(
				id, NODE_SMALL, "%s: капля %d" % [cluster_names[cluster_index], ring_index + 1],
				_small_effect(cluster_index, ring_index), center + Vector2(cos(a), sin(a)) * 82.0,
				cluster_index
			))
			ring_one.append(id)
			_add_edge(anchor_id, id)
		for ring_index in range(4):
			_add_edge(ring_one[ring_index], ring_one[(ring_index + 1) % 4])
		var ring_two: Array[String] = []
		for ring_index in range(4):
			var a := angle + PI / 4.0 + float(ring_index) * TAU / 4.0
			var id := "c%d_r2_%d" % [cluster_index, ring_index]
			var type := NODE_NOTABLE if ring_index == 1 else NODE_SMALL
			nodes.append(_make_node(
				id, type, "%s: узел %d" % [cluster_names[cluster_index], ring_index + 1],
				_notable_effect(cluster_index) if type == NODE_NOTABLE else _small_effect(cluster_index, ring_index + 4),
				center + Vector2(cos(a), sin(a)) * 158.0, cluster_index
			))
			ring_two.append(id)
			_add_edge(ring_one[ring_index], id)
		for ring_index in range(4):
			_add_edge(ring_two[ring_index], ring_two[(ring_index + 1) % 4])
		var ring_three: Array[String] = []
		for ring_index in range(4):
			var a := angle + float(ring_index) * TAU / 4.0
			var id := "c%d_r3_%d" % [cluster_index, ring_index]
			var type := NODE_KEYSTONE if ring_index == 3 else NODE_SMALL
			nodes.append(_make_node(
				id, type,
				KEYSTONE_NAMES[(cluster_index + ring_index) % KEYSTONE_NAMES.size()]
				if type == NODE_KEYSTONE else "%s: внешнее кольцо" % cluster_names[cluster_index],
				_keystone_effect(cluster_index) if type == NODE_KEYSTONE else _small_effect(cluster_index, ring_index + 8),
				center + Vector2(cos(a), sin(a)) * 238.0, cluster_index
			))
			ring_three.append(id)
			_add_edge(ring_two[ring_index], id)
		for ring_index in range(4):
			_add_edge(ring_three[ring_index], ring_three[(ring_index + 1) % 4])
		cluster_last_ring.append(ring_three[3])
	# Перемычки между соседними кластерами: граф остаётся единым, но даёт обходные пути.
	for bridge_index in range(6):
		var first := bridge_index % CLUSTER_COUNT
		var second := (bridge_index + 1) % CLUSTER_COUNT
		var midpoint := (cluster_centers[first] + cluster_centers[second]) * 0.5
		midpoint = midpoint.normalized() * 285.0
		var id := "bridge_%d" % bridge_index
		var type := NODE_NOTABLE if bridge_index < 2 else NODE_SMALL
		nodes.append(_make_node(
			id, type, "Перемычка: %s / %s" % [cluster_names[first], cluster_names[second]],
			_notable_effect(first) if type == NODE_NOTABLE else "+2 к инициативе и мобильности",
			midpoint, first
		))
		_add_edge(cluster_last_ring[first], id)
		_add_edge(id, cluster_last_ring[second])
	# Дополнительные кольцевые связи между кластерами.
	for index in range(CLUSTER_COUNT):
		var next := (index + 1) % CLUSTER_COUNT
		var a := "c%d_r2_0" % index
		var b := "c%d_r2_2" % next
		if not _has_edge(a, b):
			_add_edge(a, b)

func _make_node(
	id: String, type: String, name: String, effect: String, position: Vector2, cluster: int
) -> Dictionary:
	return {
		"id": id,
		"type": type,
		"name": name,
		"effect": effect,
		"position": position,
		"cluster": cluster,
	}

func _small_effect(cluster: int, index: int) -> String:
	var stats := ["+3 S", "+3 A", "+3 E", "+3 P", "+3 I", "+3 C", "+3 L"]
	var extras := ["+5% урон", "+2 инициатива", "+4% сопротивление", "+3% крит", "+8 ХП", "+5 Энергии"]
	return "%s, %s" % [stats[(cluster + index) % stats.size()], extras[(cluster * 2 + index) % extras.size()]]

func _notable_effect(cluster: int) -> String:
	var effects := [
		"+12% урон ветки и +4% крит",
		"+15% скорость инициативы ветки",
		"+10% лечение и +8% щит",
		"+12% сопротивление контролю",
		"+1 заряд Ульты за действие ветки",
	]
	return effects[cluster % effects.size()]

func _keystone_effect(cluster: int) -> String:
	var effects := [
		"Стеклянный дым: +25% урон, но -20% максимум ХП.",
		"Кровавый долг: кровотечение наносит +40%, но лечение -15%.",
		"Без тормозов: +30% скорость, но каждый ход теряется 2 Энергии.",
		"Последний стакан: при ХП ниже 35% действия стоят на 1 ЭД меньше.",
		"Холодный расчёт: +20% пробивание, но -10% уклонение.",
	]
	return effects[cluster % effects.size()]

func _add_edge(a: String, b: String) -> void:
	if a == b or _has_edge(a, b):
		return
	edges.append([a, b])
	if not adjacency.has(a):
		adjacency[a] = []
	if not adjacency.has(b):
		adjacency[b] = []
	adjacency[a].append(b)
	adjacency[b].append(a)

func _has_edge(a: String, b: String) -> bool:
	for edge in edges:
		if (String(edge[0]) == a and String(edge[1]) == b) or (
			String(edge[0]) == b and String(edge[1]) == a
		):
			return true
	return false

func get_node(id: String) -> Dictionary:
	for node in nodes:
		if String(node.get("id", "")) == id:
			return node
	return {}

func get_neighbors(id: String) -> Array:
	return adjacency.get(id, []).duplicate()

func is_adjacent(a: String, b: String) -> bool:
	return get_neighbors(a).has(b)

func can_unlock(id: String, unlocked: Array) -> bool:
	if id == ROOT_ID or get_node(id).is_empty() or unlocked.has(id):
		return false
	for neighbor in get_neighbors(id):
		if unlocked.has(neighbor):
			return true
	return false

## Снятие узла разрешено, только если все оставшиеся узлы связаны с корнем.
func can_refund(id: String, unlocked: Array) -> bool:
	if id == ROOT_ID or not unlocked.has(id):
		return false
	var remaining: Array = []
	for node_id in unlocked:
		if String(node_id) != id:
			remaining.append(String(node_id))
	if not remaining.has(ROOT_ID):
		return false
	return _connected_from_root(remaining)

func unlock(id: String, unlocked: Array) -> bool:
	if not can_unlock(id, unlocked):
		return false
	unlocked.append(id)
	return true

func refund(id: String, unlocked: Array) -> bool:
	if not can_refund(id, unlocked):
		return false
	unlocked.erase(id)
	return true

func connected(unlocked: Array) -> bool:
	return _connected_from_root(unlocked)

func _connected_from_root(unlocked: Array) -> bool:
	if not unlocked.has(ROOT_ID):
		return false
	var visited: Dictionary = {ROOT_ID: true}
	var queue: Array[String] = [ROOT_ID]
	while not queue.is_empty():
		var current: String = queue.pop_front()
		for neighbor in get_neighbors(current):
			if unlocked.has(neighbor) and not visited.has(neighbor):
				visited[neighbor] = true
				queue.append(neighbor)
	for id in unlocked:
		if not visited.has(String(id)):
			return false
	return true

func unlocked_count_by_type(unlocked: Array) -> Dictionary:
	var result := {NODE_SMALL: 0, NODE_NOTABLE: 0, NODE_KEYSTONE: 0}
	for id in unlocked:
		var node := get_node(String(id))
		if not node.is_empty():
			result[String(node.get("type", NODE_SMALL))] += 1
	return result
