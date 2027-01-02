# 可复现的动作与受光检查

先看项目当前测试场景和工具位置。以下用已有导入缓存、Python 3 和 Godot 4.7.2 的 Windows 控制台程序，在仓库根目录执行。将 `godot` 换成实际位置。每个进程使用工程外独立新目录，不继承用户游戏档，避免误写。需要图形设备，截图场景不要传 headless。

```python
from pathlib import Path
import os, subprocess, uuid

godot = Path("C:/Godot/Godot_v4.7.2-stable_win64_console.exe")
work = Path("../ShellStorm2-work/HareProof") / uuid.uuid4().hex
cases = {
    "pixel_zombie_combat": "PIXEL_ZOMBIE_COMBAT_OK",
    "verify_monster_startup_roar": "MONSTER_STARTUP_ROAR_OK",
    "verify_enemy_attack_stance": "ENEMY_ATTACK_STANCE_OK",
    "pixel_zombie8": "ZOMBIE8_DEATH kills=1 released=true",
    "pixel_enemies": "PIXEL_LIVE",
    "pixel_enemy_light": "PIXEL_BEAM true",
}
for name, expected in cases.items():
    folder = (work / name).resolve()
    profile = folder / "user"
    profile.mkdir(parents=True)
    env = dict(os.environ, APPDATA=profile.as_posix(), LOCALAPPDATA=profile.as_posix(),
               HARE_OUT=folder.as_posix(), SS2_GAMEPLAY_VIDEO_ISOLATION=profile.as_posix())
    log = folder / "log.txt"
    with log.open("wb") as f:
        result = subprocess.run([str(godot), "--path", ".", "--resolution", "1280x720",
            "--fixed-fps", "30", "--quit-after", "1300", f"res://tests/verification/{name}.tscn"],
            stdout=f, stderr=subprocess.STDOUT, env=env, timeout=290)
    text = log.read_text(encoding="utf-8", errors="replace")
    if result.returncode or expected not in text or "ERROR:" in text:
        raise RuntimeError(str(log))
    print(name, expected)
```

- `pixel_zombie_combat` 推进真实 AI。检查仅听声、确认发现、图标时点、前摇、打中一次、脱离范围挥空、无滑步、非打断受击、方向叠加、硬直、致死。首次刷新身高后再缓存骨架，切皮后重新获取。
- `pixel_zombie8` 是受控动作分镜。检查地面碰撞、头顶留白、角色始终在画内、脚底与影子同步、耳手无遮挡、血条与数字不盖住脸。六件死亡演出后必须回收。按日志分镜帧号剪辑，慢放加标记，不把固定状态演示当作关卡实战。
- `pixel_enemies` 和 `pixel_enemy_light` 检查其他怪物的固定面片与玩家手电照射，对照关灯、命中和转开。新怪另加自己的实战用例、镜头和受光样本。示例小僵尸通过不能替代新怪实测。
- 校验设计与路径，执行 `python -X utf8 -B scripts/check_documentation_contracts.py`。涉及关卡或资产变更时增加 `check_level_decoupling.py`、`check_asset_runtime_naming.py` 和对应账本检查。区分原有告警和本轮新增问题，保留输出。
