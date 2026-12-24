#!/usr/bin/env bash
# Nimmt alles auf, hört gegen und nimmt Patzer neu auf. Kurze Abschnitte geben den Speicher frei; Abbrechen ist harmlos.
# Aufruf: tools/stimme/alles.sh <Arbeitsordner>     (Python-Umgebung in <Arbeitsordner>/venv)
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); home=$1
export HF_HUB_OFFLINE=1 MALLOC_ARENA_MAX=2 ZEICHEN=${ZEICHEN:-4200}
run() { systemd-run --user --scope -q -p MemoryMax=15G nice -n 19 "$home/venv/bin/python" -W ignore "$here/$1" "$home" "${@:2}" 2>&1 | grep -E "noch|fertig|angehalten|gehört|=>|Error"; }
repeat() { # Skript, Kennwort für fertig, weitere Angaben
	local failures=0 out
	while :; do
		out=$(run "$1" --max=780 "${@:3}"); echo "$out" | grep -E "noch|Error" | tail -1
		if grep -q "$2" <<<"$out"; then echo "$out" | tail -45; return; fi
		grep -qE "angehalten|gehört" <<<"$out" || failures=$((failures + 1))
		[ $failures -ge 4 ] && { echo "ABBRUCH: $1"; exit 1; }
	done
}
for round in 1 2 3; do
	echo "== Runde $round, $(date +%H:%M)"
	repeat aufnehmen.py "^fertig"
	repeat gegenhoeren.py ", 0 übrig" $([ $round -lt 3 ] && echo --loeschen)
done
echo "== Ende $(date +%H:%M)"
