extends Node

const ZONE_PATH := "res://assets/art/environments/tower_zones/base/runtime/zone_base.tscn"

func _ready() -> void:
	var failures: Array[String] = []
	var original_data := BaseManager.data
	BaseManager.data = BaseData.new()
	var scene := load(ZONE_PATH) as PackedScene
	_expect(scene != null, "zone_base.tscn 加载失败", failures)
	if scene != null:
		var zone := scene.instantiate()
		add_child(zone)
		await get_tree().process_frame
		var platform := zone.find_child("51_圆形全息设备平台_资产包", true, false) as BaseFacility3D
		_expect(platform != null, "中央圆形全息平台没有包装为BaseFacility3D", failures)
		if platform != null:
			_expect(platform.facility_id == "mission_operations", "中央平台facility_id不是mission_operations", failures)
			_expect(platform.display_name == "远征情报室", "中央平台名称不是远征情报室", failures)
			var interaction := platform.get_node_or_null("InteractionShape") as CollisionShape3D
			_expect(interaction != null, "中央平台缺少E键交互范围", failures)
			if interaction != null:
				_expect(interaction.position.is_equal_approx(Vector3(5, 1.5, -1.72)), "E键热区未对准圆盘", failures)
			_expect(platform.get_node_or_null("PromptLabel") != null, "中央平台缺少交互提示", failures)
			_expect(platform.get_node_or_null("ImportedModel") != null, "中央平台原有全息模型丢失", failures)
			_expect(zone.find_child("远征情报终端", true, false) == null, "旧墙边远征终端仍存在，产生重复入口", failures)
			_verify_platform_permissions(platform, failures)
		zone.queue_free()
	await get_tree().process_frame
	BaseManager.data = original_data
	if failures.is_empty():
		print("CENTRAL_EXPEDITION_HOLOGRAM_FACILITY_OK facility=mission_operations e_key=ready lock_and_power=verified")
		get_tree().quit(0)
	else:
		for failure in failures:
			printerr("FAIL: ", failure)
		get_tree().quit(1)

func _verify_platform_permissions(platform: BaseFacility3D, failures: Array[String]) -> void:
	var activation_count := [0]
	platform.activated.connect(func(_facility: BaseFacility3D): activation_count[0] += 1)
	var body := _make_probe_body()
	platform.call("_on_body_entered", body)
	var candidate := platform.get_interaction_candidate(null)
	_expect(bool(candidate.get("available", false)), "新档锁定时仍应提供提示候选", failures)
	_expect((candidate.get("position", Vector3.ZERO) as Vector3).is_equal_approx(platform.to_global(Vector3(5, 0, -1.72))), "交互距离排序未使用圆盘中心", failures)
	var prompt := str(candidate.get("prompt", ""))
	platform.set_interaction_focus(candidate, true)
	# 2026-12-10 业主指令：锁定原因不再上世界空间提示牌。
	# 原断言「靠近平台必须提示首胜解锁条件 + 聚焦时必须显示提示牌」已被该指令推翻，
	# 这里改成它的反面，并额外守住「原因仍留在快照里」——只许不显示，不许丢数据。
	_expect(prompt.is_empty(), "新档锁定平台仍在交互候选里带提示文案：%s" % prompt, failures)
	_expect(
		platform.prompt_label != null
		and not platform.prompt_label.visible
		and platform.prompt_label.text.is_empty(),
		"聚焦时仍显示了平台的锁定提示牌",
		failures
	)
	var locked_snapshot := BaseManager.get_facility_snapshot("mission_operations")
	_expect(
		str(locked_snapshot.get("availability_reason", "")).contains("击败首个Boss"),
		"锁定原因从设施快照里丢失了",
		failures
	)
	_expect(not bool(BaseManager.get_facility_snapshot("mission_operations").get("available", true)), "供电的新档不应开放情报室", failures)
	_expect(platform.perform_interaction(null, candidate), "锁定交互应消费 E 键，不应由其它设施接管", failures)
	_expect(int(activation_count[0]) == 0, "锁定平台发出了激活信号", failures)

	# 用读档后的首胜事实驱动同一个平台；不手调设施自己的缓存。
	BaseManager.data = BaseData.from_dict({"boss_defeated": true, "base_generator_enabled": true})
	candidate = platform.get_interaction_candidate(null)
	_expect(str(candidate.get("prompt", "")) == "[E] 打开 远征情报室", "首胜后未恢复平台打开提示", failures)
	_expect(platform.perform_interaction(null, candidate), "首胜后平台未处理交互", failures)
	_expect(int(activation_count[0]) == 1, "首胜且供电后平台未激活一次", failures)

	BaseManager.data.base_generator_enabled = false
	# 模拟聚焦后断电：执行不能信任之前可用时产生的候选。
	_expect(platform.perform_interaction(null, candidate), "断电时平台未处理交互", failures)
	_expect(int(activation_count[0]) == 1, "首胜后断电仍激活了平台", failures)
	candidate = platform.get_interaction_candidate(null)
	_expect(str(candidate.get("prompt", "")).contains("基地断电"), "首胜后断电未显示供电提示", failures)
	BaseManager.data.base_generator_enabled = true
	_expect(platform.perform_interaction(null, platform.get_interaction_candidate(null)), "复电后平台未处理交互", failures)
	_expect(int(activation_count[0]) == 2, "复电后平台未恢复激活", failures)
	platform.call("_on_body_exited", body)
	body.queue_free()


func _make_probe_body() -> Node3D:
	var body := CharacterBody3D.new()
	body.add_to_group("player_3d")
	add_child(body)
	return body

func _expect(condition: bool, message: String, failures: Array[String]) -> void:
	if not condition:
		failures.append(message)
