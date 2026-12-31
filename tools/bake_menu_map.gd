extends SceneTree
## Genera la imagen del mapa del menu principal (assets/ui/menu_map.png) con
## el terreno real de la isla. Se corre a mano cuando cambia la isla:
## godot --headless --path . --script res://tools/bake_menu_map.gd

func _initialize() -> void:
	root.get_node("GameState").reset()
	var w = load("res://scenes/world/island.tscn").instantiate()
	w.cinematics_enabled = false
	w.autosave_enabled = false
	root.add_child(w)
	_go(w)


func _go(w) -> void:
	for i in 5:
		await process_frame
	var houses := PackedVector3Array()
	var plaza: Node3D = w.props.landmark_nodes.get("plaza")
	if plaza:
		for child in plaza.get_children():
			if child is Node3D and (child.name.begins_with("Casa") or child.name == "Posada"):
				houses.append((child as Node3D).global_position)
	var img := MapArt.build(w.terrain, 1024, w.props.tree_positions, houses)
	img.save_png("res://assets/ui/menu_map.png")
	print("menu_map.png listo")
	quit()
