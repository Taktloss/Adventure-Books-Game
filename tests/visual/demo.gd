extends Node
## Sichtpruefung der 3D-Welt mit nummerierten Testseiten.
## Aufruf: godot --path . res://tests/visual/demo.tscn -- --out=<Ordner> [--only=menu,open,turn,read,dice,pick]
## Ohne --out laeuft die Szene interaktiv (Klick = Buch, Pfeile = blaettern, W = wuerfeln, Esc = schliessen).

var tavern: Tavern
var out_dir := ""
var only: PackedStringArray = []
var page := 1
var failures := 0
var count := 5
var dice := Vector2i(1, 20)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
		elif a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
		elif a.begins_with("--books="):
			count = int(a.trim_prefix("--books="))
		elif a.begins_with("--dice="):
			var ab := a.trim_prefix("--dice=").split("-")
			dice = Vector2i(int(ab[0]), int(ab[1]))
	tavern = preload("res://scenes/tavern.tscn").instantiate()
	add_child(tavern)
	# Reihenfolge wie im Spiel; --books=n zeigt nur die ersten n
	var infos: Array[Dictionary] = [
		{"title": "Schatten über Grauenfels", "subtitle": "Ein Abenteuer", "cover_color": Color("#5a1a1a"), "emblem": "dragon", "sealed": false},
		{"title": "Die Krone der Toten", "subtitle": "", "cover_color": Color("#1f3a2e"), "emblem": "skull", "sealed": false},
		{"title": "Der Sternenturm", "subtitle": "", "cover_color": Color("#1c2b52"), "emblem": "star", "sealed": false},
		{"title": "Der Ruf der Tiefe", "subtitle": "", "cover_color": Color("#1a2a20"), "emblem": "deep", "sealed": false},
		{"title": "Das schreiende Buch", "subtitle": "", "cover_color": Color("#4a2a1a"), "emblem": "flesh", "sealed": false},
	]
	infos.resize(clampi(count, 1, 5))
	tavern.setup_books(infos)
	if out_dir == "":
		return
	await _run()
	print("FERTIG, Fehler: ", failures)
	get_tree().quit(1 if failures > 0 else 0)


var _story: Story = Story.load_file("res://stories/schatten_ueber_grauenfels.json")


func want(id: String) -> bool:
	return only.is_empty() or only.has(id)


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func shot(id: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join(id + ".png"))


func shots(prefix: String, times: Array) -> void:
	var t0 := Time.get_ticks_msec()
	for t: float in times:
		var left := t - (Time.get_ticks_msec() - t0) / 1000.0
		if left > 0.0:
			await wait(left)
		await shot("%s_%03d" % [prefix, int(t * 100)])


func _run() -> void:
	await wait(0.8)
	if want("perf"):
		await _perf("Menue")
	if want("menu"):
		await shot("menu")
		tavern.set_hovered(0)
		await wait(0.6)
		await shot("menu_hover")
		tavern.set_hovered(-1)
		tavern.shake_sealed(mini(1, count - 1))
		await wait(0.12)
		await shot("menu_shake")
		await wait(0.6)
	var vp_ := get_viewport()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--aa="): # Stufe (0..3), Nachglaettung (0 aus, 1 FXAA, 2 SMAA)
			vp_.msaa_3d = int(a[5]) as Viewport.MSAA
			vp_.screen_space_aa = int(a[6]) as Viewport.ScreenSpaceAA
	if want("cost"): # was kostet welcher Effekt im Menue
		var e := tavern._set.environment
		await _perf("alles")
		var at := tavern._attributes
		for q: Array in [[e, "ssr_enabled"], [e, "ssao_enabled"], [e, "volumetric_fog_enabled"], [e, "glow_enabled"], [at, "dof_blur_far_enabled"], [at, "dof_blur_near_enabled"], [tavern._set.key_light, "shadow_enabled"], [tavern._set._elixir_group, "visible"]]:
			var was: Variant = q[0].get(q[1])
			q[0].set(q[1], false)
			await _perf("ohne " + q[1])
			q[0].set(q[1], was)
		for name: String in ["table", "cover", "leather"]:
			for m in tavern.find_children("*", "MeshInstance3D", true, false):
				if m.material_override is ShaderMaterial and (m.material_override as ShaderMaterial).shader.resource_path.get_file() == name + ".gdshader":
					m.visible = false
					m.set_meta("off", true)
			await _perf("ohne Netz " + name)
			for m in tavern.find_children("*", "MeshInstance3D", true, false):
				if m.has_meta("off"):
					m.visible = true
					m.remove_meta("off")
	if want("wet") or want("wetperf"):
		tavern.set_aftermath(3, "wet")
		await wait(1.0)
		if want("wetperf"):
			await _perf("Menue nass")
		else:
			await shot("menu_wet")
			await wait(2.3)
			await shot("menu_wet2")
			tavern.set_aftermath(3, "")
	for kind: String in ["scale", "gold", "scorched", "fleshend", "all"]:
		if want(kind) or want(kind + "perf"):
			if kind == "all":
				tavern.set_aftermath(3, "wet")
				tavern.set_aftermath(0, "scorched")
			if kind == "fleshend" or kind == "all":
				tavern.set_aftermath(4, "flesh")
			else:
				tavern.set_aftermath(0, kind)
			await wait(1.0)
			if want(kind + "perf"):
				await _perf("Menue " + kind)
				if kind == "all":
					await _peak("Oeffnen all", func() -> void: await tavern.open_book(0, null, null))
					await _peak("Schliessen all", func() -> void: await tavern.close_book())
			else:
				await shot("menu_" + kind)
			for i in count:
				tavern.set_aftermath(i, "")
	if want("stir"):
		for k in 2:
			tavern._books[3].stir(1.0 - k, k)
			await shot("stir_%d" % k)
		tavern._books[3].stir(0.0, 0.0)
	if want("books"):
		for i in tavern._books.size():
			var b := tavern._books[i]
			var p := tavern._camera.unproject_position(b.global_transform * Book3D.CLOSED_CENTER)
			check(tavern.book_at(p) == i, "book_at %d" % i)
			# auch nahe den Ecken, damit sich keine zwei Buecher ueberdecken
			for c: Vector2 in [Vector2(-0.48, -0.68), Vector2(0.48, -0.68), Vector2(-0.48, 0.68), Vector2(0.48, 0.68)]:
				var q := tavern._camera.unproject_position(b.global_transform * (Book3D.CLOSED_CENTER + Vector3(c.x, Book3D.SPINE, c.y)))
				check(tavern.book_at(q) == i and get_viewport().get_visible_rect().has_point(q), "book_at %d Ecke %s" % [i, c])
		check(tavern.book_at(Vector2(5, 5)) == -1, "book_at leer")
	# Eckmarken und Muster nur fuer die Trefferpruefung, sonst die echten Spielseiten
	var real := not want("pick") or only.is_empty()
	var pg := func(id: String, fallback: int) -> Array[Texture2D]:
		var out: Array[Texture2D] = [test_page(fallback), test_page(fallback + 1)]
		if real:
			var state := GameState.create(_story)
			state.page_id = id
			var view := PageView.new()
			add_child(view)
			out = view.show_state(state)
		return out
	var first: Array[Texture2D] = pg.call("1", 1)
	var l := first[0]
	var r := first[1]
	if want("ribbon"):
		await tavern.open_book(0, l, r)
		await wait(0.6)
		tavern.turn_page(test_page(7), test_page(8), true, 1)
		for k in 40:
			await shot("rib_%02d" % k)
			await wait(0.03)
		await wait(0.5)
		var t0 := Time.get_ticks_msec()
		tavern.close_book()
		while tavern._books[0].cover_open > 0.01:
			await get_tree().process_frame
		var t1 := Time.get_ticks_msec()
		while tavern._open >= 0:
			await get_tree().process_frame
		print("ZEIT Deckel %d ms, Tisch %d ms" % [t1 - t0, Time.get_ticks_msec() - t0])
	if want("hitch"):
		tavern.set_mood("deep")
		await _peak("Oeffnen Stimmung", func() -> void: await tavern.open_book(mini(3, count - 1), l, r))
		await wait(1.0)
		await _peak("Schliessen Stimmung", func() -> void: await tavern.close_book())
		await wait(1.0)
		tavern.set_mood("")
		for k in 2:
			await _peak("Oeffnen ohne", func() -> void: await tavern.open_book(0, l, r))
			await tavern.close_book()
			await wait(1.0)
	if want("aa"):
		await wait(0.5)
		await _perf("Menue")
		await shot("aa_menu")
		await _peak("Oeffnen", func() -> void: await tavern.open_book(0, l, r))
		await wait(1.0)
		await shot("aa_read")
		await _perf("Lesen")
		await _peak("Blaettern", func() -> void: await tavern.turn_page(test_page(7), test_page(8), true, 6))
		await _peak("Schliessen", func() -> void: await tavern.close_book())
		await wait(0.5)
	if want("deep") or want("deepperf"):
		tavern.set_mood("deep")
	if want("flesh") or want("fleshperf"):
		tavern.set_mood("flesh")
	if want("open"):
		shots("open", [0.5, 1.0, 1.4, 1.7, 2.0, 2.3, 2.6, 3.0])
	await tavern.open_book(mini(3 if want("deep") else 4 if want("flesh") else 0, count - 1), l, r)
	await wait(0.3)
	await shot("read")
	if want("deepperf") or want("fleshperf"):
		await wait(1.6)
		await _perf("Lesen Stimmung")
		tavern.turn_page(test_page(7), test_page(8), true, 6)
		await _perf("Blaettern Stimmung")
	if want("still"): # feste Bildfolge (--fixed-fps 60) zum Vergleich zweier Staende
		for q in tavern.find_children("*", "GPUParticles3D", true, false):
			q.visible = false
		await wait(2.0)
		await shot("still_read")
		tavern.turn_page(test_page(7), test_page(8), true, 2)
		await wait(0.6)
		await shot("still_turn")
		await wait(2.0)
		await tavern.close_book()
		await wait(2.0)
		await shot("still_menu")
	if want("moodcycle"):
		var before := []
		tavern.set_mood("deep")
		await wait(2.0)
		check(tavern._set._mood > 0.99, "Stimmung nach 2 s voll")
		await tavern.close_book()
		await wait(1.6)
		check(tavern._set._mood == 0.0 and tavern._damp == 0.0, "Stimmung nach dem Schließen weg")
		for d in tavern._set._lamps:
			before.append(d.light.light_color == d.color and (d.light.base_energy if d.light is FlickerLight else d.light.light_energy) == d.energy or d.light == tavern._set.reading_candle)
		check(not before.has(false), "Lichter exakt auf Ausgangswerten")
		tavern.set_mood("deep")
		tavern.open_book(0, l, r)
		await wait(1.2)
		await tavern.close_book()
		await wait(1.6)
		check(tavern._set._mood == 0.0 and tavern._mood == 0.0, "Stimmung nach Abbruch weg")
		tavern.set_aftermath(3, "wet")
		tavern.set_aftermath(3, "wet")
		check(tavern._after.size() == 1, "nass")
		tavern.set_aftermath(3, "")
		check(tavern._after.is_empty() and tavern._set._elixir_group.position == Vector3.ZERO, "wieder trocken")
		tavern.set_aftermath(99, "wet")
	if want("pick"):
		if real:
			await tavern.turn_page(test_page(1), test_page(2), true, 1)
			await wait(0.6)
		await _pick()
	if want("turn"):
		shots("fwd", [0.12, 0.3, 0.45, 0.6, 0.8, 1.0])
		var p2: Array[Texture2D] = pg.call("2", 3)
		await tavern.turn_page(p2[0], p2[1], true, 1)
		await wait(0.2)
		await shot("read2")
		shots("back", [0.2, 0.45, 0.8])
		await tavern.turn_page(l, r, false, 1)
		await wait(0.2)
		shots("multi", [0.3, 0.55, 0.8, 1.1])
		var p3: Array[Texture2D] = pg.call("5", 11)
		await tavern.turn_page(p3[0], p3[1], true, 5)
		await wait(0.2)
		await shot("read3")
	if want("roll"):
		shots("roll", [0.2, 0.5, 0.8, 1.1, 1.4, 1.7, 1.95, 2.4])
		await tavern.roll_d20(20)
		await wait(0.2)
		tavern.hide_die()
		await wait(0.9)
	if want("dice"):
		for n in range(dice.x, dice.y + 1):
			tavern._speed = 1.0
			tavern.roll_d20.call_deferred(n)
			await get_tree().process_frame
			tavern._speed = 8.0
			while tavern._rolling:
				await get_tree().process_frame
			tavern._speed = 1.0
			await wait(0.35)
			await shot("d20_%02d" % n)
		tavern.hide_die()
		await wait(0.9)
	if want("close"):
		shots("close", [0.4, 0.8, 1.1, 1.4, 1.9])
		await tavern.close_book()
		await wait(0.6)
		await shot("closed")
	if want("perf"):
		await _perf("Lesen")
		tavern.turn_page(test_page(7), test_page(8), true, 6)
		await _perf("Blaettern")
	if want("ink"): # Tonwerte an den echten Seiten beurteilen
		for id: String in ["4", "22", "25"]:
			var pages: Array[Texture2D] = pg.call(id, 1)
			await tavern.turn_page(pages[0], pages[1], true, 1)
			await wait(0.4)
			await shot("ink_" + id)
	if want("live"):
		await _live()
	if want("abort"):
		await tavern.close_book()
		for delay: float in [0.0, 0.7, 1.9]:
			tavern.open_book(0, l, r)
			await wait(delay)
			check(tavern._open == 0, "Aufschlagen laeuft")
			var t0 := Time.get_ticks_msec()
			await tavern.close_book()
			print("     Tisch nach %.2f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
			check(tavern._open == -1, "Abbruch beim Aufschlagen nach %.1f s" % delay)
		await tavern.open_book(0, l, r)
		tavern.turn_page(test_page(5), test_page(6), true, 6)
		await wait(0.3)
		await tavern.close_book()
		check(tavern._open == -1, "Abbruch beim Blättern")
		await tavern.open_book(0, l, r)
		tavern.roll_d20(7)
		await wait(0.5)
		await tavern.close_book()
		check(tavern._open == -1 and not tavern._die.visible, "Abbruch beim Würfeln")
		await wait(0.5)
		await shot("after_abort")


## Bewegte Seite: Helligkeit steigt je Bild an und muss im gerenderten Bild ohne
## Rueckspruenge folgen, auf der liegenden Seite und auf dem fliegenden Blatt.
func _live() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(1024, 1448)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var patch := ColorRect.new()
	patch.size = vp.size
	vp.add_child(patch)
	var book := tavern._books[0]
	for flying: bool in [false, true]:
		if flying:
			book.set_leaf(0, test_page(2), vp.get_texture())
			book.pose_leaf(0, 0.72, 0, 1, 0.95)
			book.set_page(0, test_page(1))
		else:
			book.set_page(0, vp.get_texture())
		var frames: Array[Image] = []
		for v: float in [0.0, 1.0]:
			patch.color = Color(v, v, v)
			await wait(0.2)
			await RenderingServer.frame_post_draw
			frames.append(get_viewport().get_texture().get_image())
		var best := Vector2i.ZERO
		var span := 0.0
		for x in range(0, frames[0].get_width(), 16):
			for y in range(0, frames[0].get_height(), 16):
				var d := frames[1].get_pixel(x, y).g - frames[0].get_pixel(x, y).g
				if d > span:
					span = d
					best = Vector2i(x, y)
		var last := -1.0
		var back := 0.0
		var distinct := {}
		for i in 40:
			var v := i / 39.0
			patch.color = Color(v, v, v)
			await RenderingServer.frame_post_draw
			var g := get_viewport().get_texture().get_image().get_pixelv(best).g
			back = maxf(back, last - g)
			distinct[snappedf(g, 0.004)] = true
			last = g
		check(span > 0.25 and back < 0.02 and distinct.size() > 18, "Bewegte Seite %s: Hub %.2f, groesster Ruecksprung %.3f, %d Stufen" % ["fliegend" if flying else "liegend", span, back, distinct.size()])
	book.hide_leaves()
	vp.queue_free()


## GPU-Zeit je Bild (Zeitstempel der Grafikkarte) und CPU-Zeit fuers Rendern.
## GPU-Zeit jedes Bildes waehrend eines Ablaufs.
func _peak(id: String, act: Callable) -> void:
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var done := [false]
	var run := func() -> void:
		await act.call()
		done[0] = true
	run.call()
	var gpu: Array[float] = []
	var worst := 0
	var last := Time.get_ticks_usec()
	while not done[0]:
		await RenderingServer.frame_post_draw
		if Time.get_ticks_usec() - last > 40000:
			print("RUCKLER %s Bild %d: %.0f ms" % [id, gpu.size(), (Time.get_ticks_usec() - last) / 1000.0])
		worst = maxi(worst, Time.get_ticks_usec() - last)
		last = Time.get_ticks_usec()
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	print("LAENGSTES BILD %s: %.1f ms" % [id, worst / 1000.0])
	gpu.sort()
	print("SPITZE %s: Median %.2f, P99 %.2f, Max %.2f ms (%d Bilder)" % [id, gpu[gpu.size() / 2], gpu[int(gpu.size() * 0.99)], gpu[-1], gpu.size()])


func _perf(id: String) -> void:
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var gpu: Array[float] = []
	var cpu := 0.0
	for i in 100:
		await RenderingServer.frame_post_draw
		if i >= 20:
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid) / 80.0
	gpu.sort()
	print("LEISTUNG %s %s: GPU Median %.2f ms, 95%% %.2f ms, CPU %.2f ms" % [id, get_viewport().get_texture().get_size(), gpu[40], gpu[76], cpu])


## Seitenecken: Weltpunkt -> Bild -> page_at muss dieselbe uv liefern.
func _pick() -> void:
	for side in 2:
		for uv: Vector2 in [Vector2(0.005, 0.005), Vector2(0.995, 0.005), Vector2(0.005, 0.995), Vector2(0.995, 0.995), Vector2(0.5, 0.5), Vector2(0.25, 0.8), Vector2(0.75, 0.9)]:
			var book := tavern._books[0]
			var hit := tavern.page_at(tavern._camera.unproject_position(book.page_point(side, uv)))
			check(hit.get("side", -1) == side and (hit.get("uv", Vector2(9, 9)) as Vector2).distance_to(uv) < 0.004, "page_at Seite %d %s -> %s" % [side, uv, hit])
	check(tavern.page_at(Vector2(4, 4)).is_empty(), "page_at neben dem Buch")
	# Gegenprobe gegen das tatsaechlich gerenderte Bild: Eckmarken der Testseite suchen
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var sc := Vector2(img.get_size()) / get_viewport().get_visible_rect().size
	for side in 2:
		for c: Vector2 in [Vector2(40, 40), Vector2(984, 40), Vector2(40, 1408), Vector2(984, 1408)]:
			var p := tavern._camera.unproject_position(tavern._books[0].page_point(side, c / Vector2(1024, 1448))) * sc
			var best := Color.WHITE
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					var q := img.get_pixelv(Vector2i(p) + Vector2i(dx, dy))
					if q.g < best.g:
						best = q
			check(best.r - best.g > 0.18, "Eckmarke sichtbar Seite %d %s Farbe %s" % [side, c, best])


func check(ok: bool, what: String) -> void:
	print("OK   " if ok else "FEHLER ", what)
	if not ok:
		failures += 1


## Testseite wie im Spiel: SubViewport mit transparentem Grund.
func test_page(n: int) -> Texture2D:
	var vp := SubViewport.new()
	vp.size = Vector2i(1024, 1448)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var c := Control.new()
	vp.add_child(c)
	var ink := Color(0.13, 0.07, 0.04)
	for p: Vector2 in [Vector2(40, 40), Vector2(984, 40), Vector2(40, 1408), Vector2(984, 1408)]:
		var m := ColorRect.new()
		m.color = Color(0.8, 0.05, 0.02)
		m.size = Vector2(16, 16)
		m.position = p - Vector2(8, 8)
		c.add_child(m)
	var font := load("res://assets/textures/cover_font.otf")
	var add := func(text: String, y: float, h: float, fs: int, center: bool) -> void:
		var lab := Label.new()
		lab.text = text
		lab.position = Vector2(110, y)
		lab.size = Vector2(804, h)
		lab.autowrap_mode = TextServer.AUTOWRAP_WORD
		lab.add_theme_font_override("font", font)
		lab.add_theme_font_size_override("font_size", fs)
		lab.add_theme_color_override("font_color", ink)
		if center:
			lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c.add_child(lab)
		lab.size = Vector2(804, h)
	if n % 2 == 1:
		var names := ["forest", "tavern", "dragon", "bridge", "wolf", "witch"]
		var path := "res://assets/illustrations/%s.png" % names[(n / 2) % names.size()]
		if ResourceLoader.exists(path):
			var tr := TextureRect.new()
			tr.texture = load(path)
			tr.position = Vector2(72, 90)
			tr.size = Vector2(880, 620)
			c.add_child(tr)
		add.call("Der Finsterwald", 740, 90, 64, true)
		add.call("Lebenspunkte 12 / 12\nStärke +1   Geschick +2   Verstand +1\nRucksack: Laterne, Seil", 880, 300, 36, false)
	else:
		add.call("Der Weg gabelt sich zwischen uralten Eichen. Links drängen sich die Stämme so dicht, dass kein Mondlicht den Boden erreicht. Rechts schlängelt sich ein Pfad an einem Bach entlang, und irgendwo weiter vorn heult ein Wolf.\n\nDu hebst die Laterne. Frische Spuren im Schlamm führen in beide Richtungen, und du weißt, dass die Nacht noch lang ist.", 110, 800, 38, false)
		add.call("Links in den Wald  →  Seite 2", 1020, 60, 40, false)
		add.call("Rechts den Pfad entlang  →  Seite 3", 1110, 60, 40, false)
	add.call(str(n), 1340, 60, 40, true)
	return vp.get_texture()


func _unhandled_input(e: InputEvent) -> void:
	if out_dir != "":
		return
	if e is InputEventMouseMotion:
		tavern.set_hovered(tavern.book_at(e.position))
	elif e is InputEventMouseButton and e.pressed:
		var i := tavern.book_at(e.position)
		if i == 0:
			tavern.open_book(0, test_page(1), test_page(2))
		elif i >= 0:
			tavern.shake_sealed(i)
		else:
			print(tavern.page_at(e.position))
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_RIGHT:
				page += 2
				tavern.turn_page(test_page(page), test_page(page + 1), true, 1)
			KEY_LEFT:
				page = maxi(1, page - 2)
				tavern.turn_page(test_page(page), test_page(page + 1), false, 1)
			KEY_W:
				tavern.roll_d20(randi_range(1, 20))
			KEY_ESCAPE:
				tavern.close_book()
