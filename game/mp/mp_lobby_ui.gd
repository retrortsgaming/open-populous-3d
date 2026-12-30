extends Control

# Multiplayer Lobby & In-Game Status UI for OpenPopulous3D.
# Styled to match the game's dark teal, brass, honey-gold and stone palette.

const MpEnet = preload("res://mp/mp_enet.gd")
const MpWebRtc = preload("res://mp/mp_webrtc.gd")

const C_BG = Color("051217e8")
const C_CARD = Color("0a1e26f6")
const C_PANEL = Color("0e2832eb")
const C_BRASS = Color("bd874b")
const C_HONEY = Color("f1c676")
const C_PALE = Color("fff1d2")
const C_MUTED = Color("9fb8b2")
const C_BLUE = Color("6697fc")
const C_RED = Color("ff7a63")
const C_JADE = Color("80e3c9")
const C_AMBER = Color("ffce69")

var g
var _open: bool = false
var _transport_tab: int = 0 # 0 = LAN/ENet, 1 = Online Room, 2 = Direct P2P Code

# Lobby widgets
var _backdrop: ColorRect
var _card: PanelContainer
var _name_input: LineEdit
var _countdown_banner: PanelContainer
var _countdown_label: Label
var _tab_btns: Array = []
var _tab_pages: Array = []

# ENet inputs
var _enet_host_port: LineEdit
var _enet_join_ip: LineEdit
var _enet_join_port: LineEdit

# Online Room inputs
var _room_url: LineEdit
var _room_code: LineEdit
var _room_note: Label

# Manual P2P inputs
var _p2p_my_code: TextEdit
var _p2p_peer_code: TextEdit

# Match settings widgets
var _mode_twin_btn: Button
var _mode_long_btn: Button
var _seed_input: LineEdit
var _seed_rand_btn: Button
var _delay_spin: SpinBox
var _auto_delay_chk: CheckBox
var _swap_btn: Button
var _blue_label: Label
var _red_label: Label
var _lobby_chat_log: RichTextLabel
var _lobby_chat_input: LineEdit
var _status_label: Label
var _ready_btn: Button
var _start_btn: Button
var _disconnect_btn: Button

# In-game MP HUD bar & chat
var _hud_bar: PanelContainer
var _hud_tribe: Label
var _hud_ping: Label
var _hud_sync: Label
var _hud_chat_btn: Button
var _hud_resync_btn: Button
var _hud_pause_btn: Button
var _hud_leave_btn: Button
var _game_chat_box: PanelContainer
var _game_chat_log: RichTextLabel
var _game_chat_input: LineEdit
var _chat_open: bool = false
var _rematch_bar: PanelContainer
var _disconnect_banner: PanelContainer
var _disconnect_msg: Label

func _init(game) -> void:
	g = game
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _ready() -> void:
	_build_lobby()
	_build_hud_bar()
	if g and g.mp_session:
		g.mp_session.lobby_updated.connect(_refresh_lobby)
		g.mp_session.status_updated.connect(_on_status_updated)
		g.mp_session.match_started.connect(_on_match_started)
		g.mp_session.match_ended.connect(_on_match_ended)
		g.mp_session.manual_token_updated.connect(_on_manual_token)
		g.mp_session.chat_received.connect(_on_chat_received)
	_backdrop.visible = false
	_hud_bar.visible = false
	_game_chat_box.visible = false
	_rematch_bar.visible = false
	_disconnect_banner.visible = false

func is_open() -> bool:
	return _open

func is_chat_focused() -> bool:
	return _chat_open and _game_chat_input != null and _game_chat_input.visible

func toggle_game_chat() -> void:
	if !g or !g.mp_active or g.state != "play":
		return
	_chat_open = !_chat_open
	_game_chat_input.visible = _chat_open
	_game_chat_box.visible = _chat_open or _has_recent_chat()
	if _chat_open:
		_game_chat_input.grab_focus()
	else:
		_game_chat_input.release_focus()

func open_lobby() -> void:
	_open = true
	_backdrop.visible = true
	_disconnect_banner.visible = false
	_refresh_lobby()

func close_lobby() -> void:
	_open = false
	_backdrop.visible = false

# --- Styling Helpers ---------------------------------------------------------

func _make_box(bg: Color, border: Color = C_BRASS, bw: int = 1, radius: int = 6, pad: int = 12) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	return sb

func _style_button(btn: Button, accent: Color = C_BRASS) -> void:
	btn.add_theme_stylebox_override("normal", _make_box(Color("12313c"), accent, 1, 5, 8))
	btn.add_theme_stylebox_override("hover", _make_box(Color("1a4352"), C_HONEY, 2, 5, 8))
	btn.add_theme_stylebox_override("pressed", _make_box(Color("0d242d"), C_HONEY, 2, 5, 8))
	btn.add_theme_stylebox_override("disabled", _make_box(Color("0b1d24"), Color("39525a"), 1, 5, 8))
	btn.add_theme_color_override("font_color", C_PALE)
	btn.add_theme_color_override("font_hover_color", C_HONEY)
	btn.add_theme_color_override("font_disabled_color", Color("677d82"))

func _style_input(ctrl: Control) -> void:
	ctrl.add_theme_stylebox_override("normal", _make_box(Color("08181f"), Color("496b75"), 1, 4, 6))
	ctrl.add_theme_stylebox_override("focus", _make_box(Color("0a2029"), C_HONEY, 1, 4, 6))
	ctrl.add_theme_color_override("font_color", C_PALE)

func _make_label(text: String, size_px: int = 15, col: Color = C_PALE) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", size_px)
	lbl.add_theme_color_override("font_color", col)
	return lbl

# --- Build Lobby UI ----------------------------------------------------------

func _build_lobby() -> void:
	_backdrop = ColorRect.new()
	_backdrop.color = C_BG
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.add_child(center)

	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(780, 560)
	_card.add_theme_stylebox_override("panel", _make_box(C_CARD, C_BRASS, 2, 10, 22))
	center.add_child(_card)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	_card.add_child(root)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	root.add_child(header)
	var title := _make_label("MULTIPLAYER  —  VERSUS", 24, C_HONEY)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(_make_label("Name:", 13, C_MUTED))
	_name_input = LineEdit.new()
	_name_input.custom_minimum_size = Vector2(140, 32)
	_name_input.max_length = 20
	_name_input.text = g.mp_session.local_name if g and g.mp_session else "Navigator"
	_style_input(_name_input)
	_name_input.text_submitted.connect(func(t): if g and g.mp_session: g.mp_session.set_player_name(t))
	_name_input.focus_exited.connect(func(): if g and g.mp_session: g.mp_session.set_player_name(_name_input.text))
	header.add_child(_name_input)
	var close_btn := Button.new()
	close_btn.text = "Close (Esc)"
	_style_button(close_btn)
	close_btn.pressed.connect(close_lobby)
	header.add_child(close_btn)

	# 3-2-1 Countdown banner (hidden until starting)
	_countdown_banner = PanelContainer.new()
	_countdown_banner.add_theme_stylebox_override("panel", _make_box(Color("2a200ce8"), C_HONEY, 2, 6, 8))
	_countdown_banner.visible = false
	root.add_child(_countdown_banner)
	var cd_row := HBoxContainer.new()
	cd_row.add_theme_constant_override("separation", 10)
	_countdown_banner.add_child(cd_row)
	_countdown_label = _make_label("Starting match in 3...", 17, C_HONEY)
	_countdown_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cd_row.add_child(_countdown_label)
	var cd_cancel := Button.new()
	cd_cancel.text = "Cancel"
	_style_button(cd_cancel, C_RED)
	cd_cancel.pressed.connect(func(): if g and g.mp_session: g.mp_session.cancel_countdown())
	cd_row.add_child(cd_cancel)

	# Transport selector tabs
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	root.add_child(tab_row)
	var tab_names := ["LAN / Direct IP (ENet)", "Online Room (WebRTC / Relay)", "Direct P2P Code (No Server)"]
	for i in tab_names.size():
		var tb := Button.new()
		tb.text = tab_names[i]
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_button(tb)
		tb.pressed.connect(func(): _select_tab(i))
		tab_row.add_child(tb)
		_tab_btns.append(tb)

	# Main split: Connection (left) + Match Lobby (right)
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 16)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(split)

	var conn_panel := PanelContainer.new()
	conn_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	conn_panel.add_theme_stylebox_override("panel", _make_box(C_PANEL, Color("44646e"), 1, 6, 14))
	split.add_child(conn_panel)

	var conn_stack := VBoxContainer.new()
	conn_stack.add_theme_constant_override("separation", 10)
	conn_panel.add_child(conn_stack)
	_build_enet_page(conn_stack)
	_build_room_page(conn_stack)
	_build_p2p_page(conn_stack)

	var match_panel := PanelContainer.new()
	match_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	match_panel.add_theme_stylebox_override("panel", _make_box(C_PANEL, Color("44646e"), 1, 6, 14))
	split.add_child(match_panel)
	_build_match_panel(match_panel)

	# Status + Footer
	var sep := HSeparator.new()
	root.add_child(sep)

	_status_label = _make_label("Status: Not connected", 14, C_MUTED)
	root.add_child(_status_label)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	root.add_child(footer)

	_disconnect_btn = Button.new()
	_disconnect_btn.text = "Disconnect"
	_style_button(_disconnect_btn, C_RED)
	_disconnect_btn.pressed.connect(func(): if g.mp_session: g.mp_session.disconnect_session())
	footer.add_child(_disconnect_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)

	_ready_btn = Button.new()
	_ready_btn.text = "Ready"
	_ready_btn.custom_minimum_size = Vector2(140, 38)
	_style_button(_ready_btn, C_JADE)
	_ready_btn.pressed.connect(func(): if g.mp_session: g.mp_session.toggle_ready())
	footer.add_child(_ready_btn)

	_start_btn = Button.new()
	_start_btn.text = "Start Match"
	_start_btn.custom_minimum_size = Vector2(160, 38)
	_style_button(_start_btn, C_HONEY)
	_start_btn.pressed.connect(func(): if g.mp_session: g.mp_session.host_start_match())
	footer.add_child(_start_btn)

	_select_tab(0)

func _build_enet_page(parent: Control) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)
	_tab_pages.append(box)

	box.add_child(_make_label("Host on LAN / Localhost", 16, C_HONEY))
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	box.add_child(hrow)
	hrow.add_child(_make_label("UDP Port:", 14, C_MUTED))
	_enet_host_port = LineEdit.new()
	_enet_host_port.text = str(g.mp_session.last_port if g and g.mp_session else MpEnet.DEFAULT_PORT)
	_enet_host_port.custom_minimum_size = Vector2(90, 32)
	_style_input(_enet_host_port)
	hrow.add_child(_enet_host_port)
	var host_btn := Button.new()
	host_btn.text = "Host Game"
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(host_btn, C_HONEY)
	host_btn.pressed.connect(func():
		var port := clampi(_enet_host_port.text.to_int(), 1024, 65535)
		if g.mp_session: g.mp_session.host_enet(port)
	)
	hrow.add_child(host_btn)

	box.add_child(HSeparator.new())
	box.add_child(_make_label("Join by IP Address", 16, C_HONEY))
	var jrow := HBoxContainer.new()
	jrow.add_theme_constant_override("separation", 8)
	box.add_child(jrow)
	_enet_join_ip = LineEdit.new()
	_enet_join_ip.text = g.mp_session.last_ip if g and g.mp_session else "127.0.0.1"
	_enet_join_ip.placeholder_text = "Host IP (e.g. 192.168.1.10)"
	_enet_join_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_input(_enet_join_ip)
	jrow.add_child(_enet_join_ip)
	_enet_join_port = LineEdit.new()
	_enet_join_port.text = str(g.mp_session.last_port if g and g.mp_session else MpEnet.DEFAULT_PORT)
	_enet_join_port.custom_minimum_size = Vector2(80, 32)
	_style_input(_enet_join_port)
	jrow.add_child(_enet_join_port)

	var join_btn := Button.new()
	join_btn.text = "Join Game"
	_style_button(join_btn, C_JADE)
	join_btn.pressed.connect(func():
		var port := clampi(_enet_join_port.text.to_int(), 1024, 65535)
		if g.mp_session: g.mp_session.join_enet(_enet_join_ip.text, port)
	)
	box.add_child(join_btn)

	var tip := _make_label("Tip: Works with 127.0.0.1 (two windows), LAN, or ZeroTier/Tailscale.", 12, C_MUTED)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(tip)

func _build_room_page(parent: Control) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	parent.add_child(box)
	_tab_pages.append(box)

	box.add_child(_make_label("Online Room (Signaling / Relay)", 16, C_HONEY))
	box.add_child(_make_label("Server URL (ws:// or wss://):", 13, C_MUTED))
	_room_url = LineEdit.new()
	_room_url.text = g.mp_session.last_signaling_url if g and g.mp_session else MpWebRtc.DEFAULT_SIGNALING_URL
	_style_input(_room_url)
	box.add_child(_room_url)

	box.add_child(_make_label("Room Code (e.g. ABCD):", 13, C_MUTED))
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 8)
	box.add_child(crow)
	_room_code = LineEdit.new()
	_room_code.text = MpWebRtc.generate_room_code()
	_room_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_input(_room_code)
	crow.add_child(_room_code)
	var gen_btn := Button.new()
	gen_btn.text = "New Code"
	_style_button(gen_btn)
	gen_btn.pressed.connect(func(): _room_code.text = MpWebRtc.generate_room_code())
	crow.add_child(gen_btn)

	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 8)
	box.add_child(brow)
	var create_btn := Button.new()
	create_btn.text = "Create Room"
	create_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(create_btn, C_HONEY)
	create_btn.pressed.connect(func():
		if g.mp_session: g.mp_session.host_online_room(_room_url.text, _room_code.text)
	)
	brow.add_child(create_btn)

	var join_btn := Button.new()
	join_btn.text = "Join Room"
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(join_btn, C_JADE)
	join_btn.pressed.connect(func():
		if g.mp_session: g.mp_session.join_online_room(_room_url.text, _room_code.text)
	)
	brow.add_child(join_btn)

	_room_note = _make_label("Run 'node server/signaling/server.mjs' or point to your deployed Worker.", 12, C_MUTED)
	_room_note.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(_room_note)

func _build_p2p_page(parent: Control) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	parent.add_child(box)
	_tab_pages.append(box)

	box.add_child(_make_label("Serverless WebRTC P2P Code", 16, C_HONEY))
	var host_p2p := Button.new()
	host_p2p.text = "1. Host: Create Invite Code"
	_style_button(host_p2p, C_HONEY)
	host_p2p.pressed.connect(func(): if g.mp_session: g.mp_session.host_manual_p2p())
	box.add_child(host_p2p)

	_p2p_my_code = TextEdit.new()
	_p2p_my_code.custom_minimum_size = Vector2(0, 56)
	_p2p_my_code.placeholder_text = "Your generated OP3D-... code appears here"
	_p2p_my_code.editable = false
	_style_input(_p2p_my_code)
	box.add_child(_p2p_my_code)

	var copy_btn := Button.new()
	copy_btn.text = "Copy My Code"
	_style_button(copy_btn)
	copy_btn.pressed.connect(func(): DisplayServer.clipboard_set(_p2p_my_code.text))
	box.add_child(copy_btn)

	_p2p_peer_code = TextEdit.new()
	_p2p_peer_code.custom_minimum_size = Vector2(0, 56)
	_p2p_peer_code.placeholder_text = "Paste opponent's OP3D-... code here"
	_style_input(_p2p_peer_code)
	box.add_child(_p2p_peer_code)

	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 8)
	box.add_child(prow)
	var join_p2p := Button.new()
	join_p2p.text = "Guest: Join Code"
	join_p2p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(join_p2p, C_JADE)
	join_p2p.pressed.connect(func(): if g.mp_session: g.mp_session.join_manual_p2p(_p2p_peer_code.text))
	prow.add_child(join_p2p)

	var accept_p2p := Button.new()
	accept_p2p.text = "Host: Accept Answer"
	accept_p2p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(accept_p2p, C_HONEY)
	accept_p2p.pressed.connect(func(): if g.mp_session: g.mp_session.accept_manual_answer(_p2p_peer_code.text))
	prow.add_child(accept_p2p)

func _build_match_panel(parent: Control) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	parent.add_child(box)

	box.add_child(_make_label("Match Setup", 16, C_HONEY))

	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 8)
	box.add_child(mrow)
	_mode_twin_btn = Button.new()
	_mode_twin_btn.text = "The Twin Gates"
	_mode_twin_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_mode_twin_btn)
	_mode_twin_btn.pressed.connect(func(): if g.mp_session: g.mp_session.set_mode("twin"))
	mrow.add_child(_mode_twin_btn)

	_mode_long_btn = Button.new()
	_mode_long_btn.text = "The Long Tide"
	_mode_long_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_mode_long_btn)
	_mode_long_btn.pressed.connect(func(): if g.mp_session: g.mp_session.set_mode("long"))
	mrow.add_child(_mode_long_btn)

	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 8)
	box.add_child(srow)
	srow.add_child(_make_label("Map Seed:", 14, C_MUTED))
	_seed_input = LineEdit.new()
	_seed_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_input(_seed_input)
	_seed_input.text_submitted.connect(func(t): if g.mp_session: g.mp_session.set_seed(t.to_int()))
	srow.add_child(_seed_input)
	_seed_rand_btn = Button.new()
	_seed_rand_btn.text = "Random"
	_style_button(_seed_rand_btn)
	_seed_rand_btn.pressed.connect(func(): if g.mp_session: g.mp_session.randomize_seed())
	srow.add_child(_seed_rand_btn)

	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 8)
	box.add_child(drow)
	drow.add_child(_make_label("Delay:", 13, C_MUTED))
	_delay_spin = SpinBox.new()
	_delay_spin.min_value = 2
	_delay_spin.max_value = 12
	_delay_spin.value = 4
	_delay_spin.value_changed.connect(func(v): if g.mp_session: g.mp_session.set_input_delay(int(v)))
	drow.add_child(_delay_spin)
	_auto_delay_chk = CheckBox.new()
	_auto_delay_chk.text = "Auto"
	_auto_delay_chk.button_pressed = true
	_auto_delay_chk.toggled.connect(func(on): if g.mp_session: g.mp_session.set_auto_delay(on))
	drow.add_child(_auto_delay_chk)

	box.add_child(HSeparator.new())
	var trow := HBoxContainer.new()
	box.add_child(trow)
	var t_lbl := _make_label("Tribes", 16, C_HONEY)
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	trow.add_child(t_lbl)
	_swap_btn = Button.new()
	_swap_btn.text = "Swap Sides"
	_style_button(_swap_btn)
	_swap_btn.pressed.connect(func(): if g.mp_session: g.mp_session.swap_teams())
	trow.add_child(_swap_btn)

	var blue_box := PanelContainer.new()
	blue_box.add_theme_stylebox_override("panel", _make_box(Color("0b2235"), C_BLUE, 1, 5, 8))
	box.add_child(blue_box)
	_blue_label = _make_label("Blue Tribe (Team 0): Waiting...", 14, C_BLUE)
	blue_box.add_child(_blue_label)

	var red_box := PanelContainer.new()
	red_box.add_theme_stylebox_override("panel", _make_box(Color("2b1414"), C_RED, 1, 5, 8))
	box.add_child(red_box)
	_red_label = _make_label("Red Tribe (Team 1): Waiting...", 14, C_RED)
	red_box.add_child(_red_label)

	# Lobby chat
	_lobby_chat_log = RichTextLabel.new()
	_lobby_chat_log.bbcode_enabled = true
	_lobby_chat_log.scroll_following = true
	_lobby_chat_log.custom_minimum_size = Vector2(0, 74)
	_lobby_chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lobby_chat_log.add_theme_stylebox_override("normal", _make_box(Color("07151c"), Color("355159"), 1, 4, 6))
	box.add_child(_lobby_chat_log)

	var chat_row := HBoxContainer.new()
	chat_row.add_theme_constant_override("separation", 6)
	box.add_child(chat_row)
	_lobby_chat_input = LineEdit.new()
	_lobby_chat_input.placeholder_text = "Lobby chat..."
	_lobby_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_input(_lobby_chat_input)
	_lobby_chat_input.text_submitted.connect(_submit_lobby_chat)
	chat_row.add_child(_lobby_chat_input)
	var send_btn := Button.new()
	send_btn.text = "Send"
	_style_button(send_btn)
	send_btn.pressed.connect(func(): _submit_lobby_chat(_lobby_chat_input.text))
	chat_row.add_child(send_btn)

# --- Build In-Game MP Status Bar ---------------------------------------------

func _build_hud_bar() -> void:
	_hud_bar = PanelContainer.new()
	_hud_bar.add_theme_stylebox_override("panel", _make_box(Color("071820dc"), C_BRASS, 1, 6, 8))
	_hud_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_hud_bar.offset_left = -575
	_hud_bar.offset_right = -14
	_hud_bar.offset_top = 12
	_hud_bar.offset_bottom = 52
	add_child(_hud_bar)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_hud_bar.add_child(row)

	_hud_tribe = _make_label("BLUE TRIBE", 14, C_BLUE)
	row.add_child(_hud_tribe)
	_hud_ping = _make_label("Ping: -- ms", 13, C_PALE)
	row.add_child(_hud_ping)
	_hud_sync = _make_label("Synced", 13, C_JADE)
	_hud_sync.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_hud_sync)

	_hud_chat_btn = Button.new()
	_hud_chat_btn.text = "Chat"
	_style_button(_hud_chat_btn)
	_hud_chat_btn.pressed.connect(toggle_game_chat)
	row.add_child(_hud_chat_btn)

	_hud_resync_btn = Button.new()
	_hud_resync_btn.text = "Resync"
	_style_button(_hud_resync_btn, C_AMBER)
	_hud_resync_btn.pressed.connect(func(): if g.mp_session: g.mp_session.retry_resync())
	row.add_child(_hud_resync_btn)

	_hud_pause_btn = Button.new()
	_hud_pause_btn.text = "Pause"
	_style_button(_hud_pause_btn)
	_hud_pause_btn.pressed.connect(func(): if g.mp_session: g.mp_session.request_toggle_pause())
	row.add_child(_hud_pause_btn)

	_hud_leave_btn = Button.new()
	_hud_leave_btn.text = "Leave"
	_style_button(_hud_leave_btn, C_RED)
	_hud_leave_btn.pressed.connect(func(): if g: g.mp_leave_match())
	row.add_child(_hud_leave_btn)

	# In-game chat overlay (bottom-left beside sidebar)
	_game_chat_box = PanelContainer.new()
	_game_chat_box.add_theme_stylebox_override("panel", _make_box(Color("06141bc8"), Color("496b75"), 1, 6, 8))
	_game_chat_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_game_chat_box.offset_left = 246
	_game_chat_box.offset_right = 590
	_game_chat_box.offset_top = -170
	_game_chat_box.offset_bottom = -16
	add_child(_game_chat_box)
	var gc_col := VBoxContainer.new()
	gc_col.add_theme_constant_override("separation", 6)
	_game_chat_box.add_child(gc_col)
	_game_chat_log = RichTextLabel.new()
	_game_chat_log.bbcode_enabled = true
	_game_chat_log.scroll_following = true
	_game_chat_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	gc_col.add_child(_game_chat_log)
	_game_chat_input = LineEdit.new()
	_game_chat_input.placeholder_text = "Type message and press Enter..."
	_game_chat_input.visible = false
	_style_input(_game_chat_input)
	_game_chat_input.text_submitted.connect(_submit_game_chat)
	gc_col.add_child(_game_chat_input)

	# Post-match Rematch bar
	_rematch_bar = PanelContainer.new()
	_rematch_bar.add_theme_stylebox_override("panel", _make_box(Color("081b23ec"), C_HONEY, 2, 8, 12))
	_rematch_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_rematch_bar.offset_left = -360
	_rematch_bar.offset_right = -20
	_rematch_bar.offset_top = 20
	_rematch_bar.offset_bottom = 82
	add_child(_rematch_bar)
	var rrow := HBoxContainer.new()
	rrow.add_theme_constant_override("separation", 10)
	_rematch_bar.add_child(rrow)
	var rematch_btn := Button.new()
	rematch_btn.text = "Rematch (Lobby)"
	rematch_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(rematch_btn, C_JADE)
	rematch_btn.pressed.connect(func(): if g.mp_session: g.mp_session.request_rematch())
	rrow.add_child(rematch_btn)
	var exit_mp_btn := Button.new()
	exit_mp_btn.text = "Disconnect"
	_style_button(exit_mp_btn, C_RED)
	exit_mp_btn.pressed.connect(func(): if g: g.mp_leave_match())
	rrow.add_child(exit_mp_btn)

	_disconnect_banner = PanelContainer.new()
	_disconnect_banner.add_theme_stylebox_override("panel", _make_box(Color("1a0d10f2"), C_RED, 2, 8, 18))
	_disconnect_banner.set_anchors_preset(Control.PRESET_CENTER)
	_disconnect_banner.offset_left = -220
	_disconnect_banner.offset_right = 220
	_disconnect_banner.offset_top = -70
	_disconnect_banner.offset_bottom = 70
	add_child(_disconnect_banner)

	var dbox := VBoxContainer.new()
	dbox.add_theme_constant_override("separation", 12)
	dbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_disconnect_banner.add_child(dbox)
	_disconnect_msg = _make_label("Opponent disconnected.", 18, C_PALE)
	_disconnect_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dbox.add_child(_disconnect_msg)
	var ret_btn := Button.new()
	ret_btn.text = "Return to Title"
	_style_button(ret_btn, C_HONEY)
	ret_btn.pressed.connect(func():
		_disconnect_banner.visible = false
		if g: g.mp_leave_match()
	)
	dbox.add_child(ret_btn)

# --- State Updates -----------------------------------------------------------

func _select_tab(idx: int) -> void:
	_transport_tab = idx
	for i in _tab_pages.size():
		_tab_pages[i].visible = (i == idx)
		_style_button(_tab_btns[i], C_HONEY if i == idx else Color("44646e"))

func _on_status_updated(_state: String, _detail: String) -> void:
	_refresh_lobby()

func _on_manual_token(token: String) -> void:
	_p2p_my_code.text = token

func _on_match_started() -> void:
	close_lobby()
	_chat_open = false
	_game_chat_input.visible = false
	_rematch_bar.visible = false
	_disconnect_banner.visible = false

func _on_match_ended(reason: String) -> void:
	_disconnect_msg.text = reason
	_disconnect_banner.visible = true

func _submit_lobby_chat(txt: String) -> void:
	if g and g.mp_session:
		g.mp_session.send_chat(txt)
	_lobby_chat_input.text = ""

func _submit_game_chat(txt: String) -> void:
	if g and g.mp_session and txt.strip_edges() != "":
		g.mp_session.send_chat(txt)
	_game_chat_input.text = ""
	_chat_open = false
	_game_chat_input.visible = false
	_game_chat_input.release_focus()

func _on_chat_received(team: int, sender: String, text: String) -> void:
	var hex := "#6697fc" if team == 0 else "#ff7a63"
	var safe_sender := sender.replace("[", "[lb]")
	var line := "[color=%s][b]%s:[/b][/color] %s\n" % [hex, safe_sender, text.replace("[", "[lb]")]
	if _lobby_chat_log:
		_lobby_chat_log.append_text(line)
	if _game_chat_log:
		_game_chat_log.append_text(line)

func _has_recent_chat() -> bool:
	if !g or !g.mp_session or g.mp_session.chat_history.is_empty():
		return false
	var last: Dictionary = g.mp_session.chat_history[-1]
	return Time.get_ticks_msec() - int(last.get("ts", 0)) < 12000

func _refresh_lobby() -> void:
	if !g or !g.mp_session:
		return
	var s = g.mp_session
	var connected: bool = s.is_connected_peer()
	var host: bool = s.is_host()
	var transport_label: String = s.transport.get_transport_name() if s.transport else "None"
	_status_label.text = "[%s]  %s" % [transport_label, s.status_text]
	_status_label.add_theme_color_override("font_color", C_JADE if connected else (C_RED if s.status_kind == "error" else C_AMBER))

	_style_button(_mode_twin_btn, C_HONEY if s.mode == "twin" else Color("44646e"))
	_style_button(_mode_long_btn, C_HONEY if s.mode == "long" else Color("44646e"))
	_mode_twin_btn.disabled = !host
	_mode_long_btn.disabled = !host
	_seed_input.text = str(s.match_seed)
	_seed_input.editable = host
	_seed_rand_btn.disabled = !host
	_delay_spin.value = s.input_delay
	_delay_spin.editable = host
	_auto_delay_chk.set_pressed_no_signal(s.auto_delay)
	_auto_delay_chk.disabled = !host
	_swap_btn.disabled = !host

	var me_team: int = s.get_local_team()
	var my_nick: String = s.local_name if s.local_name != "" else "You"
	var peer_nick: String = s.remote_name if s.remote_name != "" else "Opponent"
	var host_str := "%s (Host)" % (my_nick if host else (peer_nick if connected else "Waiting..."))
	var guest_str := ("%s (Guest)" % peer_nick if connected else "Waiting for opponent...") if host else ("%s (Guest)" % my_nick)
	var host_rdy := (" [READY]" if (s.local_ready if host else s.remote_ready) else "")
	var guest_rdy := (" [READY]" if (s.remote_ready if host else s.local_ready) else "")

	var blue_who := (host_str + host_rdy) if s.host_team == 0 else (guest_str + guest_rdy)
	var red_who := (host_str + host_rdy) if s.host_team == 1 else (guest_str + guest_rdy)
	if s.transport == null:
		blue_who = "Not connected"
		red_who = "Not connected"
	_blue_label.text = "Blue Tribe (Team 0):  " + blue_who
	_red_label.text = "Red Tribe (Team 1):   " + red_who

	_countdown_banner.visible = s.countdown_left > 0
	if s.countdown_left > 0:
		_countdown_label.text = "Starting match in %d..." % s.countdown_left

	_ready_btn.disabled = !connected
	_ready_btn.text = "Unready" if s.local_ready else ("Ready (%s)" % ("Blue" if me_team == 0 else "Red"))
	_start_btn.visible = host
	_start_btn.disabled = !s.can_start_match()
	_start_btn.text = "Starting (%d)..." % s.countdown_left if s.countdown_left > 0 else "Start Match"
	_disconnect_btn.disabled = s.transport == null

func _process(_dt: float) -> void:
	if !g or !g.mp_session:
		return
	var s = g.mp_session
	var show_bar: bool = g.mp_active and g.state == "play"
	_hud_bar.visible = show_bar
	_rematch_bar.visible = g.mp_active and g.state in ["won", "lost"] and s.is_connected_peer()
	_game_chat_box.visible = show_bar and (_chat_open or _has_recent_chat())
	if !show_bar:
		return
	_hud_tribe.text = "BLUE TRIBE" if g.local_team == 0 else "RED TRIBE"
	_hud_tribe.add_theme_color_override("font_color", C_BLUE if g.local_team == 0 else C_RED)
	_hud_ping.text = "%dms / %dt" % [s.ping_ms, s.input_delay]
	_hud_resync_btn.visible = s.is_host() or s.resync_failed
	_hud_resync_btn.disabled = s.resyncing
	_hud_resync_btn.text = "Retry Resync" if s.resync_failed else "Resync"
	if s.opponent_disconnected:
		_hud_sync.text = "Waiting reconnect..."
		_hud_sync.add_theme_color_override("font_color", C_AMBER)
	elif s.resync_failed:
		_hud_sync.text = "RESYNC FAILED"
		_hud_sync.add_theme_color_override("font_color", C_RED)
	elif s.resyncing:
		_hud_sync.text = "Resyncing..."
		_hud_sync.add_theme_color_override("font_color", C_AMBER)
	elif s._synced_paused:
		_hud_sync.text = "PAUSED"
		_hud_sync.add_theme_color_override("font_color", C_AMBER)
		_hud_pause_btn.text = "Resume"
	elif s.lockstep.desync_count > 0:
		var subs := ",".join(s.lockstep.last_desync_subsystems)
		_hud_sync.text = "Desync (%d%s)" % [s.lockstep.desync_count, (":" + subs) if subs != "" else ""]
		_hud_sync.add_theme_color_override("font_color", C_RED)
		_hud_pause_btn.text = "Pause"
	elif s.lockstep.waiting_for_peer:
		_hud_sync.text = "Waiting (%dms)" % s.lockstep.wait_ms
		_hud_sync.add_theme_color_override("font_color", C_AMBER)
		_hud_pause_btn.text = "Pause"
	else:
		_hud_sync.text = "Synced"
		_hud_sync.add_theme_color_override("font_color", C_JADE)
		_hud_pause_btn.text = "Pause"
