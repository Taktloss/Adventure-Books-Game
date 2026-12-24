extends "res://tests/test_case.gd"
## Prüft den Testläufer selbst: Ein mitten im Test abgebrochenes Skript darf nie als bestanden gelten.


func test_aborted_tests_are_reported() -> void:
	var output: Array = []
	var code: int = OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--script", "res://tests/run_tests.gd", "--", "--suites-dir=res://tests/fixtures/runner", "--only=abbruch"], output, true)
	var text: String = "".join(output)
	eq(code, 1, "Exit-Code")
	ok("ok      abbruch.test_gut" in text, "guter Test besteht")
	for broken: String in ["direkt", "in_hilfsfunktion", "nach_warten"]:
		ok("FEHLER  abbruch.test_abbruch_" + broken in text, broken + " gemeldet")
		ok(not "ok      abbruch.test_abbruch_" + broken in text, broken + " nicht als ok")
	ok("4 Tests" in text and "3 fehlgeschlagen" in text, "Zusammenfassung")
