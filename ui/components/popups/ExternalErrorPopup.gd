extends ColorRect

const TOP_LEVEL_POPUP_Z_INDEX := 100

@onready var _confirm_button := $PanelContainer/Column/Margin/Column/Buttons/ConfirmButton as Button


func _ready():
	z_index = TOP_LEVEL_POPUP_Z_INDEX
	_confirm_button.pressed.connect(hide)
	visibility_changed.connect(_on_visibility_changed)


func _on_visibility_changed() -> void:
	if visible and is_instance_valid(_confirm_button) and _confirm_button.is_inside_tree():
		_confirm_button.grab_focus()
