# Handbuch

Alles für Leute, die am Spiel bauen oder Bücher von Hand schreiben. Zum Spielen genügt das [README](../README.md).

## Starten

Benötigt wird [Godot 4.7](https://godotengine.org) (entwickelt mit 4.7.2).

```bash
godot --path . --import   # nur beim ersten Mal und nach neuen Bildern/Tönen
godot --path .
```

Oder das Projekt im Godot-Editor öffnen und F5 drücken.

## Steuerung

| Eingabe | Wirkung |
|---|---|
| Maus | Buch oder Entscheidung anklicken |
| 1 bis 9 | Entscheidung auf der Seite wählen; am Tisch: Buch wählen |
| Enter / Leertaste | „Weiter“, wenn es nur eine Möglichkeit gibt |
| Pfeile links/rechts | am Tisch: weitere Bücher, wenn es mehr als fünf gibt |
| Esc | Buch zuklappen und zurück zum Tisch; am Tisch: ins Hauptmenü |
| Pfeiltasten, Enter | Hauptmenü und Einstellungen; links/rechts verstellt einen Wert |
| F11 | Vollbild an/aus (danach wieder Fenster oder maximiert wie zuvor) |

Im Hauptmenü führt „Weiterlesen“ direkt in das zuletzt gelesene Buch. Die Einstellungen (Gameplay, Anzeige, Grafik,
Audio) sind auch am Tisch und beim Lesen oben rechts erreichbar und gelten sofort. Läuft es ruckelig: Grafikstufe
oder 3D-Auflösung senken. Gespeichert wird automatisch bei jeder
Entscheidung, ein Stand pro Buch. Auch ein Würfelwurf ist sofort gespeichert, Neuladen ändert ihn nicht.
„Neu beginnen“ fragt nach, bevor ein Stand verloren geht. Unbrauchbare Stände werden als `.bak` aufgehoben.
Die Spielstände liegen unter Linux in `~/.local/share/godot/app_userdata/Das Abenteuerbuch/saves/`
(der Ordner heißt noch nach dem alten Namen des Spiels, damit alte Stände gültig bleiben). Einstellungen stehen daneben
in `einstellungen.cfg`; neue trägt man in `scripts/game/game_settings.gd` ein. `-- --tisch` überspringt das Hauptmenü.

Nach einem Wurf geht es über „Weiter“ im Buch oder auf der Ergebnistafel weiter.

## Regeln

- Probe: W20 + Attribut muss den Schwierigkeitsgrad (SG) erreichen. Eine natürliche 20 gelingt immer,
  eine natürliche 1 misslingt immer.
- Bei 0 Lebenspunkten (LP) führt der einzige Weg zur Todesseite. Wer eine Seite mit dem Ende `death` betritt,
  hat immer 0 LP; ein `hp`-Effekt ist dort nicht nötig.
- Ausgegraute Entscheidungen nennen den Grund, etwa einen fehlenden Gegenstand.

## Held, Karte und Spieleabend

- `scripts/game/hero.gd`: eigener Held in `held.json`. Name und Gabe wandern beim Beginn eines Durchgangs in den Spielstand
  (Feld `hero`), eine spätere Änderung gilt deshalb erst für das nächste neu begonnene Buch. Ohne Held bleibt jedes Buch, wie es
  geschrieben ist. Narben und Ehrenzeichen ergeben sich aus den gefundenen Enden.
- `scripts/game/way_map.gd`: gelesene Seiten und gegangene Wege in `wege.json`, über alle Durchgänge. Die Karte ordnet die Seiten
  allein nach dem Buch an und verrät keine Entscheidungen, die nur Verstörte sehen.
- `scripts/game/party.gd`: Runde für den Spieleabend in `runde.json`.
- Probespiele aus der Werkstatt lassen Held und Karte in Ruhe.

## Comicheft

`comics/<name>/` enthält ein Heft aus ganzseitigen Bildern: `book.json` mit `"format": "comic"`, `cover.jpg` und `bilder/`. Schräge Panels bekommen in `panels` zusätzlich `quad`: vier Ecken im Uhrzeigersinn als acht Zahlen. Bis zu zwei Hefte und das geheime Buch liegen hinten auf dem ersten Tisch, weitere Hefte folgen auf dem nächsten.
Hat `hero` in der `book.json` eigene `attributes`, wird auch im Comic gewürfelt: Eine Probe (`check`) kennt neben `success` und
`failure` die Wirkungen `win` und `lose` und je einen Satz `won` und `lost`; das alles gilt auch in Büchern.
Je Seite stehen unter `comic` die anklickbaren Zeilen, die Einzelbilder mit Regen, Blitz und Beben, Ton und Schauplatz
(Felder: `scripts/story/story.gd`). Rechte Maustaste, Mausrad oder Z: Lupe. Der Text der `book.json` ist deutsch und erscheint
im Lesefenster (L). **Der Ordner ist nur für den eigenen Gebrauch** und wird beim Export ausgelassen; ohne ihn läuft das Spiel normal.

## Erzählstimmen

`assets/stimme/<Stimme>/<Buch>.stimme` enthält die Aufnahmen eines Buches. Erkannt wird jedes Stück an seinem Wortlaut
(`scripts/game/narration.gd`): Nach einer Textänderung fehlt die Aufnahme, dann liest die Sprachausgabe des Systems die ganze
Seite, und `tests/test_speech.gd` meldet die Lücke. Neu aufnehmen mit `tools/stimme/`:

1. `liste.gd` schreibt alle Stücke auf.
2. `aufnehmen.py` spricht nur, was noch fehlt.
3. `gegenhoeren.py --loeschen` vergleicht mit Whisper und wirft Patzer weg; danach Schritt 2 wiederholen.
4. `packen.py` schreibt die Stimmdateien.

## Buchwerkstatt

Im Hauptmenü unter „Buchwerkstatt“ entstehen eigene Bücher ohne JSON: Vorlage wählen, Seiten und Entscheidungen
ausfüllen, „Prüfen“, „Probespielen“ (mit eigenem, getrenntem Spielstand). Das Cover kommt aus einem Bild eines
ganzen Buches: Bild wählen, vier Ringe auf die Ecken des Deckels ziehen, übernehmen.

Unter „Besondere Effekte“ hat jede Seite und Entscheidung verwandelnde Sätze, Randnotizen, Scheinwahlen, Texte für
verstörte Leser und für den zweiten Durchgang; die Vorlage „Lebendiges Buch“ führt alle vor. „Als zweiter Durchgang“
probiert ein Buch so aus, als hätte man es schon einmal beendet.

„Weitergeben“ schreibt eine `.abook`-Datei zum Verschicken; „Datei öffnen (.abook)“ liest sie ein. Unter „Neue Bücher“ (auch im
Hauptmenü) lassen sich beliebig viele Quellen eintragen, siehe unten. Fremde Pakete werden vollständig geprüft, bevor etwas
gespeichert wird (`scripts/story/abook.gd`). Eine neue Art von Quelle ist eine Unterklasse von `BookSource` und ein
Zweig in `BookSources._make()`.

Eigene Bücher liegen neben den Spielständen in `books/<id>/`.

### Eine Quelle anbieten

Eine Quelle ist ein Ordner, ein öffentliches GitHub-Repo (`github.com/name/repo`, auch `…/tree/main/ordner`), eine Webadresse mit
Bücherliste oder ein direkter Link auf eine `.abook`-Datei.

- **Am einfachsten:** `.abook`-Dateien in ein öffentliches GitHub-Repo legen. Das Spiel zeigt dann die Dateinamen.
- **Schöner:** Den Ordner im Spiel als Quelle eintragen und „Bücherliste schreiben“ drücken. Das legt `buecher.json` mit Titeln, Fassungen
  und Prüfsummen daneben. Alles zusammen hochladen, bei neuen Büchern wiederholen. Mit Liste geht jeder Webspace mit `https`.

`scripts/story/web_source.gd` lädt nur Dateien neben oder unter der Liste. Die Pakete durchlaufen dieselbe Prüfung wie verschickte Bücher.

## Updates

`scripts/game/updater.gd` fragt beim Start des fertigen Spiels (nicht aus dem Projekt heraus) die GitHub-API nach dem neuesten Release. Ist
`tag_name` neuer als `config/version` in `project.godot`, erscheint „Update“ im Hauptmenü. Der Rest passiert erst auf Klick: laden, Prüfsumme
vergleichen, nach `aktualisierung/` entpacken, neue Fassung starten; die kopiert sich an den richtigen Platz (`update_installer.gd`) und
startet das Spiel neu. Klappt der Austausch nicht, bleibt die alte Fassung.

Für ein neues Release deshalb: `config/version` erhöhen, Tag `v<Version>` setzen, die beiden ZIPs unter ihren festen Namen anhängen und den
Release erst freigeben, wenn beide oben sind. Die Punkte im Begleittext (`- …`) zeigt das Spiel als Neuigkeiten.

## Version zum Weitergeben

`tools/weitergabe/bauen.sh` baut `build/AdventureBooks-windows.zip` und `build/AdventureBooks-linux.zip`, die ohne Godot
laufen. Nötig sind die Exportvorlagen der gleichen Godot-Version (Editor: „Editor > Exportvorlagen verwalten“).

## Eigene Bücher von Hand schreiben

Lege eine `.json`-Datei in `stories/`, mehr ist nicht nötig. Auf den Tisch passen fünf Bücher (nach `order`), zu
weiteren blättert man. Ist eine Datei fehlerhaft, wird sie übersprungen und am Tisch steht der Grund.

```json
{
  "id": "mein_buch",
  "title": "Mein Buch",
  "subtitle": "Ein kurzes Abenteuer",
  "cover_color": "#2f4a36",
  "emblem": "star",
  "sealed": false,
  "order": 4,
  "start": "1",
  "death_page": "4",
  "hero": {
    "name": "Mira",
    "hp": 10,
    "attributes": {"staerke": 1, "geschick": 3, "verstand": 2},
    "items": ["Seil"]
  },
  "pages": {
    "1": {
      "title": "Die Schlucht",
      "illustration": "bridge",
      "text": "Erster Absatz.\n\nZweiter Absatz.",
      "choices": [
        {"text": "Über die Brücke gehen", "to": "2"},
        {"text": "Hinüberspringen",
         "check": {"attribute": "geschick", "dc": 12, "success": "3", "failure": "4"}},
        {"text": "Das Seil spannen", "to": "3", "requires": {"item": "Seil"},
         "effects": {"remove_items": ["Seil"]}}
      ]
    },
    "2": {
      "title": "Morsche Planken",
      "illustration": "bridge",
      "text": "Eine Planke bricht.",
      "effects": {"hp": -3},
      "choices": [{"text": "Weiter ans andere Ufer", "to": "3"}]
    },
    "3": {"title": "Geschafft", "illustration": "victory", "text": "Du bist drüben.", "ending": "victory"},
    "4": {"title": "Der Sturz", "illustration": "death", "text": "Es wird still.", "ending": "death"}
  }
}
```

**Buch:** `id` (nur A-Z, a-z, 0-9, `_`, `-`; muss einmalig sein), `emblem` (`dragon`, `skull`, `star`, `deep`, `flesh`),
`order` (Reihenfolge auf dem Tisch), `sealed: true` (versiegelt, darf dann ohne `pages` sein).
`start` und `death_page` sind Seitennamen. Nimm Zahlen als Seitennamen, sie erscheinen als Seitenzahl.

**Seite:** `text` mit `\n\n` zwischen Absätzen, etwa 80 bis 150 Wörter. Längerer Text wird kleiner gesetzt.
Eine Seite braucht `choices` oder ein `ending` (`victory`, `neutral`, `death`, `madness`).
Vorhandene `illustration`-Namen: `tavern, forest, path, wolf, bridge, ruins, cave, witch, treasure, dragon,
village, death, victory, crypt`. Eigene Bilder: PNG mit 880 × 620 Pixeln und transparentem Grund in
`assets/illustrations/`. Bilder im Format 16:9 (880 × 495, ab Zeile 62) werden etwas größer gezeigt.

Bewegte Bilder: Liegen neben `<name>.png` auch `<name>_loop.png` (Atlas in Graustufen, hell = viel Tinte) und
`<name>_loop.json` (`frames`, `columns`, `rows`, `fps`), läuft diese Schleife statt des Standbilds. Alle drei Dateien
macht `python3 tools/animation_zu_schleife.py <gif> <name> <zielordner> <vorschauordner>` (benötigt numpy und Pillow)
aus einem GIF. In der Buchdatei steht weiterhin nur `<name>`.

**Entscheidung:** `text` und entweder `to` oder `check`. Vier Entscheidungen pro Seite sind ein gutes Maximum.

**`effects`** (auf Seiten beim Betreten, bei Entscheidungen beim Wählen):
`hp` (Zahl, auch negativ), `add_items`, `remove_items`, `set_flags` (Listen), `attributes` (z. B. `{"staerke": 1}`).
Jeden Gegenstand trägt der Held höchstens einmal.

**`requires`:** `item`, `not_item`, `flag`, `not_flag` mit je einem Namen; alle Angaben müssen zutreffen.

### Verstand (freiwillig)

Ohne `hero.sanity` bleibt alles wie oben. Mit dem Feld bekommt der Held eine zweite Rautenreihe:

```json
"madness_page": "33",
"mad_at": 4,
"madness_text": "Du kannst es nicht länger zurückhalten …",
"hero": {"name": "Buchbinder", "hp": 10, "sanity": 8, "sanity_name": "Stille", "sanity_color": "#6a5a78"}
```

- `hero.sanity` (1 bis 99): Höchstwert. `sanity_name` (sonst „Verstand“) und `sanity_color` sind freiwillig.
- `mad_at`: Bei diesem Wert oder darunter gilt der Held als verstört. Ohne Angabe die Hälfte von `hero.sanity`.
- `madness_page` (dann Pflicht): Seite bei Verstand 0, `madness_text` ist die Zeile dorthin. Bei 0 LP geht der Tod vor.
- `effects.sanity` ändert den Verstand. `requires.sanity_min` / `requires.sanity_max`: nur ab bzw. nur bis zu diesem
  Wert. Eine Entscheidung mit nicht erfülltem `sanity_max` erscheint gar nicht, sonst verriete das Buch sie.
- `mad_text` (Seite oder Entscheidung) ersetzt `text`, wenn der Held nach den Effekten der Seite verstört ist. Solange
  die Seite offen ist, bleibt es dabei.
- `ending: "madness"` ist das Ende im Wahnsinn, der Verstand ist dort immer 0.

### Lebendige Seiten (freiwillig)

```json
"shifts": [{"from": "Es schläft. Noch.", "to": "Es liest. Mit."}],
"notes": [{"text": "Läute sie. Jetzt!", "item": "Silberglocke"}, {"text": "Schon wieder du.", "again": true}],
"again": {"any": "Du warst schon einmal hier. …", "24": "An deinen Händen klebt noch Gold. …"},
"choices": [{"text": "Den Bus nehmen", "phantom": true, "phantom_text": "Es fährt kein Bus."}]
```

- `shifts`: Ein Satz verwandelt sich beim Lesen, nach 8 bis 14 Sekunden oder früher, wenn man auf eine Entscheidung
  zeigt. `from` muss wörtlich in einem Absatz stehen und darf nicht mit der Initiale beginnen. Etwa gleich lange Sätze
  wirken am besten, denn der Platz der längeren Fassung wird freigehalten.
- `notes`: handschriftliche Randnotizen, höchstens zwei zugleich und möglichst unter 30 Zeichen. Buchfeld `note_color`:
  Farbe der Tinte.
- `phantom`: eine Entscheidung, die beim Zeigen oder Wählen zu `phantom_text` zerläuft und nirgends hinführt. Sie nennt
  zur Tarnung eine beliebige Seite. Ist ihr `requires` nicht erfüllt, erscheint sie nicht.
- `again`: Text ab dem zweiten Durchgang. Der Eintrag zur Seite des letzten Endes geht vor `any`, `mad_text` geht vor beidem.
- Notizen und Verwandlungen verstehen alle Bedingungen aus `requires` direkt im Eintrag, dazu `again: true` (erst ab dem
  zweiten Durchgang; auch bei `phantom`).
- `ending_label` auf einer Endseite: eigene Beschriftung, z. B. `"Ende – Der letzte Bus"`.
- `sound` (Seite): Schauplatz, den man leise hört: `kamin`, `taverne`, `nacht`, `wald`, `wind`, `dorf`, `regen`, `sturm`,
  `fluss`, `flut`, `meer`, `hoehle`, `gruft`, `gesang`, `sterne` oder `still`. Ohne Angabe klingt die Seite wie das Buch.
- `mood` (Buch): Licht und Klang beim Lesen, `deep` oder `flesh`.
- `aftermath` (Buch oder Endseite, die Endseite geht vor): Spuren auf dem Tisch nach einem Ende, `wet`, `scale`, `gold`,
  `scorched` oder `flesh`.

**Das Buch vergessen lassen:** Bücher mit `again` merken sich beendete Durchgänge in `<id>.gedaechtnis.json` neben dem
Spielstand. „Neu beginnen“ löscht das nicht. Wer wieder wie beim ersten Mal lesen will, beendet das Spiel, löscht diese
Datei und beginnt das Buch neu.

Layout und Tippfehler eines Buches, auch außerhalb von `stories/`, prüft:

```bash
godot --headless --path . --script res://tests/tools/check_layout.gd -- /pfad/zum/buch.json
```

## Wetter und Nebel

- `scripts/world/weather.gd`: Wetter vor dem Fenster samt Geräuschen von draußen und Wirkung im Raum (Zugluft, Nässe). Einstellbar unter
  *Gameplay*, „Wechselnd“ wandert langsam von einem zum nächsten.
- `scripts/world/table_fog.gd`: Nebel über dem Tisch als `FogVolume`. Die Stärke steht unter *Grafik*, bei 0 ist er aus.

## Tests

```bash
godot --headless --path . --script res://tests/run_tests.gd
```

Ein Test, der mit einem Skriptfehler abbricht, zählt als fehlgeschlagen. Einzelne Teile laufen mit `-- --only=main,save` (Dateinamen `tests/test_*.gd`), auch gleichzeitig.

Der Test prüft auch alle Bücher in `stories/` auf tote Verweise, unerreichbare Seiten, Sackgassen, Tippfehler
in Feldnamen und fehlende Bilder. Die Tests schreiben nicht in den echten Spielstand-Ordner. Zum Ausprobieren
lässt er sich auch von Hand umbiegen: `godot --path . -- --user-dir=/tmp/abenteuer --stories-dir=/pfad/zu/buechern`

## Herkunft und Lizenzen

- Schriften in `assets/fonts`: Alegreya Sans und Alegreya SC von Juan Pablo del Peral (Huerta Tipográfica),
  SIL Open Font License 1.1; siehe `OFL-AlegreyaSans.txt` und `OFL-AlegreyaSC.txt`. Zum Austauschen genügt
  `scripts/ui/page_style.gd`.
- Handschrift der Randnotizen: La Belle Aurore von Kimberly Geswein, SIL Open Font License 1.1; siehe
  `assets/fonts/OFL-LaBelleAurore.txt`.
- Initialen in `assets/initials`: selbst erzeugt mit `assets/initials/generate.py` (Python mit numpy und Pillow),
  Buchstabenform nach Alegreya SC. Vorhanden sind A bis Z, Ä, Ö, Ü und Ziffern; andere Textanfänge erscheinen
  ohne Initiale. `deep/` (Tentakel) und `flesh/` (Nähte, Ketten, Gesichter) gehören zu den Büchern mit diesem
  `emblem`: `python3 generate.py -t deep -o deep`. Rahmen und Linien dazu zeichnet `scripts/ui/themed_ornaments.gd`.
- Töne in `assets/audio`: selbst erzeugt mit `assets/audio/synthesize.py` (benötigt Python mit numpy).
