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
const SPINBOX_GAP := 16
const TOAST_FONT_SIZE := 17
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
var _last_pinch_raw_drag_ms := -1000
var _last_tree_tap_ms := -1000
var _last_tree_tap_position := Vector2.ZERO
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
var _last_os_clipboard := ""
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
	if node is SpinBox:
		_decorate_spinbox.call_deferred(node)
	var in_android_overlay := (
		AndroidContextOverlay != null
		and AndroidContextOverlay.is_ancestor_of(node)
	)
	if (
		node is BaseButton
		or node is LineEdit
		or node is TextEdit
		or (node is TextureRect and (node as TextureRect).tooltip_text != "")
		or (node is ItemList and not in_android_overlay)
		or node is TabBar
		or node is Tree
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
				_place_text_caret.call_deferred(control, event.position)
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
		elif control is Tree:
			# Trees scroll with the mouse wheel only, so turn a vertical drag
			# into wheel notches.
			state.scroll_carry = float(state.get("scroll_carry", 0.0)) - event.relative.y
			_control_touch_states[state_key] = state
			while absf(float(state.scroll_carry)) >= 40.0:
				var notch := 1 if float(state.scroll_carry) > 0.0 else -1
				state.scroll_carry = float(state.scroll_carry) - 40.0 * notch
				_replay_mouse_button(
					control,
					control.get_global_transform_with_canvas() * event.position,
					MOUSE_BUTTON_WHEEL_DOWN if notch > 0 else MOUSE_BUTTON_WHEEL_UP
				)
			_control_touch_states[state_key] = state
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
	elif control is TextureRect:
		# Info icons only expose their help text as a hover tooltip, which touch
		# screens cannot trigger, so show it as a toast instead.
		_show_toast(control.atr(control.tooltip_text))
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
	elif control is Tree:
		var now := Time.get_ticks_msec()
		var is_double := (
			now - _last_tree_tap_ms <= int(DOUBLE_TAP_SECONDS * 1000.0)
			and _last_tree_tap_position.distance_to(local_position) <= DOUBLE_TAP_DISTANCE
		)
		_last_tree_tap_ms = -1000 if is_double else now
		_last_tree_tap_position = local_position
		_replay_mouse_click(control, local_position, is_double)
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


func _replay_mouse_button(
	control: Control,
	viewport_position: Vector2,
	button: MouseButton,
	pressed_states: Array = [true, false],
	double_click: bool = false
) -> void:
	for pressed in pressed_states:
		var click := InputEventMouseButton.new()
		click.button_index = button
		click.pressed = pressed
		click.double_click = double_click and pressed
		click.button_mask = (
			MOUSE_BUTTON_MASK_LEFT if (pressed and button == MOUSE_BUTTON_LEFT) else 0
		)
		click.position = viewport_position
		click.global_position = viewport_position
		control.get_viewport().push_input(click, true)


func _replay_mouse_click(
	control: Control,
	local_position: Vector2,
	double_click: bool = false
) -> void:
	_replay_mouse_button(
		control,
		control.get_global_transform_with_canvas() * local_position,
		MOUSE_BUTTON_LEFT,
		[true, false],
		double_click
	)


func _place_text_caret(control: Control, local_position: Vector2) -> void:
	# LineEdit and TextEdit already know how to place a caret from a mouse click,
	# so replay the touch as one instead of measuring text ourselves.
	_replay_mouse_click(control, local_position)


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
	var popup_id := popup.get_instance_id()
	if event is InputEventScreenDrag:
		if _popup_touch_states.get(popup_id, -1) == event.index:
			popup.set_focused_item(_popup_item_at_position(popup, event.position))
		return
	if not event is InputEventScreenTouch:
		return
	if event.pressed:
		_popup_touch_states[popup_id] = event.index
		popup.set_focused_item(_popup_item_at_position(popup, event.position))
		return
	if _popup_touch_states.get(popup_id, -1) != event.index:
		return
	_popup_touch_states.erase(popup_id)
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
	# PopupMenu exposes no item rectangles, so split the usable height between
	# the items. Separators only take a fraction of a regular row.
	var count := popup.item_count
	if count == 0 or position.x < 0.0 or position.x > float(popup.size.x):
		return -1
	var panel := popup.get_theme_stylebox("panel")
	var top := panel.get_margin(SIDE_TOP)
	var available := float(popup.size.y) - top - panel.get_margin(SIDE_BOTTOM)
	if position.y < top or available <= 0.0:
		return -1
	var total_weight := 0.0
	for index in count:
		total_weight += 0.3 if popup.is_item_separator(index) else 1.0
	var row_y := top
	for index in count:
		var weight := 0.3 if popup.is_item_separator(index) else 1.0
		var row_height := available * weight / total_weight
		if position.y < row_y + row_height:
			return index
		row_y += row_height
	return -1


func _grid_local(global_position: Vector2) -> Vector2:
	return Grid.get_global_transform_with_canvas().affine_inverse() * global_position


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


func _decorate_spinbox(spin: SpinBox) -> void:
	# The stacked arrow buttons are far too small for a finger. Hide them and add
	# a large minus/plus pair beside the field instead.
	if not is_instance_valid(spin) or spin.has_meta("android_spin_buttons"):
		return
	if Grid != null and Grid.is_ancestor_of(spin):
		return
	var parent := spin.get_parent()
	if not parent is BoxContainer:
		return
	spin.set_meta("android_spin_buttons", true)
	_hide_android_spinbox_arrows(spin)
	# Match the other single-line fields: natural height, a shorter field, and
	# touch-sized +/- buttons that stretch to the same height as the field.
	var in_preferences := "Preferences" in String(spin.get_path())
	spin.size_flags_vertical = Control.SIZE_FILL
	if in_preferences:
		# Every gap in the row is the same fixed value; the field takes whatever
		# width is left, so the info icon stays at the right edge.
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(parent as BoxContainer).add_theme_constant_override("separation", SPINBOX_GAP)
	var insert_at := spin.get_index() + 1
	var spin_buttons: Array[Button] = []
	for direction in [-1, 1]:
		var button := Button.new()
		button.text = "-" if direction < 0 else "+"
		button.focus_mode = Control.FOCUS_NONE
		button.size_flags_vertical = Control.SIZE_FILL
		button.pressed.connect(_step_spinbox.bind(spin, direction))
		parent.add_child(button)
		parent.move_child(button, insert_at)
		insert_at += 1
		spin_buttons.append(button)
	# Keep the buttons square: as wide as the field is tall.
	var square_buttons := func() -> void:
		for button in spin_buttons:
			if is_instance_valid(button):
				button.custom_minimum_size.x = spin.size.y
	spin.resized.connect(square_buttons)
	square_buttons.call_deferred()


func _step_spinbox(spin: SpinBox, direction: int) -> void:
	if not is_instance_valid(spin) or not spin.editable:
		return
	spin.apply()
	var step := spin.custom_arrow_step if spin.custom_arrow_step > 0.0 else spin.step
	spin.value = spin.value + step * direction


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
	# The hidden arrows still reserve their column at the field's right edge,
	# which would push the +/- buttons away from the field.
	for constant_name in [
		"buttons_width",
		"buttons_vertical_separation",
		"field_and_buttons_separator",
		"up_down_buttons_separator",
	]:
		number_box.add_theme_constant_override(constant_name, 0)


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
		if event.pressed:
			_release_text_focus_outside(event.position)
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


func _release_text_focus_outside(global_position: Vector2) -> void:
	# A tap anywhere except the focused text field ends editing and hides the
	# keyboard. Tapping another field is fine: it grabs focus again right after.
	var focused := get_viewport().gui_get_focus_owner() as Control
	if not (focused is LineEdit or focused is TextEdit):
		return
	if focused.get_global_rect().has_point(global_position):
		return
	focused.release_focus()
	DisplayServer.virtual_keyboard_hide()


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
	if _is_modal_ui_open():
		# Preferences, dialogs and notifications own the screen. Let their own
		# controls receive the touch instead of treating it as canvas input.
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
				_select_node_for_menu(node_id)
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
	if _is_modal_ui_open():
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
		_last_pinch_raw_drag_ms = Time.get_ticks_msec()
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
	if (
		_canvas_mode == CanvasMode.PINCH
		and Time.get_ticks_msec() - _last_pinch_raw_drag_ms < 120
	):
		# Raw touch drags are arriving, and their midpoint already supplies the
		# two-finger translation. Adding PanGesture would apply it twice. When
		# Android swallows the raw drags during a gesture, PanGesture is used.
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
	var local_anchor: Vector2 = _grid_local(event.position)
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


func _select_node_for_menu(node_id: int) -> void:
	# Menu actions (copy, cut, remove...) work on the selection, so a node that
	# is opened with a long press is selected first. A node that already belongs
	# to a multi-selection keeps that selection.
	if (
		node_id >= 0
		and Grid._DRAWN_NODES_BY_ID.has(node_id)
		and not _selected_node_ids().has(node_id)
	):
		_select_exclusively(node_id)


func _inspect_android_node(node_id: int) -> void:
	if (
		node_id >= 0
		and Main != null
		and Main.get("Mind") != null
		and Grid._DRAWN_NODES_BY_ID.has(node_id)
	):
		_select_exclusively(node_id)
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
		Grid.get_scroll_offset() + _grid_local(midpoint)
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
		- _grid_local(midpoint)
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
	var local_position: Vector2 = _grid_local(global_position)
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
	if _grid_local(global_position).y < 42.0:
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
	var start := port.duplicate()
	# Dragging a port that already has a connection picks that connection up: the
	# line stays anchored at the other end, and letting go on empty space (or on
	# another port) detaches it from this one.
	var node_id: int = port.node._node_id
	var relations: Dictionary = Grid._CONNECTION_RELATIONS_BY_ID_DIR_SLOT
	var direction := "out" if port.outgoing else "in"
	if (
		relations.has(node_id)
		and relations[node_id][direction].has(port.slot)
	):
		var other: Array = relations[node_id][direction][port.slot]
		var other_node := Grid._DRAWN_NODES_BY_ID.get(other[0]) as GraphNode
		if other_node != null:
			var anchor_position: Vector2 = (
				other_node.get_global_transform_with_canvas()
				* (
					other_node.get_input_port_position(other[1])
					if port.outgoing
					else other_node.get_output_port_position(other[1])
				)
			)
			start = {
				"node": other_node,
				"slot": other[1],
				"outgoing": not port.outgoing,
				"position": anchor_position,
				"grabbed_node_id": node_id,
				"grabbed_slot": port.slot,
				"original": (
					[node_id, port.slot, other[0], other[1]]
					if port.outgoing
					else [other[0], other[1], node_id, port.slot]
				),
			}
	_touch_connection = start
	_touch_connection.index = event.index
	_touch_connection_preview.clear_points()
	_touch_connection_preview.add_point(start.position)
	_touch_connection_preview.add_point(event.position)
	_touch_connection_preview.visible = true


func _finish_touch_connection(global_position: Vector2) -> void:
	var start := _touch_connection
	var target := _find_port_at(global_position, not start.outgoing)
	_touch_connection = {}
	_touch_connection_preview.visible = false
	_touch_connection_preview.clear_points()
	if start.has("original"):
		# Dropped back on the port it was picked up from: nothing changes.
		if (
			not target.is_empty()
			and target.node._node_id == start.grabbed_node_id
			and target.slot == start.grabbed_slot
		):
			return
		var original: Array = start.original
		# Same removal path as the mouse (`disconnection_request`).
		Grid.disconnect_nodes_by_id(original[0], original[1], original[2], original[3])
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
	# Released on empty space: the grid decides (assisted connection or quick
	# node insertion), exactly as it does for the mouse.
	if Grid.connection_released_on_empty(
		start.node.name, start.slot, start.outgoing, global_position
	):
		_open_android_context_menu.call_deferred(
			global_position,
			Grid.offset_from_position(_grid_local(global_position)),
			[start.node._node_id, start.slot, start.outgoing]
		)
	elif start.has("original"):
		_show_toast(tr("Connection removed"))


func _show_context_menu(global_position: Vector2) -> void:
	if ContextMenu == null or Grid == null:
		return

	_open_android_context_menu.call_deferred(
		global_position,
		Grid.offset_from_position(_grid_local(global_position))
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
	ContextMenu.call("reset_quick_edit_buttons")


func _clear_selection() -> void:
	if Main != null and Main.get("Mind") != null:
		Main.Mind.force_unselect_all()
		_sync_selection_state()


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
			_select_node_for_menu(_node_hold_node_id)
			_show_context_menu(_node_hold_current)
			# Vibration intentionally disabled while testing Android long press.

	_update_text_control_long_press()
	_update_keyboard_avoidance(delta)
	_update_touch_tools()
	_update_toast_position()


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
	_toast_label.theme = Main.theme
	_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_label.visible = false
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast_label.add_theme_constant_override("line_spacing", 6)
	_toast_label.add_theme_font_size_override("font_size", TOAST_FONT_SIZE)
	var toast_style := StyleBoxFlat.new()
	toast_style.bg_color = Color(0.08, 0.08, 0.08, 0.92)
	toast_style.set_corner_radius_all(8)
	toast_style.content_margin_left = 18.0
	toast_style.content_margin_right = 18.0
	toast_style.content_margin_top = 10.0
	toast_style.content_margin_bottom = 10.0
	_toast_label.add_theme_stylebox_override("normal", toast_style)
	# Added through Main so the tree handler installs touch routing on the buttons.
	Main.add_child(_tools_panel)
	# Above every overlay layer so messages stay visible over dialogs.
	var toast_layer := CanvasLayer.new()
	toast_layer.name = "AndroidToastLayer"
	toast_layer.layer = 50
	toast_layer.add_child(_toast_label)
	Main.add_child(toast_layer)


func _selected_node_ids() -> Array:
	# The mind's list is the single source of truth: every selection flow (tap,
	# select all, branch, downstream) updates it synchronously, while the graph
	# view catches up a frame later.
	var mind := _mind_object()
	if mind != null:
		var mind_ids = mind.get("_SELECTED_NODES_IDS")
		if mind_ids is Array:
			return mind_ids
	return Grid._ALREADY_SELECTED_NODE_IDS


func _sync_selection_state() -> void:
	# Make the graph view show exactly what the mind has selected, right now,
	# instead of waiting for its deferred update.
	var ids: Array = _selected_node_ids()
	var grid_ids: Array = Grid._ALREADY_SELECTED_NODE_IDS
	var in_sync: bool = ids.size() == grid_ids.size()
	if in_sync:
		for node_id in ids:
			if not grid_ids.has(node_id):
				in_sync = false
				break
	if in_sync:
		return
	for node_id in grid_ids.duplicate():
		if ids.has(node_id):
			continue
		var node = Grid._DRAWN_NODES_BY_ID.get(node_id)
		if is_instance_valid(node):
			node.set_selected(false)
		grid_ids.erase(node_id)
		Grid._ALREADY_SELECTED_NODES_BY_ID.erase(node_id)
	for node_id in ids:
		if Grid._DRAWN_NODES_BY_ID.has(node_id) and not grid_ids.has(node_id):
			Grid.select_node_by_id(node_id)


func _select_exclusively(node_id: int) -> void:
	var mind := _mind_object()
	if mind != null:
		mind.call("select_node_exclusively", node_id)
	_sync_selection_state()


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
	if _branch_mode != BranchMode.OFF and not has_selection:
		_set_branch_mode(BranchMode.OFF)
	for spec in TOUCH_TOOL_SPECS:
		var id := String(spec[0])
		var button := _tool_buttons[id] as Button
		var wanted := true
		if bool(spec[2]):
			wanted = has_selection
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


func _update_toast_position() -> void:
	if _toast_label == null or not _toast_label.visible:
		return
	_toast_label.reset_size()
	var viewport_size := get_viewport().get_visible_rect().size
	var anchor_y := viewport_size.y * 0.86
	if _tools_panel != null and _tools_panel.visible:
		anchor_y = _tools_panel.global_position.y - 10.0
	_toast_label.position = Vector2(
		(viewport_size.x - _toast_label.size.x) * 0.5,
		anchor_y - _toast_label.size.y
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
	_sync_selection_state()
	_flash_touch_tool(tool_id)
	var count := _selected_node_ids().size()
	match tool_id:
		"delete":
			Grid.request_remove_selected_nodes()
			_show_toast_when_removed(count)
		"copy":
			_clipboard_push_selection(Settings.CLIPBOARD_MODE.COPY)
			if count > 0:
				_show_toast(tr("Copied %d node(s)") % count)
		"cut":
			_clipboard_push_selection(Settings.CLIPBOARD_MODE.CUT)
			if count > 0:
				_show_toast(tr("Cut %d node(s)") % count)
		"paste":
			_paste_clipboard()
		"select_all":
			Grid._request_mind("select_all_nodes_in_scene", null)
			_show_toast_after_selection()
		"deselect":
			_set_branch_mode(BranchMode.OFF)
			_clear_selection()
			_show_toast(tr("Selection cleared"))
		"branch":
			_toggle_branch_mode(BranchMode.BRANCH)
		"downstream":
			# Everything downstream of the selection, no target needed.
			_set_branch_mode(BranchMode.OFF)
			Grid._request_mind(
				"branch_selection", [_selected_node_ids().duplicate(true), -1, true]
			)
			_show_toast_after_selection()


func _flash_touch_tool(tool_id: String) -> void:
	# The adapter activates buttons directly, so the theme's pressed look never
	# shows. A short tint confirms the tap instead.
	var button := _tool_buttons.get(tool_id) as Button
	if button == null:
		return
	button.self_modulate = Color(0.55, 0.85, 1.0)
	var tween := create_tween()
	tween.tween_property(button, "self_modulate", Color.WHITE, 0.25)


func _show_toast_when_removed(previous_count: int) -> void:
	# Removal may be refused (entry nodes, nodes still referenced); the grid then
	# shows its own notification, so only report a real change.
	await get_tree().process_frame
	await get_tree().process_frame
	if _selected_node_ids().size() == 0 and previous_count > 0:
		_show_toast(tr("Deleted %d node(s)") % previous_count)


func _show_toast_after_selection() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	# Select-all runs inside the mind, so its own list holds the real count.
	var count := _selected_node_ids().size()
	var mind := _mind_object()
	if mind != null:
		var mind_ids = mind.get("_SELECTED_NODES_IDS")
		if mind_ids is Array:
			count = maxi(count, mind_ids.size())
	_show_toast(tr("Selected %d node(s)") % count)


func _clipboard_push_selection(mode) -> void:
	if _selected_node_ids().size() == 0:
		return
	Grid._request_mind("clean_clipboard", null)
	Grid._request_mind("clipboard_push_selection", mode)
	# Also publish the nodes to the system clipboard so they can be pasted into
	# another project or device.
	Grid._request_mind("os_clipboard_push", [[], "nodes", false])
	_last_os_clipboard = DisplayServer.clipboard_get()


func _normalized_clipboard(text: String) -> String:
	# Android may hand text back with different line endings or padding.
	return text.replace("", "").strip_edges()


func _os_clipboard_has_nodes() -> bool:
	var text := DisplayServer.clipboard_get()
	return text.find("\"arrow\"") >= 0 and text.find("\"chunk\"") >= 0


func _paste_clipboard() -> void:
	# Nodes copied elsewhere since our own copy win; otherwise the in-app
	# clipboard (which also supports cut) is used.
	var mind := _mind_object()
	var os_is_newer := (
		_os_clipboard_has_nodes()
		and _normalized_clipboard(DisplayServer.clipboard_get())
		!= _normalized_clipboard(_last_os_clipboard)
	)
	if os_is_newer or mind == null or not mind.clipboard_available():
		if _os_clipboard_has_nodes():
			Grid._request_mind(
				"os_clipboard_pull", [null, _view_center_document_offset()]
			)
			_show_toast(tr("Pasted from system clipboard"))
		else:
			_show_toast(tr("Nothing to paste"))
		return
	Grid._request_mind("clipboard_pull", _view_center_document_offset())
	_show_toast(tr("Pasted nodes"))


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
	# Stay on one line whenever it fits; only wrap inside a wide column, and
	# balance the width so the last line is never a single orphaned word.
	var viewport_width := get_viewport().get_visible_rect().size.x
	var max_width := viewport_width * 0.85 - 36.0
	var font := _toast_label.get_theme_font("font")
	var text_width := font.get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, TOAST_FONT_SIZE
	).x
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if text_width <= max_width:
		_toast_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		_toast_label.custom_minimum_size.x = 0.0
	else:
		var lines := ceili(text_width / max_width)
		_toast_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		_toast_label.custom_minimum_size.x = text_width / lines + TOAST_FONT_SIZE * 2.0
	_toast_label.modulate.a = 1.0
	_toast_label.visible = true
	_toast_tween = create_tween()
	_toast_tween.tween_interval(clampf(1.0 + text.length() * 0.04, 1.2, 4.0))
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
	_sync_selection_state()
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
			_on_touch_tool_pressed("copy")
			return true
		KEY_X:
			if not event.echo:
				_on_touch_tool_pressed("cut")
			return true
		KEY_V:
			if not event.echo:
				_on_touch_tool_pressed("paste")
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
