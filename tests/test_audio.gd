extends "res://tests/test_case.gd"


func test_files_and_missing() -> void:
	var audio: GameAudio = GameAudio.new()
	tree.root.add_child(audio)
	for sound: String in ["page_turn", "book_open", "book_close", "dice_roll", "seal", "click"]:
		eq(audio.play(sound), true, sound)
	eq(audio.play("gibt_es_nicht"), false, "fehlender Ton stürzt nicht ab")
	eq(audio.start_ambience(), true, "Kaminknistern")
	eq(audio.ambience_loops(), true, "läuft als Schleife")
	audio.set_volume(0.0)
	eq(AudioServer.is_bus_mute(0), true, "0 = stumm")
	audio.set_volume(1.0)
	eq(AudioServer.is_bus_mute(0), false, "wieder an")
	audio.queue_free()
	await tree.process_frame


func test_moods() -> void:
	var audio: GameAudio = GameAudio.new()
	tree.root.add_child(audio)
	audio.start_ambience()
	eq(audio.playing_loops(), ["fire_loop"] as Array[String], "Kamin")
	for mood: String in ["deep", "flesh"]:
		audio.fade_seconds = 0.05
		audio.set_mood(mood)
		audio.set_dread(1.0)
		await tree.create_timer(0.2).timeout
		var loops: Array[String] = audio.playing_loops()
		ok(loops.size() >= 2 and not loops.has("fire_loop"), mood + ": eigene Schleifen statt Kamin: %s" % [loops])
		var loud: float = audio.loop_volume(loops[-1])
		audio.set_dread(0.0)
		await tree.create_timer(0.2).timeout
		ok(audio.loop_volume(loops[-1]) < loud, mood + ": leiser bei klarem Kopf")
		audio.set_mood("")
		await tree.create_timer(0.2).timeout
		eq(audio.playing_loops(), ["fire_loop"] as Array[String], mood + ": wieder Kamin")
	for sound: String in ["ink", "whisper"]:
		eq(audio.play(sound), true, sound)
	audio.queue_free()
	await tree.process_frame


func test_places() -> void:
	var audio: GameAudio = GameAudio.new()
	tree.root.add_child(audio)
	audio.fade_seconds = 0.05
	audio.start_ambience()
	for place: String in GameAudio.PLACES:
		for sound: String in GameAudio.PLACES[place]:
			ok(audio._loops.has(sound), "%s: %s fehlt" % [place, sound])
	audio.set_mood("", "wind")
	await tree.create_timer(0.2).timeout
	eq(audio.playing_loops(), ["wind_loop"] as Array[String], "Schauplatz ersetzt den Kamin")
	audio.set_mood("deep", "meer")
	await tree.create_timer(0.2).timeout
	var loops: Array[String] = audio.playing_loops()
	ok(loops.has("breath_loop") and loops.has("wind_loop") and not loops.has("fire_loop"), "Stimmung und Schauplatz zusammen: %s" % [loops])
	audio.set_mood("", "gibt es nicht")
	await tree.create_timer(0.2).timeout
	eq(audio.playing_loops(), ["fire_loop"] as Array[String], "unbekannt: Kamin")
	var offered: Array = BookEditorEffects.PLACES.map(func(entry: Array) -> String: return entry[0]).filter(func(place: String) -> bool: return place != "")
	eq(offered, GameAudio.PLACES.keys(), "Werkstatt bietet alle Schauplätze an")
	audio.queue_free()
	await tree.process_frame


func test_outside() -> void:
	var audio: GameAudio = GameAudio.new()
	tree.root.add_child(audio)
	for calls: Array in Weather.CALLS.values():
		for sound: String in calls + ["thunder_far", "thunder_near"]:
			eq(audio.play(sound), true, "%s ist da" % sound)
	audio.start_ambience()
	audio.set_outside({"rain_loop": 0.5})
	audio._process(10.0)
	ok(audio._outside["rain_loop"].playing and is_equal_approx(audio._outside["rain_loop"].volume_linear, 0.5), "Regen vor dem Fenster")
	eq(audio.playing_loops(), ["fire_loop"] as Array[String], "drinnen bleibt es der Kamin")
	audio.set_mood("", "hoehle")
	audio._process(10.0)
	ok(audio._outside["rain_loop"].volume_linear < 0.2, "auf einer Seite mit eigenem Klang nur leise")
	audio.set_outside({})
	audio._process(10.0)
	ok(not audio._outside["rain_loop"].playing, "Regen hört auf")
	audio.queue_free()
	await tree.process_frame


func test_every_page_has_a_place() -> void:
	for file: String in DirAccess.get_files_at("res://stories"):
		var story: Story = Story.load_file("res://stories/" + file)
		for page: String in story.pages:
			ok(story.page(page)["sound"] != "" or story.mood != "", "%s, Seite %s: Klang" % [story.id, page])
