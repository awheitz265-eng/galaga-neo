#!/bin/bash
# Prüfbild eines Godot-Projekts ohne Bildschirm und ohne GPU (Xvfb + Software-Vulkan).
# Aufruf: shot.sh <projektordner> <bild.png> <BREITExHOEHE> [Argumente für das Spiel …]
# Das Spiel muss die Argumente nach "--" selbst auswerten (siehe assets/shot_hook.gd):
#   --shot=<png> speichert ein Bild und beendet, weitere Argumente wählen Szene, Zeit usw.
# Umgebungsvariablen: SHOT_TIMEOUT (Sekunden, Vorgabe 180), SHOT_METHOD (mobile|forward_plus|gl_compatibility)
set -u
proj=$1; out=$(realpath -m "$2"); res=$3; shift 3
log="${out%.png}.log"
method=${SHOT_METHOD:-mobile}
driver=vulkan; [ "$method" = "gl_compatibility" ] && driver=opengl3
timeout "${SHOT_TIMEOUT:-180}" xvfb-run -a -s "-screen 0 2600x2600x24" \
  godot --path "$proj" --rendering-driver "$driver" --rendering-method "$method" --audio-driver Dummy \
  --resolution "$res" -- --shot="$out" "$@" > "$log" 2>&1
code=$?
echo "exit=$code" >> "$log"
# Nur das Wesentliche zeigen: Fehler, Skriptfehler, die SHOT-Zeile, den Exit-Code
grep -E "SCRIPT ERROR|Parse Error|ERROR|SHOT|exit=" "$log" | sort | uniq -c | head -30
[ -s "$out" ] || { echo "KEIN BILD: $out (Log: $log)"; exit 1; }
