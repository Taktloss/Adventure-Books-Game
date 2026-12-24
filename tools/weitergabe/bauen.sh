#!/usr/bin/env bash
# Baut die Fassungen zum Weitergeben: build/AdventureBooks-<windows|linux>.zip
# Braucht die Exportvorlagen von Godot (gleiche Version wie der Editor) in ~/.local/share/godot/export_templates/.
# Aufruf: tools/weitergabe/bauen.sh [windows] [linux]      (ohne Angabe beide)
set -euo pipefail
cd "$(dirname "$0")/../.."
here=tools/weitergabe
for system in ${@:-windows linux}; do
	case $system in
		windows) preset=Windows; program=AdventureBooks.exe ;;
		linux) preset=Linux; program=AdventureBooks.x86_64 ;;
		*) echo "Unbekannt: $system" >&2; exit 1 ;;
	esac
	folder=build/$system/AdventureBooks
	rm -rf "build/$system" "build/AdventureBooks-$system.zip"
	mkdir -p "$folder/lizenzen"
	touch build/.gdignore
	log=$(godot --headless --path . --export-release "$preset" "$folder/$program" 2>&1) || { echo "$log" >&2; exit 1; }
	[[ -s $folder/$program && -s $folder/AdventureBooks.pck ]] || { echo "$log" >&2; echo "Export unvollständig" >&2; exit 1; }
	cp $here/LIESMICH.txt "$folder/"
	cp $here/GODOT_*.txt assets/CREDITS.md assets/fonts/OFL-*.txt assets/textures/cover_font_OFL.txt "$folder/lizenzen/"
	(cd "build/$system" && zip -q -r -1 "../AdventureBooks-$system.zip" AdventureBooks)
	ls -lh "build/AdventureBooks-$system.zip"
done
