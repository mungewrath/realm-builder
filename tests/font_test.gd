extends SceneTree

# Font coverage tests: the project must ship its own default font (so web
# and mobile never depend on OS font fallback), and every non-ASCII
# character used in scripts, scenes, the manual and settings labels must
# have a glyph in it. Catches missing-symbol regressions (like the old
# restart/placement glyphs) before an export reaches a phone.

var failed := false

const EXTRA_REQUIRED := ["✓", "✕", "·", "—", "–", "•", "…"]

func _initialize() -> void:
	_test_font_setting()
	_test_glyph_coverage()
	print("RESULT: %s" % ["PASS" if not failed else "FAIL"])
	quit(1 if failed else 0)

func _fail(msg: String) -> void:
	failed = true
	print("FAIL: " + msg)

func _project_font():
	var path = ProjectSettings.get_setting("gui/theme/custom_font", "")
	if String(path) == "":
		_fail("gui/theme/custom_font is not set; default font has no guaranteed mobile glyph coverage")
		return null
	var res = load(String(path))
	if res == null or not (res is Font):
		_fail("custom font does not load as a Font: " + String(path))
		return null
	return res

func _test_font_setting() -> void:
	var font = _project_font()
	if font == null:
		return
	if not font.has_char(ord("A")):
		_fail("bundled font is missing basic Latin")
	if not FileAccess.file_exists("res://fonts/LICENSE-DejaVu.txt"):
		_fail("bundled font license file missing")

func _test_glyph_coverage() -> void:
	var font = _project_font()
	if font == null:
		return
	var needed := {}
	for ch in EXTRA_REQUIRED:
		needed[ch] = true
	for path in _source_files():
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			_fail("cannot read " + path)
			continue
		var text := f.get_as_text()
		for i in text.length():
			var cp := text.unicode_at(i)
			if cp > 127:
				needed[text[i]] = true
	if needed.is_empty():
		_fail("no non-ASCII text found to check; scanner broken?")
		return
	for ch in needed:
		if not font.has_char(ord(ch)):
			_fail("font lacks glyph %s (U+%04X)" % [ch, ord(ch)])
	# Explicitly verify the building-placement symbols.
	for ch in ["✓", "✕"]:
		if not font.has_char(ord(ch)):
			_fail("placement glyph missing: " + ch)

func _source_files() -> Array:
	var out := []
	_add_dir(out, "res://scripts", ".gd")
	_add_dir(out, "res://scenes", ".tscn")
	for path in ["res://MANUAL.md", "res://settings/game_settings.cfg"]:
		if FileAccess.file_exists(path):
			out.append(path)
	return out

func _add_dir(out: Array, dir_path: String, suffix: String) -> void:
	var da := DirAccess.open(dir_path)
	if da == null:
		_fail("cannot open " + dir_path)
		return
	da.list_dir_begin()
	var name := da.get_next()
	while name != "":
		if not da.current_is_dir() and name.ends_with(suffix):
			out.append(dir_path + "/" + name)
		name = da.get_next()
	da.list_dir_end()
