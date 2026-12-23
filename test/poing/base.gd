extends Control
# Shared part: a text log on screen, also printed, and a button to run the test again.

var log_box: RichTextLabel


func _ready() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 40)
	add_child(box)
	var title := Label.new()
	title.text = "\n\n" + ProjectSettings.get_setting("application/config/name")
	title.add_theme_font_size_override("font_size", 36)
	box.add_child(title)
	var button := Button.new()
	button.text = "Run test"
	button.custom_minimum_size = Vector2(0, 110)
	button.add_theme_font_size_override("font_size", 36)
	button.pressed.connect(run_test)
	box.add_child(button)
	log_box = RichTextLabel.new()
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_box.scroll_following = true
	log_box.add_theme_font_size_override("normal_font_size", 26)
	box.add_child(log_box)
	say("Godot " + Engine.get_version_info().string)
	await get_tree().create_timer(2.0).timeout
	run_test()


func say(text: String) -> void:
	print("[plugin-test] ", text)
	log_box.append_text(text + "\n")


func singleton(plugin_name: String) -> Object:
	var found := Engine.has_singleton(plugin_name)
	say("singleton %s: %s" % [plugin_name, "found" if found else "MISSING"])
	return Engine.get_singleton(plugin_name) if found else null


func run_test() -> void:
	pass
