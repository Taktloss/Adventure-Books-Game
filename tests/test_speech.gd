extends "res://tests/test_case.gd"
## Vorlesen: Jedes Stück, das ein Buch verlangen kann, muss in Narration.all_of() stehen, und die Stimmdateien müssen passen.

var dir: String


func before() -> void:
	dir = fresh_dir("speech")


func after() -> void:
	wipe(dir)


func _stories() -> Array[Story]:
	var out: Array[Story] = []
	for file: String in DirAccess.get_files_at("res://stories"):
		if file.ends_with(".json"):
			out.append(Story.load_file("res://stories/" + file))
	out.append(Story.load_file("res://geheim/das_leere_buch.json"))
	for name: String in DirAccess.get_directories_at(Story.COMIC_DIR) if DirAccess.dir_exists_absolute(Story.COMIC_DIR) else PackedStringArray():
		var comic: String = "%s/%s/book.json" % [Story.COMIC_DIR, name]
		if FileAccess.file_exists(comic):
			out.append(Story.load_file(comic))
	return out


func test_numbers() -> void:
	for pair: Array in [[0, "null"], [1, "eins"], [16, "sechzehn"], [21, "einundzwanzig"], [30, "dreißig"], [77, "siebenundsiebzig"],
			[100, "hundert"], [140, "hundertvierzig"]]:
		eq(Narration.number(pair[0]), pair[1], str(pair[0]))
	eq(Narration._change("−1 LP"), "Minus ein Lebenspunkt.", "Einzahl")
	eq(Narration._change("+3 LP"), "Plus drei Lebenspunkte.", "Mehrzahl")
	eq(Narration._change("−2 Stille"), "Minus zwei Stille.", "eigener Name")
	eq(Narration._change("Mut +1"), "Mut plus eins.", "Eigenschaft")
	eq(Narration._change("Spaten verloren"), "Spaten verloren.", "Gegenstand")


## Zufällige Durchgänge, auch verstört und mit Erinnerung: Es darf nie ein Stück fehlen.
func test_every_part_is_known() -> void:
	var random: RandomNumberGenerator = RandomNumberGenerator.new()
	random.seed = 5
	for story: Story in _stories():
		var known: Dictionary = {}
		for part: String in Narration.all_of(story):
			known[part] = true
		var missing: Dictionary = {}
		var endings: Array[String] = Achievements.ending_pages(story)
		for run: int in 250:
			var game: GameState = GameState.create(story, {} if run % 2 == 0 else {"runs": run, "last": endings[run % endings.size()]})
			for _step: int in 60:
				for part: String in Narration.page(game):
					if not known.has(part):
						missing[part] = true
				var options: Array[Dictionary] = game.options()
				if options[0]["kind"] == "restart":
					break
				var index: int = random.randi_range(0, options.size() - 1)
				if not game.fade_phantom(index):
					game.choose(index, random.randi_range(1, 20))
		eq(missing.keys(), [], "fehlt in " + story.id)


func _write_pack(path: String, parts: Array[String]) -> void:
	var clip: PackedByteArray = FileAccess.get_file_as_bytes("res://tests/fixtures/ton.ogg.bin")
	var index: Dictionary = {}
	var data: PackedByteArray = []
	for part: String in parts:
		index[Narration.key(part)] = [data.size(), clip.size()]
		data.append_array(clip)
	var head: PackedByteArray = JSON.stringify(index).to_utf8_buffer()
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_32(head.size())
	file.store_buffer(head)
	file.store_buffer(data)


func test_speaker_plays_parts() -> void:
	var speaker: Speaker = Speaker.new()
	tree.root.add_child(speaker)
	var path: String = dir.path_join("probe.stimme")
	_write_pack(path, ["Eins:", "Weiter."])
	speaker.voice = "probe"
	speaker._packs[Speaker.pack_path("probe", "buch")] = Speaker.read_pack(path)
	speaker.speak("1: Weiter.", ["Eins:", "Weiter."], "buch")
	eq(speaker.last_recorded, true, "Aufnahme")
	eq(speaker.is_speaking(), true, "liest")
	await tree.process_frame
	await tree.process_frame
	eq(speaker._queue.size(), 1, "erstes Stück läuft")
	speaker.stop()
	eq(speaker._queue.size(), 0, "angehalten")
	speaker.speak("1: Zurück.", ["Eins:", "Zurück."], "buch")
	eq(speaker.last_recorded, false, "fehlt ein Stück, liest das System alles")
	speaker.voice = Speaker.SYSTEM
	speaker.speak("1: Weiter.", ["Eins:", "Weiter."], "buch")
	eq(speaker.last_recorded, false, "abgewählt")
	speaker.rate = 1.4
	ok(is_equal_approx(speaker._player.pitch_scale * speaker._pitch.pitch_scale, 1.0), "Tonhöhe bleibt")
	speaker.stop()
	speaker.queue_free()
	await tree.process_frame


func test_broken_packs() -> void:
	var path: String = dir.path_join("kaputt.stimme")
	for bytes: PackedByteArray in [PackedByteArray(), PackedByteArray([1]), PackedByteArray([255, 255, 255, 0, 1]), PackedByteArray([2, 0, 0, 0, 91, 93])]:
		var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(bytes)
		file.close()
		eq(Speaker.read_pack(path), {}, "abgelehnt")
	eq(Speaker.read_pack(dir.path_join("fehlt.stimme")), {}, "fehlt")


## Beide Stimmen kennen jedes Buch vollständig, und jede Aufnahme lässt sich abspielen.
func test_recordings_are_complete() -> void:
	for voice: String in ["erzaehler", "erzaehlerin"]:
		for story: Story in _stories():
			_check_pack(voice, story.id, Narration.all_of(story))
	var presets: String = FileAccess.get_file_as_string("res://export_presets.cfg")
	eq(presets.count("assets/stimme/*.stimme"), 2, "wird mitgegeben")


func _check_pack(voice: String, pack: String, parts: Array[String]) -> void:
	var content: Dictionary = Speaker.read_pack(Speaker.pack_path(voice, pack))
	ok(not content.is_empty(), "Stimmdatei %s/%s" % [voice, pack])
	if content.is_empty():
		return
	var missing: Array[String] = []
	for part: String in parts:
		var place: Variant = content["index"].get(Narration.key(part))
		if not place is Array:
			missing.append(part)
			continue
		var clip: AudioStream = AudioStreamOggVorbis.load_from_buffer(content["data"].slice(int(place[0]), int(place[0] + place[1])))
		if clip == null or clip.get_length() < 0.15 or clip.get_length() > part.length() / 5.0 + 3.0:
			missing.append(part)
	eq(missing, [] as Array[String], "%s/%s" % [voice, pack])
