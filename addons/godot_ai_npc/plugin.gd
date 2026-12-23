@tool
extends EditorPlugin
## Offers to register the AINPC autoload when the plugin is enabled.

const AUTOLOAD_NAME := "AINPC"
const AUTOLOAD_PATH := "res://addons/godot_ai_npc/autoload/ai_npc.gd"


func _enable_plugin() -> void:
	if ProjectSettings.has_setting("autoload/" + AUTOLOAD_NAME):
		return
	if DisplayServer.get_name() == "headless":
		print("[godot-ai-npc] Add the autoload %s by hand: %s" % [AUTOLOAD_NAME, AUTOLOAD_PATH])
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "Godot AI NPC"
	dialog.dialog_text = "要加入自動載入 %s 嗎？\n加入後任何腳本都可以直接呼叫 %s.chat()。" % [AUTOLOAD_NAME, AUTOLOAD_NAME]
	dialog.ok_button_text = "加入"
	dialog.cancel_button_text = "不用"
	dialog.confirmed.connect(func() -> void: add_autoload_singleton(AUTOLOAD_NAME, AUTOLOAD_PATH))
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	EditorInterface.popup_dialog_centered(dialog)


func _disable_plugin() -> void:
	# scenes may still use it, so it is left for the user to remove
	if ProjectSettings.has_setting("autoload/" + AUTOLOAD_NAME):
		print("[godot-ai-npc] 自動載入 %s 還在。不再使用的話，請到「專案設定 → 全域」移除。" % AUTOLOAD_NAME)
