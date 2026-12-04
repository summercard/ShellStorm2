@tool
class_name ChestSpot3D
extends Node3D
## 房间宝箱点位（2026-12-03 业主口径）。
##
## 业主在房间静态布局 TSCN（`f00_<room>_static_layout.tscn`）里**手动摆放**本节点：
## 拖到哪、绕 Y 转多少，进游戏出的箱子就在哪、朝哪。
##
## 外观**就是**宝箱本体（子节点 `Preview` 实例化 normal 档正式视觉
## `prp_reward_chest_normal_root_top3d.tscn`，`front_axis = "+Z"`），
## 所以编辑器里看到的位置/朝向 = 实机宝箱的位置/朝向，不需要再换算。
##
## 运行时本节点只是**坐标标尺**：
##   · `DungeonRoom3D.get_chest_spots()` 读出「房间本地 XZ + 绕 Y 角度」；
##   · 真正出箱由 `TreasureChest3D` 在该变换处新建，本节点不参与交互、不记账；
##   · 预览子树整棵隐藏 —— 否则暗场里会多出一只点不动的假箱子。
##
## ⛔ 不要把它当宝箱用：它没有 `open_requested`、不进 `treasure_chests{}` 账、
## 也不在 `treasure_chest_3d` 组里。它只是「宝箱该长在这里」的一张便签。
##
## 手摆优先、缺省兜底：房间若一个 `ChestSpot3D` 都没有，`DungeonRoom3D`
## 退回程序化的三处点位（`_procedural_chest_spots()`）——
## 老房间不摆也能玩，摆了就完全听人的。

## 运行时只留坐标，不留画面。
const PREVIEW_NODE_NAME := "Preview"


func _ready() -> void:
	# 编辑器里保持可见：业主摆的就是这个外观。
	if Engine.is_editor_hint():
		return
	_detach_runtime_preview()


## 隐藏预览并摘掉它可能带的碰撞。
##
## 光 `visible = false` 不够：预览是正式资产，将来若有人给宝箱视觉补了
## `StaticBody3D`（例如做"可撞的箱体"），隐藏但碰撞仍在 ⇒ 玩家会撞到一只看不见的箱子。
## 这里连碰撞层一起清零，`set_deferred` 是因为 `_ready` 时物理体可能还没入空间。
func _detach_runtime_preview() -> void:
	visible = false
	for value in find_children("*", "CollisionObject3D", true, false):
		var body := value as CollisionObject3D
		if body == null:
			continue
		body.set_deferred("collision_layer", 0)
		body.set_deferred("collision_mask", 0)


## 相对房间的本地 XZ。`room` 是本节点所属的 `DungeonRoom3D`。
##
## 用**全局变换回算**而不是直接 `position`：房间静态布局会按本局门向整体旋转
## （`_align_static_layout_to_room`），烘焙坐标与本局房间坐标不是同一套；
## 只有 `room.global × (layout 根 × 本节点)` 才是"箱子该落的房间本地位置"。
func get_room_local_offset(room: Node3D) -> Vector2:
	var relative := _room_relative_transform(room)
	return Vector2(relative.origin.x, relative.origin.z)


## 相对房间的绕 Y 朝向（度）。宝箱 `TreasureChest3D.rotation.y` 吃的就是这个值。
func get_room_local_rotation_deg(room: Node3D) -> float:
	var relative := _room_relative_transform(room)
	return rad_to_deg(relative.basis.get_euler().y)


func _room_relative_transform(room: Node3D) -> Transform3D:
	if room == null or not is_inside_tree() or not room.is_inside_tree():
		# 未入树（编辑器预览 / 单元测试直接 new）：退回本地变换，至少不抛错。
		return transform
	return room.global_transform.affine_inverse() * global_transform
