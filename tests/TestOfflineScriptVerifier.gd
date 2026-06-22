extends SceneTree


func _init() -> void:
	print("[TEST] Offline Script Verifier")

	var failed := false
	failed = _run_case(
		"valid type-hinted script",
		"class_name TEMP_UserScript\nfunc run():\n\tvar vector: Vector2 = Vector2(1, 1)\n\tvar text: String = \"Hello\"\n\tvar whole_number: int = 4\n\tvar decimal_number: float = 3.14\n",
		-1,
	) or failed
	failed = _run_case(
		"unknown type hint",
		"class_name TEMP_UserScript\nfunc run():\n\tvar health: text = 100\n",
		GDScriptCodes.ErrorCode.NONEXISTENT_IDENTIFIER,
	) or failed
	failed = _run_case(
		"type mismatch",
		"class_name TEMP_UserScript\nfunc run():\n\tvar health: int = \"Some text\"\n",
		GDScriptCodes.ErrorCode.TYPE_MISMATCH,
	) or failed
	failed = _run_case(
		"missing function colon",
		"class_name TEMP_UserScript\nfunc run()\n\tvar health := 100\n",
		GDScriptCodes.ErrorCode.UNEXPECTED_EOL,
	) or failed
	failed = _run_case(
		"missing indented block",
		"class_name TEMP_UserScript\nfunc run():\nprint(\"Hello\")\n",
		GDScriptCodes.ErrorCode.INVALID_INDENTATION,
	) or failed
	failed = _run_case(
		"unterminated string",
		"class_name TEMP_UserScript\nfunc run():\n\tprint(\"Hello)\n",
		GDScriptCodes.ErrorCode.UNEXPECTED_EOL,
	) or failed
	failed = _run_case(
		"unclosed parenthesis",
		"class_name TEMP_UserScript\nfunc run():\n\tprint(\"Hello\"\n",
		GDScriptCodes.ErrorCode.UNEXPECTED_EOL,
	) or failed
	failed = _run_case(
		"unexpected closing delimiter",
		"class_name TEMP_UserScript\nfunc run():\n\tprint(\"Hello\"))\n",
		GDScriptCodes.ErrorCode.UNEXPECTED_CHARACTER,
	) or failed
	failed = _run_case(
		"incomplete assignment",
		"class_name TEMP_UserScript\nfunc run():\n\tvar health =\n",
		GDScriptCodes.ErrorCode.UNEXPECTED_CHARACTER,
	) or failed
	failed = _run_case(
		"missing variable name",
		"class_name TEMP_UserScript\nfunc run():\n\tvar = 100\n",
		GDScriptCodes.ErrorCode.MISPLACED_IDENTIFIER,
	) or failed
	failed = _run_case(
		"missing variable type",
		"class_name TEMP_UserScript\nfunc run():\n\tvar health:\n",
		GDScriptCodes.ErrorCode.MISPLACED_TYPE_IDENTIFIER,
	) or failed
	failed = _run_case(
		"incomplete operator expression",
		"class_name TEMP_UserScript\nfunc run():\n\tvar health := 100\n\thealth = health +\n",
		GDScriptCodes.ErrorCode.UNEXPECTED_CHARACTER,
	) or failed
	failed = _run_case(
		"duplicate declaration",
		"class_name TEMP_UserScript\nfunc run():\n\tvar health := 100\n\tvar health := 50\n",
		GDScriptCodes.ErrorCode.DUPLICATE_DECLARATION,
	) or failed
	failed = _run_case(
		"duplicate unicode variable declaration",
		"class_name TEMP_UserScript\nfunc run():\n\tvar 生命值 := 100\n\tvar 生命值 := 50\n",
		GDScriptCodes.ErrorCode.DUPLICATE_DECLARATION,
	) or failed
	failed = _run_case(
		"assignment in condition",
		"class_name TEMP_UserScript\nfunc run():\n\tvar health := 100\n\tif health = 100:\n\t\tprint(health)\n",
		GDQuestCodes.ErrorCode.ASSIGNMENT_IN_CONDITION,
	) or failed
	failed = _run_case(
		"for loop missing in",
		"class_name TEMP_UserScript\nfunc run():\n\tfor number range(5):\n\t\tprint(number)\n",
		GDScriptCodes.ErrorCode.IN_EXPECTED_AFTER_IDENTIFIER,
	) or failed
	failed = _run_case(
		"full-width punctuation",
		"class_name TEMP_UserScript\nfunc run():\n\tprint（\"Hello\"）\n",
		GDQuestCodes.ErrorCode.UNSUPPORTED_PUNCTUATION,
	) or failed
	failed = _run_case(
		"smart quote",
		"class_name TEMP_UserScript\nfunc run():\n\tprint(“Hello”)\n",
		GDQuestCodes.ErrorCode.UNSUPPORTED_PUNCTUATION,
	) or failed
	failed = _run_case(
		"native compiler fallback",
		"class_name TEMP_UserScript\nfunc run():\n\tunknown_function()\n",
		GDQuestCodes.ErrorCode.NATIVE_COMPILE_ERROR,
	) or failed

	if failed:
		_quit(1)
		return

	print("- Passed")
	_quit(0)


func _run_case(case_name: String, source: String, expected_code: int) -> bool:
	var verifier := OfflineScriptVerifier.new(source)
	verifier.test()

	if expected_code == -1:
		if verifier.errors.is_empty():
			return false
		printerr("Case '%s' expected no errors, got %d." % [case_name, verifier.errors.size()])
		for error: ScriptError in verifier.errors:
			printerr("  %s" % error)
		return true

	if verifier.errors.size() != 1:
		printerr("Case '%s' expected one error, got %d." % [case_name, verifier.errors.size()])
		return true

	var error := verifier.errors[0] as ScriptError
	if error.code != expected_code:
		printerr(
			"Case '%s' expected error code %d, got %d: %s"
			% [case_name, expected_code, error.code, error.message]
		)
		return true

	return false


func _quit(code: int) -> void:
	quit(code)
