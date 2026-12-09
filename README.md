# 电弧回路（ARC LOOP）

围绕「**联结（Connection / Link）**」主题打造的 Godot 4.7.2（GDScript, Forward Plus + HDR 2D）2D 俯视角霓虹几何动作肉鸽游戏。

## 核心玩法与阶段演进（S1 -> S2 -> S3 -> S4）
- **Stage 1 · 底层雷绳引擎**：`40px` 定距采样、超长尾部动态回收、`0.2s` 距离衰减电击与多点软上限叠加、20 层导电降抗；基于路径累计转向角（$\ge 250^\circ$）与缺口比的准闭合检测，结合等周商 $Q = 4\pi A / P^2$ 量化圆度并降下 `PERFECT / GREAT / OK` 三档无 ICD 分形天雷。
- **Stage 2 · 高等元素论 + `Q` 插桩通道 + 月感电**：实现 `1U/2U` 元素量线性衰减、`2.5s / 3-hit` 独立 ICD、水雷共存、风扩散（`火 > 水 > 雷 > 冰`）、7 组双桩共鸣通道及多桩闭合大阵；水桩满层召唤 `FastNoiseLite` 雷暴云 + HDR 弯月环 + 分形月雷与 `-7°` 倾斜暴击飘字；全键盘 `E / L` 短按 $\pm 30^\circ$ 微吸附瞬发及长按慢放调角风场。
- **Stage 3 · 5 间单屏地下城与肉鸽构筑**：`ObjectPool` 对象池 + 节点式 FSM 状态机；4 种特色小怪（`Swarmer`、`Charger`、`Cutter`、`Tank`）+ Room 5 Boss `BossResonantCore`；20 份 `.tres` 配置资产、双分支传送门与 10 项全键盘肉鸽三选一词条；通关解锁无尽模式（Room 6+）及 `F1/F2/F3` 调试工具链。
- **Stage 4 · 视听精修、引导优化与正式封包（v1.0 FINAL）**：
  - **程序化零版权音效引擎（`AudioManager.gd`）**：27 组 `22050Hz 16-bit Mono` `AudioStreamWAV` 合成音效、14 路 `--headless` 安全轮转语音池、2.2s 连杀升调（`pitch_scale` `1.0 -> 1.45`）、严谨受击判伤防误触与 `[M]` 全局静音开关。
  - **双 Shader 视听升级**：`grid_bg.gdshader` 接入四大场景（`DungeonRoom` / `Stage1Arena` / `TitleScreen` / `ResultScreen`），支持闭合落雷/桩终极/Boss 响应式脉冲；`hit_flash.gdshader` 隔离挂载于 `BodyVisual` 子节点，受击闪白不遮蔽血条、元素光环与战斗预警线。
  - **引导、打击感与 UI 可读性**：Room 1 地面引导动态脉冲与首圈后文案切换；`CutterEnemy` 切线预警虚线与准星；`Tank`/`Boss` 破盾独立信号与飘字；通道激活/断线过热/进房回血飘字；Boss 二阶段专属过载提示；`HUD` 静音/连杀/激活通道展示、`ResultScreen` 闭合回路统计与 `tools/package_release.ps1` 一键封包脚本。

## 环境要求
- **引擎**：Godot 4.7.2 Standard（GDScript，Forward Plus + `HDR 2D`）
- **主场景入口**：`res://scenes/main/TitleScreen.tscn`（支持主菜单 `A/D` 直选 Room `1~5`、无尽模式或 `Stage1Arena.tscn` 自由训练场）

## 全键盘零鼠标操作说明

| 按键 | 功能 |
| :--- | :--- |
| `W A S D` / `↑ ↓ ← →` | 菜单导航 / 八方向移动与朝向（TitleScreen 中 `A/D` 选择起始房间 `1~5`） |
| `Space` / `J` | 菜单确认 / 拖出雷绳（默认按住出线、松开收线；按 `T` 切换常驻自动拖线） |
| `Shift` / `K` | 相位冲刺（短无敌帧，冲刺中不断线） |
| `Q` / `U` | 在脚下插下当前装填的元素桩并自动轮转 |
| `Tab` / `1~4` / `I` | 切换装填元素（`1` 火、`2` 水、`3` 冰、`4` 草）；三选一界面 `1~3` 选卡 |
| `E` / `L` | 发射风场（短按朝向微吸附瞬发；长按慢放并用方向键旋转调角，松手发射） |
| `M` | 全局静音开关（Title / 战斗 / 暂停 / 结算全界面即时切换） |
| `Esc` / `R` | 暂停菜单（继续战斗 / 重新开始 / 返回主菜单）/ 快速重开当前场景 |
| `F1` / `F2` / `F3` | 调试跳关与自动选卡 / 无敌模式开关 / 数学与 `ObjectPool` 对象池调试面板显隐 |

## 无头校验、全量测试与打包脚本（串行执行）

> **重要提示**：在 Windows 下运行多个 `Godot --headless` 进程操作同一工程目录会产生缓存与输入竞争，请务必串行运行或直接使用一键脚本。

```powershell
# 一键串行校验与打包（推荐）
Set-Location d:\pr_g\fresh\anliqun\game\arc_loop
powershell -ExecutionPolicy Bypass -File .\tools\package_release.ps1
```

也可手动逐条串行执行（每步后检查 `$LASTEXITCODE`）：

```powershell
$godot = "..\tools\godot\Godot_v4.7.2-stable_win64_console.exe"

# 1. 资源导入与主场景冒烟
& $godot --headless --path . --import --quit
& $godot --headless --path . --quit-after 30

# 2. Stage 2 / 3 / 4 全量自动化测试与对抗探针（串行）
& $godot --headless --path . --script res://tests/run_stage2_tests.gd
& $godot --headless --path . --script res://tests/challenger_probes.gd
& $godot --headless --path . --script res://tests/run_stage3_tests.gd
& $godot --headless --path . --script res://tests/challenger_s3_probes.gd
& $godot --headless --path . --script res://tests/run_stage4_tests.gd
& $godot --headless --path . --script res://tests/challenger_s4_probes.gd

# 3. 资源包校验（无需导出模板）
& $godot --headless --path . --export-pack "Windows Desktop" "build/arc_loop.pck"

# 4. Windows 单文件 .exe 导出（需在 tools/godot/editor_data/export_templates/4.7.2.stable/ 放置官方导出模板）
& $godot --headless --path . --export-release "Windows Desktop" "build/arc_loop.exe"
```

## 1～3 分钟 MP4 实机演示视频录制分镜清单（Shotlist）

总建议时长：**02:15**（1080p / 60fps，开启游戏音效，零旁白即可清晰展示机制）：

1. **00:00 – 00:15｜标题界面与零鼠标操控总览**
   - 展示 `TitleScreen` 动态脉冲网格背景与右侧全键盘键位图例，按 `A/D` 切换起始房间后再按 `Space` 进入 Room 1。
2. **00:15 – 00:40｜Room 1 新手引导与首次闭合落雷**
   - 沿地面旋转脉冲虚线圆拖曳雷绳电击追逐者，触发首次 `PERFECT/GREAT` 准闭合天雷，展示引导文案动态切换与连杀升调提示音。
3. **00:40 – 01:10｜`Q` 补桩、双桩共鸣通道与「月感电」雷暴云**
   - 按 `Q` 插桩并用雷绳磁吸连过两根元素桩，展示中点 `"通道: <名称>"` 飘字与 HUD `激活通道`；触发水桩满 4 层召唤「月感电·雷暴云」，展示银青弯月、分形月雷与 `-7°` 倾斜暴击数字。
4. **01:10 – 01:35｜风场聚怪扩散与双传送门三选一**
   - 长按 `E` 展示慢放调角风场聚怪扩散清场；走入上方发光传送门，键盘 `A/D` + `Space` 完成肉鸽三选一强化进入下一房间（展示进房 `+20 HP 回路修复`）。
5. **01:35 – 02:00｜Room 3 剪线者预警与护盾守卫破盾**
   - 展示 `CutterEnemy` 紫红切线预警虚线及冲刺规避（或触发过热飘字），用超载/超导/`PERFECT` 落雷击碎 `TankEnemy` 护盾触发 `"护盾击破!"` 顿帧与碎冰音效。
6. **02:00 – 02:20｜Room 5 Boss「元素谐振核」与结算闭环**
   - 展示 Boss 元素护盾破盾、二阶段 `"相位过载 · II"` 切换、击败进入 `ResultScreen`（显示击杀/反应/闭合回路次数与无尽模式入口），演示 `M` 静音切换或 `F3` 调试面板收尾。
