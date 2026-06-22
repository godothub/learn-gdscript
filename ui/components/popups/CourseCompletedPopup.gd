class_name CourseCompletedPopup
extends CanvasLayer

signal course_list_requested
signal main_menu_requested

@onready var _title_label := $PanelContainer/Column/Margin/Column/Title as Label
@onready var _summary_label := $PanelContainer/Column/Margin/Column/Summary as RichTextLabel
@onready var _course_list_button := $PanelContainer/Column/Margin/Column/Buttons/CourseListButton as Button
@onready var _main_menu_button := $PanelContainer/Column/Margin/Column/Buttons/MainMenuButton as Button

@onready var _title := _title_label.text
@onready var _summary := _summary_label.text


func _ready() -> void:
	hide()
	_course_list_button.pressed.connect(course_list_requested.emit)
	_main_menu_button.pressed.connect(main_menu_requested.emit)
	_update_translations()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED:
		_update_translations()


func popup() -> void:
	show()
	_course_list_button.grab_focus()


func _update_translations() -> void:
	if not is_node_ready():
		return
	_title_label.text = tr(_title)
	_summary_label.text = tr(_summary)
