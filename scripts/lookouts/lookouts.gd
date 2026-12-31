class_name Lookouts
extends Node3D
## Los acertijos de los tres miradores. Avisa cuando uno se enciende.

signal lit(id: String)

var puzzles: Dictionary = {}


func setup(guardian: Kiko) -> void:
	for id in LookoutData.ids():
		var lookout_puzzle := LightPuzzle.new()
		add_child(lookout_puzzle)
		lookout_puzzle.setup(id, guardian)
		lookout_puzzle.solved.connect(func(lid: String) -> void: lit.emit(lid))
		puzzles[id] = lookout_puzzle


func puzzle(id: String) -> LightPuzzle:
	return puzzles.get(id)


func lit_count() -> int:
	var n := 0
	for id in puzzles:
		if (puzzles[id] as LightPuzzle).is_solved:
			n += 1
	return n
