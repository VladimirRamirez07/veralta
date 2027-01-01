class_name FigureBuilder
extends RefCounted
## Arma el cuerpo de un habitante: un CharacterModel (cuerpo base de
## Quaternius con ropa, pelo y accesorios) dentro de un nodo "Body" que la
## navegacion gira para que mire hacia donde camina.
##
## look: {shirt, pants, skin, hair, height (1 = adulto), hat (Color o null),
##        apron (Color o null), long_hair (bool), body, shoes, long_sleeves}

static func build(parent: Node3D, look: Dictionary) -> Node3D:
	var body := Node3D.new()
	body.name = "Body"
	parent.add_child(body)
	var character := CharacterModel.new()
	character.name = "Character"
	body.add_child(character)
	character.setup(look)
	return body


## El CharacterModel de un cuerpo armado con build().
static func character_of(body: Node3D) -> CharacterModel:
	return body.get_node_or_null("Character") as CharacterModel
