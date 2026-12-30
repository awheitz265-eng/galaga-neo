class_name Events
extends RefCounted
## Schnittstelle von der Spiellogik zur Aussenwelt (Ton, Effekte, Vibration, Speichern).
## Die Standardausführung tut nichts, damit die Logik ohne Grafik getestet werden kann.

func play(_snd: int) -> void: pass
func start_music() -> void: pass
func stop_music() -> void: pass
func set_wave(_wave: int, _boss: bool) -> void: pass
func explode(_x: float, _y: float, _col: Color, _big: bool) -> void: pass
func spark(_x: float, _y: float, _col: Color, _n: int) -> void: pass
func ring(_x: float, _y: float, _col: Color, _r: float, _life: float) -> void: pass
func haptic(_kind: int) -> void: pass
func save_hi(_v: int) -> void: pass
