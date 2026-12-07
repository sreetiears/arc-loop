# 电弧回路（ARC LOOP）

围绕「**联结（Connection / Link）**」主题打造的 Godot 4（GDScript）2D 俯视角霓虹几何动作肉鸽原型。

## 核心玩法与机制亮点
- **电弧绳判定点持续电击 + 导电降抗**：拖曳雷绳时沿线按固定步长（`40px`）生成带电判定点，每 `0.2s` 按距离衰减电击并叠加导电易伤（上限 20 层 / `-60%` 雷抗），打破“必须画满一整圈才有正反馈”的空窗期。
- **准闭合检测与等周商圆度落雷**：综合回环缺口与路径累计转向角（$\ge 250^\circ$）实现准闭合自动吸附封口，并通过等周商 $Q = 4\pi A / P^2$ 客观量化圆度，映射 `PERFECT / GREAT / OK` 三档无 ICD 分形天雷。
- **高等元素论底座 + `Q` 插桩 7 组双桩共鸣通道**：实现 `1U/2U` 元素量线性衰减、`2.5s / 3-hit` 独立 ICD、水雷共存、风系扩散（`火 > 水 > 雷 > 冰`），支持 `Q` 轮转插桩并在雷绳磁吸连过两根元素桩时激活 7 组独立共鸣通道及多桩闭合大阵。
- **「月感电」三层特效与全键盘风场**：水桩满 4 次反应召唤悬浮追踪的 `FastNoiseLite` 雷暴云 + HDR 弯月环、分形 `Line2D` 月雷与银白涟漪/星芒粒子、`-7°` 倾斜冰蓝描边暴击飘字；支持全键盘 `E / L` 短按 $\pm 30^\circ$ 微吸附瞬发及长按慢放调角。

## 环境要求
- **引擎**：Godot 4.7.2 Standard（GDScript，Forward Plus + `HDR 2D`）
- **运行方式**：使用 Godot 4.7+ 打开本目录下的 `project.godot` 即可直接运行主场景 `res://scenes/main/Stage1Arena.tscn`。

## 全键盘零鼠标操作说明

| 按键 | 功能 |
| :--- | :--- |
| `W A S D` / `↑ ↓ ← →` | 八方向移动与朝向 |
| `Space` / `J` | 拖出雷绳（默认按住出线、松开收线；按 `T` 切换常驻自动拖线） |
| `Shift` / `K` | 相位冲刺（短无敌帧，冲刺中不断线） |
| `Q` / `U` | 在脚下插下当前装填的元素桩并自动轮转 |
| `Tab` / `1~4` / `I` | 切换装填元素（`1` 火、`2` 水、`3` 冰、`4` 草） |
| `E` / `L` | 发射风场（短按朝向微吸附瞬发；长按慢放并用方向键旋转调角，松手发射） |
| `G` / `R` / `Esc` | 刷怪 / 重置测试场 / 暂停 |
| `F1` / `F2` / `F3` | 调试跳波重随 / 无敌模式开关 / 数学与性能调试面板显隐 |

## 无头校验与自动化测试

```powershell
# 导入资源校验
Godot_v4.7.2-stable_win64_console.exe --headless --path . --import --quit

# 主场景 30 帧运行冒烟
Godot_v4.7.2-stable_win64_console.exe --headless --path . --quit-after 30

# Stage 2 黑盒功能验收（180 项断言）
Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/run_stage2_tests.gd

# 对抗边缘探针校验（66 项断言）
Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/challenger_probes.gd
```
