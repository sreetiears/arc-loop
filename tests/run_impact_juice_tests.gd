extends SceneTree
## Stage 5 多维度爆炸“卡肉”与爆发慢动作特写专项无头自动化验收测试套件 (IJ-1 ~ IJ-8)
## 执行命令：Godot_v4.7.2-stable_win64_console.exe --headless --path "d:\pr_g\fresh\anliqun\game\arc_loop" --script res://tests/run_impact_juice_tests.gd

const STEP_DT: float = 0.05
const SWARMER_SCENE_PATH: String = "res://scenes/enemies/SwarmerEnemy.tscn"
const TEST_ENEMY_SCENE_PATH: String = "res://scenes/enemies/TestEnemy.tscn"
const BOSS_SCENE_PATH: String = "res://scenes/enemies/BossResonantCore.tscn"
const PYLON_SCENE_PATH: String = "res://scenes/world/ElementalPylon.tscn"
const PYLON_BRIDGE_SCENE_PATH: String = "res://scenes/world/PylonBridge.tscn"
const LIGHTNING_ZONE_SCRIPT_PATH: String = "res://scenes/world/LightningZone.gd"
const VFX_BURST_RING_SCRIPT_PATH: String = "res://scenes/vfx/VfxBurstRing.gd"
const CAMERA_DIRECTOR_SCRIPT_PATH: String = "res://scenes/main/CameraDirector.gd"
const AUDIO_SFX_SYNTH_PATH: String = "res://autoload/AudioSfxSynthesizer.gd"

var _passed: int = 0
var _failed: int = 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run_all")


func _run_all() -> void:
	await physics_frame
	await process_frame

	print("============================================================")
	print("[ImpactJuiceTests] 开始执行 IJ-1 ~ IJ-8 打击感与特写验收测试...")
	print("============================================================")

	var orphans_start := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	await _test_ij1_hitstop_tiers_curve_cooldown_and_preemption()
	await _test_ij2_enemy_unscaled_shudder_and_impact_frame()
	await _test_ij3_vfx_vitality_impact_flare_and_budget()
	await _test_ij4_post_fx_shader_caps_and_cleanup()
	await _test_ij5_camera_director_closeup_clamping_and_priority()
	await _test_ij6_time_scale_arbitration_pause_draft_and_transitions()
	await _test_ij7_audio_crunch_and_whoosh_synth_and_signals()
	await _test_ij8_end_to_end_combat_triggers_and_room_finish()

	await _cleanup_current_scene()
	_reset_global_state(true)
	await physics_frame
	await process_frame

	var orphans_end := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_assert(
		orphans_end <= orphans_start,
		"Suite: 全部测试结束后无新增孤儿节点泄漏 (start=%d, end=%d)" % [orphans_start, orphans_end]
	)

	print("============================================================")
	print("[ImpactJuiceTests] 总结: PASS=%d  FAIL=%d" % [_passed, _failed])
	if _failed > 0:
		for msg in _failures:
			printerr("  FAILED: ", msg)
		quit(1)
	else:
		print("[ImpactJuiceTests] ALL TESTS PASSED")
		quit(0)


# ------------------------------------------------------------------------------
# 辅助函数
# ------------------------------------------------------------------------------

func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		_failures.append(msg)
		printerr("[FAIL] ", msg)


func _assert_approx(actual: float, expected: float, tol: float, msg: String) -> void:
	if absf(actual - expected) <= tol:
		_passed += 1
	else:
		_failed += 1
		var detail := "%s (actual=%.4f, expected=%.4f, tol=%.4f)" % [msg, actual, expected, tol]
		_failures.append(detail)
		printerr("[FAIL] ", detail)


func _gm() -> Node:
	return root.get_node_or_null("GameManager")


func _eb() -> Node:
	return root.get_node_or_null("EventBus")


func _vfx() -> Node:
	return root.get_node_or_null("VFXManager")


func _am() -> Node:
	return root.get_node_or_null("AudioManager")


func _reset_global_state(reset_run_fields: bool = false) -> void:
	Engine.time_scale = 1.0
	paused = false
	var gm := _gm()
	if gm != null:
		gm.set("is_paused", false)
		gm.set("god_mode", false)
		gm.set("_slowmo_active", false)
		gm.set("_slowmo_scale", 1.0)
		gm.set("_hitstop_active", false)
		if gm.has_method("_clear_impact_and_cinematic"):
			gm.call("_clear_impact_and_cinematic", true)
		gm.call("set_game_state", 1) # PLAYING
		if reset_run_fields:
			gm.call("reset_run_upgrades")
			gm.set("current_room_index", 1)
			gm.set("start_room_index", 1)
			gm.set("is_endless_mode", false)
			gm.set("endless_unlocked", false)
			gm.set("run_victory", false)
			gm.set("run_player_hp", -1.0)
			gm.set("suppress_next_room_heal", false)
	var vfx := _vfx()
	if vfx != null and vfx.has_method("clear_all_active"):
		vfx.call("clear_all_active")
	var am := _am()
	if am != null and am.has_method("reset_state"):
		am.call("reset_state", true)


func _create_host(host_name: String = "IJTestHost") -> Node2D:
	await _cleanup_current_scene()
	_reset_global_state(true)
	var host := Node2D.new()
	host.name = host_name
	root.add_child(host)
	current_scene = host
	return host


func _cleanup_host(host: Node) -> void:
	var vfx := _vfx()
	if vfx != null and vfx.has_method("clear_all_active"):
		vfx.call("clear_all_active")
	if current_scene == host:
		current_scene = null
	if host != null and is_instance_valid(host):
		host.queue_free()
	await physics_frame
	await process_frame
	_reset_global_state(true)


func _cleanup_current_scene() -> void:
	var vfx := _vfx()
	if vfx != null and vfx.has_method("clear_all_active"):
		vfx.call("clear_all_active")
	if current_scene != null and is_instance_valid(current_scene):
		var prev := current_scene
		current_scene = null
		prev.queue_free()
	await physics_frame
	await process_frame


func _wait_for_scene_change(frames: int = 4) -> void:
	for _i in range(frames):
		await process_frame
	await physics_frame


func _advance_gm_unscaled(total_real_sec: float, step_real: float = 0.01) -> void:
	var gm := _gm()
	if gm == null:
		return
	var steps := maxi(1, int(ceil(total_real_sec / step_real)))
	var dt_real := total_real_sec / float(steps)
	for _i in range(steps):
		var scaled_dt := dt_real * maxf(Engine.time_scale, 0.02)
		gm.call("_process", scaled_dt)


static func _make_loop_polygon(center: Vector2, radius: float, segs: int = 10) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for i in range(segs):
		var ang := (TAU / float(segs)) * float(i)
		poly.append(center + Vector2.from_angle(ang) * radius)
	return poly


# ------------------------------------------------------------------------------
# IJ-1: 4 档卡肉曲线峰值、平滑缓出恢复、防连卡冷却与高档抢占
# ------------------------------------------------------------------------------
func _test_ij1_hitstop_tiers_curve_cooldown_and_preemption() -> void:
	print("[IJ-1] 验证 4 档卡肉曲线、弹性缓出恢复、防连卡冷却与高档抢占...")
	var host := await _create_host("IJ1Host")
	var gm := _gm()
	var eb := _eb()
	var triggered := {"count": 0, "last_tier": -1}
	var on_trig := func(_p: Vector2, tier: int, _c: Color, _r: float, _d: Vector2, _f: float, _rec: float) -> void:
		triggered["count"] = int(triggered["count"]) + 1
		triggered["last_tier"] = tier
	eb.connect("impact_hitstop_triggered", on_trig)

	var expected_scales := [0.18, 0.09, 0.045, 0.03]
	for t in range(4):
		gm.call("reset_impact_cooldowns")
		gm.call("_clear_impact_and_cinematic", true)
		triggered["count"] = 0
		eb.emit_signal("impact_hitstop_requested", Vector2.ZERO, t, Color(1.0, 0.7, 0.2, 1.0), 100.0, Vector2.RIGHT)
		_assert(bool(gm.call("is_hitstop_active")), "IJ-1: Tier %d 激活 is_hitstop_active" % t)
		_assert(int(gm.call("get_hitstop_tier")) == t, "IJ-1: Tier %d 等级记录准确" % t)
		_assert_approx(Engine.time_scale, expected_scales[t], 0.005, "IJ-1: Tier %d 峰值 time_scale 准确" % t)
		_assert(int(triggered["count"]) == 1 and int(triggered["last_tier"]) == t, "IJ-1: Tier %d 发射 impact_hitstop_triggered" % t)

	# 验证同档冷却防连卡 + 高档随时抢占升级
	gm.call("reset_impact_cooldowns")
	gm.call("_clear_impact_and_cinematic", true)
	triggered["count"] = 0
	eb.emit_signal("impact_hitstop_requested", Vector2.ZERO, 1, Color.ORANGE, 90.0, Vector2.RIGHT)
	eb.emit_signal("impact_hitstop_requested", Vector2.ZERO, 1, Color.ORANGE, 90.0, Vector2.RIGHT)
	eb.emit_signal("impact_hitstop_requested", Vector2.ZERO, 0, Color.ORANGE, 90.0, Vector2.RIGHT)
	_assert(int(triggered["count"]) == 1, "IJ-1: 同档/低档在活跃与冷却期内被抑制防连卡")

	eb.emit_signal("impact_hitstop_requested", Vector2.ZERO, 3, Color.GOLD, 160.0, Vector2.UP)
	_assert(int(triggered["count"]) == 2 and int(gm.call("get_hitstop_tier")) == 3, "IJ-1: CLIMAX 高档可立即抢占升级 MEDIUM")
	_assert_approx(Engine.time_scale, 0.03, 0.005, "IJ-1: 抢占后 time_scale 降至 0.03")

	# 验证三段式曲线（冻结保持 -> 缓出回弹 -> 归位 1.0）
	_advance_gm_unscaled(0.04, 0.01)
	_assert_approx(Engine.time_scale, 0.03, 0.008, "IJ-1: CLIMAX 冻结保持段维持 0.03x")
	_advance_gm_unscaled(0.09, 0.01) # 总计 0.13s，进入 recover (0.092..0.177)
	_assert(Engine.time_scale > 0.04 and Engine.time_scale < 0.99, "IJ-1: CLIMAX 缓出段平滑回弹中 (ts=%.3f)" % Engine.time_scale)
	_advance_gm_unscaled(0.10, 0.01) # 总计 0.23s > 0.177s
	_assert(not bool(gm.call("is_hitstop_active")), "IJ-1: CLIMAX 结束后 is_hitstop_active == false")
	_assert_approx(Engine.time_scale, 1.0, 0.005, "IJ-1: CLIMAX 结束后 Engine.time_scale 恢复 1.0")

	eb.disconnect("impact_hitstop_triggered", on_trig)
	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# IJ-2: BaseEnemy 与 TestEnemy 非缩放颤抖、冲击帧、碰撞体零漂移与惰性休眠
# ------------------------------------------------------------------------------
func _test_ij2_enemy_unscaled_shudder_and_impact_frame() -> void:
	print("[IJ-2] 验证 BaseEnemy / TestEnemy 非缩放颤抖、冲击帧、碰撞隔离与惰性休眠...")
	var host := await _create_host("IJ2Host")
	var gm := _gm()

	var swarmer_scene := load(SWARMER_SCENE_PATH) as PackedScene
	var test_enemy_scene := load(TEST_ENEMY_SCENE_PATH) as PackedScene
	var sw := swarmer_scene.instantiate() as Node2D
	sw.global_position = Vector2(120.0, 0.0)
	host.add_child(sw)
	var te := test_enemy_scene.instantiate() as Node2D
	te.set("is_dummy", true)
	te.global_position = Vector2(-120.0, 0.0)
	host.add_child(te)
	await physics_frame
	await process_frame

	_assert(not sw.is_processing(), "IJ-2: BaseEnemy 空闲默认 is_processing() == false")
	_assert(not te.is_processing(), "IJ-2: TestEnemy 空闲默认 is_processing() == false")

	var sw_pos0 := sw.global_position
	var te_pos0 := te.global_position
	var sw_bv := sw.get_node_or_null("BodyVisual") as Node2D
	var te_bv := te.get_node_or_null("BodyVisual") as Node2D
	var sw_mat := sw_bv.material as ShaderMaterial if sw_bv != null else null
	var te_mat := te_bv.material as ShaderMaterial if te_bv != null else null

	# 模拟重击卡肉低时间流速 (0.03x)
	Engine.time_scale = 0.03
	gm.set("_hitstop_active", true)
	gm.set("_hitstop_current_scale", 0.03)
	sw.call("apply_impact_shudder", Vector2.ZERO, 9.0, 0.10, Color(1.0, 0.55, 0.18, 1.0), true)
	te.call("apply_impact_shudder", Vector2.ZERO, 8.0, 0.10, Color(0.55, 0.90, 1.0, 1.0), true)

	_assert(sw.is_processing() and te.is_processing(), "IJ-2: 触发颤抖后敌人唤醒 _process")
	_assert(sw_mat != null and float(sw_mat.get_shader_parameter("impact_frame")) >= 0.95, "IJ-2: BaseEnemy 冲击帧激活 == 1.0")
	_assert(te_mat != null and float(te_mat.get_shader_parameter("impact_frame")) >= 0.95, "IJ-2: TestEnemy 冲击帧激活 == 1.0")

	# 步进极小 scaled delta (对应 0.015s 真实时间)
	sw.call("_process", 0.015 * 0.03)
	te.call("_process", 0.015 * 0.03)
	_assert(sw_bv.position.length() > 0.5, "IJ-2: BaseEnemy BodyVisual 在 0.03x 卡肉中产生可见非缩放颤抖")
	_assert(te_bv.position.length() > 0.5, "IJ-2: TestEnemy BodyVisual 在 0.03x 卡肉中产生可见非缩放颤抖")
	_assert(sw.global_position.is_equal_approx(sw_pos0), "IJ-2: BaseEnemy global_position 与碰撞体绝对零漂移")
	_assert(te.global_position.is_equal_approx(te_pos0), "IJ-2: TestEnemy global_position 与碰撞体绝对零漂移")

	# 推进至颤抖/冲击帧结束
	for _i in range(12):
		sw.call("_process", 0.015 * 0.03)
		te.call("_process", 0.015 * 0.03)
	_assert(sw_bv.position == Vector2.ZERO, "IJ-2: BaseEnemy 颤抖结束后 BodyVisual.position 归零")
	_assert(te_bv.position == Vector2.ZERO, "IJ-2: TestEnemy 颤抖结束后 BodyVisual.position 归零")
	_assert_approx(float(sw_mat.get_shader_parameter("impact_frame")), 0.0, 0.005, "IJ-2: BaseEnemy impact_frame 归零")
	_assert_approx(float(te_mat.get_shader_parameter("impact_frame")), 0.0, 0.005, "IJ-2: TestEnemy impact_frame 归零")
	_assert(not sw.is_processing(), "IJ-2: BaseEnemy 结束后重新进入 set_process(false)")
	_assert(not te.is_processing(), "IJ-2: TestEnemy 结束后重新进入 set_process(false)")

	# 对象池 release 强制重置验证
	sw.call("apply_impact_shudder", Vector2.ZERO, 8.0, 0.12, Color.GOLD, true)
	sw.call("on_pool_release")
	_assert(sw_bv.position == Vector2.ZERO and not sw.is_processing(), "IJ-2: on_pool_release 强制清零颤抖并休眠")
	_assert_approx(float(sw_mat.get_shader_parameter("impact_frame")), 0.0, 0.005, "IJ-2: on_pool_release 强制清零 impact_frame")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# IJ-3: VFX 差异化流速保活、IMPACT_FLARE 与 Ring-Buffer 上限压测
# ------------------------------------------------------------------------------
func _test_ij3_vfx_vitality_impact_flare_and_budget() -> void:
	print("[IJ-3] 验证卡肉期间 VFX 差异化流速保活、IMPACT_FLARE 与预算硬上限...")
	var host := await _create_host("IJ3Host")
	var gm := _gm()
	var eb := _eb()
	var vfx := _vfx()

	gm.call("reset_impact_cooldowns")
	eb.emit_signal("impact_hitstop_requested", Vector2(40.0, 0.0), 3, Color(1.0, 0.56, 0.18, 1.0), 160.0, Vector2.RIGHT)

	var rings: Array = vfx.get("_active_burst_rings")
	var vfx_burst_script := load(VFX_BURST_RING_SCRIPT_PATH) as Script
	var impact_flare_mode: int = int(vfx_burst_script.get("Mode")["IMPACT_FLARE"])
	var has_flare := false
	for r in rings:
		if is_instance_valid(r) and int(r.get("mode")) == impact_flare_mode:
			has_flare = true
			var e0 := float(r.get("elapsed"))
			# 在 0.03x 冻结峰值期间，VFXManager._process 应按差异化保活流速推进 burst_ring
			vfx.call("_process", 0.02 * 0.03)
			var e1 := float(r.get("elapsed"))
			_assert(e1 - e0 > 0.005, "IJ-3: 卡肉冻结期间 IMPACT_FLARE 按非缩放保活流速推进 (de=%.4f)" % (e1 - e0))
			break
	_assert(has_flare, "IJ-3: HEAVY/CLIMAX 卡肉生成 VfxBurstRing.Mode.IMPACT_FLARE")

	# 连续压测 30 次 CLIMAX，确认 Ring-Buffer 硬上限严格受控
	for i in range(30):
		gm.call("reset_impact_cooldowns")
		eb.emit_signal("impact_hitstop_requested", Vector2(float(i * 12), 0.0), 3, Color.ORANGE, 120.0, Vector2.RIGHT)
	var st: Dictionary = vfx.call("get_debug_stats")
	_assert(int(st.get("active_burst_rings", 999)) <= 18, "IJ-3: active_burst_rings <= 18 (actual=%d)" % int(st.get("active_burst_rings", -1)))
	_assert(int(st.get("active_shards", 999)) <= 96, "IJ-3: active_shards <= 96 (actual=%d)" % int(st.get("active_shards", -1)))

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# IJ-4: impact_post_fx.gdshader 控光硬上限、自动隐藏与切房清零
# ------------------------------------------------------------------------------
func _test_ij4_post_fx_shader_caps_and_cleanup() -> void:
	print("[IJ-4] 验证 impact_post_fx.gdshader 控光硬上限、glow_enabled==false 与自动隐藏...")
	var vfx := _vfx()
	var gm := _gm()
	var eb := _eb()

	_assert(ResourceLoader.exists("res://shaders/impact_post_fx.gdshader"), "IJ-4: impact_post_fx.gdshader 存在")
	var shader := vfx.call("get_impact_post_fx_shader") as Shader
	_assert(shader != null, "IJ-4: impact_post_fx.gdshader 成功编译加载")

	var dungeon_packed := load("res://scenes/main/DungeonRoom.tscn") as PackedScene
	var room_check := dungeon_packed.instantiate() as Node
	var world_env := room_check.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_assert(
		world_env != null and world_env.environment != null and not world_env.environment.glow_enabled,
		"IJ-4: DungeonRoom WorldEnvironment.glow_enabled 严格保持 false"
	)
	room_check.free()

	var host := await _create_host("IJ4Host")
	var layer := vfx.get("_post_fx_layer") as CanvasLayer
	var rect := vfx.get("_post_fx_rect") as ColorRect
	var mat := vfx.get("_post_fx_mat") as ShaderMaterial
	_assert(layer != null and rect != null and mat != null, "IJ-4: VFXImpactPostFXLayer 常驻节点已初始化")
	_assert(not layer.visible, "IJ-4: 初始无冲击时后处理层自动隐藏")
	_assert(rect.mouse_filter == Control.MOUSE_FILTER_IGNORE, "IJ-4: 后处理 ColorRect 忽略鼠标")

	eb.emit_signal("impact_hitstop_requested", Vector2.ZERO, 3, Color(1.0, 0.52, 0.18, 1.0), 220.0, Vector2.RIGHT)
	eb.emit_signal("cinematic_closeup_requested", Vector2.ZERO, 1.30, 0.20, 0.50, 3, Color.GOLD, "测试终结")
	_assert(layer.visible, "IJ-4: 触发卡肉与特写后后处理层显示")
	_assert(float(mat.get_shader_parameter("focus_vignette")) <= 0.35, "IJ-4: focus_vignette <= 0.35")
	_assert(float(mat.get_shader_parameter("letterbox_ratio")) <= 0.08, "IJ-4: letterbox_ratio <= 0.08")

	# 推进后处理结束并确认自动隐藏
	for _i in range(25):
		vfx.call("_step_post_fx", 0.03)
	_assert(not layer.visible, "IJ-4: 效果衰减完毕后后处理层自动隐藏")
	_assert_approx(float(mat.get_shader_parameter("aberration_strength")), 0.0, 0.001, "IJ-4: 色散归零")
	_assert_approx(float(mat.get_shader_parameter("letterbox_ratio")), 0.0, 0.001, "IJ-4: 黑边归零")

	# 切房强制清零
	gm.call("_clear_impact_and_cinematic", true)
	eb.emit_signal("cinematic_closeup_requested", Vector2.ZERO, 1.24, 0.24, 0.48, 1, Color.ORANGE, "核爆")
	_assert(layer.visible, "IJ-4: 再次触发特写显示后处理层")
	eb.emit_signal("room_loaded", 2, "Room 2", false, false)
	_assert(not layer.visible, "IJ-4: room_loaded 强制隐藏并清零后处理层")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# IJ-5: CameraDirector 三段拉近特写、安全边界钳制、冷却与优先级抢占
# ------------------------------------------------------------------------------
func _test_ij5_camera_director_closeup_clamping_and_priority() -> void:
	print("[IJ-5] 验证 CameraDirector 特写拉近、防露黑边钳制、4.5s 冷却与优先级抢占...")
	var host := await _create_host("IJ5Host")
	var cam := Camera2D.new()
	host.add_child(cam)
	var cam_dir_script := load(CAMERA_DIRECTOR_SCRIPT_PATH) as Script
	var director: Variant = cam_dir_script.new()
	director.bind(cam, Vector2(0.82, 0.82), Vector2(760.0, 430.0), false)

	# 极端贴墙爆点：钳制确保不露出竞技场外虚空
	director.on_cinematic_closeup(Vector2(760.0, -430.0), 1.30, 0.50)
	for _i in range(8):
		director.update(0.02, Vector2(680.0, -350.0), true)
	var zoom_peak := float(director.get_effective_zoom_mult())
	_assert(zoom_peak >= 1.24 and zoom_peak <= 1.36, "IJ-5: 特写锁定段缩放倍数在预期范围 (actual=%.3f)" % zoom_peak)
	var half_w := 640.0 / cam.zoom.x
	var half_h := 360.0 / cam.zoom.y
	_assert(
		cam.position.x <= maxf(0.0, 760.0 - half_w) + 0.5 and absf(cam.position.y) <= maxf(0.0, 430.0 - half_h) + 0.5,
		"IJ-5: 特写焦点严格钳制在竞技场安全边界内 (pos=%s)" % str(cam.position)
	)

	# 完整走完特写曲线回归基线
	for _i in range(30):
		director.update(0.02, Vector2.ZERO, true)
	_assert(not director.is_closeup_active(), "IJ-5: 特写结束后自动退出")
	_assert_approx(director.get_effective_zoom_mult(), 1.0, 0.01, "IJ-5: 特写结束后恢复基线缩放 1.0x")

	# 验证 GameManager 4.5s 爆发冷却与 BOSS_MILESTONE / FINISHER 抢占
	var gm := _gm()
	var eb := _eb()
	gm.call("reset_impact_cooldowns")
	var started_labels: Array[String] = []
	var on_start := func(_p: Vector2, _z: float, _ts: float, _d: float, _pr: int, _c: Color, label: String) -> void:
		started_labels.append(label)
	eb.connect("cinematic_closeup_started", on_start)

	eb.emit_signal("cinematic_closeup_requested", Vector2.ZERO, 1.22, 0.25, 0.45, 1, Color.ORANGE, "BURST_1")
	eb.emit_signal("cinematic_closeup_requested", Vector2.ZERO, 1.22, 0.25, 0.45, 1, Color.CYAN, "BURST_2_BLOCKED")
	_assert(started_labels.size() == 1 and started_labels[0] == "BURST_1", "IJ-5: BURST 冷却期内抑制第二个 BURST")
	_assert(float(gm.call("get_cinematic_cooldown")) >= 4.0, "IJ-5: BURST 冷却设定 ~4.5s")

	eb.emit_signal("cinematic_closeup_requested", Vector2.ZERO, 1.26, 0.22, 0.52, 2, Color.RED, "BOSS_P2")
	_assert(started_labels.size() == 2 and started_labels[1] == "BOSS_P2", "IJ-5: BOSS_MILESTONE 可抢占 BURST")

	eb.emit_signal("cinematic_closeup_requested", Vector2.ZERO, 1.30, 0.20, 0.58, 3, Color.GOLD, "FINISHER")
	_assert(started_labels.size() == 3 and started_labels[2] == "FINISHER", "IJ-5: FINISHER 可无冷却抢占一切")

	eb.disconnect("cinematic_closeup_started", on_start)
	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# IJ-6: 三方时间缩放仲裁（风场瞄准 + 卡肉 + 特写）与暂停/Draft/标题复位
# ------------------------------------------------------------------------------
func _test_ij6_time_scale_arbitration_pause_draft_and_transitions() -> void:
	print("[IJ-6] 验证 WindSkillSystem 慢放 + 卡肉 + 特写仲裁及暂停/Draft/切房复位...")
	var host := await _create_host("IJ6Host")
	var gm := _gm()
	var eb := _eb()

	gm.call("set_slow_motion", true, 0.35)
	_assert_approx(Engine.time_scale, 0.35, 0.005, "IJ-6: 风场瞄准慢放 0.35x 生效")
	eb.emit_signal("cinematic_closeup_requested", Vector2.ZERO, 1.22, 0.24, 0.45, 1, Color.ORANGE, "ARB_BURST")
	_advance_gm_unscaled(0.12, 0.01)
	_assert_approx(Engine.time_scale, 0.24, 0.01, "IJ-6: 特写慢放 0.24x 压过风场 0.35x（取最小值）")
	eb.emit_signal("impact_hitstop_requested", Vector2.ZERO, 3, Color.GOLD, 120.0, Vector2.RIGHT)
	_assert_approx(Engine.time_scale, 0.03, 0.005, "IJ-6: 卡肉 0.03x 压过特写与风场")
	_advance_gm_unscaled(0.20, 0.01) # 卡肉结束，仍在特写 hold 段
	_assert_approx(Engine.time_scale, 0.24, 0.015, "IJ-6: 卡肉结束后平滑回到特写慢放 0.24x")
	_advance_gm_unscaled(0.30, 0.01) # 特写也结束，应回到风场 0.35x
	_assert_approx(Engine.time_scale, 0.35, 0.01, "IJ-6: 特写结束后回到风场瞄准 0.35x")

	# Esc 暂停立即恢复 1.0
	eb.emit_signal("impact_hitstop_requested", Vector2.ZERO, 2, Color.CYAN, 120.0, Vector2.RIGHT)
	gm.call("toggle_pause")
	_assert_approx(Engine.time_scale, 1.0, 0.005, "IJ-6: 暂停立即恢复 Engine.time_scale == 1.0")
	gm.call("toggle_pause")

	# DRAFTING 立即恢复 1.0
	eb.emit_signal("cinematic_closeup_requested", Vector2.ZERO, 1.25, 0.22, 0.50, 3, Color.GOLD, "DRAFT_CANCEL")
	gm.call("set_game_state", 2) # DRAFTING
	_assert_approx(Engine.time_scale, 1.0, 0.005, "IJ-6: 进入 DRAFTING 立即恢复 Engine.time_scale == 1.0")
	_assert(not bool(gm.call("is_cinematic_active")), "IJ-6: DRAFTING 清理特写状态")

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# IJ-7: impact_crunch 与 closeup_whoosh 确定性 PCM 波形、信号触发、冷却与静音
# ------------------------------------------------------------------------------
func _test_ij7_audio_crunch_and_whoosh_synth_and_signals() -> void:
	print("[IJ-7] 验证 impact_crunch / closeup_whoosh PCM 波形、冷却与静音...")
	var audio_synth_script := load(AUDIO_SFX_SYNTH_PATH) as Script
	var streams: Dictionary = audio_synth_script.call("build_all_streams")
	for sfx_id in ["impact_crunch", "closeup_whoosh"]:
		_assert(streams.has(sfx_id), "IJ-7: 合成器注册音效 '%s'" % sfx_id)
		var wav := streams.get(sfx_id, null) as AudioStreamWAV
		_assert(wav != null and wav.data.size() > 1000, "IJ-7: '%s' 生成非空 16-bit PCM 数据" % sfx_id)
		var max_abs := 0
		var i := 0
		while i + 1 < wav.data.size():
			var s: int = absi(wav.data.decode_s16(i))
			if s > max_abs:
				max_abs = s
			i += 2
		_assert(max_abs > 1000, "IJ-7: '%s' 波形具备有效能量 (peak=%d)" % [sfx_id, max_abs])

	var host := await _create_host("IJ7Host")
	var gm := _gm()
	var eb := _eb()
	var am := _am()

	var crunch_before := int(am.call("get_play_count", "impact_crunch"))
	var whoosh_before := int(am.call("get_play_count", "closeup_whoosh"))

	# LIGHT (tier=0) 不播 crunch；HEAVY (tier=2) 播 crunch
	gm.call("reset_impact_cooldowns")
	eb.emit_signal("impact_hitstop_requested", Vector2.ZERO, 0, Color.ORANGE, 80.0, Vector2.RIGHT)
	_assert(int(am.call("get_play_count", "impact_crunch")) == crunch_before, "IJ-7: LIGHT 卡肉不触发 impact_crunch")

	gm.call("reset_impact_cooldowns")
	eb.emit_signal("impact_hitstop_requested", Vector2.ZERO, 2, Color.ORANGE, 120.0, Vector2.RIGHT)
	_assert(int(am.call("get_play_count", "impact_crunch")) == crunch_before + 1, "IJ-7: HEAVY 卡肉触发 impact_crunch")

	eb.emit_signal("cinematic_closeup_requested", Vector2.ZERO, 1.24, 0.24, 0.48, 3, Color.GOLD, "AUDIO_WHOOSH")
	_assert(int(am.call("get_play_count", "closeup_whoosh")) == whoosh_before + 1, "IJ-7: 特写触发 closeup_whoosh")

	# 静音状态下不播放
	am.call("set_muted", true)
	gm.call("reset_impact_cooldowns")
	eb.emit_signal("impact_hitstop_requested", Vector2.ZERO, 3, Color.GOLD, 120.0, Vector2.RIGHT)
	_assert(int(am.call("get_play_count", "impact_crunch")) == crunch_before + 1, "IJ-7: 静音期间不播放 impact_crunch")
	am.call("set_muted", false)

	await _cleanup_host(host)


# ------------------------------------------------------------------------------
# IJ-8: 真实战斗端到端触发联动 + 非无尽 Room 5 Boss 即时跳转 ResultScreen
# ------------------------------------------------------------------------------
func _test_ij8_end_to_end_combat_triggers_and_room_finish() -> void:
	print("[IJ-8] 验证真实战斗触发联动（核爆/极温/雷罚/Boss 破盾&P2/清房终结/Room 5 结算）...")
	var gm := _gm()
	var eb := _eb()

	var log := {"hs_count": 0, "hs_max_tier": -1, "cin_count": 0, "cin_labels": [], "rx_count": 0}
	var on_hs := func(_p: Vector2, tier: int, _c: Color, _r: float, _d: Vector2, _f: float, _rec: float) -> void:
		log["hs_count"] = int(log["hs_count"]) + 1
		log["hs_max_tier"] = maxi(int(log["hs_max_tier"]), tier)
	var on_cin := func(_p: Vector2, _z: float, _ts: float, _d: float, _pr: int, _c: Color, label: String) -> void:
		log["cin_count"] = int(log["cin_count"]) + 1
		(log["cin_labels"] as Array).append(label)
	var on_rx := func(_p: Vector2, _id: String, _d: String, _c: Color, _t: Node) -> void:
		log["rx_count"] = int(log["rx_count"]) + 1

	eb.connect("impact_hitstop_triggered", on_hs)
	eb.connect("cinematic_closeup_started", on_cin)
	eb.connect("reaction_triggered", on_rx)

	# 1. 火桩核爆超载
	var host := await _create_host("IJ8Host")
	var pylon_scene := load(PYLON_SCENE_PATH) as PackedScene
	var swarmer_scene := load(SWARMER_SCENE_PATH) as PackedScene
	var bridge_scene := load(PYLON_BRIDGE_SCENE_PATH) as PackedScene
	var boss_scene := load(BOSS_SCENE_PATH) as PackedScene
	var lz_script := load(LIGHTNING_ZONE_SCRIPT_PATH) as Script

	var pyro_pylon := pylon_scene.instantiate() as Node2D
	pyro_pylon.call("setup", 2, true) # PYRO
	pyro_pylon.global_position = Vector2.ZERO
	host.add_child(pyro_pylon)
	await physics_frame
	pyro_pylon.call("_trigger_ultimate_and_reset")
	_assert(int(log["hs_max_tier"]) == 3 and (log["cin_labels"] as Array).has("核爆超载"), "IJ-8: 火桩核爆超载触发 CLIMAX + 特写")

	# 2. PERFECT 闭环多目标雷罚
	log["hs_max_tier"] = -1
	(log["cin_labels"] as Array).clear()
	gm.call("_clear_impact_and_cinematic", true)
	for i in range(3):
		var s := swarmer_scene.instantiate() as Node2D
		s.global_position = Vector2(float(i - 1) * 28.0, 0.0)
		host.add_child(s)
	await physics_frame
	var lz := lz_script.new() as Node2D
	lz.call("setup", _make_loop_polygon(Vector2.ZERO, 95.0, 10), 0.94, 0.94, "PERFECT", 2.0, 2.0, 0.4)
	host.add_child(lz)
	await process_frame
	_assert(int(log["hs_max_tier"]) == 3 and (log["cin_labels"] as Array).has("PERFECT 雷罚"), "IJ-8: PERFECT 多目标落雷触发 CLIMAX + 特写")

	# 3. 极温融化震爆
	log["hs_max_tier"] = -1
	(log["cin_labels"] as Array).clear()
	gm.call("_clear_impact_and_cinematic", true)
	var pa := pylon_scene.instantiate() as Node2D
	var pb := pylon_scene.instantiate() as Node2D
	pa.global_position = Vector2(-80.0, 0.0)
	pb.global_position = Vector2(80.0, 0.0)
	host.add_child(pa)
	host.add_child(pb)
	var bridge := bridge_scene.instantiate() as Node2D
	host.add_child(bridge)
	bridge.set("pylon_a", pa)
	bridge.set("pylon_b", pb)
	await physics_frame
	bridge.set("recipe_id", "thermal_melt_burst")
	bridge.get("_effects").call("execute_thermal_melt_burst", bridge, pa.global_position, pb.global_position, pa, pb)
	_assert(int(log["hs_max_tier"]) >= 2 and (log["cin_labels"] as Array).has("极温融化震爆"), "IJ-8: 极温融化震爆触发 HEAVY + 特写")

	# 4. Boss 破盾 & Phase 2 转换（且 P2 绝不发射 reaction_triggered）
	log["hs_max_tier"] = -1
	(log["cin_labels"] as Array).clear()
	gm.call("_clear_impact_and_cinematic", true)
	var boss := boss_scene.instantiate() as Node2D
	boss.global_position = Vector2(0.0, -40.0)
	host.add_child(boss)
	await physics_frame
	boss.call("activate_elemental_shield")
	boss.call("apply_lightning_strike", 40.0, "PERFECT")
	_assert((log["cin_labels"] as Array).has("护盾击破"), "IJ-8: Boss 破盾触发 BOSS_MILESTONE 特写")

	log["rx_count"] = 0
	(log["cin_labels"] as Array).clear()
	gm.call("_clear_impact_and_cinematic", true)
	var b_hc := boss.get_node("HealthComponent")
	b_hc.call("apply_electro_damage", float(b_hc.get("max_health")) * 0.70, 0, false, false)
	_assert(int(log["rx_count"]) == 0, "IJ-8: Boss Phase 2 转换绝不发射 reaction_triggered")
	_assert((log["cin_labels"] as Array).has("相位过载 · II"), "IJ-8: Boss Phase 2 触发 BOSS_MILESTONE 特写")
	await _cleanup_host(host)

	# 5. 非无尽 Room 5 Boss 击杀立即跳转 ResultScreen（零延迟）
	_reset_global_state(true)
	gm.call("start_new_run", 5, false)
	await _wait_for_scene_change(5)
	var r5_boss: Node = null
	for n in get_nodes_in_group("enemies"):
		if bool(n.get("is_boss")):
			r5_boss = n
			break
	_assert(r5_boss != null, "IJ-8: Room 5 成功生成 Boss")
	if r5_boss != null:
		var hc5 := r5_boss.get_node("HealthComponent")
		hc5.call("apply_electro_damage", 99999.0, 0, true, true)
		await _wait_for_scene_change(5)
		_assert(current_scene != null and current_scene.name == "ResultScreen" and bool(gm.get("run_victory")), "IJ-8: 非无尽 Room 5 Boss 击杀 5 帧内即时跳转 ResultScreen")

	# 6. 普通房 Room 1 清房触发 FINISHER 特写
	_reset_global_state(true)
	(log["cin_labels"] as Array).clear()
	gm.call("start_new_run", 1, false)
	await _wait_for_scene_change(5)
	var room1 := current_scene
	if room1 != null and room1.has_method("_on_room_all_enemies_defeated"):
		room1.call("_on_room_all_enemies_defeated")
		_assert((log["cin_labels"] as Array).has("终结清场"), "IJ-8: 普通房清房触发 FINISHER 终结清场特写")

	eb.disconnect("impact_hitstop_triggered", on_hs)
	eb.disconnect("cinematic_closeup_started", on_cin)
	eb.disconnect("reaction_triggered", on_rx)
	await _cleanup_current_scene()
