extends Node

# Android-only input and keyboard adaptation.
# Desktop, Linux and Web builds are unaffected.

const LONG_PRESS_SECONDS := 0.55
const NODE_DRAG_CANCEL_DISTANCE := 18.0
const DOUBLE_TAP_SECONDS := 0.34
const DOUBLE_TAP_DISTANCE := 56.0
const TAP_MOVE_DISTANCE := 24.0
const KEYBOARD_MARGIN := 56.0
const KEYBOARD_MOVE_SPEED := 1800.0
const ANDROID_BASE_DPI := 160.0
const ANDROID_UI_SCALE_MIN := 1.0
const ANDROID_UI_SCALE_MAX := 1.6
const ANDROID_GRAPH_TOOL_SIZE := 64.0
const ANDROID_GRAPH_BUTTON_SIZE := ANDROID_GRAPH_TOOL_SIZE * 0.85
const ANDROID_GRAPH_NUMBER_HEIGHT := ANDROID_GRAPH_TOOL_SIZE * 0.90
const ANDROID_GRAPH_NUMBER_WIDTH_SCALE := 0.75
const ANDROID_GRAPH_ZOOM_LABEL_SHIFT := 18.0
const ANDROID_GRAPH_TOOL_FONT_SIZE := 22
const ANDROID_GRAPH_NUMBER_FONT_SIZE := 30
const ANDROID_GRAPH_TOOL_ICON_SIZE := 34
const ANDROID_TOP_ACTION_SCALE := 1.5
const ANDROID_HISTORY_BUTTON_WIDTH := 48.0
const ANDROID_HISTORY_BUTTON_GAP := 12
const ANDROID_BOTTOM_ACTION_SIZE := Vector2(64.0, 48.0)
const ANDROID_SCENE_TITLE_STRETCH := 0.65
const ANDROID_QUERY_FONT_SIZE := 22
const ANDROID_PROJECT_TITLE_FONT_SIZE := 22
const ANDROID_SCENE_TITLE_FONT_SIZE := 26
const ANDROID_INSPECTOR_BLOCKER_FONT_SIZE := 22
const TOUCH_TOOLS_FONT_SIZE := 22
const TOUCH_TOOLS_BUTTON_HEIGHT := 56.0
const TOUCH_TOOLS_BOTTOM_GAP := 12.0
const BACK_DEBOUNCE_MS := 250
const BACK_EXIT_WINDOW_MS := 2000
const KEY_PAN_STEP := 96.0
const BLOCKING_PANELS_BACK_ORDER := [
	"notification",
	"about",
	"authors",
	"preferences",
	"new_project_prompt",
	"console",
]
# Tool id, English msgid (translated through tr()), needs a selection.
const TOUCH_TOOL_SPECS := [
	["delete", "Delete", true],
	["copy", "Copy", true],
	["cut", "Cut", true],
	["paste", "Paste", false],
	["select_all", "Select All", false],
	["deselect", "Deselect", true],
	["branch", "Branch Select", true],
	["downstream", "Downstream Select", true],
	["system_copy", "System Copy", true],
	["system_paste", "System Paste", false],
]

enum BranchMode {
	OFF,
	BRANCH,
	DOWNSTREAM,
}

enum CanvasMode {
	NONE,
	PENDING,
	LONG_READY,
	PAN,
	PINCH,
}

var Main: Control
var Grid: GraphEdit
var ContextMenu: PopupPanel
var AndroidContextOverlay: Control
var AndroidContextPanel: Control
var MiniMapBox: Control
var InspectorPanel: Control
var NewDocumentPanel: Control
var AppMenuButton: MenuButton
var SaveButton: Button
var EditorPanel: Control
var InspectorToggleButton: Button
var BottomQuery: Control
var BottomPanel: Control
var QueryInput: LineEdit
var PreferencesPanel: Control

var _setup_complete := false
var _keyboard_shift := 0.0
var _keyboard_avoidance_active := false
var _keyboard_movable_panel: Control
var _keyboard_base_position := Vector2.ZERO

var _touch_points: Dictionary = {}

var _canvas_mode := CanvasMode.NONE
var _canvas_touch_index := -1
var _canvas_origin := Vector2.ZERO
var _canvas_current := Vector2.ZERO
var _canvas_start_scroll := Vector2.ZERO
var _canvas_elapsed := 0.0
var _last_empty_tap_time_ms := -1000
var _last_empty_tap_position := Vector2.ZERO
var _last_node_tap_time_ms := -1000
var _last_node_tap_position := Vector2.ZERO
var _last_node_tap_id := -1

var _node_hold_active := false
var _node_hold_index := -1
var _node_hold_node_id := -1
var _node_hold_origin := Vector2.ZERO
var _node_hold_current := Vector2.ZERO
var _node_hold_elapsed := 0.0
var _node_long_press_triggered := false
var _node_dragging := false
var _node_resizing := false
var _node_start_offset := Vector2.ZERO
var _node_start_size := Vector2.ZERO

var _pinch_start_distance := 1.0
var _pinch_start_zoom := 1.0
var _pinch_anchor_graph_position := Vector2.ZERO
var _pinch_update_pending := false
var _pinch_pan_accumulator := Vector2.ZERO
var _app_menu_touch_index := -1
var _inspector_toggle_touch_index := -1
var _control_touch_states: Dictionary = {}
var _touch_connection: Dictionary = {}
var _touch_connection_preview: Line2D
var _inspector_hidden_for_query := false
var _query_inspector_was_visible := false
var _query_focus_active := false
var _keyboard_was_visible := false
var _popup_touch_states: Dictionary = {}
var _tools_panel: PanelContainer
var _tool_buttons: Dictionary = {}
var _toast_label: Label
var _toast_tween: Tween
var _branch_mode := BranchMode.OFF
var _last_back_ms := -10000
var _last_back_exit_hint_ms := -10000


func _enter_tree() -> void:
	if OS.has_feature("android"):
		# Keep touch and mouse as independent input streams. Android gestures are
		# handled below; a connected mouse remains entirely native GraphEdit input.
		Input.set_emulate_mouse_from_touch(false)


func _ready() -> void:
	if not OS.has_feature("android"):
		queue_free()
		return

	set_process(true)
	set_process_input(true)
	call_deferred("_setup_android")


func _setup_android() -> void:
	# Autoloads start before the main scene, so wait for the scene tree.
	while Main == null or Grid == null:
		Main = get_node_or_null("/root/Main") as Control
		Grid = get_node_or_null("/root/Main/Editor/Center/Grid") as GraphEdit
		if Main == null or Grid == null:
			await get_tree().process_frame

	ContextMenu = get_node_or_null(
		"/root/Main/FloatingTools/Control/Context"
	) as PopupPanel
	AndroidContextOverlay = get_node_or_null(
		"/root/Main/Overlays/Control/AndroidContext"
	) as Control
	AndroidContextPanel = get_node_or_null(
		"/root/Main/Overlays/Control/AndroidContext/Center/Menu"
	) as Control
	MiniMapBox = get_node_or_null(
		"/root/Main/Editor/Center/MiniMap"
	) as Control
	InspectorPanel = get_node_or_null(
		"/root/Main/FloatingTools/Control/Inspector"
	) as Control
	NewDocumentPanel = get_node_or_null(
		"/root/Main/Overlays/Control/NewDocument"
	) as Control
	AppMenuButton = get_node_or_null(
		"/root/Main/Editor/Top/Bar/AppMenu"
	) as MenuButton
	SaveButton = get_node_or_null(
		"/root/Main/Editor/Top/Bar/Save"
	) as Button
	EditorPanel = get_node_or_null("/root/Main/Editor") as Control
	InspectorToggleButton = get_node_or_null(
		"/root/Main/Editor/Bottom/Bar/Quick/Access/InspectorVisibility"
	) as Button
	BottomQuery = get_node_or_null(
		"/root/Main/Editor/Bottom/Bar/Query"
	) as Control
	BottomPanel = get_node_or_null(
		"/root/Main/Editor/Bottom"
	) as Control
	QueryInput = get_node_or_null(
		"/root/Main/Editor/Bottom/Bar/Query/Tools/Input"
	) as LineEdit
	PreferencesPanel = get_node_or_null(
		"/root/Main/Overlays/Control/Preferences"
	) as Control
	_install_touch_control_handlers(Main)
	for tab_container in Main.find_children("*", "TabContainer", true, false):
		_install_touch_control_handlers(tab_container.get_tab_bar())
	_touch_connection_preview = Line2D.new()
	_touch_connection_preview.name = "AndroidConnectionPreview"
	_touch_connection_preview.width = 4.0
	_touch_connection_preview.default_color = Color(0.9, 0.9, 0.9, 0.9)
	_touch_connection_preview.visible = false
	Main.add_child(_touch_connection_preview)
	if QueryInput != null:
		QueryInput.focus_entered.connect(_on_query_focus_entered)
		QueryInput.focus_exited.connect(_on_query_focus_exited)

	DisplayServer.screen_set_orientation(
		DisplayServer.SCREEN_SENSOR_LANDSCAPE
	)

	_setup_complete = true
	_build_touch_tools()
	_configure_optional_android_controls()
	_apply_android_ui_scale()
	_enlarge_graph_toolbar.call_deferred()
	_enlarge_top_right_actions.call_deferred()
	_enlarge_history_actions.call_deferred()
	_refine_bottom_query_layout.call_deferred()
	_enlarge_android_titles.call_deferred()
	Main.UI.call_deferred("_apply_android_inspector_layout")
	if InspectorToggleButton != null:
		InspectorToggleButton.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _configure_optional_android_controls() -> void:
	var preferences_panel := get_node_or_null(
		"/root/Main/Overlays/Control/Preferences"
	) as Control
	if preferences_panel != null:
		preferences_panel.anchor_top = 0.08
		preferences_panel.anchor_bottom = 0.92
		preferences_panel.offset_top = 0.0
		preferences_panel.offset_bottom = 0.0
	var path_dialog := get_node_or_null(
		"/root/Main/Overlays/Control/PathDialog"
	)
	if path_dialog is FileDialog:
		path_dialog.use_native_dialog = true
	var work_dir_row := get_node_or_null(
		"/root/Main/Overlays/Control/Preferences/Margin/Sections/Configs/Scroll/Params/WorkDir"
	)
	if work_dir_row is CanvasItem:
		work_dir_row.hide()
	var interface_font_row := get_node_or_null(
		"/root/Main/Overlays/Control/Preferences/Margin/Sections/Configs/Scroll/Params/Font"
	)
	if interface_font_row is CanvasItem:
		interface_font_row.hide()


func _install_touch_control_handlers(node: Node) -> void:
	# The desktop popup is unused on Android. Its controls are reparented into
	# the Android overlay, which needs the same touch-to-button routing.
	if (
		ContextMenu != null
		and (node == ContextMenu or ContextMenu.is_ancestor_of(node))
	):
		return
	if not node.has_meta("android_touch_tree_handler"):
		node.set_meta("android_touch_tree_handler", true)
		node.child_entered_tree.connect(_install_touch_control_handlers)
	var in_android_overlay := (
		AndroidContextOverlay != null
		and AndroidContextOverlay.is_ancestor_of(node)
	)
	if (
		node is BaseButton
		or node is LineEdit
		or node is TextEdit
		or (node is ItemList and not in_android_overlay)
		or node is TabBar
		or node is HSlider
		or node is VSlider
	):
		var control := node as Control
		if not control.has_meta("android_touch_handler"):
			control.set_meta("android_touch_handler", true)
			control.gui_input.connect(
				_on_native_control_touch.bind(control)
			)
	for child in node.get_children(true):
		_install_touch_control_handlers(child)


func _on_native_control_touch(event: InputEvent, control: Control) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_control_touch_states[control.get_instance_id()] = {
				"index": event.index,
				"origin": event.position,
				"current": event.position,
				"started_ms": Time.get_ticks_msec(),
				"long_pressed": false,
			}
			control.accept_event()
			if control is LineEdit or control is TextEdit:
				control.grab_focus()
				_place_text_caret(
					control,
					control.get_global_transform_with_canvas().affine_inverse()
						* event.position
				)
		elif _control_touch_states.has(control.get_instance_id()):
			var state: Dictionary = _control_touch_states[control.get_instance_id()]
			_control_touch_states.erase(control.get_instance_id())
			if state.index != event.index:
				return
			if (
				state.origin.distance_to(event.position) <= TAP_MOVE_DISTANCE
				and Rect2(Vector2.ZERO, control.size).has_point(event.position)
			):
				_activate_native_control(control, event.position)
			control.accept_event()
		return
	if event is InputEventScreenDrag:
		var state_key := control.get_instance_id()
		if not _control_touch_states.has(state_key):
			return
		var state: Dictionary = _control_touch_states[state_key]
		if state.index != event.index:
			return
		state.current = event.position
		_control_touch_states[state_key] = state
		if control is HSlider or control is VSlider:
			_update_touch_slider(control as Range, event.position)
			control.accept_event()


func _activate_native_control(control: Control, local_position: Vector2) -> void:
	if control is OptionButton:
		var option_button := control as OptionButton
		if not option_button.disabled:
			_prepare_touch_popup(option_button.get_popup())
			option_button.show_popup()
	elif control is MenuButton:
		var menu_button := control as MenuButton
		if not menu_button.disabled:
			_prepare_touch_popup(menu_button.get_popup())
			menu_button.show_popup()
	elif control is BaseButton:
		var button := control as BaseButton
		if button.disabled:
			return
		if button.toggle_mode:
			button.set_pressed_no_signal(not button.button_pressed)
			button.toggled.emit(button.button_pressed)
		button.pressed.emit()
	elif control is LineEdit or control is TextEdit:
		# Text focus, initial selection and caret placement are handled on press.
		# Repeating them on release cancels the selection before the IME can edit.
		pass
	elif control is ItemList:
		var item_list := control as ItemList
		var item_index := item_list.get_item_at_position(local_position, true)
		if item_index >= 0:
			item_list.select(item_index)
			item_list.item_selected.emit(item_index)
	elif control is TabBar:
		var tab_bar := control as TabBar
		var tab_index := tab_bar.get_tab_idx_at_point(local_position)
		if tab_index >= 0 and not tab_bar.is_tab_disabled(tab_index):
			tab_bar.current_tab = tab_index
	elif control is HSlider or control is VSlider:
		_update_touch_slider(control as Range, local_position)


func _place_text_caret(control: Control, local_position: Vector2) -> void:
	if control is LineEdit:
		var line_edit := control as LineEdit
		line_edit.caret_column = line_edit.get_character_index_at_position(
			int(local_position.x)
		)
	elif control is TextEdit:
		var text_edit := control as TextEdit
		var line_column := text_edit.get_line_column_at_pos(local_position)
		text_edit.set_caret_line(line_column.y)
		text_edit.set_caret_column(line_column.x)


func _update_touch_slider(slider: Range, local_position: Vector2) -> void:
	var ratio := 0.0
	if slider is VSlider:
		ratio = 1.0 - clampf(local_position.y / maxf(slider.size.y, 1.0), 0.0, 1.0)
	else:
		ratio = clampf(local_position.x / maxf(slider.size.x, 1.0), 0.0, 1.0)
	slider.value = lerpf(slider.min_value, slider.max_value, ratio)


func _prepare_touch_popup(popup: PopupMenu) -> void:
	popup.add_theme_font_size_override("font_size", 24)
	popup.add_theme_constant_override("v_separation", 12)
	if popup.has_meta("android_touch_popup"):
		return
	popup.set_meta("android_touch_popup", true)
	popup.window_input.connect(_on_popup_touch.bind(popup))


func _on_popup_touch(event: InputEvent, popup: PopupMenu) -> void:
	if event is InputEventScreenDrag:
		if _popup_touch_states.get(popup.get_instance_id(), -1) == event.index:
			popup.set_focused_item(_popup_item_at_position(popup, event.position))
		return
	if not event is InputEventScreenTouch:
		return
	if event.pressed:
		_popup_touch_states[popup.get_instance_id()] = event.index
		popup.set_focused_item(_popup_item_at_position(popup, event.position))
		return
	if _popup_touch_states.get(popup.get_instance_id(), -1) != event.index:
		return
	_popup_touch_states.erase(popup.get_instance_id())
	var item_index := _popup_item_at_position(popup, event.position)
	if item_index < 0:
		popup.set_focused_item(-1)
		popup.hide()
		return
	if popup.is_item_disabled(item_index) or popup.is_item_separator(item_index):
		popup.set_focused_item(-1)
		return
	popup.index_pressed.emit(item_index)
	popup.id_pressed.emit(popup.get_item_id(item_index))
	popup.set_focused_item(-1)
	popup.hide()


func _popup_item_at_position(popup: PopupMenu, position: Vector2) -> int:
	for item_index in popup.get_item_count():
		if popup.get_item_rect(item_index).has_point(position):
			return item_index
	return -1


func _on_query_focus_entered() -> void:
	if _query_focus_active:
		return
	_query_focus_active = true
	_query_inspector_was_visible = (
		InspectorPanel != null and InspectorPanel.is_visible_in_tree()
	)
	_inspector_hidden_for_query = _query_inspector_was_visible
	if _inspector_hidden_for_query:
		Main.UI.set_panel_visibility("inspector", false)


func _on_query_focus_exited() -> void:
	if not _query_focus_active:
		return
	_query_focus_active = false
	if InspectorPanel != null:
		Main.UI.set_panel_visibility(
			"inspector",
			_query_inspector_was_visible
		)
	_inspector_hidden_for_query = false

func _apply_android_ui_scale() -> void:
	var dpi := float(DisplayServer.screen_get_dpi())
	if dpi <= 0.0:
		return

	var android_scale := clampf(
		dpi / ANDROID_BASE_DPI,
		ANDROID_UI_SCALE_MIN,
		ANDROID_UI_SCALE_MAX
	)
	get_window().content_scale_factor = android_scale


func _enlarge_graph_toolbar() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	_resize_graph_toolbar_controls(Grid)
	await get_tree().process_frame
	_refine_graph_toolbar_layout()


func _resize_graph_toolbar_controls(parent: Node) -> void:
	for child in parent.get_children(true):
		if child is GraphNode:
			continue
		if child is Control:
			var control := child as Control
			var toolbar_bottom := Grid.global_position.y + 72.0
			if control.global_position.y <= toolbar_bottom:
				control.add_theme_font_size_override(
					"font_size",
					ANDROID_GRAPH_TOOL_FONT_SIZE
				)
				control.custom_minimum_size.y = maxf(
					control.custom_minimum_size.y,
					ANDROID_GRAPH_TOOL_SIZE
				)
				if control is BaseButton:
					control.custom_minimum_size = Vector2.ONE * (
						ANDROID_GRAPH_BUTTON_SIZE
					)
					control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				if control is Button:
					var button := control as Button
					button.expand_icon = true
					button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
					button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
					button.add_theme_constant_override(
						"icon_max_width",
						ANDROID_GRAPH_TOOL_ICON_SIZE
					)
					button.add_theme_constant_override("h_separation", 8)
				if control is LineEdit:
					var line_edit := control as LineEdit
					line_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
					line_edit.add_theme_font_size_override(
						"font_size",
						ANDROID_GRAPH_NUMBER_FONT_SIZE
					)
				if control is Label:
					var label := control as Label
					label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
					label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				if control is BoxContainer:
					control.add_theme_constant_override("separation", 0)
		_resize_graph_toolbar_controls(child)


func _refine_graph_toolbar_layout() -> void:
	var toolbar := Grid.get_menu_hbox()
	if toolbar == null:
		return

	toolbar.add_theme_constant_override("separation", 8)
	var spacer := toolbar.get_node_or_null("AndroidZoomLabelSpacer") as Control
	if spacer == null:
		spacer = Control.new()
		spacer.name = "AndroidZoomLabelSpacer"
		spacer.custom_minimum_size.x = ANDROID_GRAPH_ZOOM_LABEL_SHIFT
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		toolbar.add_child(spacer)
		toolbar.move_child(spacer, 0)
	for child in toolbar.get_children():
		if child is Label:
			var zoom_label := child as Label
			zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		elif child is Button:
			var toolbar_button := child as Button
			toolbar_button.custom_minimum_size = Vector2.ONE * (
				ANDROID_GRAPH_BUTTON_SIZE
			)
			toolbar_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		elif child is SpinBox:
			var number_box := child as SpinBox
			number_box.custom_minimum_size = Vector2(
				number_box.size.x * ANDROID_GRAPH_NUMBER_WIDTH_SCALE,
				ANDROID_GRAPH_NUMBER_HEIGHT
			)
			number_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var number_input := number_box.get_line_edit()
			number_input.expand_to_text_length = false
			number_input.add_theme_constant_override(
				"minimum_character_width",
				1
			)
			number_input.custom_minimum_size.y = ANDROID_GRAPH_NUMBER_HEIGHT
			_hide_android_spinbox_arrows(number_box)
	# The first three toolbar buttons are GraphEdit's zoom out, reset-to-100%,
	# and zoom in controls. Pinch zoom replaces the outer two on Android while
	# keeping the center reset button available.
	var zoom_buttons: Array[Button] = []
	var found_zoom_label := false
	for child in toolbar.get_children():
		if child is Label:
			found_zoom_label = true
			continue
		if child is SpinBox:
			break
		if found_zoom_label and child is Button:
			zoom_buttons.append(child)
	if zoom_buttons.size() >= 3:
		zoom_buttons[0].hide()
		zoom_buttons[2].hide()
	toolbar.queue_sort()


func _hide_android_spinbox_arrows(number_box: SpinBox) -> void:
	var empty_image := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	var empty_icon := ImageTexture.create_from_image(empty_image)
	for icon_name in [
		"updown",
		"up",
		"up_disabled",
		"up_hover",
		"up_pressed",
		"down",
		"down_disabled",
		"down_hover",
		"down_pressed",
	]:
		number_box.add_theme_icon_override(icon_name, empty_icon)
	var empty_style := StyleBoxEmpty.new()
	for style_name in [
		"up_background",
		"up_background_disabled",
		"up_background_hovered",
		"up_background_pressed",
		"down_background",
		"down_background_disabled",
		"down_background_hovered",
		"down_background_pressed",
		"field_and_buttons_separator",
		"up_down_buttons_separator",
	]:
		number_box.add_theme_stylebox_override(style_name, empty_style)


func _enlarge_top_right_actions() -> void:
	await get_tree().process_frame
	var play_buttons := get_node_or_null(
		"/root/Main/Editor/Top/Bar/Play/From"
	) as Container
	if play_buttons != null:
		for child in play_buttons.get_children():
			if child is Button:
				var button := child as Button
				button.custom_minimum_size = Vector2.ONE * (
					24.0 * ANDROID_TOP_ACTION_SCALE
				)
				button.expand_icon = true
				button.add_theme_constant_override("icon_max_width", 30)

	var save_button := get_node_or_null(
		"/root/Main/Editor/Top/Bar/Save"
	) as Button
	if save_button != null:
		save_button.text = ""
		save_button.custom_minimum_size = Vector2.ONE * 54.0
		save_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		save_button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
		save_button.add_theme_constant_override("icon_max_width", 44)
		save_button.mouse_filter = Control.MOUSE_FILTER_STOP
		var indicator := save_button.get_node_or_null("Indicator") as Control
		if indicator != null:
			indicator.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _enlarge_history_actions() -> void:
	await get_tree().process_frame
	var history_tools := get_node_or_null(
		"/root/Main/Editor/Top/Bar/History/Tools"
	) as HBoxContainer
	if history_tools == null:
		return
	history_tools.add_theme_constant_override(
		"separation",
		ANDROID_HISTORY_BUTTON_GAP
	)
	for child in history_tools.get_children():
		if child is Button:
			var button := child as Button
			button.custom_minimum_size.x = ANDROID_HISTORY_BUTTON_WIDTH
			button.expand_icon = true


func _refine_bottom_query_layout() -> void:
	await get_tree().process_frame
	var scene_title := get_node_or_null(
		"/root/Main/Editor/Bottom/Bar/SceneTitle"
	) as Label
	if scene_title != null:
		scene_title.size_flags_stretch_ratio = ANDROID_SCENE_TITLE_STRETCH
	var query_input := get_node_or_null(
		"/root/Main/Editor/Bottom/Bar/Query/Tools/Input"
	) as LineEdit
	if query_input != null:
		query_input.custom_minimum_size.x = 0.0
		query_input.size_flags_stretch_ratio = 0.75
		query_input.add_theme_font_size_override(
			"font_size",
			ANDROID_QUERY_FONT_SIZE
		)
		query_input.focus_entered.connect(_hide_inspector_for_query)
	for path in [
		"/root/Main/Editor/Bottom/Bar/Query/Tools/Scoped",
		"/root/Main/Editor/Bottom/Bar/Query/Tools/Search",
	]:
		var button := get_node_or_null(path) as Button
		if button != null:
			button.custom_minimum_size = ANDROID_BOTTOM_ACTION_SIZE
			button.expand_icon = true
			button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER


func _hide_inspector_for_query() -> void:
	if InspectorPanel != null and InspectorPanel.is_visible_in_tree():
		Main.UI.set_panel_visibility("inspector", false)


func _enlarge_android_titles() -> void:
	await get_tree().process_frame
	var project_title := get_node_or_null(
		"/root/Main/Editor/Top/Bar/ProjectTitle"
	) as Label
	if project_title != null:
		project_title.add_theme_font_size_override(
			"font_size",
			ANDROID_PROJECT_TITLE_FONT_SIZE
		)
	var scene_title := get_node_or_null(
		"/root/Main/Editor/Bottom/Bar/SceneTitle"
	) as Label
	if scene_title != null:
		scene_title.add_theme_font_size_override(
			"font_size",
			ANDROID_SCENE_TITLE_FONT_SIZE
		)
	var inspector_blocker := get_node_or_null(
		"/root/Main/FloatingTools/Control/Inspector/Sections/Tabs/Node/Blocker"
	) as Label
	if inspector_blocker != null:
		inspector_blocker.add_theme_font_size_override(
			"font_size",
			ANDROID_INSPECTOR_BLOCKER_FONT_SIZE
		)


func _input(event: InputEvent) -> void:
	# Main forwards raw Android input before child Controls can consume it.
	# Keeping this callback empty prevents a single touch from being handled twice.
	pass


func handle_raw_touch_input(event: InputEvent) -> void:
	if not _setup_complete:
		return

	if event is InputEventScreenTouch:
		_handle_screen_touch(event)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event)
	elif event is InputEventPanGesture:
		_handle_pan_gesture(event)
	elif event is InputEventMagnifyGesture:
		_handle_magnify_gesture(event)
	elif event is InputEventKey:
		if (
			event.pressed
			and not event.echo
			and event.keycode == KEY_BACKSPACE
		):
			_schedule_android_backspace_fallback()
		_handle_hardware_key(event)


func _schedule_android_backspace_fallback() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if not (focused is LineEdit or focused is TextEdit):
		return
	_ensure_android_backspace.call_deferred(focused, focused.text)


func _ensure_android_backspace(control: Control, original_text: String) -> void:
	if not is_instance_valid(control) or control.text != original_text:
		return
	if control is LineEdit:
		(control as LineEdit).delete_char_at_caret()
	elif control is TextEdit:
		var text_edit := control as TextEdit
		if text_edit.has_selection():
			text_edit.delete_selection()
		else:
			text_edit.backspace()


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if (
		AndroidContextOverlay != null
		and AndroidContextOverlay.is_visible_in_tree()
	):
		if (
			event.pressed
			and AndroidContextPanel != null
			and not AndroidContextPanel.get_global_rect().has_point(event.position)
		):
			AndroidContextOverlay.hide()
			_touch_points.erase(event.index)
			_cancel_active_canvas_gesture()
			get_viewport().set_input_as_handled()
			return
		if not event.pressed:
			_touch_points.erase(event.index)
			_cancel_active_canvas_gesture()
		return
	if _handle_android_menu_touch(event):
		get_viewport().set_input_as_handled()
		return
	if event.pressed and _is_touch_control_area(event.position):
		return

	if event.pressed:
		_touch_points[event.index] = event.position

		if _touch_points.size() == 2 and _touch_pair_is_on_grid():
			_begin_pinch()
			get_viewport().set_input_as_handled()
			return

		var touched_port := _find_port_at(event.position)
		if not touched_port.is_empty():
			_begin_touch_connection(event, touched_port)
			get_viewport().set_input_as_handled()
			return

		var node_id := _find_node_at(event.position)
		if node_id >= 0:
			if _is_node_resize_point(event.position, node_id):
				_begin_node_resize(event, node_id)
				get_viewport().set_input_as_handled()
				return
			if (
				event.double_tap
				or _is_manual_node_double_tap(event.position, node_id)
			):
				_last_node_tap_time_ms = -1000
				_cancel_active_canvas_gesture()
				_show_context_menu(event.position)
				get_viewport().set_input_as_handled()
				return
			_begin_node_hold(event, node_id)
			get_viewport().set_input_as_handled()
			return

		if _is_direct_canvas_point(event.position):
			handle_grid_touch_press(event, event.position)
			get_viewport().set_input_as_handled()
			return

	else:
		_touch_points.erase(event.index)
		if (
			not _touch_connection.is_empty()
			and _touch_connection.index == event.index
		):
			_finish_touch_connection(event.position)
			get_viewport().set_input_as_handled()
			return

		if _canvas_mode == CanvasMode.PINCH:
			if _touch_points.size() < 2:
				_finish_pinch()
			get_viewport().set_input_as_handled()
			return

		if (
			_canvas_mode != CanvasMode.NONE
			and event.index == _canvas_touch_index
		):
			_finish_canvas_touch(event.position)
			get_viewport().set_input_as_handled()
			return

		if _node_hold_active and event.index == _node_hold_index:
			_finish_node_hold(event.position)
			get_viewport().set_input_as_handled()


func _handle_android_menu_touch(event: InputEventScreenTouch) -> bool:
	if event.pressed:
		if (
			SaveButton != null
			and EditorPanel != null
			and SaveButton.get_global_rect().grow(18.0).has_point(event.position)
		):
			EditorPanel.call("_request_android_save")
			return true
		if (
			InspectorToggleButton != null
			and InspectorToggleButton.get_global_rect().has_point(event.position)
		):
			_inspector_toggle_touch_index = event.index
			return true
		if (
			AppMenuButton != null
			and AppMenuButton.get_global_rect().has_point(event.position)
		):
			_app_menu_touch_index = event.index
			AppMenuButton.get_popup().hide()
			Main.UI.call_deferred("set_panel_visibility", "preferences", true)
			return true
		return false

	if event.index == _app_menu_touch_index:
		_app_menu_touch_index = -1
		return true
	if event.index == _inspector_toggle_touch_index:
		_inspector_toggle_touch_index = -1
		if InspectorToggleButton.get_global_rect().has_point(event.position):
			Main.UI.set_panel_visibility(
				"inspector",
				not InspectorPanel.is_visible_in_tree()
			)
		return true
	return false


func _is_touch_control_area(global_position: Vector2) -> bool:
	for panel in [InspectorPanel, BottomPanel, NewDocumentPanel, _tools_panel]:
		if (
			panel != null
			and panel.is_visible_in_tree()
			and panel.get_global_rect().has_point(global_position)
		):
			return true
	return false


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	if (
		AndroidContextOverlay != null
		and AndroidContextOverlay.is_visible_in_tree()
	):
		return
	_touch_points[event.index] = event.position
	if (
		not _touch_connection.is_empty()
		and _touch_connection.index == event.index
	):
		_touch_connection_preview.set_point_position(1, event.position)
		get_viewport().set_input_as_handled()
		return

	if _canvas_mode == CanvasMode.PINCH:
		_pinch_update_pending = true
		get_viewport().set_input_as_handled()
		return

	if (
		_canvas_mode != CanvasMode.NONE
		and event.index == _canvas_touch_index
	):
		_canvas_current = event.position
		_canvas_mode = CanvasMode.PAN
		Grid.set_scroll_offset(Grid.get_scroll_offset() - event.relative)
		get_viewport().set_input_as_handled()
		return

	if _node_hold_active and event.index == _node_hold_index:
		_node_hold_current = event.position
		var graph_node := Grid._DRAWN_NODES_BY_ID.get(
			_node_hold_node_id
		) as GraphNode
		if graph_node == null:
			_cancel_node_hold()
			return
		var drag_delta := (
			_node_hold_current - _node_hold_origin
		) / Grid.get_zoom()
		if _node_resizing:
			Grid._on_resize_request(
				_node_start_size + drag_delta,
				graph_node
			)
		elif (
			_node_dragging
			or drag_delta.length() > NODE_DRAG_CANCEL_DISTANCE
		):
			_node_dragging = true
			_node_hold_elapsed = 0.0
			graph_node.position_offset = _node_start_offset + drag_delta
		get_viewport().set_input_as_handled()


func _handle_pan_gesture(event: InputEventPanGesture) -> void:
	if not Grid.get_global_rect().has_point(event.position):
		return
	if _touch_points.size() >= 2:
		# The raw touch midpoint already supplies two-finger translation. Adding
		# PanGesture here applies the same movement twice and causes large jumps.
		get_viewport().set_input_as_handled()
		return
	# Android reports two-finger navigation as PanGesture even when raw touch
	# drag events are not emitted. Move the graph opposite the finger delta so
	# the canvas visually follows the gesture.
	_cancel_active_canvas_gesture()
	Grid.set_scroll_offset(Grid.get_scroll_offset() + event.delta)
	get_viewport().set_input_as_handled()


func _handle_magnify_gesture(event: InputEventMagnifyGesture) -> void:
	if not Grid.get_global_rect().has_point(event.position):
		return

	_cancel_active_canvas_gesture()
	var local_anchor: Vector2 = Grid.to_local(event.position)
	var old_zoom := Grid.get_zoom()
	var graph_anchor: Vector2 = (
		Grid.get_scroll_offset() + local_anchor
	) / old_zoom
	var new_zoom := clampf(
		old_zoom * event.factor,
		Grid.get_zoom_min(),
		Grid.get_zoom_max()
	)
	Grid.set_zoom(new_zoom)
	Grid.set_scroll_offset(graph_anchor * new_zoom - local_anchor)
	get_viewport().set_input_as_handled()


func _cancel_active_canvas_gesture() -> void:
	_cancel_node_hold()
	_canvas_mode = CanvasMode.NONE
	_canvas_touch_index = -1
	_canvas_origin = Vector2.ZERO
	_canvas_start_scroll = Vector2.ZERO
	_canvas_elapsed = 0.0


func _begin_canvas_touch(event: InputEventScreenTouch) -> void:
	_begin_canvas_at(event.position, event.index)


func _begin_canvas_at(position: Vector2, input_index: int) -> void:
	_canvas_mode = CanvasMode.PENDING
	_canvas_touch_index = input_index
	_canvas_origin = position
	_canvas_current = position
	_canvas_start_scroll = Grid.get_scroll_offset()
	_canvas_elapsed = 0.0


func _finish_canvas_touch(release_position: Vector2) -> void:
	_canvas_current = release_position

	match _canvas_mode:
		CanvasMode.PENDING:
			# A short tap on empty canvas clears the current selection.
			if _canvas_origin.distance_to(release_position) <= TAP_MOVE_DISTANCE:
				_last_empty_tap_time_ms = Time.get_ticks_msec()
				_last_empty_tap_position = release_position
			_dismiss_text_input()
			_clear_selection()
		CanvasMode.LONG_READY:
			# The menu was already shown as soon as the hold threshold elapsed.
			pass
		CanvasMode.PAN:
			# The canvas was moved continuously during the drag.
			pass

	_canvas_mode = CanvasMode.NONE
	_canvas_touch_index = -1
	_canvas_origin = Vector2.ZERO
	_canvas_start_scroll = Vector2.ZERO
	_canvas_elapsed = 0.0


func handle_grid_touch_press(
	event: InputEventScreenTouch,
	global_position: Vector2
) -> bool:
	if not _setup_complete or not event.pressed:
		return false
	if _find_node_at(global_position) >= 0:
		return false
	_dismiss_text_input()
	if event.double_tap or _is_manual_double_tap(global_position):
		_last_empty_tap_time_ms = -1000
		_cancel_active_canvas_gesture()
		_show_context_menu(global_position)
	else:
		_begin_canvas_at(global_position, event.index)
	return true


func _dismiss_text_input() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null:
		focused.release_focus()
	DisplayServer.virtual_keyboard_hide()


func _is_manual_double_tap(position: Vector2) -> bool:
	var elapsed_ms := Time.get_ticks_msec() - _last_empty_tap_time_ms
	return (
		elapsed_ms >= 0
		and elapsed_ms <= int(DOUBLE_TAP_SECONDS * 1000.0)
		and _last_empty_tap_position.distance_to(position) <= DOUBLE_TAP_DISTANCE
	)


func _begin_node_hold(event: InputEventScreenTouch, node_id: int) -> void:
	_node_hold_active = true
	_node_hold_index = event.index
	_node_hold_node_id = node_id
	_node_hold_origin = event.position
	_node_hold_current = event.position
	_node_hold_elapsed = 0.0
	_node_long_press_triggered = false
	_node_dragging = false
	_node_resizing = false
	var graph_node := Grid._DRAWN_NODES_BY_ID.get(node_id) as GraphNode
	if graph_node != null:
		_node_start_offset = graph_node.position_offset
		_node_start_size = graph_node.size


func _begin_node_resize(event: InputEventScreenTouch, node_id: int) -> void:
	_begin_node_hold(event, node_id)
	_node_resizing = true


func _is_node_resize_point(global_position: Vector2, node_id: int) -> bool:
	var graph_node := Grid._DRAWN_NODES_BY_ID.get(node_id) as GraphNode
	if graph_node == null or not graph_node.resizable:
		return false
	var rect := graph_node.get_global_rect()
	var handle_size := 64.0
	return Rect2(
		rect.end - Vector2.ONE * handle_size,
		Vector2.ONE * handle_size
	).has_point(global_position)


func _finish_node_hold(release_position: Vector2) -> void:
	_node_hold_current = release_position
	var was_long_press := _node_long_press_triggered
	var held_node_id := _node_hold_node_id
	var was_dragging := _node_dragging
	var was_resizing := _node_resizing
	var graph_node := Grid._DRAWN_NODES_BY_ID.get(held_node_id) as GraphNode
	if was_resizing and graph_node != null:
		Grid._on_resize_end(graph_node.size, graph_node)
	elif was_dragging:
		Grid._on_node_move_end()
	_cancel_node_hold()
	if was_long_press or was_dragging or was_resizing:
		# The menu was already shown while the finger was held.
		get_viewport().set_input_as_handled()
	elif _try_branch_select(held_node_id):
		get_viewport().set_input_as_handled()
	else:
		_last_node_tap_time_ms = Time.get_ticks_msec()
		_last_node_tap_position = release_position
		_last_node_tap_id = held_node_id
		_inspect_android_node.call_deferred(held_node_id)


func _is_manual_node_double_tap(position: Vector2, node_id: int) -> bool:
	var elapsed_ms := Time.get_ticks_msec() - _last_node_tap_time_ms
	return (
		node_id == _last_node_tap_id
		and elapsed_ms >= 0
		and elapsed_ms <= int(DOUBLE_TAP_SECONDS * 1000.0)
		and _last_node_tap_position.distance_to(position) <= DOUBLE_TAP_DISTANCE
	)


func _inspect_android_node(node_id: int) -> void:
	if (
		node_id >= 0
		and Main != null
		and Main.get("Mind") != null
		and Grid._DRAWN_NODES_BY_ID.has(node_id)
	):
		Grid.select_node_by_id(node_id, true)
		Main.Mind.inspect_node(node_id, -1, true)


func _cancel_node_hold() -> void:
	_node_hold_active = false
	_node_hold_index = -1
	_node_hold_node_id = -1
	_node_hold_origin = Vector2.ZERO
	_node_hold_elapsed = 0.0
	_node_long_press_triggered = false
	_node_dragging = false
	_node_resizing = false
	_node_start_offset = Vector2.ZERO
	_node_start_size = Vector2.ZERO


func _begin_pinch() -> void:
	var points := _get_touch_pair()
	if points.size() < 2:
		return

	_cancel_node_hold()
	_canvas_mode = CanvasMode.PINCH

	var first: Vector2 = points[0]
	var second: Vector2 = points[1]
	var midpoint := (first + second) * 0.5

	_pinch_start_distance = maxf(first.distance_to(second), 1.0)
	_pinch_start_zoom = Grid.get_zoom()
	_pinch_anchor_graph_position = (
		Grid.get_scroll_offset() + Grid.to_local(midpoint)
	) / _pinch_start_zoom
	_pinch_pan_accumulator = Vector2.ZERO
	_pinch_update_pending = true


func _update_pinch() -> void:
	var points := _get_touch_pair()
	if points.size() < 2:
		return

	var first: Vector2 = points[0]
	var second: Vector2 = points[1]
	var midpoint := (first + second) * 0.5
	var current_distance := maxf(first.distance_to(second), 1.0)

	var new_zoom := clampf(
		_pinch_start_zoom * current_distance / _pinch_start_distance,
		Grid.get_zoom_min(),
		Grid.get_zoom_max()
	)

	Grid.set_zoom(new_zoom)
	Grid.set_scroll_offset(
		_pinch_anchor_graph_position * new_zoom
		- Grid.to_local(midpoint)
		+ _pinch_pan_accumulator
	)


func _finish_pinch() -> void:
	_canvas_mode = CanvasMode.NONE
	_canvas_touch_index = -1
	_pinch_start_distance = 1.0
	_pinch_update_pending = false
	_pinch_pan_accumulator = Vector2.ZERO


func _get_touch_pair() -> Array[Vector2]:
	var result: Array[Vector2] = []
	for touch_index in _touch_points:
		result.append(_touch_points[touch_index])
		if result.size() == 2:
			break
	return result


func _touch_pair_is_on_grid() -> bool:
	var points := _get_touch_pair()
	if points.size() < 2:
		return false
	return (
		Grid.get_global_rect().has_point(points[0])
		and Grid.get_global_rect().has_point(points[1])
	)


func _is_empty_canvas_point(global_position: Vector2) -> bool:
	if not Grid.get_global_rect().has_point(global_position):
		return false

	if _find_node_at(global_position) >= 0:
		return false

	# Do not intercept GraphEdit's built-in top toolbar.
	var local_position: Vector2 = Grid.to_local(global_position)
	if local_position.y < 42.0:
		return false

	if (
		MiniMapBox != null
		and MiniMapBox.is_visible_in_tree()
		and MiniMapBox.get_global_rect().has_point(global_position)
	):
		return false

	return true


func _is_direct_canvas_point(global_position: Vector2) -> bool:
	if not Grid.get_global_rect().has_point(global_position):
		return false
	if Grid.to_local(global_position).y < 42.0:
		return false
	if (
		MiniMapBox != null
		and MiniMapBox.is_visible_in_tree()
		and MiniMapBox.get_global_rect().has_point(global_position)
	):
		return false
	return true


func _find_node_at(global_position: Vector2) -> int:
	for node_id in Grid._DRAWN_NODES_BY_ID:
		var node = Grid._DRAWN_NODES_BY_ID[node_id]
		if (
			is_instance_valid(node)
			and node is Control
			and node.get_global_rect().has_point(global_position)
		):
			return int(node_id)

	return -1


func _find_port_at(global_position: Vector2, outgoing = null) -> Dictionary:
	const PORT_TOUCH_RADIUS := 36.0
	for node_id in Grid._DRAWN_NODES_BY_ID:
		var graph_node := Grid._DRAWN_NODES_BY_ID[node_id] as GraphNode
		if graph_node == null:
			continue
		if outgoing == null or outgoing == false:
			for input_index in graph_node.get_input_port_count():
				var input_position := (
					graph_node.get_global_transform_with_canvas()
					* graph_node.get_input_port_position(input_index)
				)
				if global_position.distance_to(input_position) <= PORT_TOUCH_RADIUS:
					return {
						"node": graph_node,
						"slot": input_index,
						"outgoing": false,
						"position": input_position,
					}
		if outgoing == null or outgoing == true:
			for output_index in graph_node.get_output_port_count():
				var output_position := (
					graph_node.get_global_transform_with_canvas()
					* graph_node.get_output_port_position(output_index)
				)
				if global_position.distance_to(output_position) <= PORT_TOUCH_RADIUS:
					return {
						"node": graph_node,
						"slot": output_index,
						"outgoing": true,
						"position": output_position,
					}
	return {}


func _begin_touch_connection(event: InputEventScreenTouch, port: Dictionary) -> void:
	_touch_connection = port.duplicate()
	_touch_connection.index = event.index
	_touch_connection_preview.clear_points()
	_touch_connection_preview.add_point(port.position)
	_touch_connection_preview.add_point(event.position)
	_touch_connection_preview.visible = true


func _finish_touch_connection(global_position: Vector2) -> void:
	var start := _touch_connection
	var target := _find_port_at(global_position, not start.outgoing)
	_touch_connection = {}
	_touch_connection_preview.visible = false
	_touch_connection_preview.clear_points()
	if not target.is_empty():
		if start.outgoing:
			Grid._on_connection_request(
				start.node.name,
				start.slot,
				target.node.name,
				target.slot
			)
		else:
			Grid._on_connection_request(
				target.node.name,
				target.slot,
				start.node.name,
				start.slot
			)
		return
	_open_android_context_menu.call_deferred(
		global_position,
		Grid.offset_from_position(Grid.to_local(global_position)),
		[start.node._node_id, start.slot, start.outgoing]
	)


func _show_context_menu(global_position: Vector2) -> void:
	if ContextMenu == null or Grid == null:
		return

	_open_android_context_menu.call_deferred(
		global_position,
		Grid.offset_from_position(Grid.to_local(global_position))
	)


func _open_android_context_menu(
	global_position: Vector2,
	document_offset: Vector2,
	quick_insertion = null
) -> void:
	if ContextMenu == null or AndroidContextOverlay == null:
		return
	ContextMenu.show_up(global_position, document_offset, quick_insertion)
	await get_tree().process_frame
	# Showing once more after the release has fully propagated prevents the same
	# touch sequence from closing the overlay immediately.
	AndroidContextOverlay.show()
	ContextMenu.call("_position_android_overlay")


func _clear_selection() -> void:
	if Main != null and Main.get("Mind") != null:
		Main.Mind.force_unselect_all()


func _process(delta: float) -> void:
	if not _setup_complete:
		return
	if _pinch_update_pending and _canvas_mode == CanvasMode.PINCH:
		_pinch_update_pending = false
		_update_pinch()

	if _canvas_mode == CanvasMode.PENDING:
		_canvas_elapsed += delta
		if _canvas_elapsed >= LONG_PRESS_SECONDS:
			_canvas_mode = CanvasMode.LONG_READY
			_show_context_menu(_canvas_current)
			# Vibration intentionally disabled while testing Android long press.

	if _node_hold_active:
		_node_hold_elapsed += delta
		if (
			not _node_dragging
			and not _node_resizing
			and not _node_long_press_triggered
			and _node_hold_elapsed >= LONG_PRESS_SECONDS
		):
			_node_long_press_triggered = true
			_show_context_menu(_node_hold_current)
			# Vibration intentionally disabled while testing Android long press.

	_update_text_control_long_press()
	_update_keyboard_avoidance(delta)
	_update_touch_tools()


func _update_text_control_long_press() -> void:
	for instance_id in _control_touch_states:
		var state: Dictionary = _control_touch_states[instance_id]
		if state.get("long_pressed", false):
			continue
		if (
			Time.get_ticks_msec() - int(state.get("started_ms", 0))
			< int(LONG_PRESS_SECONDS * 1000.0)
		):
			continue
		if state.origin.distance_to(state.current) > TAP_MOVE_DISTANCE:
			continue
		var control := instance_from_id(instance_id) as Control
		if control is LineEdit:
			(control as LineEdit).select_all()
		elif control is TextEdit:
			(control as TextEdit).select_all()
		else:
			continue
		state.long_pressed = true
		_control_touch_states[instance_id] = state


func _update_keyboard_avoidance(delta: float) -> void:
	var keyboard_visible := DisplayServer.virtual_keyboard_get_height() > 0
	var focused := get_viewport().gui_get_focus_owner() as Control
	if (
		_keyboard_was_visible
		and not keyboard_visible
		and (focused is LineEdit or focused is TextEdit)
	):
		focused.release_focus()
		focused = null
	_keyboard_was_visible = keyboard_visible
	var focused_panel := _keyboard_panel_for(focused)

	if (
		keyboard_visible
		and focused_panel != null
		and (
			not _keyboard_avoidance_active
			or focused_panel != _keyboard_movable_panel
		)
	):
		_restore_keyboard_panel()
		_keyboard_movable_panel = focused_panel
		_keyboard_base_position = focused_panel.position
		_keyboard_shift = 0.0
		_keyboard_avoidance_active = true

	if not _keyboard_avoidance_active:
		return

	var target_shift := 0.0
	if keyboard_visible and focused_panel == _keyboard_movable_panel:
		target_shift = _calculate_keyboard_shift(
			focused,
			_keyboard_movable_panel
		)
	_keyboard_shift = move_toward(
		_keyboard_shift,
		target_shift,
		KEYBOARD_MOVE_SPEED * delta
	)

	if is_instance_valid(_keyboard_movable_panel):
		_keyboard_movable_panel.position = _keyboard_base_position + Vector2(
			0.0,
			round(_keyboard_shift)
		)
	if not keyboard_visible and is_zero_approx(_keyboard_shift):
		_restore_keyboard_panel()
		_keyboard_avoidance_active = false


func _keyboard_panel_for(focused: Control) -> Control:
	if focused == null or not focused.is_visible_in_tree():
		return null
	if NewDocumentPanel != null and NewDocumentPanel.is_ancestor_of(focused):
		return NewDocumentPanel
	if InspectorPanel != null and InspectorPanel.is_ancestor_of(focused):
		return InspectorPanel
	if PreferencesPanel != null and PreferencesPanel.is_ancestor_of(focused):
		return PreferencesPanel
	if (
		BottomQuery != null
		and (focused == BottomQuery or BottomQuery.is_ancestor_of(focused))
	):
		return BottomPanel
	return null


func _restore_keyboard_panel() -> void:
	if is_instance_valid(_keyboard_movable_panel):
		_keyboard_movable_panel.position = _keyboard_base_position
	_keyboard_movable_panel = null


func _calculate_keyboard_shift(
	focused: Control,
	movable_panel: Control
) -> float:
	var keyboard_height_pixels := DisplayServer.virtual_keyboard_get_height()
	if keyboard_height_pixels <= 0:
		return 0.0

	if (
		focused == null
		or not focused.is_visible_in_tree()
		or movable_panel == null
	):
		return 0.0

	var stretch_scale_y := (
		get_viewport().get_stretch_transform().get_scale().y
	)
	if is_zero_approx(stretch_scale_y):
		stretch_scale_y = 1.0

	var keyboard_height := (
		float(keyboard_height_pixels) / absf(stretch_scale_y)
	)
	var viewport_height := get_viewport().get_visible_rect().size.y
	var visible_bottom := (
		viewport_height - keyboard_height - KEYBOARD_MARGIN
	)

	var focused_bottom_without_shift := focused.get_global_rect().end.y - _keyboard_shift
	var requested_shift := minf(
		visible_bottom - focused_bottom_without_shift,
		0.0
	)
	return requested_shift


# ---------------------------------------------------------------------------
# Touch tools: selection, clipboard and deletion without a mouse or keyboard.
# ---------------------------------------------------------------------------

func _build_touch_tools() -> void:
	_tools_panel = PanelContainer.new()
	_tools_panel.name = "AndroidTouchTools"
	_tools_panel.top_level = true
	_tools_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_tools_panel.visible = false
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_tools_panel.add_child(row)
	for spec in TOUCH_TOOL_SPECS:
		var button := Button.new()
		button.name = String(spec[0])
		button.text = tr(String(spec[1]))
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(0.0, TOUCH_TOOLS_BUTTON_HEIGHT)
		button.add_theme_font_size_override("font_size", TOUCH_TOOLS_FONT_SIZE)
		button.pressed.connect(_on_touch_tool_pressed.bind(String(spec[0])))
		row.add_child(button)
		_tool_buttons[String(spec[0])] = button
	_toast_label = Label.new()
	_toast_label.name = "AndroidToast"
	_toast_label.top_level = true
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.visible = false
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.add_theme_font_size_override("font_size", TOUCH_TOOLS_FONT_SIZE)
	var toast_style := StyleBoxFlat.new()
	toast_style.bg_color = Color(0.08, 0.08, 0.08, 0.92)
	toast_style.set_corner_radius_all(8)
	toast_style.set_content_margin_all(12.0)
	_toast_label.add_theme_stylebox_override("normal", toast_style)
	# Added through Main so the tree handler installs touch routing on the buttons.
	Main.add_child(_tools_panel)
	Main.add_child(_toast_label)


func _selected_node_ids() -> Array:
	return Grid._ALREADY_SELECTED_NODE_IDS


func _mind_object() -> Object:
	return Main.get("Mind") as Object


func _update_touch_tools() -> void:
	if _tools_panel == null or Grid == null:
		return
	var mind := _mind_object()
	var show_tools := (
		mind != null
		and Grid.is_visible_in_tree()
		and not _is_modal_ui_open()
		and DisplayServer.virtual_keyboard_get_height() <= 0
		and not _query_focus_active
	)
	if _tools_panel.visible != show_tools:
		_tools_panel.visible = show_tools
	if not show_tools:
		return
	var has_selection := _selected_node_ids().size() > 0
	var has_clipboard: bool = mind.clipboard_available()
	if _branch_mode != BranchMode.OFF and not has_selection:
		_set_branch_mode(BranchMode.OFF)
	for spec in TOUCH_TOOL_SPECS:
		var id := String(spec[0])
		var button := _tool_buttons[id] as Button
		var wanted := true
		if bool(spec[2]):
			wanted = has_selection
		elif id == "paste":
			wanted = has_clipboard
		if button.visible != wanted:
			button.visible = wanted
	(_tool_buttons["branch"] as Button).modulate = (
		Color(1.0, 0.85, 0.35) if _branch_mode == BranchMode.BRANCH else Color.WHITE
	)
	(_tool_buttons["downstream"] as Button).modulate = (
		Color(1.0, 0.85, 0.35) if _branch_mode == BranchMode.DOWNSTREAM else Color.WHITE
	)
	_tools_panel.reset_size()
	var viewport_size := get_viewport().get_visible_rect().size
	var grid_rect := Grid.get_global_rect()
	var bottom_y := viewport_size.y
	if BottomPanel != null and BottomPanel.is_visible_in_tree():
		bottom_y = BottomPanel.get_global_rect().position.y
	_tools_panel.global_position = Vector2(
		clampf(
			grid_rect.get_center().x - _tools_panel.size.x * 0.5,
			8.0,
			maxf(8.0, viewport_size.x - _tools_panel.size.x - 8.0)
		),
		bottom_y - _tools_panel.size.y - TOUCH_TOOLS_BOTTOM_GAP
	)
	if _toast_label != null and _toast_label.visible:
		_toast_label.reset_size()
		_toast_label.global_position = Vector2(
			clampf(
				grid_rect.get_center().x - _toast_label.size.x * 0.5,
				8.0,
				maxf(8.0, viewport_size.x - _toast_label.size.x - 8.0)
			),
			_tools_panel.global_position.y - _toast_label.size.y - 10.0
		)


func _is_modal_ui_open() -> bool:
	if (
		AndroidContextOverlay != null
		and AndroidContextOverlay.is_visible_in_tree()
	):
		return true
	for panel in Settings.BLOCKING_PANELS:
		if Main.UI.is_panel_open(panel):
			return true
	return false


func _view_center_document_offset() -> Vector2:
	return Grid.view_to_document_vector(
		Grid.offset_from_position(Grid.size * 0.5)
	)


func _on_touch_tool_pressed(tool_id: String) -> void:
	match tool_id:
		"delete":
			Grid.request_remove_selected_nodes()
		"copy":
			_clipboard_push_selection(Settings.CLIPBOARD_MODE.COPY)
		"cut":
			_clipboard_push_selection(Settings.CLIPBOARD_MODE.CUT)
		"paste":
			Grid._request_mind("clipboard_pull", _view_center_document_offset())
		"select_all":
			Grid._request_mind("select_all_nodes_in_scene", null)
		"deselect":
			_set_branch_mode(BranchMode.OFF)
			_clear_selection()
		"branch":
			_toggle_branch_mode(BranchMode.BRANCH)
		"downstream":
			_toggle_branch_mode(BranchMode.DOWNSTREAM)
		"system_copy":
			if _selected_node_ids().size() > 0:
				Grid._request_mind("clean_clipboard", null)
				Grid._request_mind("os_clipboard_push", [[], "nodes", false])
		"system_paste":
			Grid._request_mind(
				"os_clipboard_pull",
				[null, _view_center_document_offset()]
			)


func _clipboard_push_selection(mode) -> void:
	if _selected_node_ids().size() == 0:
		return
	Grid._request_mind("clean_clipboard", null)
	Grid._request_mind("clipboard_push_selection", mode)


func _toggle_branch_mode(mode: int) -> void:
	_set_branch_mode(BranchMode.OFF if _branch_mode == mode else mode)
	if _branch_mode != BranchMode.OFF:
		_show_toast(tr("Tap the target node to select the path"))


func _set_branch_mode(mode: int) -> void:
	_branch_mode = mode


func _try_branch_select(target_node_id: int) -> bool:
	if _branch_mode == BranchMode.OFF:
		return false
	var selection := _selected_node_ids()
	if selection.size() == 0 or selection.has(target_node_id):
		return false
	var with_waterfall := _branch_mode == BranchMode.DOWNSTREAM
	_set_branch_mode(BranchMode.OFF)
	Grid._request_mind.call_deferred(
		"branch_selection",
		[selection.duplicate(true), target_node_id, with_waterfall]
	)
	return true


func _show_toast(text: String) -> void:
	if _toast_label == null:
		return
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_label.text = text
	_toast_label.modulate.a = 1.0
	_toast_label.visible = true
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, 0.3)
	_toast_tween.tween_callback(_toast_label.hide)


# ---------------------------------------------------------------------------
# Back button and hardware keyboard mapping.
# ---------------------------------------------------------------------------

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _setup_complete:
		_on_back_requested()


func _on_back_requested() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_back_ms < BACK_DEBOUNCE_MS:
		return
	_last_back_ms = now
	if _dismiss_topmost_ui():
		return
	# Nothing left to dismiss: require a second press so a stray swipe or tap
	# cannot close the project.
	if now - _last_back_exit_hint_ms <= BACK_EXIT_WINDOW_MS:
		Main.safe_quit_app()
		return
	_last_back_exit_hint_ms = now
	_show_toast(tr("Press Back again to exit"))


func _dismiss_topmost_ui() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit or focused is TextEdit:
		focused.release_focus()
		DisplayServer.virtual_keyboard_hide()
		return true
	if (
		AndroidContextOverlay != null
		and AndroidContextOverlay.is_visible_in_tree()
	):
		AndroidContextOverlay.hide()
		return true
	for panel in BLOCKING_PANELS_BACK_ORDER:
		if Main.UI.is_panel_open(panel):
			Main.UI.set_panel_visibility(panel, false)
			return true
	if _branch_mode != BranchMode.OFF:
		_set_branch_mode(BranchMode.OFF)
		return true
	if _selected_node_ids().size() > 0:
		_clear_selection()
		return true
	if InspectorPanel != null and InspectorPanel.is_visible_in_tree():
		Main.UI.set_panel_visibility("inspector", false)
		return true
	return false


func _handle_hardware_key(event: InputEventKey) -> void:
	if not event.pressed:
		return
	if event.keycode == KEY_BACK:
		_on_back_requested()
		get_viewport().set_input_as_handled()
		return
	var focused := get_viewport().gui_get_focus_owner()
	if focused is LineEdit or focused is TextEdit:
		if event.keycode == KEY_ESCAPE and not event.echo:
			_dismiss_topmost_ui()
			get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_ESCAPE:
		if not event.echo:
			_dismiss_topmost_ui()
		get_viewport().set_input_as_handled()
		return
	# Everything below edits the graph, which is only reachable when no modal UI
	# is covering it and the graph (or nothing) has keyboard focus.
	if _is_modal_ui_open() or Grid == null or not Grid.is_visible_in_tree():
		return
	if focused != null and focused != Grid:
		return
	var handled := false
	if event.ctrl_pressed or event.meta_pressed:
		handled = _handle_ctrl_key(event)
	elif not event.echo and (
		event.keycode == KEY_DELETE or event.keycode == KEY_BACKSPACE
	):
		# Soft and compact keyboards often have no Delete key.
		handled = _selected_node_ids().size() > 0
		if handled:
			Grid.request_remove_selected_nodes()
	else:
		handled = _handle_arrow_pan(event)
	if handled:
		get_viewport().set_input_as_handled()


func _handle_ctrl_key(event: InputEventKey) -> bool:
	match event.keycode:
		KEY_A:
			if event.echo:
				return true
			Grid._request_mind("select_all_nodes_in_scene", null)
			return true
		KEY_C:
			if event.echo:
				return true
			if event.shift_pressed:
				_on_touch_tool_pressed("system_copy")
			else:
				_clipboard_push_selection(Settings.CLIPBOARD_MODE.COPY)
			return true
		KEY_X:
			if not event.echo:
				_clipboard_push_selection(Settings.CLIPBOARD_MODE.CUT)
			return true
		KEY_V:
			if not event.echo:
				_on_touch_tool_pressed(
					"system_paste" if event.shift_pressed else "paste"
				)
			return true
		KEY_0, KEY_KP_0:
			Grid.set_zoom(Grid.DEFAULT_ZOOM)
			return true
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			Grid.update_zoom(1, true)
			return true
		KEY_MINUS, KEY_KP_SUBTRACT:
			Grid.update_zoom(1, false)
			return true
		KEY_UP:
			Grid.update_selected_nodes_offset(Vector2.UP, null, event.shift_pressed)
			return true
		KEY_DOWN:
			Grid.update_selected_nodes_offset(Vector2.DOWN, null, event.shift_pressed)
			return true
		KEY_LEFT:
			Grid.update_selected_nodes_offset(Vector2.LEFT, null, event.shift_pressed)
			return true
		KEY_RIGHT:
			Grid.update_selected_nodes_offset(Vector2.RIGHT, null, event.shift_pressed)
			return true
	# Ctrl+S, Ctrl+Z, Ctrl+Y and the rest continue to Mind.handle_shortcuts().
	return false


func _handle_arrow_pan(event: InputEventKey) -> bool:
	var direction := Vector2.ZERO
	match event.keycode:
		KEY_UP:
			direction = Vector2.UP
		KEY_DOWN:
			direction = Vector2.DOWN
		KEY_LEFT:
			direction = Vector2.LEFT
		KEY_RIGHT:
			direction = Vector2.RIGHT
		_:
			return false
	var step := KEY_PAN_STEP * (3.0 if event.shift_pressed else 1.0)
	Grid.set_scroll_offset(Grid.get_scroll_offset() + direction * step)
	return true
