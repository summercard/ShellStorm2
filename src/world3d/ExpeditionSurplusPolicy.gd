extends Resource
## 仅计算本波额外数量，alive 包括已预约的延迟生成。不得写回关卡或卡价。
@export var ratio: float
@export var min_extra: int
@export var max_extra: int
@export var excluded_types: PackedStringArray
@export var targets: Dictionary


func deficit(room_id: String, room_type: String, boxes_only: bool, alive: int) -> int:
	# 手调编成优先于历史固定目标和比例补齐。
	if boxes_only or alive <= 0 or room_type in excluded_types:
		return 0
	if targets.has(room_id):
		return maxi(0, int(targets[room_id]) - alive)
	return clampi(int(round(float(alive) * ratio)), min_extra, max_extra)
