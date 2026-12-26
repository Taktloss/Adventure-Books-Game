extends SceneTree
## godot --headless --path . --script res://tests/run_tests.gd [-- --only=main,save]
## Ein Test besteht nur, wenn er bis zum Ende läuft und dabei kein Skriptfehler protokolliert wird.
## (GDScript bricht bei einem Laufzeitfehler nur die Funktion ab, der Aufrufer merkt davon nichts.)

const SUITES: Array[String] = ["runner", "story", "state", "sanity", "extras", "save", "settings", "page_view", "picture", "audio", "abook", "editor", "main", "speech", "keepsakes", "ways", "hero", "update", "sources", "integration"]
const TIMEOUT_SECONDS: int = 300


class ScriptErrors:
	extends Logger
	var _lock: Mutex = Mutex.new()
	var _found: PackedStringArray = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			_lock.lock()
			_found.append("Skriptfehler: %s (%s:%d)" % [rationale if not rationale.is_empty() else code, file, line])
			_lock.unlock()

	func take() -> PackedStringArray:
		_lock.lock()
		var out: PackedStringArray = _found.duplicate()
		_found.clear()
		_lock.unlock()
		return out


var _errors: ScriptErrors = ScriptErrors.new()
var _finished: bool = false


func _initialize() -> void:
	OS.add_logger(_errors)
	_run.call_deferred()


func _run() -> void:
	var suites: PackedStringArray = SUITES
	var dir: String = "res://tests"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			suites = arg.trim_prefix("--only=").split(",")
		elif arg.begins_with("--suites-dir="):
			dir = arg.trim_prefix("--suites-dir=")
	var total: int = 0
	var failed: int = 0
	var checks: int = 0
	for suite: String in suites:
		var path: String = "%s/test_%s.gd" % [dir, suite]
		var script: GDScript = load(path) as GDScript if ResourceLoader.exists(path) else null
		if script == null or not script.can_instantiate():
			printerr("FEHLER  %s: Testdatei lädt nicht" % suite)
			total += 1
			failed += 1
			continue
		for method: Dictionary in script.get_script_method_list():
			var method_name: String = method["name"]
			if not method_name.begins_with("test_"):
				continue
			total += 1
			var case: RefCounted = script.new()
			case.set("tree", self)
			_errors.take()
			_finished = false
			_run_case(case, method_name)
			var deadline: int = Time.get_ticks_msec() + TIMEOUT_SECONDS * 1000
			while not _finished and Time.get_ticks_msec() < deadline:
				await process_frame
			checks += case.get("checks")
			var failures: PackedStringArray = case.get("failures")
			failures.append_array(_errors.take())
			if not _finished:
				failures.append("Test endet nicht")
			elif int(case.get("checks")) == 0:
				failures.append("Test hat nichts geprüft")
			if failures.is_empty():
				print("ok      %s.%s" % [suite, method_name])
			else:
				failed += 1
				for failure: String in failures:
					printerr("FEHLER  %s.%s: %s" % [suite, method_name, failure])
	print("%d Tests, %d Prüfungen, %d fehlgeschlagen" % [total, checks, failed])
	await create_timer(0.3).timeout  # Tonwiedergabe auslaufen lassen
	OS.remove_logger(_errors)
	quit(1 if failed > 0 or total == 0 else 0)


func _run_case(case: RefCounted, method_name: String) -> void:
	await case.call("before")
	await case.call(method_name)
	await case.call("after")
	_finished = true
