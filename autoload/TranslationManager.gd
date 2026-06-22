extends Node

signal translation_changed()

const DEFAULT_LOCALE := "en"
const SIMPLIFIED_CHINESE := "zh_Hans"

const SUPPORTED_LANGUAGES := [
	{
		"code": DEFAULT_LOCALE,
		"name": "English",
	},
	{
		"code": SIMPLIFIED_CHINESE,
		"name": "简体中文",
	},
]

var current_language := DEFAULT_LOCALE
var selected_language := DEFAULT_LOCALE


func _ready() -> void:
	var current_profile := UserProfiles.get_profile()
	set_language(current_profile.language)


func get_available_languages() -> Array:
	return SUPPORTED_LANGUAGES.duplicate(true)


func set_language(language_code: String) -> void:
	var resolved_language := _resolve_language(language_code)
	selected_language = resolved_language
	current_language = resolved_language
	TranslationServer.set_locale(resolved_language)

	var current_profile := UserProfiles.get_profile()
	current_profile.language = selected_language
	current_profile.save()

	translation_changed.emit()


func _resolve_language(language_code: String) -> String:
	if language_code.is_empty():
		return _detect_system_language()
	if _is_supported_locale(language_code):
		return language_code
	return DEFAULT_LOCALE


func _detect_system_language() -> String:
	var locale := OS.get_locale()
	if locale.is_empty():
		return DEFAULT_LOCALE

	var normalized_locale := locale.replace("-", "_")
	if normalized_locale.begins_with("zh"):
		return SIMPLIFIED_CHINESE

	return DEFAULT_LOCALE


func _is_supported_locale(language_code: String) -> bool:
	return language_code in [DEFAULT_LOCALE, SIMPLIFIED_CHINESE]
