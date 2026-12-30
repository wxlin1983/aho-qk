extends ConfirmationDialog
## Embedded confirmations inherit the owning controller's input policy before their buttons handle events.

func _input(event: InputEvent) -> void:
	if not preload("res://ui/pad_nav.gd").accepts(self, event):
		get_viewport().set_input_as_handled()
