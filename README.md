<div align="center">

# Adventure Books

**Ein Abenteuer-Spielbuch, das wirklich vor dir auf dem Tisch liegt.**

Such dir in der Taverne ein Buch aus, schlag es auf, entscheide am Seitenende und lass den W20 rollen.

![Hauptmenü mit Blick in die Taverne](docs/bilder/menue.jpg)

### [⬇ Für Windows](https://github.com/Taktloss/Adventure-Books-Game/releases/latest/download/AdventureBooks-windows.zip) &nbsp;·&nbsp; [⬇ Für Linux](https://github.com/Taktloss/Adventure-Books-Game/releases/latest/download/AdventureBooks-linux.zip)

Je rund 400 MB · [alle Fassungen und Neuigkeiten](https://github.com/Taktloss/Adventure-Books-Game/releases)

</div>

## So sieht es aus

| | |
|:---:|:---:|
| ![Fünf Bücher auf dem Tavernentisch](docs/bilder/tisch.jpg) | ![Aufgeschlagenes Buch mit Holzschnitt und Heldenbogen](docs/bilder/grauenfels.jpg) |
| **Fünf Bücher** liegen auf dem Tisch | **Links** dein Held, **rechts** die Geschichte |
| ![Handgezeichnete Karte der gelesenen Seiten](docs/bilder/karte.jpg) | ![Charakterbogen mit Porträt, Gabe und Ehrenzeichen](docs/bilder/held.jpg) |
| **Deine Wege** als handgezeichnete Karte | **Dein Held** kommt in jedes Buch mit |
| ![Ein W20 zeigt 17, die Probe ist geglückt](docs/bilder/wurf.jpg) | ![Seite im grünlichen Licht von Der Ruf der Tiefe](docs/bilder/ruf_der_tiefe.jpg) |
| **Der W20** entscheidet, was riskant ist | **Jedes Buch** hat sein eigenes Licht |

## Die Bücher

| Buch | Darum geht es |
|---|---|
| **Schatten über Grauenfels** | Ein Brief ruft dich zu einer Ruine, über der ein Schatten erwacht. |
| **Die Krone der Toten** | Die Toten stehen auf, und jemand muss herausfinden, warum. |
| **Der Sternenturm** | Auf der Heide steht ein Turm, den keine Karte kennt. |
| **Der Ruf der Tiefe** | Ein Küstendorf, ein Leuchtturm und etwas im Wasser. *Horror* |
| **Das schreiende Buch** | Ein Kloster und ein Buch, das man besser zulässt. *Horror, ab 18* |

Am Anfang ist nur das erste Buch offen, jedes Ende in einem Buch öffnet das nächste. Wer nicht warten mag, öffnet unter
*Einstellungen > Gameplay* alle auf einmal.

## Was es besonders macht

- **Lebendige Seiten:** Bilder bewegen sich, Sätze verändern sich beim Lesen, und am Rand kritzelt jemand mit.
- **Bücher mit Gedächtnis:** Beim zweiten Durchgang wissen sie noch, wie es beim ersten ausging.
- **Vorgelesen:** Eine Erzählerin oder ein Erzähler liest alle Bücher vor. Die Stimmen stammen von einer KI.
- **Dein eigener Held:** Name, eines von zwölf Porträts und eine Gabe, dazu Andenken, Narben und Ehrenzeichen aus allen Büchern.
- **Karte deiner Wege:** Zu jedem Buch zeichnet sich beim Lesen eine Karte. Was du noch nicht kennst, bleibt ein Fragezeichen.
- **Spieleabend:** Zwei bis sechs Leute an einem Bildschirm stimmen ab und würfeln reihum.
- **Wetter und Nebel:** Vor dem Fenster wechseln Mond, Regen, Gewitter und Schnee, und langsam zieht Nebel über den Tisch.
- **Klangkulisse:** Kamin, Regen, Brandung oder Gruft, leise und passend zur Seite.
- **Eine Taverne, die sich erinnert:** Beendete Bücher lassen etwas auf dem Tisch zurück. Schau genau hin.
- **Buchwerkstatt:** Schreib eigene Bücher ohne Programmieren und verschick sie als `.abook`-Datei.
- **Neue Bücher:** Trag GitHub-Repos, Webadressen oder Ordner als Quellen ein und hol dir von dort Bücher auf den Tisch.
- **Updates:** Das Spiel sagt Bescheid, wenn es eine neue Fassung gibt, und tauscht sich auf Klick selbst aus. Abschaltbar.
- **Barrierefrei:** Lesefenster mit großer Schrift und starkem Kontrast, klare Schriftart, Vorlesen und Tastaturbedienung.

## Loslegen

1. ZIP herunterladen und **ganz** entpacken.
2. **Windows:** `AdventureBooks.exe` starten. Kommt eine Warnung, weil das Programm nicht signiert ist: *Weitere Informationen*,
   dann *Trotzdem ausführen*. **Linux:** `AdventureBooks.x86_64` starten.
3. Ein Buch anklicken.

Du brauchst eine Grafikkarte mit Vulkan, unter Windows geht auch Direct3D 12. Wenn es ruckelt, hilft eine niedrigere
Grafikstufe in den Einstellungen. Wenn feine Kanten flimmern, stell die Kantenglättung auf *TAA*.

| Eingabe | Wirkung |
|---|---|
| Maus oder 1 bis 9 | Buch oder Entscheidung wählen |
| Enter / Leertaste | Weiter |
| Tab | Andenken auf dem Tisch auswählen, Enter berührt es |
| K | Karte deiner Wege |
| L | Seite groß im Lesefenster zeigen |
| V | Seite vorlesen |
| Rücktaste | Beim Spieleabend: letzte Stimme zurücknehmen |
| Esc | Zurück zum Tisch, von dort ins Hauptmenü |
| F11 | Vollbild |

Gespeichert wird automatisch nach jeder Entscheidung.

## Selbst bauen und Bücher schreiben

Das Spiel ist mit [Godot 4.7](https://godotengine.org) gemacht:

```bash
godot --path . --import
godot --path .
```

Buchformat, Regeln, Buchwerkstatt, Tests und das Bauen der ZIPs erklärt das **[Handbuch](docs/HANDBUCH.md)**.
Herkunft und Lizenzen von Schriften, Bildern und Tönen stehen in [assets/CREDITS.md](assets/CREDITS.md) und am Ende des
Handbuchs.
