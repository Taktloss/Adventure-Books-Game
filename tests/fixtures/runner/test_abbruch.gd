extends "res://tests/test_case.gd"
## Absichtlich fehlerhafte Tests für tests/test_runner.gd: Der Testläufer muss jeden Abbruch melden.

var _nothing: RefCounted = null


func test_gut() -> void:
	ok(true, "läuft durch")


func test_abbruch_direkt() -> void:
	ok(true, "erste Prüfung")
	_nothing.call("gibt_es_nicht")
	ok(true, "nie erreicht")


func test_abbruch_in_hilfsfunktion() -> void:
	ok(true, "erste Prüfung")
	_break()
	ok(true, "läuft trotzdem weiter")


func test_abbruch_nach_warten() -> void:
	ok(true, "erste Prüfung")
	await tree.process_frame
	_nothing.call("gibt_es_nicht")


func _break() -> void:
	_nothing.call("gibt_es_nicht")
