class_name Lookouts
extends Node3D
## Los acertijos de los tres miradores. Avisa cuando uno se enciende.

signal lit(id: String)

var puzzles: Dictionary = {}


func setup(guardian: Kiko) -> void:
	for id in LookoutData.ids():
		var puzzle := LightPuzzle.new()
		add_child(puzzle)
		puzzle.setup(id, guardian)
		puzzle.solved.connect(func(lid: String) -> void: lit.emit(lid))
		puzzles[id] = puzzle


func puzzle(id: String) -> LightPuzzle:
	return puzzles.get(id)


func lit_count() -> int:
	var n := 0
	for id in puzzles:
		if (puzzles[id] as LightPuzzle).is_solved:
			n += 1
	return n
