<div align="center">

<img src="icon.png" alt="Icono de Veralta" width="128">

# Veralta

**Juego 3D de exploración en mundo abierto, hecho en Godot 4.**
Una cartógrafa dibuja el mapa de una isla cubierta por una bruma que cada noche borra los caminos.

[![Validar proyecto](https://github.com/VladimirRamirez07/veralta/actions/workflows/validate.yml/badge.svg)](https://github.com/VladimirRamirez07/veralta/actions/workflows/validate.yml)
[![Release](https://img.shields.io/github/v/release/VladimirRamirez07/veralta?label=versi%C3%B3n&color=2e9e6b)](https://github.com/VladimirRamirez07/veralta/releases/latest)
[![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478CBF?logo=godotengine&logoColor=white)](https://godotengine.org)
[![GDScript](https://img.shields.io/badge/GDScript-tipado-355570)](https://docs.godotengine.org/es/stable/tutorials/scripting/gdscript/)
[![Pruebas](https://img.shields.io/badge/pruebas-16%20suites-2e9e6b)](#calidad)
[![Plataformas](https://img.shields.io/badge/plataformas-Windows%20%7C%20Linux-6b7280)](#descargar)
[![Licencia MIT](https://img.shields.io/badge/licencia-MIT-blue)](LICENSE)

**Español** | [English](README.en.md)

<img src="docs/media/pueblo.gif" alt="El pueblo de Puerto Niebla al atardecer: las ventanas se encienden una por una" width="760">

</div>

## El juego

Lía Mora llega a Isla Veralta tras recibir una carta de su mentor desaparecido, el cartógrafo Elías. Desde hace un año, una bruma cubre la isla cada noche y borra todo camino que no esté en un mapa. Su trabajo: recorrer la isla, dibujar el mapa, encender los tres miradores antiguos y descubrir qué provoca la bruma.

| | |
|---|---|
| **Género** | Aventura de exploración y misterio, en mundo abierto |
| **Mecánica central** | El mapa se dibuja solo mientras exploras, y la bruma solo respeta los caminos que ya están en él |
| **Mundo** | Una isla pequeña y densa con 6 zonas: pueblo, bosque, cascadas, costa, llanos y pico |
| **Duración** | Historia en tres actos, con misiones secundarias y páginas perdidas del diario de Elías |
| **Estilo** | Low-poly estilizado, cámara en tercera persona |
| **Idiomas** | Español e inglés, se cambia desde Opciones |
| **Guardado** | Automático (al dormir, al encender un mirador y al cambiar de zona) y 3 ranuras manuales |
| **Motor** | Godot 4.8 (Forward+, física Jolt), GDScript tipado |

## Galería

| | |
|:---:|:---:|
| <img src="docs/media/exploracion.gif" alt="Lía corre y salta por el campo" width="380"><br>**Explorar:** correr, saltar y trepar por la isla | <img src="docs/media/planeo.gif" alt="Lía planea con el velero" width="380"><br>**Planear** con el velero desde lo alto |
| <img src="docs/media/mapa.gif" alt="El mapa se dibuja mientras se explora" width="380"><br>**El mapa** se dibuja solo a medida que exploras | <img src="docs/media/noche.gif" alt="De noche, con la linterna entre la bruma" width="380"><br>**La noche:** la linterna alumbra entre la bruma |
| <img src="docs/media/conversacion.gif" alt="Conversación con Marisol con planos de cine" width="380"><br>**Conversaciones** con planos de cine | <img src="docs/media/interior.gif" alt="El interior de la posada con la chimenea encendida" width="380"><br>**Interiores** amueblados, con fuego y velas |
| <img src="docs/media/mirador.gif" alt="Un mirador se enciende al atardecer" width="380"><br>**Los miradores** se encienden al resolver su acertijo de luz | <img src="docs/media/muelle.jpg" alt="El muelle y el ferry de la capitana Rosa" width="380"><br>**El muelle** y el ferry de la capitana Rosa |

## Características

**Exploración**
- Isla generada con ruido y esculpida a mano en 6 zonas, cada una con su relieve, su color y su vegetación.
- Correr, saltar, nadar (con corrientes que te devuelven a la orilla), trepar rocas marcadas y planear con un velero.
- Zonas que se descubren con una toma de cámara la primera vez.

**El mapa que se dibuja**
- Se revela alrededor de Lía mientras camina y se puede marcar con 4 tipos de marcadores.
- De noche, la bruma cubre todo lo que no está en el mapa; adentro aparecen Sombras que te empujan.

**Día, noche y vida**
- Ciclo de día y noche de 20 minutos con cielo propio (nubes, estrellas, fases de la luna).
- Vecinos con horario: trabajan, se sientan en la plaza, conversan entre ellos, saludan y miran a Lía.
- Las ventanas de cada casa se encienden al atardecer y se apagan de madrugada, cada una a su hora; humo en las chimeneas cuando hay fuego.

**Historia y misiones**
- Tres actos con cinemáticas, diálogos con opciones, temas de conversación diarios y un final.
- Misiones con diario, inventario, recompensas y un tesoro escondido.
- Tres miradores con acertijos de espejos y luz, y Kiko, un guardián de piedra que te acompaña.

**Arte**
- Personajes animados (Quaternius, CC0) con ropa y peinados propios, y clips extra de trepar, planear y aterrizar.
- Casas, muelle, faro, molinos y muebles construidos por código, con un shader de materiales (revoque, madera, piedra, tejas, metal, tela) sin texturas pintadas.
- Agua con olas y espuma en la costa, cascadas, hierba y árboles que se mueven con el viento.

**Audio**
- Música original compuesta para el juego: temas de menú, día, noche e interiores, y remates para los momentos clave.
- Efectos sintetizados desde cero: pasos distintos en pasto, arena, piedra y madera, agua, escalada, objetos, puertas e interfaz.
- Ambientes que cambian con el lugar y la hora: viento en lo alto, mar en la costa, pájaros de día, grillos de noche.

**Menús y opciones**
- Menú principal, pausa, 3 ranuras de guardado, idioma, volumen general, de música y de efectos, cámara, calidad gráfica y pantalla completa.

## Descargar

Las versiones para **Windows** y **Linux** están en [Releases](https://github.com/VladimirRamirez07/veralta/releases/latest). Descomprime el `.zip` y ejecuta `Veralta.exe` (Windows) o `Veralta.x86_64` (Linux).

También se puede ejecutar desde el código:

```bash
git clone https://github.com/VladimirRamirez07/veralta.git
```

1. Abre [Godot 4.8](https://godotengine.org/download).
2. **Importar** y selecciona `project.godot`.
3. Presiona **F5**.

## Controles

| Acción | Teclado | Mando |
|---|---|---|
| Moverse | W A S D o flechas | Stick izquierdo |
| Cámara | Ratón | Stick derecho |
| Saltar (en el agua: salir a la orilla) | Espacio | A |
| Abrir o cerrar el velero (en el aire) | Espacio | A |
| Escalar (con guantes) | Caminar hacia una roca con marcas ocres | Stick izquierdo |
| Correr | Shift | Clic del stick izquierdo |
| Interactuar | E | X |
| Mapa | M o Tab | Back / Select |
| Linterna | F | Y |
| Diario | J | RB |
| Silbato (llama a Kiko) | V | Cruceta arriba |
| Pausa | Esc | Start |
| En el mapa: poner marcador | Clic izquierdo | A (con el cursor del stick) |
| En el mapa: quitar marcador | Clic derecho | X |
| En el mapa: tipo de marcador | 1 a 4 | Y |

Los controles se definen en [`tools/setup_input.gd`](tools/setup_input.gd), que los escribe en `project.godot`.

## Cómo está hecho

- **Sin escenas gigantes:** la isla, las casas, los interiores y los puntos de referencia se construyen por código al cargar. [`MeshKit`](scripts/world/mesh_kit.gd) junta cada construcción en un solo mesh con colores por vértice, y [`props.gdshader`](shaders/props.gdshader) le agrega el detalle de cada material.
- **Personajes:** los modelos de Quaternius se reorientan al esqueleto humanoide de Godot; un árbol de animación mezcla andar, trotar y correr según la velocidad real, y un modificador de esqueleto inclina el cuerpo y gira la cabeza hacia lo que Lía mira.
- **Vecinos:** navegación horneada para el pueblo, horarios por hora del día, poses (sentados, trabajando) y un orquestador que arma charlas entre ellos.
- **Datos separados del código:** diálogos, misiones, objetos y páginas en JSON (`data/`); el español es la clave y el inglés vive en `translations/en.json`.
- **Audio generado:** [`tools/audio`](tools/audio) compone la música nota por nota y sintetiza todos los efectos y ambientes; el autoload [`Sound`](scripts/autoload/sound.gd) maneja buses, fundidos y remates.

## Calidad

- Cada PR y cada push a `main` corre [`validate.yml`](.github/workflows/validate.yml): importa el proyecto sin pantalla, lo ejecuta, falla ante cualquier error y corre las 16 suites de `tests/` (jugador, isla, mapa, noche, vecinos, misiones, exploración, historia, menús, guardado, gráficos, personajes, cinemáticas, pueblo, audio y estructura).
- Las pruebas se corren también a 30 y 20 fps para que nada dependa de la velocidad de la máquina.
- [`tools/check_warnings.py`](tools/check_warnings.py) lista las advertencias de GDScript de todo el proyecto con el servidor de lenguaje de Godot (hoy: ninguna).
- Al publicar un Release, [`release-builds.yml`](.github/workflows/release-builds.yml) exporta Windows y Linux y adjunta las descargas.

```bash
godot --headless --path . --script res://tests/test_player.gd
```

## Estructura

```
veralta/
├── scenes/            Escenas (.tscn)
├── scripts/           Código GDScript (autoloads, jugador, mundo, vecinos, historia, interfaz)
├── shaders/           Cielo, agua, terreno, vegetación, materiales, ventanas y personajes
├── data/              Diálogos, misiones, objetos y páginas (JSON)
├── translations/      Traducción al inglés
├── assets/            Personajes, audio e interfaz
├── tests/             Pruebas automatizadas
├── tools/             Generación de audio, controles, plantillas y advertencias
├── docs/media/        GIFs del README
└── .github/workflows/ Integración continua y descargas
```

## Hoja de ruta

| Fase | Contenido | Estado |
|---|---|---|
| 0 | Base del proyecto, CI y controles | Hecha |
| 1 | Personaje en tercera persona y cámara | Hecha |
| 2 | Terreno de la isla y sus 6 zonas | Hecha |
| 3 | El mapa que se dibuja y los marcadores | Hecha |
| 4 | Día y noche, bruma, linterna y Sombras | Hecha |
| 5 | Vecinos, diálogos y Kiko | Hecha |
| 6 | Misiones, diario e inventario | Hecha |
| 7 | Nado, escalada, velero, acertijos de luz y miradores | Hecha |
| 8 | Historia completa en tres actos, interiores y cinemáticas | Hecha |
| 9 | Menús, guardado, opciones e idiomas | Hecha |
| 10A | Cielo, agua, cascadas, hierba, árboles y luz | Hecha |
| 10B | Personajes animados, vecinos con vida y cinemáticas | Hecha |
| 10C | Casas, interiores y detalles | Hecha |
| 10D | Música, efectos y ambientes | Hecha |
| 11 | Pulido, README completo y Releases | Hecha |

## Créditos

- **Diseño, código, arte procedural, música y efectos:** Axel Vladimir Ramirez.
- **Personajes y animaciones:** [Quaternius](https://quaternius.com), licencia CC0 ([detalle](assets/characters/CREDITS.md)).
- **SoundFont para tocar la música:** TimGM6mb de Tim Brechbill (GPL 2), usada solo para generar los archivos de audio ([detalle](assets/audio/CREDITS.md)).
- **Motor:** [Godot Engine](https://godotengine.org).

## Licencia

Código bajo licencia [MIT](LICENSE). Los personajes de Quaternius son CC0.

## Autor

**Axel Vladimir Ramirez** · [GitHub](https://github.com/VladimirRamirez07) · [LinkedIn](https://www.linkedin.com/in/vladimir-ramírez-303a433ba)
