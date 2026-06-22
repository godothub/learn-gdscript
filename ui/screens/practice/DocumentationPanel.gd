class_name DocumentationPanel
extends RichTextLabel

@export var documentation_resource: Resource:
	set = set_documentation_resource

var documentation_references := PackedStringArray()


func setup() -> void:
	text = get_documentation_resource().get_references_as_bbcode(documentation_references)


func set_documentation_resource(new_documentation_resource: Resource) -> void:
	assert(
		(new_documentation_resource == null) or (new_documentation_resource is Documentation),
		"resource `%s` is not a Documentation resource" % [new_documentation_resource.resource_path],
	)
	documentation_resource = new_documentation_resource


func get_documentation_resource() -> Documentation:
	return documentation_resource as Documentation
