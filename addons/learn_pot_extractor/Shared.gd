@tool
extends RefCounted


static var GLOSSARY_RE := RegEx.create_from_string(r"\[url=(?!http)[^\]]+\]([^\[]+)\[\/url\]")


static func fix_glossary_entries(raw_string: String, out_did_find: Array) -> String:
	var finds := GLOSSARY_RE.search_all(raw_string)
	out_did_find.resize(1)
	out_did_find[0] = not finds.is_empty()
	
	for i in range(finds.size()-1, -1, -1):
		var find: RegExMatch = finds[i]
		raw_string = raw_string.substr(0, find.get_start()) + '[glossary term="%s"]' % [find.get_string(1)] + raw_string.substr(find.get_end())
	return raw_string
