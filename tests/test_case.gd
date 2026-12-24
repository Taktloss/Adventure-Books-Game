extends RefCounted
## Kleine Testbasis: Methoden mit Präfix "test_" werden von run_tests.gd ausgeführt.

var tree: SceneTree
var failures: PackedStringArray = []
var checks: int = 0


func ok(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)


func eq(actual: Variant, expected: Variant, message: String) -> void:
	checks += 1
	if typeof(actual) != typeof(expected) or actual != expected:
		failures.append("%s: erwartet %s, erhalten %s" % [message, str(expected), str(actual)])


## Wird vor und nach jedem Test aufgerufen.
func before() -> void:
	pass


func after() -> void:
	pass


static func fresh_dir(name: String) -> String:
	var base: String = OS.get_environment("ABENTEUERBUCH_TEST_DIR")
	if base.is_empty():
		base = OS.get_cache_dir().path_join("abenteuerbuch-tests")
	var dir: String = base.path_join("%d-%s" % [OS.get_process_id(), name])
	wipe(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


static func wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub: String in DirAccess.get_directories_at(dir):
		wipe(dir.path_join(sub))
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
