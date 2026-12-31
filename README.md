<div align="center">

<img src="icon.png" alt="Icono de Veralta" width="128">

# Veralta

**Juego 3D de exploración en mundo abierto, hecho en Godot 4.**
Una cartógrafa dibuja el mapa de una isla cubierta por una bruma que cada noche borra los caminos.

[![Validar proyecto](https://github.com/VladimirRamirez07/veralta/actions/workflows/validate.yml/badge.svg)](https://github.com/VladimirRamirez07/veralta/actions/workflows/validate.yml)
[![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478CBF?logo=godotengine&logoColor=white)](https://godotengine.org)
[![GDScript](https://img.shields.io/badge/GDScript-tipado-355570)](https://docs.godotengine.org/es/stable/tutorials/scripting/gdscript/)
[![Estado](https://img.shields.io/badge/estado-en%20desarrollo-f9b838)](#hoja-de-ruta)
[![Licencia MIT](https://img.shields.io/badge/licencia-MIT-blue)](LICENSE)

**Español** | [English](README.en.md)

</div>

> El proyecto está en desarrollo activo. Este README crece con cada fase; al final tendrá galería de GIFs, controles completos y descargas.

## El juego

Lía Mora llega a Isla Veralta tras recibir una carta de su mentor desaparecido. Desde hace un año, una bruma cubre la isla cada noche y borra todo camino que no esté en un mapa. Su trabajo: recorrer la isla, dibujar el mapa y descubrir qué provoca la bruma.

| | |
|---|---|
| **Género** | Aventura de exploración y misterio, en mundo abierto |
| **Mecánica central** | El mapa se dibuja solo mientras exploras, y la bruma solo respeta los caminos que ya están en él |
| **Mundo** | Una isla pequeña y densa con 6 zonas: pueblo, bosque, cascadas, costa, llanos y pico |
| **Estilo** | Low-poly estilizado, cámara en tercera persona |
| **Idiomas** | Español e inglés, se cambia desde Opciones |
| **Guardado** | Automático (al dormir, al encender un mirador y al cambiar de zona) y 3 ranuras manuales |
| **Motor** | Godot 4.8 (Forward+, física Jolt), GDScript tipado |

## Hoja de ruta

| Fase | Contenido | Estado |
|---|---|---|
| 0 | Base del proyecto, CI y controles | Hecha |
| 1 | Personaje en tercera persona y cámara | Hecha |
| 2 | Terreno de la isla y sus 6 zonas | Hecha |
| 3 | El mapa que se dibuja y los marcadores | Hecha |
| 4 | Día y noche, bruma, linterna y Sombras | Hecha |
| 5 | NPCs, diálogos y Kiko | Hecha |
| 6 | Misiones, diario e inventario | Hecha |
| 7 | Nado, escalada, velero, acertijos de luz y miradores | Hecha |
| 8 | Historia completa en tres actos, interiores y cinemáticas | Hecha |
| 9 | Menús, guardado, opciones e idiomas | Hecha |
| 10 | Arte final, música y sonido | Pendiente |
| 11 | Pulido, README completo y Releases | Pendiente |

## Ejecutarlo desde el código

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

## Calidad

Cada PR y cada push a `main` corre [`validate.yml`](.github/workflows/validate.yml): importa el proyecto en Godot sin pantalla, lo ejecuta, falla si aparece cualquier error y corre todas las pruebas de `tests/`.

```bash
godot --headless --path . --script res://tests/test_player.gd
```

## Estructura

```
veralta/
├── scenes/            Escenas (.tscn)
├── scripts/           Código GDScript
├── assets/            Modelos, texturas, audio, fuentes e interfaz
├── tests/             Pruebas automatizadas
├── tools/             Scripts de apoyo para el desarrollo
├── docs/media/        Imágenes y GIFs del README
└── .github/workflows/ Integración continua
```

## Licencia

Código bajo licencia [MIT](LICENSE).

## Autor

**Axel Vladimir Ramirez** · [GitHub](https://github.com/VladimirRamirez07) · [LinkedIn](https://www.linkedin.com/in/vladimir-ramírez-303a433ba)
