class_name GDScriptASTAnalyzer
extends GDScriptLocalAnalyzer


var root
var _constant_cache := {}


func _init(student_class) -> void:
	root = student_class


func get_function_named(name: StringName):
	if root.has_function(name):
		return root.get_member(name).get_as_function_node()
	return null


func get_var_named(name: StringName):
	if root.has_member(name):
		var member = root.get_member(name)
		if member.get_type() == _constant("GDNode", "VARIABLE"):
			return member.get_as_signal_variable_node()
	return null


func get_function_parameter_name(function, index: int) -> StringName:
	if index >= function.get_parameters().size():
		return &""
	return function.get_parameters()[index].get_identifier().name


func get_statement_assignment(function_node, assignee: StringName, starting_from_index := 0):
	var statements = function_node.get_body().get_statements()
	for i: int in range(starting_from_index, statements.size()):
		var assign_statement = statements[i]
		if assign_statement.get_type() != _constant("GDNode", "ASSIGNMENT"):
			continue
		var assignee_node = assign_statement.get_assignee()
		if assignee_node and assignee_node.name == assignee:
			return assign_statement
	return null


func get_statement_call_named(function_node, name: StringName, starting_from_index := 0):
	var statements = function_node.get_body().get_statements()
	for i: int in range(starting_from_index, statements.size()):
		var call_statement = statements[i]
		if call_statement.get_type() == _constant("GDNode", "CALL") and call_statement.get_function_name() == name:
			return call_statement
	return null


func get_local_var_named(function_node, name: StringName, starting_from_index := 0):
	var statements = function_node.get_body().get_statements()
	for i: int in range(starting_from_index, statements.size()):
		var var_statement = statements[i]
		if var_statement.get_type() == _constant("GDNode", "VARIABLE") and var_statement.get_identifier().name == name:
			return var_statement
	return null


func find_any_recursive_function() -> String:
	var functions := []
	for member in root.get_members():
		if member.get_type() != _constant("GDMember", "FUNCTION"):
			continue
		functions.push_back(member.get_as_function_node())
	for function in functions:
		var function_name = function.get_identifier().get_name()
		var statements = function.get_body().get_statements()
		for statement in statements:
			if statement.get_type() == _constant("GDNode", "CALL") and statement.get_function_name() == function_name:
				return function_name
	return ""


func has_infinite_while_loop() -> bool:
	var functions := []
	for member in root.get_members():
		if member.get_type() != _constant("GDMember", "FUNCTION"):
			continue
		functions.push_back(member.get_as_function_node())
	for function in functions:
		if _check_body_for_infinite_while(function.get_body()):
			return true
	return false


func _check_body_for_infinite_while(suite) -> bool:
	var statements = suite.get_statements()
	for statement in statements:
		var statement_type = statement.get_type()
		if statement_type == _constant("GDNode", "FOR"):
			if _check_body_for_infinite_while(statement.get_loop()):
				return true
		elif statement_type == _constant("GDNode", "FUNCTION"):
			if _check_body_for_infinite_while(statement.get_body()):
				return true
		elif statement_type == _constant("GDNode", "IF"):
			var false_block = statement.get_false_block()
			if (
				_check_body_for_infinite_while(statement.get_true_block()) or
				(false_block and _check_body_for_infinite_while(false_block))
			):
				return true
		elif statement_type == _constant("GDNode", "MATCH"):
			for branch in statement.get_branches():
				if _check_body_for_infinite_while(branch.get_block()):
					return true
		elif statement_type == _constant("GDNode", "WHILE"):
			if _is_while_loop_infinite(statement):
				return true
			if _check_body_for_infinite_while(statement.get_loop()):
				return true
		elif statement_type == _constant("GDNode", "LAMBDA"):
			if _check_body_for_infinite_while(statement.get_function().get_body()):
				return true
		elif statement_type == _constant("GDNode", "VARIABLE"):
			var initializer = statement.get_initializer()
			if initializer and initializer.get_type() == _constant("GDNode", "LAMBDA"):
				if _check_body_for_infinite_while(initializer.get_function().get_body()):
					return true
	return false


func _is_while_loop_infinite(loop) -> bool:
	if _has_break_statement(loop.get_loop()):
		return false

	var condition = loop.get_condition()
	# true, 1, -1.2
	if condition.get_type() == _constant("GDNode", "LITERAL"):
		var value: Variant = condition.get_reduced_value()
		if (
			(value is bool and value == true) or
			(value is int and value != 0) or
			(value is float and value != 0.0)
		):
			return true

	# 'not false', 'not 0', !false
	if (
		condition.get_type() == _constant("GDNode", "UNARY_OP") and
		condition.get_operation() == _constant("GDUnaryOpNode", "OP_LOGIC_NOT")
	):
		var operand = condition.get_operand()
		if operand.get_type() == _constant("GDNode", "LITERAL"):
			var value: Variant = operand.get_reduced_value()
			if (
				(value is bool and value == false) or
				(value is int and value == 0) or
				(value is float and value == 0.0)
			):
				return true

	# math that amounts to non zero
	if condition.get_type() == _constant("GDNode", "BINARY_OP"):
		if (
			condition.get_left_operand().get_type() == _constant("GDNode", "LITERAL") and
			condition.get_right_operand().get_type() == _constant("GDNode", "LITERAL")
		):
			var value: Variant = condition.get_reduced_value()
			if (
				(value is bool and value == true) or
				(value is int and value != 0) or
				(value is float and value != 0.0)
			):
				return true

	# TODO: ultimately we aren't catching function calls that will always return true

	return false


func _has_break_statement(body) -> bool:
	for statement in body.get_statements():
		var statement_type = statement.get_type()
		if statement_type == _constant("GDNode", "BREAK"):
			return true
		elif statement_type == _constant("GDNode", "IF"):
			if (
				_has_break_statement(statement.get_true_block()) or
				_has_break_statement(statement.get_false_block())
			):
				return true
		elif statement_type == _constant("GDNode", "MATCH"):
			for branch in statement.get_branches():
				if _has_break_statement(branch.get_block()):
					return true
	return false


func _constant(source_class: StringName, constant_name: StringName) -> int:
	var key := "%s.%s" % [source_class, constant_name]
	if _constant_cache.has(key):
		return _constant_cache[key]
	if not ClassDB.class_exists(source_class):
		_constant_cache[key] = -1
		return -1
	var value := ClassDB.class_get_integer_constant(source_class, constant_name)
	_constant_cache[key] = value
	return value
