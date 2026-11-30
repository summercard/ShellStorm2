extends Resource
## 场景美术配方。玩家的全局色彩调整开关仍由 GraphicsSettingsManager 管理。

@export var enabled := true
@export_range(0.0, 1.0, 0.001) var hue_shift := 0.0
@export_range(0.0, 2.0, 0.01) var brightness := 1.01
@export_range(0.0, 2.0, 0.01) var contrast := 1.07
@export_range(0.0, 2.0, 0.01) var saturation := 1.04
