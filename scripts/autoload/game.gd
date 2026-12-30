class_name Game
extends RefCounted
## Acceso a los autoloads desde cualquier clase. Se usa en lugar de nombrarlos
## directamente porque las pruebas (scripts de SceneTree) compilan las clases
## antes de que existan los nombres de los autoloads.


static func state() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node("GameState")
