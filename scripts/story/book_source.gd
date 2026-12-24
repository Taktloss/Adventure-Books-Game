class_name BookSource
extends RefCounted
## Schnittstelle für Quellen, aus denen sich Bücher holen lassen. Aufrufer nutzen "await", damit eine Umsetzung
## auch warten darf. Was fetch() liefert, gilt als nicht vertrauenswürdig und geht immer durch BookStore.import_bytes().

## Grund, warum der letzte Aufruf nichts geliefert hat; leer = in Ordnung.
var error: String = ""


## Anzeigename in der Oberfläche.
func label() -> String:
	return ""


## Eintrag für quellen.json; "type" bestimmt die Umsetzung, siehe BookSources.
func to_data() -> Dictionary:
	return {}


## Angebotene Bücher: {id, title, subtitle, version}, jede id einmal.
func list() -> Array[Dictionary]:
	return []


## Das Paket (.abook) zu einer id aus list(); leer bei einem Fehler.
func fetch(_id: String) -> PackedByteArray:
	return PackedByteArray()
