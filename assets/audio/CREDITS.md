# Audio

Todo el audio de Veralta es original y se genera con los scripts de
`tools/audio`, sin grabaciones ni bancos de sonidos externos.

- `music/`: musica compuesta para el juego nota por nota
  (`tools/audio/compose_music.py`) y tocada con la SoundFont General MIDI
  TimGM6mb (de Tim Brechbill, licencia GPL 2, usada solo para generar los
  archivos; la SoundFont no esta en el repositorio).
  Temas: menu, dia, noche e interior, y cuatro remates cortos.
- `sfx/`: efectos sintetizados desde cero (`tools/audio/make_sfx.py`):
  pasos en pasto, arena, piedra y madera, saltos, agua, escalada, objetos,
  puertas, Sombras e interfaz.
- `ambience/`: ambientes en loop sintetizados: viento, mar, pajaros, grillos,
  fuente, cascada, fuego y molino.

Para regenerar todo:

```
pip install numpy scipy
pip install --no-deps tinysoundfont
python3 tools/audio/compose_music.py
python3 tools/audio/make_sfx.py
```
