# 像素兔八向模型与动作

八个独立模型使用同一套动作参数。查看南向模型时，打开 `S/Hare_S.model3.json`，其余方向按文件夹名选择。每个文件夹内的 `texture.png` 与 `normal.png` 共用同一套 UV。常规 Cubism 显示只读取前者，后者供有三维光照的材质使用。

模型画布为 96×96，分件使用四角网格。每个方向有 14 到 15 个网格，共 117 个。头部、耳朵、眼睛、围巾、背包、脚、枪和手按视角调整遮挡关系。待机 2.4 秒，跑步 0.48 秒，开枪 0.2 秒。

- `ParamBreath` 从 0 到 1，使上身和手持物一起起伏一个像素。
- `ParamStep` 从 −1 到 1，控制两脚交替迈步、抬脚、耳尖弹动、围巾和尾巴摆动。
- `ParamFire` 从 0 到 1，使枪和手沿射击反方向后坐三个像素。
- `ParamEyeLOpen` 默认 1，降到 0 时闭眼。背向的三套模型不画眼睛。

## 制作与验证

分层源和原始绘制脚本在上一级目录。模型由 Python 写入 Cubism 4 运行格式，未通过 Cubism Editor 制作或生成可编辑的 .cmo3 文件。Godot 风格测试读取从 .moc3 回读的分件形变和 .motion3.json 动作，使用独立的三维着色器处理光照。

导出脚本需要 Python、Pillow 和 [MIT 授权的模型写入工具](https://github.com/realwandering/live2d-autorig-claude/tree/9c21423559cd4dafebf4c4304f1b2dacdd9f7d31) 的 src 目录。原版构建器使用 NumPy 及其 mesh 模块依赖。本机测试在工程外使用等价的列表版构建器，将 NumPy 的数组展开换成逐点展开，保留原始文件格式和绑定逻辑。工作目录中保留了写入工具的许可证。导出输入为工程内 `tests/pixel_hare/data/` 下的 rig.json、color.png 与 normal.png。脚本会覆盖本目录中的八套运行模型，并将姿态数据写到指定的工程外工作目录。

从 ShellStorm2 目录运行以下命令。先准备可信的外部工具目录，再按实际路径调整参数。

```powershell
$work = '../ShellStorm2-work/pixel_hare/live'
$src = 'art_source/characters/pixel_hare/cubism'
python -B "$src/export_cubism.py" $work "$work/review/src"
python -B "$src/verify_cubism.py" "$work/purism/purism.dll" "$work/poses.json"
```

独立验证使用从 [PurismCore 1.1.0 的 MIT 源码](https://github.com/SakuraMotion/PurismCore/tree/1069334965522df5d0b791e97f01e26b19c45456) 本机编译的 DLL。工具和 DLL 均留在工程外，未下载或运行官方 Cubism Core。运行文件在该兼容核心通过一致性检查、初始化和参数驱动。每向测试全部 24 个端点组合和 2 个连续值组合，核对渲染顺序、不透明度及 12,168 次顶点坐标。与 Godot 使用的姿态数据比较，最大误差小于 0.000007 像素。静止状态按每个网格的 UV 从贴图还原和叠加后，八向均与原分层图逐像素一致。
