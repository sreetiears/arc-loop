======================================================================
电弧回路 (ARC LOOP) - Stage 3 可玩版提交与试玩说明 (README.txt)
======================================================================

一、项目概述
------------
《电弧回路（ARC LOOP）》是一款围绕「联结（Connection / Link）」主题打造的
Godot 4.7.2 (GDScript, Forward Plus + HDR 2D) 2D 俯视角霓虹几何动作肉鸽原型。
核心循环结合了：
  1) 电弧雷绳判定点持续电击 + 导电叠层降抗 + 准闭合等周商圆度落雷；
  2) 高等元素论底座（1U/2U 元素量衰减、独立 2.5s/3-hit ICD、水雷共存、
     7 组双桩共鸣通道与「月感电·雷暴云」）；
  3) 5 关递进式地下城房间（4 种特色敌人 + 最终 Boss「元素谐振核」）
     + 双分支传送门（雷绳 / 元素与风场）肉鸽三选一 + 无尽模式（Room 6+）。

二、运行方式（100% 全键盘零鼠标操作）
------------------------------------
- 主场景入口：res://scenes/main/TitleScreen.tscn
- 支持在主菜单通过 [W/S / ↑↓] 切换模式、[A/D / ←→] 选择起始房间（Room 1~5），
  并支持直接进入「无尽模式（Room 6+）」或「自由训练场（Stage 1/2 Sandbox）」。

三、全键盘操作键位表
--------------------
[TitleScreen / UpgradeDraftUI / PauseOverlay / ResultScreen]
  W / S 或 ↑ / ↓        : 菜单选项上下切换
  A / D 或 ← / →        : 主菜单切换起始房间 (1~5) / 三选一卡片左右切换
  1 / 2 / 3             : 肉鸽三选一界面直接高亮对应强化卡片
  Space / Enter         : 确认选择

[战斗操作]
  W A S D 或 ↑ ↓ ← →    : 八方向高响应移动与朝向
  Space / J             : 拖出雷绳（默认按住出线；按 T 切换常驻自动拖线）
  Shift / K             : 相位冲刺（短无敌帧，冲刺中不断线）
  Q / U                 : 在脚下插下当前装填的元素桩（上限 3 座，自动轮转）
  Tab / I 或 1 2 3 4    : 切换装填元素（1 火 / 2 水 / 3 冰 / 4 草）
  E / L                 : 发射风场（短按 ±30° 微吸附瞬发；长按慢放并用方向键调角）
  Esc / R               : 暂停菜单（继续战斗 / 重新开始 / 返回主菜单）/ 快速重开当前场景

[评估与调试热键]
  F1                    : 调试跳过当前波次/房间并打开强化三选一（在三选一界面再按 F1 自动选第 1 张；非无尽 Room 5 直接通关）
  F2                    : 切换无敌模式（God Mode）
  F3                    : 显示/隐藏数学调试与 ObjectPool 对象池实时统计面板

四、资源与 AI 生成说明（合规声明）
--------------------------------
- 本项目所有视觉呈现均由 GDScript 程序化几何渲染（_draw() / Line2D / Polygon2D /
  CanvasItem + Forward Plus HDR 2D 泛光）与内置 Godot Shader（lunar_cloud.gdshader）构成，
  未使用任何外部版权图片、模型或音频素材。
- 代码与数据配置均基于 Godot 4.7.2 原生 GDScript 与 .tres Resource 资产开发。

五、Windows 可执行文件（.exe）一键打包说明
------------------------------------------
仓库内工具链为便携自包含模式（tools/godot/_sc_），模板目录位于：
  tools/godot/editor_data/export_templates/4.7.2.stable/

若当前目录尚未安装 Godot 4.7.2 官方 Export Templates：
1) 将 Godot 4.7.2 Standard 官方导出模板（windows_release_x86_64.exe 等）解压放置于：
   d:\pr_g\fresh\anliqun\game\tools\godot\editor_data\export_templates\4.7.2.stable\
2) 在项目根目录 arc_loop 下执行单步导出命令即可生成独立单文件 build/arc_loop.exe（embed_pck=true）：
   ..\tools\godot\Godot_v4.7.2-stable_win64_console.exe --headless --path . --export-release "Windows Desktop" "build/arc_loop.exe"

若仅需校验资源与场景打包（无需模板）：
   ..\tools\godot\Godot_v4.7.2-stable_win64_console.exe --headless --path . --export-pack "Windows Desktop" "build/arc_loop.pck"
