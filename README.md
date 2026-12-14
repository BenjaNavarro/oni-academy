# Oni Academy

Oni Academy es un prototipo 3D desarrollado en **Godot 4.6**, centrado en el movimiento de un personaje en tercera persona y la sincronización de sus animaciones. Incluye un escenario de pruebas para experimentar con desplazamientos, saltos, obstáculos y transiciones entre acciones.

Las mecánicas actuales incluyen:

- Caminata, carrera y control del movimiento en pendientes.
- Saltos normales y cargados, bunny hop y gestión de estamina.
- Dash, esquivas laterales y hacia atrás, rodadas y deslizamiento.
- Posturas de pie, agachado y tumbado, giros aéreos y zambullida.
- Saltos de pared, agarre y subida de cornisas.
- Cámara con órbita y efectos de movimiento, y un panel de depuración que se muestra u oculta con **F3**.

La escena principal configurada es [`scenes/movement_test.tscn`](scenes/movement_test.tscn). Los parámetros del personaje se ajustan desde el inspector. La interfaz [`MovementInput`](scripts/movement_input.gd) separa las acciones de su fuente de entrada para facilitar la incorporación futura de bots.

## Registro de avances

### 14 de diciembre de 2026 — Inercia al cambiar de dirección

La locomoción conserva el vector de velocidad al girar: pasar de carrera hacia adelante a retroceso requiere frenar, y los cambios laterales describen una transición gradual. El bunny hop conserva el rumbo al despegar y utiliza control aéreo progresivo. El frenado sin input es uniforme en todas las direcciones.

En el inspector, `Speed Smoothing > Ground Turn Acceleration` regula la tracción para cambiar de rumbo (12 m/s² por defecto): reducirla aumenta la inercia. La aceleración de arranque, la de carrera y el frenado mantienen sus ajustes independientes. Las pruebas específicas están en [`tools/test_player_inertia.gd`](tools/test_player_inertia.gd).

### 14 de diciembre de 2026 — Modularización del controlador de personaje

Se completó la modularización de [`scripts/player.gd`](scripts/player.gd), distribuyendo sus responsabilidades en módulos dentro de [`scripts/player/`](scripts/player/): estamina y pulsaciones, bibliotecas y control de animación, cámara, acciones de suelo, saltos, bunny hop, maniobras aéreas, aterrizajes, paredes, cornisas y locomoción.

`Player` conserva la coordinación de las acciones, sus prioridades y el ciclo de física. Se mantuvieron las mecánicas y animaciones existentes, los parámetros configurables del inspector y la abstracción de entrada para futuros bots. El estado mutable de los módulos pertenece a cada personaje.

La modularización se verificó con pruebas automatizadas durante sus etapas y comparaciones de comportamiento contra el controlador inicial. Posteriormente, el usuario realizó una prueba manual y confirmó su funcionamiento. Las pruebas de regresión están disponibles en [`tools/test_dodge.gd`](tools/test_dodge.gd), [`tools/test_player_modules.gd`](tools/test_player_modules.gd), [`tools/test_player_actions.gd`](tools/test_player_actions.gd) y [`tools/trace_player.gd`](tools/trace_player.gd).
