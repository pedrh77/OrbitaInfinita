@tool
extends EditorPlugin

var android_export := AndroidExport.new()


func _enter_tree() -> void:
	add_export_plugin(android_export)


func _exit_tree() -> void:
	remove_export_plugin(android_export)


class AndroidExport extends EditorExportPlugin:
	func _get_name() -> String:
		return "OrbitaPlatform"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray([ProjectSettings.globalize_path("res://addons/orbita_platform/orbita-platform.aar")])

	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray([
			"com.google.android.gms:play-services-ads:25.5.0",
			"com.google.android.ump:user-messaging-platform:4.0.0",
		])
