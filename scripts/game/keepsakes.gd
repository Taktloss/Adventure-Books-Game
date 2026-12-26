class_name Keepsakes
extends RefCounted
## Andenken: Wer in einem mitgelieferten Buch ein Ende erreicht hat, findet ein Stück daraus auf dem Tisch.
## Jedes trägt eine Inschrift. Wer alle auf dem Tisch hat und sie in der Reihenfolge berührt, die sie erzählen, weckt das geheime Buch.

## Buch -> {id (Modell in KeepsakeTable), title, text}.
const LIST: Dictionary = {
	"schatten_ueber_grauenfels": {"id": "schuppe", "title": "Drachenschuppe", "text": "„Vor mir war niemand hier.“"},
	"krone_der_toten": {"id": "klopfer", "title": "Eiserner Türklopfer", "text": "„Dreimal. So stand es im Brief.“"},
	"sternenturm": {"id": "tasse", "title": "Tasse mit blauem Stern", "text": "„Es klopfte, da stand ich schon auf dem Tisch.“"},
	"ruf_der_tiefe": {"id": "brief", "title": "Nasser Brief", "text": "„Mein Siegel ist unter einer Schuppe geschmolzen.“"},
	"schreiendes_buch": {"id": "schluessel", "title": "Messingschlüssel", "text": "„Austrinken. Abschließen. Dann erst lesen.“"},
}
## Was davon auf dem Tisch liegt. Die Tasse steht nur im Charakterbogen, sonst wird der Tisch zu voll.
const ORDER: Array[String] = ["schuppe", "brief", "klopfer", "schluessel"]
const SECRET_DIR: String = "res://geheim"
const ACHIEVEMENT: String = "leeres_buch"

## Richtig berührte Andenken, in Reihenfolge.
var touched: Array[String] = []


static func find(id: String) -> Dictionary:
	for entry: Dictionary in LIST.values():
		if entry["id"] == id:
			return entry
	return {}


## Andenken aus allen Büchern, in denen schon ein Ende erreicht ist.
static func owned(achievements: Achievements, bundled: Array[Story]) -> Array[String]:
	var out: Array[String] = []
	for story: Story in bundled:
		if LIST.has(story.id) and not achievements.found_endings(story).is_empty():
			out.append(LIST[story.id]["id"])
	return out


static func on_table(achievements: Achievements, bundled: Array[Story]) -> Array[String]:
	return owned(achievements, bundled).filter(func(id: String) -> bool: return ORDER.has(id))


## Spuren eines Endes, ohne das, was schon als Andenken auf dem Tisch liegt: Es gibt nur eine Drachenschuppe.
static func traces(story: Story, page_id: String, on_table_now: Array[String]) -> String:
	var kind: String = story.aftermath_of(page_id)
	if kind == "scale" and LIST.has(story.id) and on_table_now.has(LIST[story.id]["id"]):
		return "dawn"
	return kind


## Berührt ein Andenken. Ein falsches lässt alle wieder erlöschen, beginnt aber selbst neu, wenn es das erste ist.
func touch(id: String) -> bool:
	if touched.has(id):
		return true
	if ORDER[touched.size()] == id:
		touched.append(id)
		return true
	touched.clear()
	if ORDER[0] == id:
		touched.append(id)
	return false


func is_solved() -> bool:
	return touched.size() == ORDER.size()
