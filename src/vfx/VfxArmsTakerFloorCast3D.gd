class_name VfxArmsTakerFloorCast3D
extends VfxEffectBase3D

var _impact := false

func _on_configure(context: Dictionary) -> void:
	lifetime = maxf(0.05, float(context.get("duration", 0.7)))
	_impact = bool(context.get("impact", false))

func _on_activate(_position: Vector3, _color: Color, _size: float, _context: Dictionary) -> void:
	_on_tick(0.0, lifetime)

func _on_tick(elapsed: float, total: float) -> void:
	var progress := clampf(elapsed / total, 0.0, 1.0)
	# 八向刻度对齐母弹真实散射方向；前摇内收，发射前锁定，落地时沿弹道展开。
	var lock := smoothstep(0.0, 0.86, progress)
	var radius := lerpf(0.32, 1.8, progress) if _impact else lerpf(1.08, 0.83, lock)
	$Ring.scale = Vector3.ONE * radius * effect_size
	$Ticks.scale = $Ring.scale if _impact else Vector3.ONE * lerpf(1.63, 0.83, lock) * effect_size
	$Ring.visible = not _impact or progress < 0.74
	$Ticks.visible = not _impact or progress < 0.9
