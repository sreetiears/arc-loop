class_name KeybindConfig
extends RefCounted
## 自定义按键配置核心：管理可改键动作元数据、事件序列化/格式化、冲突自动处理、配置读写与默认恢复。

const CONFIG_SECTION_KEYBINDS: String = "keybinds"
const CONFIG_SECTION_GAMEPLAY: String = "gameplay"
const CONFIG_SECTION_CONTROLS: String = "controls"

const RESERVED_KEYS: Array[int] = [
	KEY_ESCAPE,
	KEY_F1,
	KEY_F2,
	KEY_F3,
	KEY_PRINT,
	KEY_PAUSE,
	KEY_META,
	KEY_NONE,
]

const ALLOWED_MOUSE_BUTTONS: Array[int] = [
	MOUSE_BUTTON_LEFT,
	MOUSE_BUTTON_RIGHT,
	MOUSE_BUTTON_MIDDLE,
	MOUSE_BUTTON_XBUTTON1,
	MOUSE_BUTTON_XBUTTON2,
]

const SHAKE_PRESETS: Array[Dictionary] = [
	{"label": "关闭 (0%)", "value": 0.0},
	{"label": "轻柔 (35%)", "value": 0.35},
	{"label": "适中 (70%)", "value": 0.70},
	{"label": "标准 (100%)", "value": 1.0},
]

static var _action_defs_cache: Array[Dictionary] = []


static func get_action_defs() -> Array[Dictionary]:
	if _action_defs_cache.is_empty():
		_action_defs_cache = [
			{"action": "move_up", "label": "向上移动", "category": "移动", "defaults": ["key:%d" % KEY_W, "key:%d" % KEY_UP]},
			{"action": "move_down", "label": "向下移动", "category": "移动", "defaults": ["key:%d" % KEY_S, "key:%d" % KEY_DOWN]},
			{"action": "move_left", "label": "向左移动", "category": "移动", "defaults": ["key:%d" % KEY_A, "key:%d" % KEY_LEFT]},
			{"action": "move_right", "label": "向右移动", "category": "移动", "defaults": ["key:%d" % KEY_D, "key:%d" % KEY_RIGHT]},
			{"action": "rope_hold", "label": "雷绳拖线", "category": "战斗", "defaults": ["key:%d" % KEY_SPACE, "key:%d" % KEY_J, "mouse:%d" % MOUSE_BUTTON_RIGHT]},
			{"action": "dash", "label": "相位冲刺", "category": "战斗", "defaults": ["key:%d" % KEY_SHIFT, "key:%d" % KEY_K]},
			{"action": "cast_pylon", "label": "插元素桩", "category": "战斗", "defaults": ["key:%d" % KEY_Q, "key:%d" % KEY_U]},
			{"action": "wind_skill", "label": "风场扩散", "category": "战斗", "defaults": ["key:%d" % KEY_E, "key:%d" % KEY_L]},
			{"action": "toggle_rope_mode", "label": "切换雷绳常驻", "category": "战斗", "defaults": ["key:%d" % KEY_T]},
			{"action": "cycle_element", "label": "循环切元素", "category": "元素", "defaults": ["key:%d" % KEY_TAB, "key:%d" % KEY_I]},
			{"action": "select_element_pyro", "label": "装填 · 火元素", "category": "元素", "defaults": ["key:%d" % KEY_1]},
			{"action": "select_element_hydro", "label": "装填 · 水元素", "category": "元素", "defaults": ["key:%d" % KEY_2]},
			{"action": "select_element_cryo", "label": "装填 · 冰元素", "category": "元素", "defaults": ["key:%d" % KEY_3]},
			{"action": "select_element_dendro", "label": "装填 · 草元素", "category": "元素", "defaults": ["key:%d" % KEY_4]},
			{"action": "mute_audio", "label": "静音开关", "category": "辅助", "defaults": ["key:%d" % KEY_M]},
		]
	return _action_defs_cache


static func get_action_def(action_name: String) -> Dictionary:
	for entry in get_action_defs():
		if str(entry["action"]) == action_name:
			return entry
	return {}


static func is_rebindable(action_name: String) -> bool:
	return not get_action_def(action_name).is_empty()


static func serialize_event(ev: InputEvent) -> String:
	if ev is InputEventKey:
		var kev := ev as InputEventKey
		var code := int(kev.keycode if kev.keycode != KEY_NONE else kev.physical_keycode)
		if code == KEY_NONE:
			return ""
		return "key:%d" % code
	if ev is InputEventMouseButton:
		var mev := ev as InputEventMouseButton
		var btn := int(mev.button_index)
		if btn <= 0:
			return ""
		return "mouse:%d" % btn
	return ""


static func deserialize_event(token: String) -> InputEvent:
	var trimmed := token.strip_edges()
	if trimmed.begins_with("key:"):
		var code := int(trimmed.substr(4))
		if code <= 0:
			return null
		var kev := InputEventKey.new()
		kev.keycode = code as Key
		return kev
	if trimmed.begins_with("mouse:"):
		var btn := int(trimmed.substr(6))
		if btn not in ALLOWED_MOUSE_BUTTONS:
			return null
		var mev := InputEventMouseButton.new()
		mev.button_index = btn as MouseButton
		return mev
	return null


static func validate_capture_event(ev: InputEvent) -> Dictionary:
	if ev is InputEventKey:
		var kev := ev as InputEventKey
		var code := int(kev.keycode if kev.keycode != KEY_NONE else kev.physical_keycode)
		if code in RESERVED_KEYS:
			return {"ok": false, "reason": "系统保留键（Esc / F1-F3）不可绑定"}
		var clean_k := InputEventKey.new()
		clean_k.keycode = code as Key
		return {"ok": true, "event": clean_k, "token": "key:%d" % code}
	if ev is InputEventMouseButton:
		var mev := ev as InputEventMouseButton
		var btn := int(mev.button_index)
		if btn not in ALLOWED_MOUSE_BUTTONS:
			return {"ok": false, "reason": "仅支持鼠标左/右/中键与侧键"}
		var clean_m := InputEventMouseButton.new()
		clean_m.button_index = btn as MouseButton
		return {"ok": true, "event": clean_m, "token": "mouse:%d" % btn}
	return {"ok": false, "reason": "不支持的输入类型"}


static func format_event_label(ev: InputEvent, compact: bool = false) -> String:
	if ev == null:
		return "—"
	if ev is InputEventKey:
		var kev := ev as InputEventKey
		var code := int(kev.keycode if kev.keycode != KEY_NONE else kev.physical_keycode)
		match code:
			KEY_SPACE:
				return "Space"
			KEY_SHIFT:
				return "Shift"
			KEY_CTRL:
				return "Ctrl"
			KEY_ALT:
				return "Alt"
			KEY_TAB:
				return "Tab"
			KEY_UP:
				return "↑"
			KEY_DOWN:
				return "↓"
			KEY_LEFT:
				return "←"
			KEY_RIGHT:
				return "→"
			KEY_ENTER, KEY_KP_ENTER:
				return "Enter"
			KEY_BACKSPACE:
				return "Bksp"
			KEY_CAPSLOCK:
				return "Caps"
			KEY_ESCAPE:
				return "Esc"
			_:
				var raw := OS.get_keycode_string(code as Key)
				if raw.is_empty():
					return "Key%d" % code
				if compact and raw.length() > 6:
					return raw.substr(0, 6)
				return raw
	if ev is InputEventMouseButton:
		var mev := ev as InputEventMouseButton
		match int(mev.button_index):
			MOUSE_BUTTON_LEFT:
				return "LMB" if compact else "鼠标左键"
			MOUSE_BUTTON_RIGHT:
				return "RMB" if compact else "鼠标右键"
			MOUSE_BUTTON_MIDDLE:
				return "MMB" if compact else "鼠标中键"
			MOUSE_BUTTON_XBUTTON1:
				return "MB4" if compact else "鼠标侧键1"
			MOUSE_BUTTON_XBUTTON2:
				return "MB5" if compact else "鼠标侧键2"
			_:
				return "MB%d" % int(mev.button_index)
	return "?"


static func get_action_tokens(action_name: String) -> Array[String]:
	var out: Array[String] = []
	if not InputMap.has_action(action_name):
		return out
	for ev in InputMap.action_get_events(action_name):
		var tok := serialize_event(ev)
		if not tok.is_empty() and tok not in out:
			out.append(tok)
	return out


static func set_action_tokens(action_name: String, tokens: Array[String]) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	InputMap.action_erase_events(action_name)
	var seen: Dictionary = {}
	for tok in tokens:
		if tok.is_empty() or seen.has(tok):
			continue
		var ev := deserialize_event(tok)
		if ev != null:
			seen[tok] = true
			InputMap.action_add_event(action_name, ev)


static func get_slot_event(action_name: String, slot_idx: int) -> InputEvent:
	if not InputMap.has_action(action_name):
		return null
	var evs := InputMap.action_get_events(action_name)
	if slot_idx < 0 or slot_idx >= evs.size():
		return null
	return evs[slot_idx]


static func get_action_primary_label(action_name: String, compact: bool = true) -> String:
	var ev := get_slot_event(action_name, 0)
	if ev == null:
		return "—"
	return format_event_label(ev, compact)


static func get_action_pair_labels(action_name: String, compact: bool = true, max_count: int = 2) -> Array[String]:
	var out: Array[String] = []
	if not InputMap.has_action(action_name):
		return out
	for ev in InputMap.action_get_events(action_name):
		if out.size() >= max_count:
			break
		var lbl := format_event_label(ev, compact)
		if not lbl.is_empty() and lbl not in out:
			out.append(lbl)
	return out


static func get_action_display_joined(action_name: String, compact: bool = true, max_count: int = 2) -> String:
	var parts := get_action_pair_labels(action_name, compact, max_count)
	if parts.is_empty():
		return "未绑定"
	return "/".join(parts)


static func get_movement_compact_label() -> String:
	var u := get_action_primary_label("move_up", true)
	var l := get_action_primary_label("move_left", true)
	var d := get_action_primary_label("move_down", true)
	var r := get_action_primary_label("move_right", true)
	if u.length() == 1 and l.length() == 1 and d.length() == 1 and r.length() == 1:
		return "%s%s%s%s" % [u, l, d, r]
	return "%s/%s/%s/%s" % [u, l, d, r]


static func rebind_action_slot(action_name: String, slot_idx: int, raw_event: InputEvent) -> Dictionary:
	if not is_rebindable(action_name):
		return {"ok": false, "message": "该操作不支持改键"}
	if slot_idx < 0 or slot_idx > 1:
		return {"ok": false, "message": "无效的按键槽位"}

	var check := validate_capture_event(raw_event)
	if not bool(check.get("ok", false)):
		return {"ok": false, "message": str(check.get("reason", "无效按键"))}

	var new_token := str(check["token"])
	var new_label := format_event_label(check["event"] as InputEvent, false)
	var cur_tokens := get_action_tokens(action_name)
	var old_token := cur_tokens[slot_idx] if slot_idx < cur_tokens.size() else ""

	# 若该键已绑定在本动作的同一槽位，直接视为成功
	if old_token == new_token:
		return {"ok": true, "message": "保持当前按键 [%s]" % new_label, "changed": false}

	# 处理同一动作内部互换（如把副键直接设为新的主键）
	var same_idx := cur_tokens.find(new_token)
	if same_idx >= 0 and same_idx != slot_idx:
		if not old_token.is_empty():
			cur_tokens[same_idx] = old_token
			cur_tokens[slot_idx] = new_token
		else:
			cur_tokens.remove_at(same_idx)
			if slot_idx >= cur_tokens.size():
				cur_tokens.append(new_token)
			else:
				cur_tokens.insert(slot_idx, new_token)
		set_action_tokens(action_name, cur_tokens)
		return {"ok": true, "message": "已调整主/副键顺序为 [%s]" % new_label, "changed": true}

	# 检查是否与其他可改键动作冲突：优先移除对方冗余键，若对方仅剩单键则与其互换旧键
	var conflict_msg := ""
	for def in get_action_defs():
		var other_action := str(def["action"])
		if other_action == action_name:
			continue
		var other_tokens := get_action_tokens(other_action)
		var c_idx := other_tokens.find(new_token)
		if c_idx >= 0:
			var other_label := str(def["label"])
			if other_tokens.size() > 1:
				other_tokens.remove_at(c_idx)
				set_action_tokens(other_action, other_tokens)
				conflict_msg = "（已从「%s」解除冲突）" % other_label
			elif not old_token.is_empty():
				other_tokens[c_idx] = old_token
				set_action_tokens(other_action, other_tokens)
				conflict_msg = "（已与「%s」互换按键）" % other_label
			else:
				# 目标槽位原本为空且冲突动作仅单键：从当前动作主键借调或恢复对方默认首键
				var fallback_tok := cur_tokens[0] if not cur_tokens.is_empty() else ""
				if not fallback_tok.is_empty() and fallback_tok != new_token:
					other_tokens[c_idx] = fallback_tok
					set_action_tokens(other_action, other_tokens)
					conflict_msg = "（已与「%s」互换按键）" % other_label
				else:
					return {"ok": false, "message": "按键 [%s] 是「%s」的唯一按键，无法直接清空" % [new_label, other_label]}

	# 写入目标动作的新槽位
	if slot_idx < cur_tokens.size():
		cur_tokens[slot_idx] = new_token
	else:
		cur_tokens.append(new_token)
	set_action_tokens(action_name, cur_tokens)
	return {"ok": true, "message": "已绑定 [%s]%s" % [new_label, conflict_msg], "changed": true}


static func clear_secondary_slot(action_name: String) -> Dictionary:
	if not is_rebindable(action_name):
		return {"ok": false, "message": "该操作不支持改键"}
	var cur_tokens := get_action_tokens(action_name)
	if cur_tokens.size() <= 1:
		return {"ok": false, "message": "至少需保留 1 个有效按键"}
	cur_tokens.remove_at(1)
	set_action_tokens(action_name, cur_tokens)
	return {"ok": true, "message": "已清除副键", "changed": true}


static func reset_all_to_defaults() -> void:
	for def in get_action_defs():
		var action_name := str(def["action"])
		var defaults: Array[String] = []
		for raw_tok in (def["defaults"] as Array):
			defaults.append(str(raw_tok))
		set_action_tokens(action_name, defaults)


static func save_to_config(cfg: ConfigFile) -> void:
	if cfg == null:
		return
	for def in get_action_defs():
		var action_name := str(def["action"])
		var toks := get_action_tokens(action_name)
		cfg.set_value(CONFIG_SECTION_KEYBINDS, action_name, ",".join(toks))


static func load_from_config(cfg: ConfigFile) -> void:
	if cfg == null or not cfg.has_section(CONFIG_SECTION_KEYBINDS):
		return
	for def in get_action_defs():
		var action_name := str(def["action"])
		if not cfg.has_section_key(CONFIG_SECTION_KEYBINDS, action_name):
			continue
		var raw := str(cfg.get_value(CONFIG_SECTION_KEYBINDS, action_name, ""))
		var parsed: Array[String] = []
		for part in raw.split(",", false):
			var tok := part.strip_edges()
			if deserialize_event(tok) != null and tok not in parsed:
				parsed.append(tok)
		if not parsed.is_empty():
			set_action_tokens(action_name, parsed)
