# 八向像素兔风格试验

PLAYER-MOVE / WEAPON-COMBAT / ASSET-PIPELINE · 独立表现样机，正式 3D 玩家与制作账本状态不变。

## 范围

- 原画和分层 PSD 在 `art_source/characters/pixel_hare/`，每向 14 或 15 个四角网格。脚本生成 96 像素画布上的分件，PSD 用最近邻放大到 768。八张 PSD 共 117 层逐层回读，与原像素一致。
- `cubism/` 保存八套 Cubism 格式的模型、动作与匹配 UV 的法线图。第三方工具导出，PurismCore 对比 12,168 个顶点，最大误差 0.0000063 像素。没有官方编辑器工程或官方 Core 验收。
- `tests/pixel_hare/hare.gd` 从模型回读后的 `poses.json` 和线性 motion3 曲线采样。保持相机朝向，在世界空间合成一个带切线的网格。最近邻取样，对场景直射光作高光压缩，弱光下保留底色。朝向按瞄准分为八档。手和枪一起后坐，枪焰跟随像素枪口，原弹道连续瞄准且仍从正式武器发射。倾斜角度或临界方向可能有视觉偏差。投地阴影为接触阴影。未替换原角色的玩法、存档、伤害与动作系统。
- `show.tscn` 拍八向、灯光和场景特写。场景中控制相机和演示姿态。天台用了测试移动输入。远征摄像在起始房，未遍历每个房间。远征 04 没有独立场景。`combat.tscn` 继承项目远征 01 进门录制入口，使用移动、交互、右摇杆瞄准和射击输入。首秒显示 3D，之后隐藏 Avatar3D。镜头推近用于比较，不测帧率。程序退出即恢复正常入口。
- 合成片在工程外 `ShellStorm2-work/pixel_hare/PixelHare.mp4`。1280×720，30 fps，1,673 帧。剪辑时按事件叠入项目音效，分层拼装示意由原画生成。

## 验证结果

Godot 4.7.2 / Forward+ / RTX 4060 Ti，进程启动前隔离 APPDATA、LOCALAPPDATA。最终 studio、ab、base12、base21、00、01、02、03、99、combat 的实渲日志均正常结束，无预期故障或脚本报错。99 初次误用 expedition_99 被拒，改为登记 ID 99 后通过。00 / 01 有原场景材质 UID 回退、秘密房尺寸及 Boss 门提示，99 有静态布局缺失回退程序生成的提示。本轮未改动这些装配。

远征 01 实录 564 帧，手枪 bp_pistol 发射 60 次，观测敌人扣血 9 次、共 297 点，3 次击杀，玩家最终 100 HP。碰撞形状保持同一实例，高 1.20 m、半径 0.272 m。实战限此一关、一把枪。未覆盖换装、其它武器、全部动作和移动端。原版的隐藏骨架仍在更新，不能由本试验推断性能收益。正式替换前还需要补齐状态、美术登记和交互测试。

## 复现

在工程根用 PowerShell 设置独享输出目录，确保路径含 HareProof 且不与正式用户目录重叠。每次战斗使用空目录。将下例的 combat 换成其它模式名即可重拍。

```powershell
$env:HARE_MODE='combat'
$env:HARE_OUT="E:/HareProof/replay_$([guid]::NewGuid().ToString('N'))"
$env:APPDATA="$env:HARE_OUT/app"
$env:LOCALAPPDATA=$env:APPDATA
New-Item -ItemType Directory -Path $env:APPDATA -Force | Out-Null
$scene=if($env:HARE_MODE -eq 'combat'){'combat'}else{'show'}
& 'C:/Godot/Godot_v4.7.2-stable_win64_console.exe' --path . --resolution 1280x720 --windowed --fixed-fps 30 --disable-vsync --scene "res://tests/pixel_hare/$scene.tscn"
```
