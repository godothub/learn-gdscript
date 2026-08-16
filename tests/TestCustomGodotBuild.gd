extends SceneTree


func _init() -> void:
	if not ClassDB.class_exists(&"GDScriptErrorChecker"):
		_fail("GDScriptErrorChecker is not available")
		return

	var checker := GDScriptErrorChecker.new()
	var valid_source := "extends RefCounted\nfunc run():\n\treturn\n"
	if checker.set_source(valid_source) != OK or checker.has_errors():
		_fail("The custom parser rejected valid GDScript")
		return

	var root := checker.get_root_parse_node()
	if root == null or not root.has_function(&"run"):
		_fail("The custom parser did not expose the GDScript AST")
		return

	var vector_source := (
		"class_name TEMP_CustomBuildVectorTest\n"
		+ "extends Node2D\n"
		+ "func level_up():\n"
		+ "\tscale += Vector2(0.2, 0.2)\n"
	)
	if checker.set_source(vector_source) != OK or checker.has_errors():
		_fail("The custom parser rejected the vector-assignment fixture")
		return
	root = checker.get_root_parse_node()
	var analyzer := GDScriptASTAnalyzer.new(root)
	var level_up := analyzer.get_function_named(&"level_up")
	var vector_expression := GDExpr.function_call(
		&"Vector2",
		GDExpr.literal(0.2, true),
		GDExpr.literal(0.2, true),
	)
	if not GDExpr.suite(
		GDExpr.assignment(
			GDExpr.identifier("scale"),
			vector_expression,
			GDAssignmentNode.OP_ADDITION,
		),
	).matches(level_up):
		_fail("The exposed AST did not match an augmented vector assignment")
		return

	var guarded_loop_source := (
		"class_name TEMP_CustomBuildLoopTest\n"
		+ "extends RefCounted\n"
		+ "func run(should_stop):\n"
		+ "\twhile true:\n"
		+ "\t\tif should_stop:\n"
		+ "\t\t\tbreak\n"
	)
	if checker.set_source(guarded_loop_source) != OK or checker.has_errors():
		_fail("The custom parser rejected the guarded-loop fixture")
		return
	root = checker.get_root_parse_node()
	var loop_analysis := GDScriptASTAnalyzer.new(root).analyze_ast()
	if loop_analysis.has_infinite_loop:
		_fail("A guarded loop was incorrectly classified as infinite")
		return

	var invalid_source := "extends RefCounted\nfunc broken(:\n\treturn\n"
	if checker.set_source(invalid_source) == OK or not checker.has_errors():
		_fail("The custom parser did not report invalid GDScript")
		return
	if checker.get_error_count() < 1 or checker.get_error(0).is_empty():
		_fail("The custom parser returned an empty diagnostic")
		return

	root = null
	checker = null
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
