# 电弧回路（ARC LOOP）

围绕「**联结（Connection / Link）**」主题打造的 Godot 4（GDScript）2D 俯视角霓虹几何动作肉鸽游戏。

## 核心玩法与阶段演进（S1 -> S2 -> S3）
- **电弧绳判定点持续电击 + 导电降抗**：拖曳雷绳时沿线按固定步长（`40px`）生成带电判定点，每 `0.2s` 按距离衰减电击并叠加导电易伤（上限 20 层 / `-60%` 雷抗；配合词条「高压过载」可达 `-80%`）。
- **准闭合检测与等周商圆度落雷**：综合回环缺口与路径累计转向角（$\ge 250^\circ$）实现准闭合自动吸附封口，并通过等周商 $Q = 4\pi A / P^2$ 客观量化圆度，映射 `PERFECT / GREAT / OK` 三档无 ICD 分形天雷。
- **高等元素论底座 + `Q` 插桩 7 组双桩共鸣通道**：实现 `1U/2U` 元素量线性衰减、`2.5s / 3-hit` 独立 ICD、水雷共存、风系扩散（`火 > 水 > 雷 > 冰`），支持 `Q` 轮转插桩并在雷绳磁吸连过两根元素桩时激活 7 组独立共鸣通道及多桩闭合大阵。
- **「月感电」三层特效与全键盘风场**：水桩满 4 次反应召唤悬浮追踪的 `FastNoiseLite` 雷暴云 + HDR 弯月环、分形 `Line2D` 月雷与银白涟漪/星芒粒子、`-7°` 倾斜冰蓝描边暴击飘字；支持全键盘 `E / L` 短按 $\pm 30^\circ$ 微吸附瞬发及长按慢放调角。
- **Stage 3 完整可玩地下城循环（M1–M4）**：
  - **5 关递进式单屏地下城 + 对称几何柱体掩体 + Room 1 地面动态引导**；
  - **4 种特色敌人 + 最终 Boss「元素谐振核」**：蜂群（`Swarmer`）、冲锋者（`Charger`）、剪线者（`Cutter`，截断未闭合雷绳并触发 `1.0s` 过热）、护盾守卫（`Tank`，需超导/超载/融化或 `PERFECT` 落雷破盾）、`BossResonantCore`（阶段切换、弹幕环、元素护盾破盾虚弱、召唤随从）；
  - **双分支传送门与 10 项肉鸽三选一词条**：清场开启左侧「雷绳强化门」与右侧「元素/风场门」，支持 100% 全键盘三选一构建；通关 Room 5 解锁并可无缝挑战 **无尽模式（Room 6+）**；
  - **对象池（`ObjectPool`）与 FSM 状态机**：复用敌人、弹幕与飘字节点，并在 `F3` 调试面板实时展示池命中与活跃统计。

## 环境要求
- **引擎**：Godot 4.7.2 Standard（GDScript，Forward Plus + `HDR 2D`）
- **主场景入口**：`res://scenes/main/TitleScreen.tscn`（可在主菜单通过 `A/D` 直选 Room `1~5`、进入无尽模式，或进入 `Stage1Arena.tscn` 自由训练场）。

## 全键盘零鼠标操作说明

| 按键 | 功能 |
| :--- | :--- |
| `W A S D` / `↑ ↓ ← →` | 菜单导航 / 八方向移动与朝向（TitleScreen 中 `A/D` 选择起始房间 `1~5`） |
| `Space` / `J` | 菜单确认 / 拖出雷绳（默认按住出线、松开收线；按 `T` 切换常驻自动拖线） |
| `Shift` / `K` | 相位冲刺（短无敌帧，冲刺中不断线） |
| `Q` / `U` | 在脚下插下当前装填的元素桩并自动轮转 |
| `Tab` / `1~4` / `I` | 切换装填元素（`1` 火、`2` 水、`3` 冰、`4` 草）；在三选一界面 `1~3` 选卡 |
| `E` / `L` | 发射风场（短按朝向微吸附瞬发；长按慢放并用方向键旋转调角，松手发射） |
| `Esc` / `R` | 暂停菜单（继续战斗 / 重新开始 / 返回主菜单）/ 快速重开当前场景 |
| `F1` / `F2` / `F3` | 调试跳关与自动选卡 / 无敌模式开关 / 数学与 `ObjectPool` 对象池调试面板显隐 |

## 无头校验与导出打包

```powershell
$godot = "..\tools\godot\Godot_v4.7.2-stable_win64_console.exe"

# 资源导入与主场景冒烟
& $godot --headless --path . --import --quit
& $godot --headless --path . --quit-after 30

# Stage 2 回归与 Stage 3 自动化验收（共 544 项断言）
& $godot --headless --path . --script res://tests/run_stage2_tests.gd
& $godot --headless --path . --script res://tests/challenger_probes.gd
& $godot --headless --path . --script res://tests/run_stage3_tests.gd
& $godot --headless --path . --script res://tests/challenger_s3_probes.gd

# 资源包校验（无需导出模板）
& $godot --headless --path . --export-pack "Windows Desktop" "build/arc_loop.pck"

# Windows 单文件 .exe 导出（需在 tools/godot/editor_data/export_templates/4.7.2.stable/ 放置官方导出模板）
& $godot --headless --path . --export-release "Windows Desktop" "build/arc_loop.exe"
```
