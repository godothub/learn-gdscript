# Verifies a GDScript file using Godot's native compiler.
#
# Older GDQuest builds could use an optional parser wrapper class to extract
# detailed diagnostics. Official Godot 4.7 does not expose that parser API at
# runtime, so this verifier falls back to native GDScript.reload() and local
# diagnostics for the course's common mistakes.
#
# Usage:
#
# var verifier = OfflineScriptVerifier.new(script_text)
# verifier.test()
# var errors: Array = verifier.errors
#
# Where `errors` is an array of ScriptErrors
#
class_name OfflineScriptVerifier
extends ScriptVerifier

const PARSE_WRAPPER_CLASS := "GDScriptErrorChecker"

static var _variable_type_hint_regex := RegEx.create_from_string(
	"^\\s*(?:var|const)\\s+(?<name>[^\\s:=]+)\\s*:\\s*(?<type>[A-Za-z_][A-Za-z0-9_]*)\\s*(?:=\\s*(?<value>.*))?$"
)
static var _function_signature_regex := RegEx.create_from_string(
	"^\\s*func\\s+[^\\(]*\\((?<params>[^)]*)\\)\\s*(?:->\\s*(?<return_type>[A-Za-z_][A-Za-z0-9_]*))?\\s*:"
)
static var _typed_parameter_regex := RegEx.create_from_string(
	"(?<name>[^,\\s:]+)\\s*:\\s*(?<type>[A-Za-z_][A-Za-z0-9_]*)"
)
static var _declaration_regex := RegEx.create_from_string(
	"^\\s*(?<kind>var|const|func)\\s+(?<name>[^\\s:=\\(]+)"
)
static var _missing_variable_name_regex := RegEx.create_from_string(
	"^\\s*var\\s*(?::|=|$)"
)
static var _missing_function_name_regex := RegEx.create_from_string(
	"^\\s*func\\s*(?:\\(|:|$)"
)
static var _missing_variable_type_regex := RegEx.create_from_string(
	"^\\s*(?:var|const)\\s+[^\\s:=]+\\s*:\\s*(?:=|$)"
)
static var _missing_return_type_regex := RegEx.create_from_string(
	"^\\s*func\\s+[^\\(]*\\([^)]*\\)\\s*->\\s*(?::|$)"
)
static var _assignment_without_value_regex := RegEx.create_from_string(
	"(^|[^=!<>])=\\s*$"
)
static var _integer_literal_regex := RegEx.create_from_string("^[+-]?\\d+$")
static var _float_literal_regex := RegEx.create_from_string(
	"^[+-]?(?:(?:\\d+\\.\\d*)|(?:\\.\\d+)|(?:\\d+(?:\\.\\d*)?[eE][+-]?\\d+))$"
)

static var _opening_delimiters := {
	"(": ")",
	"[": "]",
	"{": "}",
}
static var _closing_delimiters := {
	")": "(",
	"]": "[",
	"}": "{",
}
static var _unsupported_punctuation_replacements := {
	"（": "(",
	"）": ")",
	"［": "[",
	"］": "]",
	"【": "[",
	"】": "]",
	"｛": "{",
	"｝": "}",
	"，": ",",
	"；": ";",
	"：": ":",
	"。": ".",
	"＝": "=",
	"＋": "+",
	"－": "-",
	"＊": "*",
	"／": "/",
	"％": "%",
	"“": "\"",
	"”": "\"",
	"‘": "'",
	"’": "'",
}

static var _primitive_types := {
	"bool": true,
	"int": true,
	"float": true,
	"String": true,
	"StringName": true,
	"NodePath": true,
	"Vector2": true,
	"Vector2i": true,
	"Rect2": true,
	"Rect2i": true,
	"Vector3": true,
	"Vector3i": true,
	"Transform2D": true,
	"Vector4": true,
	"Vector4i": true,
	"Plane": true,
	"Quaternion": true,
	"AABB": true,
	"Basis": true,
	"Transform3D": true,
	"Projection": true,
	"Color": true,
	"RID": true,
	"Object": true,
	"Callable": true,
	"Signal": true,
	"Dictionary": true,
	"Array": true,
	"PackedByteArray": true,
	"PackedInt32Array": true,
	"PackedInt64Array": true,
	"PackedFloat32Array": true,
	"PackedFloat64Array": true,
	"PackedStringArray": true,
	"PackedVector2Array": true,
	"PackedVector3Array": true,
	"PackedColorArray": true,
	"Variant": true,
	"void": true,
}

# Array[ScriptError]
var errors := []
var _wrap_instance: RefCounted


func _init(new_script_text: String) -> void:
	super(new_script_text)
	pass


func test() -> void:
	_update_instance_if_missing()
	if _wrap_instance:
		@warning_ignore("unsafe_method_access")
		if _wrap_instance.has_errors():
			errors = []
			var lines := _new_script_text.split("\n")
			@warning_ignore("unsafe_method_access")
			for i: int in _wrap_instance.get_error_count():
				@warning_ignore("unsafe_method_access")
				var error_line: int = _wrap_instance.get_error_line(i)
				@warning_ignore("unsafe_method_access")
				error_line = clampi(error_line - 1, 0, lines.size()-1)
				var line_text := lines[error_line]
				@warning_ignore("unsafe_method_access")
				var error_data := make_error_from_data(
					1,
					_wrap_instance.get_error(i) as String,
					"gdscript",
					-1,
					error_line,
					line_text.length() - line_text.strip_edges(true, false).length(),
					line_text.strip_edges(false).length(),
				)
				errors.push_back(error_data)
		else:
			errors = []
	else:
		_test_with_native_gdscript()


func _update_instance_if_missing() -> void:
	if _wrap_instance == null and ClassDB.class_exists(PARSE_WRAPPER_CLASS):
		_wrap_instance = ClassDB.instantiate(PARSE_WRAPPER_CLASS)
		@warning_ignore("unsafe_method_access")
		_wrap_instance.set_source(_new_script_text)


func get_class_ast() -> RefCounted:
	_update_instance_if_missing()
	if _wrap_instance:
		@warning_ignore("unsafe_method_access")
		return _wrap_instance.get_root_parse_node()
	return null


static func make_error_from_data(
		severity: int,
		message: String,
		source: String,
		code: int,
		line: int,
		character_start: int,
		character_end: int,
) -> ScriptError:
	var error_block := {
		"severity": severity,
		"message": message,
		"source": source,
		"code": code,
		"range": {
			"start": {
				"line": line,
				"character": character_start,
			},
			"end": {
				"line": line,
				"character": character_end,
			},
		},
	}

	var error = ScriptError.new()
	error.from_JSON(error_block)
	return error


func _test_with_native_gdscript() -> void:
	errors = []

	var static_error := _find_first_static_error()
	if static_error:
		errors = [static_error]
		return

	var script := GDScript.new()
	script.source_code = _new_script_text
	var result := script.reload()
	if result == OK:
		return

	errors = [_make_generic_native_compile_error()]


func _find_first_static_error() -> ScriptError:
	var lines := _new_script_text.split("\n")

	var punctuation_error := _check_unsupported_punctuation(lines)
	if punctuation_error:
		return punctuation_error

	var structural_error := _check_structural_errors(lines)
	if structural_error:
		return structural_error

	var indentation_error := _check_missing_indented_blocks(lines)
	if indentation_error:
		return indentation_error

	var duplicate_declaration_error := _check_duplicate_declarations(lines)
	if duplicate_declaration_error:
		return duplicate_declaration_error

	for line_index in lines.size():
		var line := lines[line_index]
		var error := _check_line_for_missing_colon(line, line_index)
		if error:
			return error

		error = _check_line_for_control_flow_errors(line, line_index)
		if error:
			return error

		error = _check_line_for_type_hint_errors(line, line_index)
		if error:
			return error

		error = _check_line_for_function_type_errors(line, line_index)
		if error:
			return error

		error = _check_line_for_incomplete_statements(line, line_index)
		if error:
			return error

	return null


func _check_unsupported_punctuation(lines: PackedStringArray) -> ScriptError:
	for line_index in lines.size():
		var line := lines[line_index]
		var string_quote := ""
		var character_index := 0
		while character_index < line.length():
			var character := line[character_index]

			if not string_quote.is_empty():
				if character == "\\":
					character_index += 2
					continue
				if character == string_quote:
					string_quote = ""
				character_index += 1
				continue

			if character == "#":
				break
			if character == "\"" or character == "'":
				string_quote = character
				character_index += 1
				continue
			if _unsupported_punctuation_replacements.has(character):
				return _make_line_error(
					tr("Unsupported punctuation \"%s\". Use \"%s\" instead.") % [
						character,
						_unsupported_punctuation_replacements[character],
					],
					line_index,
					character_index,
					character_index + 1,
					GDQuestCodes.ErrorCode.UNSUPPORTED_PUNCTUATION,
				)

			character_index += 1

	return null


func _check_structural_errors(lines: PackedStringArray) -> ScriptError:
	var delimiter_stack := []
	for line_index in lines.size():
		var line := lines[line_index]
		var string_quote := ""
		var string_start_column := -1
		var character_index := 0
		while character_index < line.length():
			var character := line[character_index]

			if not string_quote.is_empty():
				if character == "\\":
					character_index += 2
					continue
				if character == string_quote:
					string_quote = ""
				character_index += 1
				continue

			if character == "#":
				break
			if character == "\"" or character == "'":
				string_quote = character
				string_start_column = character_index
				character_index += 1
				continue
			if _opening_delimiters.has(character):
				delimiter_stack.push_back({
					"character": character,
					"line": line_index,
					"column": character_index,
				})
			elif _closing_delimiters.has(character):
				if delimiter_stack.is_empty() or delimiter_stack[-1]["character"] != _closing_delimiters[character]:
					return _make_line_error(
						tr("Unexpected closing \"%s\".") % character,
						line_index,
						character_index,
						character_index + 1,
						GDScriptCodes.ErrorCode.UNEXPECTED_CHARACTER,
					)
				delimiter_stack.pop_back()

			character_index += 1

		if not string_quote.is_empty():
			return _make_line_error(
				tr("Unterminated string. Add a matching closing quote."),
				line_index,
				string_start_column,
				line.length(),
				GDScriptCodes.ErrorCode.UNEXPECTED_EOL,
			)

	if not delimiter_stack.is_empty():
		var delimiter_data: Dictionary = delimiter_stack[-1]
		var opening := delimiter_data["character"] as String
		return _make_line_error(
			tr("Expected closing \"%s\" for \"%s\".") % [_opening_delimiters[opening], opening],
			delimiter_data["line"] as int,
			delimiter_data["column"] as int,
			(delimiter_data["column"] as int) + 1,
			GDScriptCodes.ErrorCode.UNEXPECTED_EOL,
		)

	return null


func _check_missing_indented_blocks(lines: PackedStringArray) -> ScriptError:
	for line_index in lines.size():
		var line := lines[line_index]
		var code := _strip_inline_comment(line).strip_edges()
		if code.is_empty() or not _is_block_opener(code):
			continue

		var next_code_line := _find_next_code_line(lines, line_index + 1)
		var block_indent := _indent_width(line)
		if next_code_line == -1:
			return _make_line_error(
				tr("Expected an indented block after \"%s\".") % _get_block_opener_name(code),
				line_index,
				_first_non_space_column(line),
				line.strip_edges(false).length(),
				GDScriptCodes.ErrorCode.INVALID_INDENTATION,
			)

		if _indent_width(lines[next_code_line]) <= block_indent:
			return _make_line_error(
				tr("Expected an indented block after \"%s\".") % _get_block_opener_name(code),
				next_code_line,
				_first_non_space_column(lines[next_code_line]),
				lines[next_code_line].strip_edges(false).length(),
				GDScriptCodes.ErrorCode.INVALID_INDENTATION,
			)

	return null


func _check_duplicate_declarations(lines: PackedStringArray) -> ScriptError:
	var scopes := [
		{
			"indent": -1,
			"names": {},
		},
	]

	for line_index in lines.size():
		var line := lines[line_index]
		var code := _strip_inline_comment(line).strip_edges()
		if code.is_empty():
			continue

		var indent := _indent_width(line)
		while scopes.size() > 1 and indent <= scopes[-1]["indent"]:
			scopes.pop_back()

		var declaration_match := _declaration_regex.search(code)
		if declaration_match:
			var name := declaration_match.get_string("name")
			var names := scopes[-1]["names"] as Dictionary
			if names.has(name):
				return _make_line_error(
					tr("The name \"%s\" is already declared in this scope.") % name,
					line_index,
					line.find(name),
					line.find(name) + name.length(),
					GDScriptCodes.ErrorCode.DUPLICATE_DECLARATION,
				)
			names[name] = true

		if _is_block_opener(code):
			scopes.push_back({
				"indent": indent,
				"names": {},
			})

	return null


func _check_line_for_missing_colon(line: String, line_index: int) -> ScriptError:
	var code := _strip_inline_comment(line).strip_edges()
	if code.is_empty() or code.ends_with(":"):
		return null

	var message := ""
	if code.begins_with("func ") and code.contains(")"):
		message = tr("Expected \":\" after \")\".")
	elif code.begins_with("if "):
		message = tr("Expected \":\" after \"if\" condition.")
	elif code.begins_with("elif "):
		message = tr("Expected \":\" after \"elif\" condition.")
	elif code.begins_with("for "):
		message = tr("Expected \":\" after \"for\" condition.")
	elif code.begins_with("while "):
		message = tr("Expected \":\" after \"while\" condition.")
	elif code == "else":
		message = tr("Expected \":\" after \"else\".")
	elif code.begins_with("match "):
		message = tr("Expected \":\" after \"match\" expression.")

	if message.is_empty():
		return null

	return _make_line_error(
		message,
		line_index,
		_first_non_space_column(line),
		line.strip_edges(false).length(),
		GDScriptCodes.ErrorCode.UNEXPECTED_EOL,
	)


func _check_line_for_control_flow_errors(line: String, line_index: int) -> ScriptError:
	var code := _strip_inline_comment(line).strip_edges()
	if code.is_empty():
		return null

	var condition := ""
	var condition_start := -1
	if code.begins_with("if "):
		condition = code.trim_prefix("if ").trim_suffix(":").strip_edges()
		condition_start = line.find("if ") + 3
	elif code.begins_with("elif "):
		condition = code.trim_prefix("elif ").trim_suffix(":").strip_edges()
		condition_start = line.find("elif ") + 5
	elif code.begins_with("while "):
		condition = code.trim_prefix("while ").trim_suffix(":").strip_edges()
		condition_start = line.find("while ") + 6

	if not condition.is_empty():
		var assignment_index := _find_standalone_assignment_operator(condition)
		if assignment_index >= 0:
			return _make_line_error(
				tr("Use \"==\" to compare values in a condition. A single \"=\" assigns a value."),
				line_index,
				condition_start + assignment_index,
				condition_start + assignment_index + 1,
				GDQuestCodes.ErrorCode.ASSIGNMENT_IN_CONDITION,
			)

	if code.begins_with("for "):
		var for_body := code.trim_prefix("for ").trim_suffix(":").strip_edges()
		if not _contains_word(for_body, "in"):
			return _make_line_error(
				tr("Expected \"in\" in the for loop."),
				line_index,
				_first_non_space_column(line),
				line.strip_edges(false).length(),
				GDScriptCodes.ErrorCode.IN_EXPECTED_AFTER_IDENTIFIER,
			)

	return null


func _check_line_for_type_hint_errors(line: String, line_index: int) -> ScriptError:
	var match := _variable_type_hint_regex.search(line)
	if not match:
		return null

	var declared_type := match.get_string("type")
	if not _is_known_type(declared_type):
		return _make_line_error(
			tr("Could not find type \"%s\" in the current scope.") % declared_type,
			line_index,
			match.get_start("type"),
			match.get_end("type"),
			GDScriptCodes.ErrorCode.NONEXISTENT_IDENTIFIER,
		)

	var value := _strip_inline_comment(match.get_string("value")).strip_edges()
	if value.is_empty():
		return null

	var value_type := _infer_literal_type(value)
	if value_type.is_empty() or _types_are_compatible(declared_type, value_type):
		return null

	var variable_name := match.get_string("name")
	return _make_line_error(
		tr("Cannot assign a value of type %s to variable \"%s\" with specified type %s.") % [
			value_type,
			variable_name,
			declared_type,
		],
		line_index,
		match.get_start("value"),
		match.get_end("value"),
		GDScriptCodes.ErrorCode.TYPE_MISMATCH,
	)


func _check_line_for_function_type_errors(line: String, line_index: int) -> ScriptError:
	var match := _function_signature_regex.search(line)
	if not match:
		return null

	var return_type := match.get_string("return_type")
	if not return_type.is_empty() and not _is_known_type(return_type):
		return _make_line_error(
			tr("Could not find type \"%s\" in the current scope.") % return_type,
			line_index,
			match.get_start("return_type"),
			match.get_end("return_type"),
			GDScriptCodes.ErrorCode.NONEXISTENT_IDENTIFIER,
		)

	var params := match.get_string("params")
	for param_match in _typed_parameter_regex.search_all(params):
		var param_type := param_match.get_string("type")
		if not _is_known_type(param_type):
			var params_start := match.get_start("params")
			return _make_line_error(
				tr("Could not find type \"%s\" in the current scope.") % param_type,
				line_index,
				params_start + param_match.get_start("type"),
				params_start + param_match.get_end("type"),
				GDScriptCodes.ErrorCode.NONEXISTENT_IDENTIFIER,
			)

	return null


func _check_line_for_incomplete_statements(line: String, line_index: int) -> ScriptError:
	var code := _strip_inline_comment(line).strip_edges()
	if code.is_empty():
		return null

	if _missing_variable_name_regex.search(code):
		return _make_line_error(
			tr("Expected variable name after \"var\"."),
			line_index,
			_first_non_space_column(line),
			line.strip_edges(false).length(),
			GDScriptCodes.ErrorCode.MISPLACED_IDENTIFIER,
		)

	if _missing_function_name_regex.search(code):
		return _make_line_error(
			tr("Expected function name after \"func\"."),
			line_index,
			_first_non_space_column(line),
			line.strip_edges(false).length(),
			GDScriptCodes.ErrorCode.MISPLACED_IDENTIFIER,
		)

	if _missing_variable_type_regex.search(code) and not code.contains(":="):
		return _make_line_error(
			tr("Expected type after \":\"."),
			line_index,
			line.find(":"),
			line.strip_edges(false).length(),
			GDScriptCodes.ErrorCode.MISPLACED_TYPE_IDENTIFIER,
		)

	if _missing_return_type_regex.search(code):
		return _make_line_error(
			tr("Expected type after \"->\"."),
			line_index,
			line.find("->"),
			line.strip_edges(false).length(),
			GDScriptCodes.ErrorCode.MISPLACED_TYPE_IDENTIFIER,
		)

	if _assignment_without_value_regex.search(code):
		return _make_line_error(
			tr("Expected an expression after \"=\"."),
			line_index,
			line.rfind("="),
			line.strip_edges(false).length(),
			GDScriptCodes.ErrorCode.UNEXPECTED_CHARACTER,
		)

	var last_character := code.substr(code.length() - 1, 1)
	if ["+", "-", "*", "/", "%"].has(last_character):
		return _make_line_error(
			tr("Expected expression after \"%s\" operator.") % last_character,
			line_index,
			line.rfind(last_character),
			line.strip_edges(false).length(),
			GDScriptCodes.ErrorCode.UNEXPECTED_CHARACTER,
		)
	if last_character == ".":
		return _make_line_error(
			tr("Expected identifier after \".\" for attribute access."),
			line_index,
			line.rfind("."),
			line.strip_edges(false).length(),
			GDScriptCodes.ErrorCode.UNEXPECTED_CHARACTER,
		)

	return null


func _make_generic_native_compile_error() -> ScriptError:
	var line_index := _find_first_code_line()
	var line := _new_script_text.split("\n")[line_index]
	return _make_line_error(
		tr("The script did not pass Godot 4.7's compiler check, but this app could not identify a more specific error."),
		line_index,
		_first_non_space_column(line),
		line.strip_edges(false).length(),
		GDQuestCodes.ErrorCode.NATIVE_COMPILE_ERROR,
	)


func _find_first_code_line() -> int:
	var lines := _new_script_text.split("\n")
	for line_index in lines.size():
		var line := lines[line_index].strip_edges()
		if line.is_empty() or line.begins_with("#") or line.begins_with("@"):
			continue
		if line.begins_with("class_name TEMP_UserScript") and line_index + 1 < lines.size():
			continue
		return line_index
	return 0


func _make_line_error(
	message: String,
	line: int,
	character_start: int,
	character_end: int,
	code := -1,
) -> ScriptError:
	character_start = maxi(character_start, 0)
	character_end = maxi(character_end, character_start)
	return make_error_from_data(1, message, "gdscript", code, line, character_start, character_end)


func _strip_inline_comment(line: String) -> String:
	var string_quote := ""
	var character_index := 0
	while character_index < line.length():
		var character := line[character_index]
		if not string_quote.is_empty():
			if character == "\\":
				character_index += 2
				continue
			if character == string_quote:
				string_quote = ""
			character_index += 1
			continue

		if character == "\"" or character == "'":
			string_quote = character
		elif character == "#":
			return line.left(character_index)
		character_index += 1

	return line


func _first_non_space_column(line: String) -> int:
	return line.length() - line.strip_edges(true, false).length()


func _indent_width(line: String) -> int:
	return line.length() - line.strip_edges(true, false).length()


func _find_next_code_line(lines: PackedStringArray, from_index: int) -> int:
	for line_index in range(from_index, lines.size()):
		var code := _strip_inline_comment(lines[line_index]).strip_edges()
		if not code.is_empty():
			return line_index
	return -1


func _find_standalone_assignment_operator(text: String) -> int:
	for character_index in text.length():
		if text[character_index] != "=":
			continue

		var previous_character := text[character_index - 1] if character_index > 0 else ""
		var next_character := text[character_index + 1] if character_index + 1 < text.length() else ""
		if previous_character in ["=", "!", "<", ">"] or next_character == "=":
			continue
		return character_index
	return -1


func _contains_word(text: String, word: String) -> bool:
	var search_from := 0
	while search_from < text.length():
		var found := text.find(word, search_from)
		if found == -1:
			return false

		var before := text[found - 1] if found > 0 else ""
		var after := text[found + word.length()] if found + word.length() < text.length() else ""
		if not _is_identifier_character(before) and not _is_identifier_character(after):
			return true

		search_from = found + word.length()
	return false


func _is_identifier_character(character: String) -> bool:
	return (
		(character >= "a" and character <= "z")
		or (character >= "A" and character <= "Z")
		or (character >= "0" and character <= "9")
		or character == "_"
	)


func _get_block_opener_name(code: String) -> String:
	if code.begins_with("func "):
		return "func"
	if code.begins_with("if "):
		return "if"
	if code.begins_with("elif "):
		return "elif"
	if code == "else:":
		return "else"
	if code.begins_with("for "):
		return "for"
	if code.begins_with("while "):
		return "while"
	if code.begins_with("match "):
		return "match"
	return ":"


func _is_block_opener(code: String) -> bool:
	if not code.ends_with(":"):
		return false
	if _missing_return_type_regex.search(code):
		return false
	return (
		code.begins_with("func ")
		or code.begins_with("if ")
		or code.begins_with("elif ")
		or code == "else:"
		or code.begins_with("for ")
		or code.begins_with("while ")
		or code.begins_with("match ")
	)


func _is_known_type(type_name: String) -> bool:
	if _primitive_types.has(type_name):
		return true
	if ClassDB.class_exists(type_name):
		return true

	for global_class in ProjectSettings.get_global_class_list():
		if str(global_class.get("class", "")) == type_name:
			return true

	return false


func _infer_literal_type(value: String) -> String:
	if value.begins_with("\"") or value.begins_with("'"):
		return "String"
	if value == "true" or value == "false":
		return "bool"
	if _integer_literal_regex.search(value):
		return "int"
	if _float_literal_regex.search(value):
		return "float"
	for type_name in [
		"Vector2",
		"Vector2i",
		"Vector3",
		"Vector3i",
		"Color",
		"Array",
		"Dictionary",
	]:
		if value.begins_with(type_name + "(") or value.begins_with(type_name + "["):
			return type_name
	if value.begins_with("["):
		return "Array"
	if value.begins_with("{"):
		return "Dictionary"
	return ""


func _types_are_compatible(declared_type: String, value_type: String) -> bool:
	if declared_type == value_type or declared_type == "Variant":
		return true
	if declared_type == "float" and value_type == "int":
		return true
	return false
