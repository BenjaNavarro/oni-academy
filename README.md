# Oni Academy

Oni Academy es un prototipo 3D desarrollado en **Godot 4.6**, centrado en el movimiento de un personaje en tercera persona y la sincronización de sus animaciones. Incluye un escenario de pruebas para experimentar con desplazamientos, saltos, obstáculos y transiciones entre acciones.

Las mecánicas actuales incluyen:

- Caminata, carrera y control del movimiento en pendientes.
- Saltos normales y cargados, bunny hop y gestión de estamina.
- Esquivas hacia delante, a los lados y hacia atrás, rodadas y deslizamiento.
- Posturas de pie, agachado y tumbado, giros aéreos y zambullida.
- Tropiezo al correr contra obstáculos bajos, con rodada de recuperación y caída a alta velocidad.
- Wall run por pasos, saltos de pared, agarre y subida de cornisas.
- Progresión en las arenas: al caer, tu marcador da puntos para mejorar atributos y habilidades.
- Cámara con órbita y efectos de movimiento, y un panel de depuración que se muestra u oculta con **F3**.

El proyecto usa **Jolt Physics** (`physics/3d/physics_engine` en `project.godot`). El ragdoll lo necesita: con Godot Physics, las articulaciones entran en resonancia al golpear el suelo y el cuerpo sale disparado.

**F5** abre el [menú principal](scenes/main_menu.tscn), donde se elige entre el **mapa de movimiento** ([`scenes/movement_test.tscn`](scenes/movement_test.tscn), sin bots), la [**arena con bots**](#mapa-con-bots), la [**carrera de tackles**](#carrera-de-tackles) y la [**arena de armas**](#arena-de-armas). Se maneja con el ratón o con las flechas y Enter, y se vuelve a él desde la pausa (**Esc**). Para ir directo a un mapa, abre su escena y pulsa **F6**. Los mapas del menú están en la lista `MAPS` de [main_menu.gd](scripts/main_menu.gd).

Los parámetros del personaje se ajustan desde el inspector. La interfaz [`MovementInput`](scripts/movement_input.gd) separa las acciones de su fuente de entrada y es la que usan los [bots](#mapa-con-bots).

## Tropiezo

Tropezar sin caer no suelta lo que se lleva en brazos.

Correr contra algo que llega entre 8 y 50 cm sobre los pies engancha el pie: el personaje pasa por encima trastabillando, pierde equilibrio y durante un momento no puede girar, saltar ni atacar. **C** al volver a apoyar lo convierte en una rodada, que salva parte del equilibrio. Caminando o agachado no se tropieza, y un salto apurado todavía libra el obstáculo.

Se cae (ragdoll) desde 7,5 m/s, sin equilibrio o al engancharse otra vez antes de recuperarse. Los límites se ajustan en los grupos **Tropiezo** y **Empujones** del inspector.

### Empujones, choques y tackles

El mismo desequilibrio responde a los golpes: el torso se encorva hacia donde lo empujan, los brazos manotean y la mano se apoya en la pared que tenga cerca. Se puede seguir avanzando un poco mientras tanto.

- **Paredes y obstáculos móviles:** los lentos hacen trastabillar; los rápidos derriban. Rebotar de un lado a otro agota el equilibrio y termina en caída.
- **Choques:** chocar corriendo hace rebotar; desde 11 m/s se cae.
- **Tackle:** los dos cuerpos chocan pieza contra pieza y caen agarrados (ver *Física de los cuerpos*). En guardia y de frente el rival aguanta de pie, pero el tackle lo arrolla: a 7 m/s retrocede 1,6 m y pierde 31 de equilibrio. Quien se lanzó se estrella contra la guardia y cae a sus pies. Si al rival no le queda tanto equilibrio, cae.
- **Correr agachado (Shift + C):** aguanta un tackle de frente con el hombro. Trastabilla medio segundo, sigue adelante y quien se lanzó sale despedido. Cuesta 46 de equilibrio a 7 m/s y 59 a 9 m/s. Sin equilibrio suficiente, de lado, por la espalda o todavía trastabillando, cae. Se ajusta con `RAM_BALANCE`, `RAM_STUMBLE_TIME` y `RAM_THROW` en [player.gd](scripts/player.gd).
- **Empuje:** con esa [habilidad](#progresión-en-las-arenas), correr o esquivar aparta a quien toques en vez de chocar con él.

### Física de los cuerpos

Al caer, cada personaje son 16 piezas con su masa (72 kg en total), que chocan con el escenario, con los objetos sueltos y con las piezas de los demás.

- **Tackle:** el hombro entra por la parte más cercana, casi siempre la cintura, y los brazos la rodean durante un segundo o menos. La velocidad se reparte entre los dos según su masa y la que llevaba cada uno: quien está quieto se dobla sobre el hombro, quien corre de frente se frena en seco y quien huye cae hacia delante. Quien se lanza también cae, pero se levanta antes, no cuenta como derribado y no recupera el equilibrio gastado. El agarre está en [grapple.gd](scripts/ragdoll/grapple.gd) (`SHOULDER_FORCE`, `HAND_FORCE`, `HOLD_TIME`).
- **Objetos que caen o se lanzan:** cuenta el impulso (masa × velocidad). Un contenedor de 90 kg soltado sobre alguien lo tira, le hace unos 30 de trauma si cae desde poco más de un metro sobre la cabeza y lo deja atrapado. Una caja de 10 kg solo hace trastabillar. Sobre la cabeza se aguantan hasta **40 kg** (más con Fuerza); con más, ceden las piernas.
- **Atrapado:** con algo de más de 15 kg encima no se puede levantar. Consciente, lo aparta con las manos, cada vez con más fuerza, y a los 9 s sale en cualquier caso. Inconsciente, se queda debajo.
- **Cuerpos lanzados:** un personaje arrojado con telequinesis tira a quien encuentre.
- **Músculos:** el golpe los afloja una décima de segundo, reaccionan y luego se relajan. Cada pieza sale con el movimiento que llevaba en la animación.

Se ajusta en el grupo **Objetos que golpean** del Player. La detección está en [loose_impact.gd](scripts/player/loose_impact.gd). Para que un `RigidBody3D` nuevo note el peso de los caídos, su `collision_mask` debe incluir la capa 4, como las cajas y el contenedor. Comprobación: `godot --headless --fixed-fps 60 --script tools/test_body_physics.gd`.

En el mapa, el **pasillo de paredes** está al oeste de la pista de derribos. En el mapa, la pista de tropiezos está entre el recorrido principal y la pista de derribos, con vallas de 15 a 45 cm. Comprobación: `godot --headless --fixed-fps 60 --script tools/test_stumble.gd`.

## Motion Matching de locomoción

En el mapa de movimiento, camina con **WASD**, corre con **Shift** y cambia de dirección sin soltar Shift. Para comparar, desmarca **Motion Matching Enabled** en el nodo Player. El interruptor también funciona en el inspector remoto durante la partida. Las acciones especiales y la guardia conservan sus propias animaciones.

El controlador sigue moviendo el cuerpo. [Motion Matching](scripts/player/animation/motion_matching.gd) predice el desplazamiento a 0,2, 0,4 y 0,6 segundos y consulta la [búsqueda en C++](native/motion_matching/search.hpp) hasta 15 veces por segundo en marcha, con consultas inmediatas al cambiar el objetivo. Compara la trayectoria, la orientación, la velocidad y la postura de los pies. Continuar la toma actual tiene preferencia si el cambio apenas mejora el resultado. La toma de transiciones (`TR1`) lleva una penalización de 0,4 frente a la marcha estable: entra sobre todo al invertir la dirección. La animación se reproduce entre consultas. En el AnimationPlayer se ve la toma real (`neutral/FW`, por ejemplo). El estado lógico del jugador mantiene los nombres de siempre.

Durante la importación, la columna compensa parte del balanceo lateral y el cuello acompaña suavemente el giro de los hombros. La mirada sigue al frente del personaje incluso al correr hacia atrás con **Shift + S**.

Las velocidades del jugador son mayores que las grabadas. El importador amplía la zancada y el reproductor limita el ritmo de la captura. El [ajuste de los apoyos](scripts/player/animation/motion_contacts.gd) orienta el paso en diagonal y mantiene el pie apoyado mientras la IK se adapta al suelo. El ancla del pie apoyado vale también mientras el cuerpo acelera o pasa por velocidad cero al invertir, y el pie que cambia de sitio deprisa se levanta un poco más. Al frenar, los pies se quedan donde pisaron y pasan al reposo con un paso corto cada uno. La toma de carrera lateral se grabó con los brazos estirados, así que ahí [los brazos](scripts/player/animation/motion_arms.gd) vienen del clip de correr del juego, al ritmo de las piernas. Al arrancar corriendo y en giros de 90° caminando todavía puede haber algo de deslizamiento.

De pie, la velocidad depende de la dirección: hacia delante se anda a 2,5 m/s y se corre a 5; de lado se conserva el 80 % (2 y 4 m/s) y hacia atrás el 70 % (1,75 y 3,5 m/s). Las diagonales quedan entre ambas. Ajústalo con `Strafe Speed Factor` y `Backward Speed Factor` del Player. Agachado, tumbado y en guardia no cambia.

La biblioteca generada (19.731 poses a 30 Hz) y los binarios x86-64 están incluidos. Si falta la extensión o la biblioteca, el jugador usa los clips anteriores. Al instalar la extensión por primera vez, vuelve a abrir el proyecto si el editor estaba abierto.

Para reconstruir desde la raíz en Linux, con Godot 4.6 y un compilador C++17, ejecuta los siguientes comandos. Añade `--windows` al primero para generar también la DLL con Clang y LLD. Para regenerar las animaciones usa el ZIP original de [Zenodo](https://zenodo.org/records/8127870) o una carpeta con los ocho BVH de Neutral.

```bash
native/motion_matching/build.sh
godot --headless --import
godot --headless --script tools/build_neutral.gd -- /ruta/100STYLE.zip
godot --headless --fixed-fps 60 --script tools/test_motion_matching.gd
```

**Créditos de captura.** [The 100STYLE Dataset](https://www.ianxmason.com/100style/), Ian Mason, Sebastian Starke y Taku Komura (2022), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). [Conversión](tools/build_neutral.gd) de las tomas Neutral ID, FW, BW, SW, FR, BR, SR y TR1. Se recortaron según Frame_Cuts.csv, se adaptaron a Mixamo, se muestrearon a 30 Hz y se separó la trayectoria del movimiento de la cadera. El [sprint](tools/build_sprint.gd) usa además la toma Rushed FR. Conservar este crédito en la distribución del juego.

## Prueba de armas

En el mapa de movimiento, recoge las armas del suelo, gira unos 90° a la derecha y busca los dos blancos rojos. El disco se inclina al recibir un impacto y vuelve a su sitio. Para comparar el alcance de las varas, ponte a un metro y medio del blanco y prueba ambas sin moverte.

En la misma fila, más a la izquierda, están la **daga**, la **katana** y el **mazo** de la [arena con bots](#armas-en-el-suelo). Detrás, junto a la valla, las armas de la [arena de armas](#arena-de-armas): subfusil (el automático), escopeta, lanzacohetes, riel y **6 granadas**. Las teclas **5**, **6** y **7** sirven para dos armas cada una (daga y escopeta, katana y subfusil, mazo y lanzacohetes): si llevas las dos, cada pulsación pasa a la otra. Recógelas con **F**; las granadas se eligen con la rueda hacia arriba y se lanzan con **F**.

| Tecla | Equipo | Manos | Clic izquierdo | Clic derecho |
| --- | --- | --- | --- | --- |
| 1 | Pistola | Una | Disparar, 10 cartuchos | Apuntar |
| 2 | Rifle semiautomático | Dos | Disparar, 5 cartuchos | Apuntar |
| 3 | Vara corta | Una | Barrido rápido, 7 de estamina base por golpe | Guardia o amague |
| 4 | Vara larga | Dos | Barrido largo, 12 de estamina base por golpe | Guardia o amague |
| 0 | Sin arma | Libres | Puño | Guardia o amague |

Al pulsar un número, la mano principal busca el arma en su sitio del cuerpo y la saca hasta el agarre en **0,55 s**: la pistola desde la funda de la cadera derecha, la vara corta desde la izquierda, y el rifle y la vara larga desde la espalda. La segunda mano se suma al final. Al cambiar de arma, primero guarda la que llevas (**0,45 s**); **0** solo la guarda. Mientras tanto no se dispara, apunta ni golpea. Si cambias de idea a medio guardar, pulsar la misma arma la vuelve a sacar. Si empieza una maniobra (rodada, slide, trepada...) el cambio se completa de golpe. Recoger un objeto, abrir el inventario, ser derribado o lanzar el arma la guardan al instante, como antes. Los tiempos están en `DRAW_TIME` y `HOLSTER_TIME` de [weapon_controller.gd](scripts/player/weapons/weapon_controller.gd), y el gesto en `_draw_motion` de [weapon_pose.gd](scripts/player/animation/weapon_pose.gd).

**Q** cambia de mano principal y de hombro. Con el rifle o la vara larga, la otra mano sostiene el extremo delantero del agarre. **F** guarda el arma al recoger un objeto. Mientras lo llevas, conserva los controles de lanzamiento y deja las armas guardadas. Al rodar, girar en el aire, hacer slide o trepar, el arma sigue en la mano principal y acompaña la animación, pero no se puede usar. Al terminar, vuelve al agarre normal.

**Armas tumbado.** Con **Z** puedes sacar, cambiar, apuntar, disparar, recargar y lanzar (**G**) la pistola y el rifle boca abajo, de costado o boca arriba, según hacia dónde mires. La mano secundaria también funciona. Al arrastrarte, el arma va en la mano. Un clic o el clic derecho la encara, y vuelve al arrastre 0,6 s después de usarla. Las varas se pueden llevar y lanzar, pero tumbado no hay golpes ni guardia. Al tumbarte y al levantarte las armas esperan a que termine el gesto. La posición en cada postura está en `LYING_OFFSETS` de [weapon_pose.gd](scripts/player/animation/weapon_pose.gd).

**Apoyarse en una pared.** Quieto y de pie junto a una pared, **Q** inclina el cuerpo hasta apoyar en ella el hombro o la espalda, según hacia dónde mires. El arma y la cámara pasan al lado libre, y puedes apuntar, disparar y recargar. Otra **Q** te separa y cambia de hombro. También te separas al moverte, saltar, agacharte, golpear, cubrirte o mirar de frente a la pared. La inclinación termina en el primer contacto: con la mochila o la vara a la espalda te recuestas menos. Lejos de una pared, de frente a ella o junto a un muro más bajo que los hombros, **Q** solo cambia de hombro. El alcance está en [wall_lean.gd](scripts/player/wall_lean.gd) y la pose en [wall_lean_pose.gd](scripts/player/animation/wall_lean_pose.gd).

Ambas armas de fuego disparan una vez por pulsación. Mantén el clic derecho para acercar la cámara y reducir el paso. **R** recarga con reserva ilimitada para las pruebas. Cambiar de arma interrumpe la recarga y conserva la munición de cada cargador. La mira indica el punto al que apunta la cámara. Si una pared tapa el cañón, el disparo se detiene en ella. Los disparos causan heridas, restan postura y hacen reaccionar al torso según el lado del impacto. También empujan objetos físicos. Puedes anticipar el siguiente clic hasta 85 ms antes de que termine la espera entre disparos.

Con una vara, cada clic izquierdo es un golpe, y el clic derecho durante la preparación lo convierte en amague. Sin dirección, la vara barre desde el hombro adelantado. Cambia de hombro con **Q** o invierte el recorrido con **A** o **D**. **W** corta desde arriba, **S** desde abajo y las diagonales combinan ambos ejes. La vara corta se prepara antes y la larga tiene más alcance y quita más postura.

**Apoyos al golpear.** Con la vara corta (**3**), el pie que recibe el peso se adelanta o se abre y vuelve a guardia, mientras el otro pivota sobre la punta. Este gesto deja al personaje en su sitio. Con la vara larga (**4**), la cadera gira más y el pie de atrás sigue al primero durante el paso. En ambos casos, las piernas se flexionan al preparar el ascendente o al terminar el descendente. El giro, la transferencia de peso y los pivotes se ajustan en [rod_pose.gd](scripts/player/animation/rod_pose.gd).

**Estocada con ambas varas.** De pie, avanza con **Shift + W** y pulsa el **clic izquierdo**. Funciona desde el primer paso. El personaje recoge el codo, se impulsa desde la punta del pie trasero y planta el delantero al extender el brazo. En carrera aprovecha la zancada en curso. Si sueltas **W** al atacar, el paso aporta hasta 30 cm de avance según la duración del golpe.

Para amagar, pulsa el **clic derecho** durante la preparación. El personaje carga el peso sin completar la zancada. Vuelve a pulsar el clic izquierdo con **Shift + W** durante el amague para completar la estocada desde esa posición, o cambia de dirección para enlazar otro golpe.

**Paso con la vara larga (4).** De pie, el personaje carga el peso sobre una pierna y da un paso corto al soltar el golpe. El primer pie se planta durante el barrido y el otro recupera la separación de guardia. Sin dirección o con **W** avanza hasta 24 cm, con **A/D** se desplaza hasta 20 cm y con **S** retrocede hasta 15 cm. Las diagonales combinan ambos ejes. Se conserva la dirección al pulsar aunque sueltes la tecla. El amague solo transfiere el peso. Caminar reduce el avance adicional y correr aprovecha la propia zancada. Los ajustes están en [staff_footwork.gd](scripts/player/melee/staff_footwork.gd).

**Paso de arrastre en guardia.** De pie, mantén el **clic derecho** y avanza con **W**. Con los puños (**0**) y la vara corta (**3**) se adelanta el pie del lado del hombro principal. Con la vara larga (**4**) se adelanta el del lado de la mano de apoyo. **Q** invierte la guardia en los tres casos.

Los tobillos quedan casi alineados. El pie delantero inicia el paso y el trasero empieza a seguirlo antes de que el primero termine de avanzar. Con **Shift** se elevan los talones, aumenta la cadencia y se acorta el desfase entre los pies. Al retroceder abre el pie trasero. De lado o en diagonal abre el pie de ese lado mientras el otro sostiene el peso, y después se cierra la base: los apoyos se alternan y no patinan. La longitud del paso, el desfase y la elevación de los talones se ajustan en [guard_steps.gd](scripts/player/animation/guard_steps.gd).

**Caminar y correr de lado.** Sin guardia, la cadera gira hacia el avance, los pies cruzan y el pecho sigue al frente. Con **Shift** se usa una zancada de carrera propia. La cadencia sigue la velocidad real, también al apuntar. Para regenerar los clips laterales y diagonales usa `godot --headless --script tools/build_character_poses.gd -- --diagonal-only`.

**Giro en guardia.** Con el **clic derecho** mantenido, suelta **WASD** y gira con el mouse. Los ajustes pequeños conservan el apoyo y los giros amplios alternan pasos cortos en el sitio. Se mantiene el mismo pie adelantado al girar y al retomar el paso de arrastre.

Si la vara toca una pared, un poste, una caja o el suelo, rebota desde el punto de contacto y el golpe termina ahí. La estocada pierde el impulso al chocar. Las cajas reciben un empujón y los balones salen despedidos sin cortar el barrido. También rebota en la **guardia de otro personaje**: bloqueada, vuelve desde donde tocó; desviada, con más fuerza y mientras dura el aturdimiento. El golpe termina ahí, así que quien se cubre protege a quien tiene detrás. Los tiempos no cambian. Si la guardia cede por falta de estamina, el golpe entra y no rebota. Para probarlo, equipa la vara larga con **4** y pulsa **W + clic izquierdo** sobre terreno plano. Después prueba **S + clic izquierdo** para golpear hacia arriba.

Ajusta los disparos en [weapon_controller.gd](scripts/player/weapons/weapon_controller.gd), las varas en [melee_catalog.gd](scripts/player/melee/melee_catalog.gd) y los agarres en [weapon_pose.gd](scripts/player/animation/weapon_pose.gd). Después de importar el proyecto, ejecuta la prueba con `godot --headless --fixed-fps 60 --script tools/test_weapons.gd`.

## Dos manos y acceso rápido

Cada mano tiene su propia selección. **Rueda hacia abajo** (o **0–4**) cambia el arma de la mano principal; **rueda hacia arriba** recorre la mano secundaria: *mano libre*, pistola, granada, [escudo](#escudo), botiquín, venda, *telequinesis* y las [habilidades](#progresión-en-las-arenas) que hayas comprado en una arena. El panel de abajo a la derecha muestra las dos manos y la munición o la cantidad.

- El **rifle** y la **vara larga** ocupan las dos manos: elegir algo para la secundaria los guarda, y sacarlos vuelve a dejar la secundaria libre. La **vara corta** usa una mano.
- La **pistola** es versátil: con la otra mano libre se empuña a dos manos; con algo en la otra mano, a una. Puede ir en la secundaria junto a la vara corta, pero no en las dos manos a la vez (solo hay una pistola en el inventario).
- **F** hace todo: con la mano libre (o con la telequinesis u otra habilidad, que cuentan como mano libre) recoge, suelta e interactúa; si no hay nada al alcance, la telequinesis levanta lo que hay bajo la mira y las demás se lanzan. Con la pistola en la secundaria, F apunta y dispara; con botiquín o venda, los usa (1,2 s y 0,8 s). El botiquín detiene el sangrado y cura 40; la venda solo detiene el sangrado.
- **Telequinesis**: apunta con la mira a un objeto suelto (caja, balón, objeto del suelo) a menos de **14 m** y de hasta **120 kg**, y pulsa **F**. Mientras está elegida se ve el punto de mira en el centro de la pantalla. Se pone turquesa y aparece una marca sobre lo que se puede levantar. El objeto flota delante de ti, entre 2,2 y 4,5 m, a donde mire la cámara, rodeado de dos anillos de luz, y la mano secundaria lo apunta. Sostenerlo y lanzarlo cuesta **concentración**, no estamina: es el recurso de las [habilidades](#progresión-en-las-arenas) (100 de base, recupera 8 por segundo tras 1 s sin usarlas, en el grupo **Concentración** del inspector). Sostener cuesta según la masa y lanzar, 8. **F** lo suelta y **G** o el **clic izquierdo** lo lanzan hacia la mira (hasta 17 m/s; los pesados, más lento), aunque lleves el rifle. También levanta a otros personajes, estén de pie, derribados o muertos: el cuerpo queda suspendido, no puede actuar y no se levanta hasta que lo sueltas. Al lanzarlo sale a 12 m/s y estrellarse le hace daño y le resta postura con las mismas reglas que un choque. Sostener a alguien cuesta unos 8 de concentración por segundo. Se suelta solo si cambias la mano secundaria, recoges algo en brazos, te quedas sin concentración o se atasca. En las arenas se le puede subir el alcance, la fuerza y el ahorro (ver [Progresión en las arenas](#progresión-en-las-arenas)). Está en [telekinesis.gd](scripts/player/telekinesis.gd).
- Recoger cualquier objeto en brazos sigue guardando el arma principal.

La lógica está en [off_hand.gd](scripts/player/off_hand.gd), la pose en [off_hand_pose.gd](scripts/player/animation/off_hand_pose.gd) y la conexión en la sección `MANOS` de [player.gd](scripts/player.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_hands.gd`.

## Escudo

El **escudo** (3,5 kg) va colgado a la espalda, por fuera de la mochila. En el mapa de movimiento hay que recogerlo del suelo. **Rueda hacia arriba** lo pasa a la mano secundaria; también se puede elegir desde el menú de **Tab**. Va con los puños, la pistola o la vara corta. El rifle y la vara larga ocupan las dos manos y lo devuelven a la espalda.

- **Bloquear (clic derecho).** Levanta el escudo, adelanta su hombro y pie, y permite avanzar con el paso de arrastre. Con la pistola, el mismo clic apunta y cubre a la vez.
- **Desvío.** Pulsar justo antes del impacto (0,16 s; sin escudo son 0,20 s) aturde al atacante.
- **Golpe de escudo (F).** Empuja y quita mucha postura con poco daño. Corriendo con **Shift + W** es una **carga**.

| | Brazos | Escudo |
| --- | --- | --- |
| Arco cubierto a cada lado | ~100° | ~115° |
| Daño que pasa al bloquear | 20 % | 0 % |
| Postura que cuesta un puño o vara corta | 60 % | 30 % |
| Postura que cuesta una patada o vara larga | 60 % | 65 % |
| Balas | No | Solo las que dan en la plancha |
| Golpes bajos | Solo agachado | Solo agachado |
| Golpes desde arriba | Solo de pie | De pie y agachado |

Cada bloqueo gasta estamina; sin ella, la guardia cede y el golpe entra completo. Tumbado no se puede bloquear.

**Balas.** El escudo detiene las que atraviesan su silueta antes de llegar al cuerpo, esté donde esté: levantado tapa torso y vientre y deja fuera la cabeza y las piernas; bajado, solo el costado; a la espalda, protege por detrás. Levantado, cada bala cuesta estamina y algo de postura; a la espalda, nada. No cubre explosiones. La silueta es `SHIELD_ROWS` de [item_models.gd](scripts/inventory/item_models.gd).

**La cabeza es el punto débil:** una bala ahí hace el doble de daño (`HEAD_MULTIPLIER` y `HEAD_RADIUS` en [player.gd](scripts/player.gd)). En la arena de armas avisa con «¡A la cabeza!».

En la práctica de **T**, **Y** le da un escudo al rival (o se lo quita).

Las reglas están en [melee_guard.gd](scripts/player/melee/melee_guard.gd) y [melee_controller.gd](scripts/player/melee/melee_controller.gd), los tiempos del golpe en [melee_catalog.gd](scripts/player/melee/melee_catalog.gd), la pose en [off_hand_pose.gd](scripts/player/animation/off_hand_pose.gd) y el modelo en [item_models.gd](scripts/inventory/item_models.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_shield.gd`.

## Inventario

El personaje lleva sus objetos en un inventario con peso. Las teclas 1–4 solo equipan un arma si está en él; si el arma equipada sale del inventario, el personaje vuelve a **0**. En el mapa de movimiento, la esquina inferior izquierda muestra la carga y **Tab** abre el menú de inventario.

En ese mapa el personaje aparece **sin nada encima**. Su equipo (vara larga, rifle, vara corta, pistola, escudo y mochila) está en fila en el suelo, a la izquierda del punto de partida: recógelo con **F** o desde el menú. Lo que hay en la fila se cambia en `items` del nodo `LooseGear` de [movement_test.tscn](scenes/movement_test.tscn). Para volver a aparecer equipado, restablece *Starting Items* en el nodo Player de esa escena.

| Objeto | Peso |
| --- | --- |
| Pistola | 0,9 kg |
| Rifle semiautomático | 3,8 kg |
| Vara corta | 0,6 kg |
| Vara larga | 1,8 kg |
| Mochila | 1,4 kg, +15 kg de capacidad |
| Venda | 0,05 kg, pila de 20 |
| Botiquín | 0,6 kg, pila de 3 |
| Munición de pistola | 0,012 kg por bala, pila de 120 |
| Munición de rifle | 0,025 kg por bala, pila de 90 |
| Saco de arena | 8 kg, pila de 4 (lastre para probar la carga) |

### Menú de inventario

**Tab** abre el menú si el personaje está en el suelo y con las manos libres. Al abrirlo se agacha, guarda el arma y deja la mochila abierta en el suelo, a su derecha. No camina ni gira la cámara mientras el menú está abierto, y el ratón queda libre. **Tab** o **Esc** lo cierran; entonces vuelve a la espalda la mochila, el personaje se levanta y saca el arma elegida.

El menú tiene tres columnas:

- **Cerca**: objetos sueltos a menos de 2,5 m. Clic para recogerlos. Si la pila se llena, el resto queda en el suelo.
- **Mochila**: suministros y la carga actual. Clic derecho suelta la pila delante del personaje.
- **Equipo**: mochila y una ranura para cada arma. Clic elige el arma que irá a la mano al cerrar, y clic derecho la suelta.

También se puede arrastrar un objeto entre columnas: hacia Cerca lo suelta y desde Cerca lo recoge. Si el personaje cae, se desmaya o pierde el equilibrio, el menú se cierra. Junto a la salida del mapa hay vendas, un botiquín, munición y sacos de arena en el suelo para probarlo.

El menú está en [inventory_menu.gd](scripts/inventory_menu.gd). Las acciones de recoger y soltar están en `pick_up`, `drop_item` y `set_inventory_open` de [player.gd](scripts/player.gd). Los modelos de los objetos están en [item_models.gd](scripts/inventory/item_models.gd).

Con un arma equipada, mantén **G** para cargar y suelta para lanzarla hacia donde mira la cámara. Cuesta estamina según su peso y la carga, como los demás objetos. El arma sale del inventario y queda en el escenario; el primer impacto fuerte causa trauma a quien lo recibe. Pulsa **F** frente a ella para devolverla al inventario. Si ya llevas una igual, la recoges en brazos como cualquier objeto.

**Golpear con objetos.** Todo lo que se lanza hace daño y hace reaccionar a quien lo recibe: armas y objetos del inventario, balones, cajas y lo lanzado con telequinesis. El golpe crece con la masa y la velocidad; los de menos de 5 kg restan vida, postura y equilibrio, y los pesados se rigen además por las reglas de [Física de los cuerpos](#física-de-los-cuerpos). Está en [thrown_impact.gd](scripts/inventory/thrown_impact.gd). Los objetos sueltos están en [item_pickup.gd](scripts/inventory/item_pickup.gd). Usan la capa de física 5, *Objetos sueltos*: el personaje no los pisa ni choca con ellos, y al pasar por encima los empuja como a los balones.

Las armas que no están en la mano se ven sobre el cuerpo: la pistola en una funda en la cadera derecha, la vara corta colgada a la izquierda, y el rifle y la vara larga cruzados en la espalda junto a la mochila. Siguen la animación de la columna y la cadera. Las posiciones se ajustan en [body_gear.gd](scripts/player/animation/body_gear.gd).

La capacidad base es de 25 kg y crece hasta un 60 % con Fuerza. La mochila suma 15 kg. Según la fracción ocupada, la carga es **ligera** (hasta 40 %), **media** (hasta 70 %), **pesada** (hasta 100 %) o **sobrecarga**. Lo que llevas en brazos con **F** (una caja, el balón o un objeto suelto) también cuenta: su peso se suma al del inventario mientras lo sostienes. La barra de carga lo indica, por ejemplo "33.5 / 40.0 kg · 1.0 en brazos".

### Efectos de la carga

A partir de carga media, el peso total (inventario y lo que lleva en brazos) frena al personaje:

| Carga ocupada | Velocidad | Salto | Costo de estamina | Recuperación de estamina |
| --- | --- | --- | --- | --- |
| Hasta 40 % (ligera) | 100 % | 100 % | 100 % | 100 % |
| 70 % (media) | 92 % | 95 % | 115 % | 90 % |
| 100 % (pesada) | 80 % | 85 % | 135 % | 75 % |
| 150 % o más | 50 % | 60 % | 180 % | 50 % |

- **Interpolación:** entre filas los valores se interpolan, así que no hay saltos bruscos al cambiar de nivel.
- **Qué se frena:** la velocidad afecta a caminar, correr, agacharse y reptar. El salto reduce la velocidad vertical del salto normal y del bunny hop. El costo afecta a todas las acciones que gastan estamina.
- **Sobrecarga** (más del 100 %): Shift ya no hace correr y no se puede hacer bunny hop.

El menú de inventario muestra el efecto actual bajo la carga, por ejemplo "Velocidad −13 % · Salto −9 %". Junto a la salida del mapa hay tres sacos de arena para probarlo: con los tres y todo el equipo, la carga es pesada; si además sueltas la mochila, entras en sobrecarga. La tabla está en `LOAD_EFFECTS` de [item_catalog.gd](scripts/inventory/item_catalog.gd).

Los pesos y los niveles están en [item_catalog.gd](scripts/inventory/item_catalog.gd) y las reglas en [inventory.gd](scripts/inventory/inventory.gd). La capacidad y los objetos iniciales se ajustan en el grupo *Inventario* del Player o en un `CharacterProfile`. Prueba: `godot --headless --fixed-fps 60 --script tools/test_inventory.gd`.

## Agarre y lanzamiento

En el mapa de movimiento hay un balón naranja y dos cajas a la derecha del punto de partida. Al aparecer puedes pulsar **F** sin moverte. La marca turquesa indica cuál de los objetos cercanos recogerás. Para recoger con la mano hay que estar cerca: el objeto debe quedar a menos de **1,2 m** en horizontal (`pickup_reach` en [player.gd](scripts/player.gd)), esté en el suelo o a la altura del pecho. Para lo que está más lejos está la telequinesis.

Recoger y dejar tienen gesto. Al pulsar **F** en el suelo, el personaje da un paso corto hacia el objeto, dobla las rodillas, inclina el torso según la altura del objeto y estira la mano libre (la derecha sin arma; si no, la contraria al arma). A mitad del gesto lo toma o, si es un objeto de inventario, lo guarda, y luego se incorpora: unos 0,5 s desde el suelo y 0,3 s a la altura del pecho. Pulsar **F** con algo en brazos lo **deja en el suelo** delante, quieto: el personaje se agacha, lo apoya y se incorpora. En el aire, o con un pase preparándose, F sigue soltando al instante, y recibir un pase en vuelo sigue siendo inmediato. El gesto se cancela si el objeto se aleja o el personaje deja el suelo. El avance está en `_begin_gesture` y `_advance_gesture` de [object_carry.gd](scripts/player/object_carry.gd), la pose del torso y el brazo en [pickup_pose.gd](scripts/player/animation/pickup_pose.gd) y la bajada de la cadera en `pickup_dip` de [foot_ik.gd](scripts/player/animation/foot_ik.gd).

| Control | Acción |
| --- | --- |
| F | Recoger el objeto seleccionado o dejar en el suelo el que llevas, sin lanzarlo. Con una carga en curso, la cancela y lo deja caer. |
| Clic derecho | Con el balón, mantén para apuntar: el personaje arma el brazo, la cámara se acerca y camina más despacio. Soltarlo durante una carga la cancela. |
| Clic izquierdo (apuntando) | Mantén para cargar y suelta para lanzar. Un toque amaga. |
| Clic izquierdo (sin apuntar) | Mantén para lanzar: el balón sale solo, siempre con la misma potencia. Un toque amaga. |
| G | Un toque hace un lanzamiento corto. Mantén y suelta para lanzarlo con más fuerza. Es la única forma de lanzar las cajas. |
| Ratón | Apuntar con la cámara. Levanta la vista para dar altura al pase. |

**Amague.** Soltar el clic antes de **0,16 s** (`FEINT_TIME` en [object_carry.gd](scripts/player/object_carry.gd)) hace el mismo gesto del pase, pero el brazo frena a medio camino y el balón sigue en la mano. No cuesta estamina y se puede enlazar con un lanzamiento real u otro amague. Si estabas apuntando, sigues apuntando.

**E** solo sirve para agarrarse, trepar y subir; **F** recoge, suelta y recibe el balón en vuelo. Si te sujetas a un borde con algo en las manos, lo sueltas para trepar. Ya colgado, **E** sigue sirviendo para subir. Una pulsación se resuelve una sola vez.

El objeto conserva sus colisiones con el escenario durante el transporte, salvo al saltar o tropezar: ahí no se engancha ni se suelta, y solo lo pierde si cae. La velocidad de lanzamiento incorpora la del personaje. La masa reduce el alcance y la Fuerza aumenta la velocidad y el límite de peso. La carga consume estamina al soltar, con una reducción por Fuerza y Atleticismo. Si no alcanza la estamina, sale el pase corto. Perder el equilibrio o la conciencia deja caer el objeto.

En el inspector de Player, **Agarre y lanzamiento** permite configurar la distancia de selección (2,05 m), el límite de masa base (15 kg) el tiempo de carga completa (0,70 s) y la potencia fija del pase sin apuntar (`quick_throw_power`, 0,40). Para añadir un objeto, usa un `RigidBody3D` activo con colisión, visible para la máscara del jugador, y agrégalo al grupo `pickup`. Para ajustar las manos automáticamente, usa un hijo `CollisionShape3D` con esfera o caja centrada. El grupo adicional `throwable_ball` habilita los dos clics y la pose de balón. La escena reutilizable está en `scenes/arena_ball.tscn`.

Los balones usan la capa física 2. El jugador los detecta para recogerlos, pero su movimiento solo usa la capa 1. Al caer sobre un balón suelto, el personaje llega al suelo y la pelota recibe un desvío horizontal por contacto. El balón conserva los rebotes contra el escenario y el torso. Para añadir otro balón, instancia `scenes/arena_ball.tscn` con su script y sus capas.

## Contenedores empujables

Junto a los objetos sueltos del inicio, a la izquierda, hay dos contenedores con ruedas de 90 kg. No se recogen: camina contra una de sus caras y el personaje apoya las dos manos, se inclina y lo empuja a paso lento (unos **1,7 m/s** con 90 kg; más pesado, más lento; la Fuerza ayuda). Empujar cuesta **4 de estamina por segundo** por cada 100 kg; sin estamina, suelta. Si llevas un arma en la mano, primero la guarda. Empujado por el centro va recto; empujado junto a una esquina, gira. Al soltarlo frena solo en un segundo y no vuelca. Pulsa **E** de frente para subirte encima, como a una caja fija: la subida y los agarres aceptan el escenario fijo y los cuerpos del grupo `pushable`.

Con la mano secundaria libre, pulsa **F** frente a una barra o un asa para **agarrarla**: las manos la rodean y el contenedor queda unido a ti. **S** tira de él (el cuerpo se inclina hacia atrás), **W** lo empuja y caminar de lado lo hace girar. Cuesta la misma estamina que empujar. **F** suelta; también se suelta al saltar, al quedarte sin estamina, al darle la espalda o si el contenedor se atasca y te alejas más de 35 cm del agarre. Hay barras en las dos caras largas y asas en los costados (`handles()` de [push_container.gd](scripts/push_container.gd)). El agarre está en `grab` y `tick_grab` de [push_action.gd](scripts/player/push_action.gd).

Para añadir otro, instancia [push_container.tscn](scenes/push_container.tscn) y ajusta su masa y su tamaño (`size`) en el inspector. Cualquier `RigidBody3D` en el grupo `pushable` se empuja igual. El empuje está en [push_action.gd](scripts/player/push_action.gd), la pose en [push_pose.gd](scripts/player/animation/push_pose.gd) y el costo en `push_stamina_per_second` del Player. El contenedor no tiene rozamiento con el suelo (sus ruedas no se simulan) y frena por amortiguación: con rozamiento, el suelo de triángulos del mapa lo hacía girar solo. Prueba: `godot --headless --fixed-fps 60 --script tools/test_push.gd`.

## Combate cuerpo a cuerpo

En el mapa de movimiento, pulsa **T** al aparecer para colocar un rival al alcance de tus puños. Las siguientes pulsaciones pasan por **guardia alta**, **duelo** y **salir**. La práctica muestra la trayectoria y el resultado de cada contacto. En duelo, el rival elige la dirección según tu posición y usa patadas para alcanzar desde más lejos o superar una guardia alta. Ambos personajes sufren daño real. Si el rival queda inconsciente o muere, pulsa **T** para retirarlo y otra vez para crear uno nuevo.

| Control | Acción |
| --- | --- |
| 0 | Guarda el arma. Con el balón el clic izquierdo sigue siendo el pase. |
| Clic izquierdo | Puñetazo o golpe con el arma. Cada pulsación es un golpe, aunque la sueltes enseguida. |
| V | Patada. En un salto normal puedes lanzar una patada aérea por salto. |
| C + V | Barrido bajo desde la posición agachada. |
| Clic derecho | Un toque desvía y mantenerlo bloquea. Durante la preparación del puño o de la vara, amaga. |
| Clic izquierdo con la guardia mantenida | Ataca. Justo antes de un impacto, además lo desvía y ese golpe sigue como réplica (en prueba). |
| U | En el mapa de movimiento, cambia entre el combate enlazado y las reglas anteriores para comparar. |
| C + clic derecho | Guardia baja para cubrir las piernas. Los ataques desde arriba y las patadas aéreas la superan. |
| Q | Cambia el hombro y el pie adelantados y mueve la cámara a ese lado. |
| Q junto a una pared | Quieto y de pie, apoya el hombro o la espalda en ella. Otra Q se separa y cambia de hombro. |

El **amague** inicia el arco elegido, frena antes de golpear y devuelve el 70 % de la estamina del ataque. Mientras el personaje recoge el brazo puedes volver a pulsar el clic; si no, el amague termina en guardia. Repetir la dirección aprovecha la preparación que queda. Si cambias de dirección, el nuevo golpe parte de la pose actual. También puedes enlazar una patada con **V**.

Para verlo, equipa la vara larga con **4**. Mantén **A**, pulsa el clic izquierdo, enseguida el derecho y otra vez el izquierdo. Luego repite cambiando de **A** a **D** para el segundo ataque. Prueba la misma secuencia con **3** y **0**.

El ritmo depende de la fuerza, la agilidad y la habilidad cuerpo a cuerpo. La fuerza compensa la carga del arma: cuanto más pesada, más se nota (ver [Progresión en las arenas](#progresión-en-las-arenas)). Las varas usan el peso y la distancia del agarre al centro de masa definidos en [item_catalog.gd](scripts/inventory/item_catalog.gd). Con los atributos en cero, un recto se prepara en unos 0,115 s y un barrido normal tarda unos 0,15 s con la vara corta o 0,26 s con la larga.

### Ataques direccionales

Elige la trayectoria con **WASD** al pulsar el botón de ataque. Cada pulsación conserva su dirección aunque después sueltes las teclas. Puedes repetir el mismo golpe o cambiar de dirección mientras tengas estamina. El orden de los ataques no modifica el daño, la recuperación ni el costo.

| Movimiento al atacar | Puño o vara | Patada |
| --- | --- | --- |
| Sin dirección | Puño recto o barrido de vara desde el hombro adelantado | Frontal |
| W | Descendente | Baja |
| S | Ascendente | Alta |
| A | Cruza de derecha a izquierda | Circular hacia la izquierda |
| D | Cruza de izquierda a derecha | Circular hacia la derecha |
| W + A / W + D | Diagonal descendente hacia la izquierda / derecha | Circular baja |
| S + A / S + D | Diagonal ascendente hacia la izquierda / derecha | Circular alta |
| En carrera hacia delante | Estocada | Patada con impulso |

Para probarlo con **T**, da varios puños rectos y pulsa **S + clic** cuando quieras lanzar el ascendente. Con una vara, alterna **A + clic** y **D + clic** para ir y volver. Las patadas aéreas también admiten dirección y los barridos agachados conservan el sentido lateral.

Se recuerda **una** pulsación anticipada: durante tu propio golpe, hasta que pueda salir; si esquivas o estás aturdido, 0,38 s. Sale en cuanto puedes moverte, hacia donde mires entonces. Conectar permite iniciar antes el siguiente ataque. Fallar exige más recuperación, y un bloqueo la alarga 0,08 s y retrasa el enlace, sin cortar el intercambio. Un golpe limpio devuelve la mitad de su estamina. Los puños y pies siguen el mismo arco que se usa para comprobar los impactos. Los barridos empujan en el sentido del golpe y cada blanco recibe un solo impacto por ataque.

Levantar la guardia y mantenerla sin recibir golpes es gratis. Al pulsarla tienes **0,20 s** para desviar un golpe sin gastar estamina, aunque la sueltes enseguida. Si fallas, hay que esperar 0,60 s para volver a desviar; si aciertas, no. El desvío aturde al atacante durante 0,55 s y abre una réplica durante 0,70 s. Solo el siguiente ataque recibe un 25 % más de daño y una preparación más corta. Si absorbes un impacto con la guardia mantenida, pierdes postura y estamina y recibes el 20 % del trauma. La guardia no cubre la espalda.

**Desvío con clic (en prueba).** Con la guardia mantenida, el clic de ataque lanza siempre su golpe. Si en los **0,15 s** siguientes te llega un ataque, lo desvía: el rival queda aturdido 0,70 s, pierde 30 de postura y tu golpe sigue con un 25 % más de daño. Pronto, ya bajaste la guardia y el ataque entra, salvo que tu golpe llegue antes. Tarde, todavía bloqueas. Hay que mirar al atacante (60° a cada lado) y respetar la altura: de pie no para las patadas a las piernas; agachado, sí. Tras fallar hay que esperar 0,60 s, y sin estamina para golpear no funciona. Mientras está activado, el toque de guardia solo salva: aturde 0,32 s, quita 14 de postura y no abre réplica. Los bots siguen desviando como antes. Se apaga con `Combate > Click Deflect` del Player y la ventana se ajusta en `Click Deflect Window`. En el duelo de práctica, el rival ataca por abajo solo una de cada tres veces si te ve con la guardia alta. Con pistola y escudo, el clic dispara.

La guardia también **sale de tu propia recuperación**: desde el 15 % si tocaste algo, el 35 % si fallaste. Puedes pulsarla hasta 0,20 s antes (0,10 s si estás aturdido). La fase activa del golpe no se cancela, y cubrirse no adelanta el siguiente ataque.

Todo esto es el **combate enlazado** (`Fluid Combat` en el grupo **Combate** del Player). En el mismo grupo, `Hit Fov Pulse` ajusta el cierre del campo de visión al conectar; nunca mueve la mira y con 0 se apaga. Las estelas están en [strike_trail.gd](scripts/player/animation/strike_trail.gd).

### Postura y equilibrio

Son dos barras distintas. La **postura** es la defensa y el **equilibrio**, lo que mantiene en pie.

| | Postura | Equilibrio |
| --- | --- | --- |
| La gastan | Golpes, bloqueos, que te desvíen, caídas de altura y choques contra paredes | Patadas, vara larga, escudo, tropiezos, empujones, tackles y, un poco, los puños |
| Al llegar a 0 | Quedas **expuesto** unos 2 s: de pie y tambaleándote, sin atacar, cubrirte ni esquivar | Caes al suelo (ragdoll) |
| Vuelve | 25 por segundo tras 1 s; el doble de rápido si está rota | 25 por segundo tras 1 s |

A un rival expuesto cada golpe le hace un **50 % más de daño** y le quita **4 veces más equilibrio**. Los puños aprovechan para herir. Una patada tira a quien ya venía tambaleándose, y dos, a cualquiera. Los golpes no alargan la ventana, y quien se levanta del suelo lo hace con las dos barras llenas.

| Golpe | Postura | Equilibrio |
| --- | --- | --- |
| Puño | 14 | 3 |
| Vara corta | 21 | 6 |
| Vara larga | 35 | 14 |
| Patada recta / baja | 26 / 39 | 15 / 18 |
| Golpe de escudo | 38 | 18 |
| Patada aérea | 35 | 22 |

Los valores por golpe (`posture` y `topple`) están en [melee_catalog.gd](scripts/player/melee/melee_catalog.gd); la recuperación y el multiplicador, en los grupos **Postura** y **Equilibrio** del inspector.

### Arrollamiento

Los golpes que se lanzan con todo el cuerpo empujan aunque se paren. Cada uno tiene un valor `trample` de 0 a 1: la parte de su empuje y de su desequilibrio que atraviesa la guardia. Desviarlo deja pasar la mitad, no hace daño y aturde igual al atacante.

| Golpe | `trample` | Sin cubrirse | Bloqueado | Desviado |
| --- | --- | --- | --- | --- |
| Puños, varas y patadas desde el suelo | 0 | Según el golpe | No mueve | No mueve |
| Patada aérea | 0,4 | 0,9 m | 0,4 m y 9 de equilibrio | 0,2 m y 4 |
| Carga con escudo (atacar corriendo) | 0,4 | 1,6 m | 0,6 m y 10 de equilibrio | 0,3 m y 5 |
| Tackle a 7 m/s | 0,4 | Derriba, 5,8 m | 1,6 m y 31 de equilibrio | No se desvía |

Mientras dura el empujón la guardia sigue arriba, pero no se puede avanzar. Si el equilibrio llega a 0, se cae.

Está pensado también para criaturas grandes, que todavía no existen. Su golpe sería un `MeleeController.Hit` con `trample = 1`: con 12 de `knockback` y 110 de `topple`, bloquearlo lanza por los aires con solo el 20 % del daño, y desviarlo no hiere pero arrastra 2,7 m. Los valores están en [melee_catalog.gd](scripts/player/melee/melee_catalog.gd) y [melee_controller.gd](scripts/player/melee/melee_controller.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_combat_flow.gd`.


Ajusta tiempos, daño y trayectorias en [melee_catalog.gd](scripts/player/melee/melee_catalog.gd). La lectura de los ataques y los contactos se resuelven en [melee_controller.gd](scripts/player/melee/melee_controller.gd), las poses en [melee_pose.gd](scripts/player/animation/melee_pose.gd) y el rival en [combat_practice.gd](scripts/combat_practice.gd).

```bash
godot --headless --fixed-fps 60 --script tools/test_melee.gd
godot --headless --fixed-fps 60 --script tools/test_combat_flow.gd
godot --headless --fixed-fps 60 --script tools/test_weapons.gd
godot --headless --fixed-fps 60 --script tools/test_rod_pose.gd
```

Cuando un impacto agota la postura, el portador suelta la pelota aunque esté cargando un pase o girando. Para simular ese efecto desde otra mecánica se puede usar `posture.lose(cantidad, demora)` en el personaje.

Después de la primera importación, ejecuta las pruebas de agarre y de contacto con el balón.

```bash
godot --headless --fixed-fps 60 --script tools/test_object_carry.gd
godot --headless --fixed-fps 60 --script tools/test_ball_contact.gd
```

## Mapa con bots

Elige **Arena con bots** en el menú principal, o ve directo con `godot scenes/bot_arena.tscn`. Es un patio de la academia con un ring central, una terraza con escalera y rampa, un almacén y coberturas ([`scenes/bot_arena.tscn`](scenes/bot_arena.tscn)).

Es un **todos contra todos**: tú y cinco bots, cada uno por su cuenta. Se empieza a puños y patadas, y las armas cuerpo a cuerpo están en el suelo (ver *Armas en el suelo*). Los bots rondan el patio y van a por el rival más cercano que ven, que los golpea o que oyen disparar; si lo pierden, lo buscan un rato. Cuando a uno le pega otro que tiene más cerca, cambia de rival. Cada bot tiene un color, que es también su nombre en el marcador.

- **Mismas reglas:** los bots usan el cuerpo del jugador y pulsan las mismas acciones. Se cansan, pierden la postura, caen y se pueden levantar con telequinesis.
- **Defensa:** ven venir los golpes de cualquiera que tengan delante, no solo de su rival. Responden con el paso en guardia, hacia atrás o en diagonal, que cuesta la mitad que la esquiva. La esquiva larga queda para embestidas, patadas aéreas y patadas bajas, y solo si les sobra estamina.
- **Estamina:** no alargan un combo por debajo del 35 % y se retiran cubiertos por debajo del 20 %.
- **Remate:** si a su rival se le rompe la postura, se lanzan sin esperar su descanso (35, 75 o 100 % de las veces según la dificultad).
- **Marcador:** arriba a la izquierda, derribos y caídas de cada uno. Un derribo es del último que golpeó en los 8 s anteriores (o tuyo, si lo tenías levantado con telequinesis); sin nadie detrás, solo cuenta como caída.
- **Turnos:** solo unos pocos atacan a la vez al mismo rival; los demás lo rodean.
- **Reaparición:** los bots vuelven a los 6 s y tú a los 4 s, en el punto más despejado de rivales.
- **Mejoras:** al caer, tu marcador da puntos para mejorar (ver [Progresión en las arenas](#progresión-en-las-arenas)).
- **HUD:** abajo a la izquierda, tu vitalidad, postura, equilibrio, estamina y concentración. Sobre cada bot a la vista, su vitalidad, su postura y su equilibrio; **ABIERTO** es que tiene la postura rota; **ATURDIDO**, que está en blanco por el truco mental; **!** es que va a por ti y **?** que busca a alguien.

En el nodo `BotArena` se ajustan la cantidad (1 a 8), la dificultad, los tiempos de reaparición, las mejoras y tres variantes:

- **`Floor Weapons` sin marcar:** sin armas en el suelo, solo puños y patadas.
- **`Free For All` sin marcar:** todos los bots van a por ti y se avisan entre ellos. Reapareces en la entrada y cada bot caído te quita 20 de trauma.
- **`Armed`:** tú llevas las armas del `Player`, aparecen botiquines en la entrada, el almacén y la terraza, y cada bot lleva las de su tipo, en el orden de `Roster`:

| Bot | Color | Cómo pelea |
| --- | --- | --- |
| Púgil | Naranja | Puños y patadas, muy de cerca |
| Vara corta | Azul | Golpes direccionales y estocadas en carrera |
| Vara larga | Morado | Lo mismo, con más alcance |
| Escudero | Verde | Espera cubierto, empuja con el escudo para abrir tu guardia y carga con él para arrollarte |
| Tirador | Rojo | Apunta, dispara y recarga guardando la distancia. Muévete para que falle |

### Armas en el suelo

Se recogen al pasar por encima y vuelven a aparecer. A puño limpio, la primera sale sola a la mano; las demás se guardan y se eligen con su tecla o con la rueda hacia abajo. **0** vuelve a los puños, y se puede patear con cualquiera. Al caer se pierde todo, y el arma que se llevaba en la mano queda 15 s en el suelo.

| Tecla | Arma | Manos | Cómo pega | Vuelve en |
| --- | --- | --- | --- | --- |
| 3 | Vara corta | Una | Equilibrada | 8 s |
| 4 | Vara larga | Dos | La de más alcance | 12 s |
| 5 | Daga | Una | Rápida y gasta poca estamina, pero hay que pegarse al rival | 8 s |
| 6 | Katana | Una o dos | La que más hiere de una mano; rompe poco la guardia. Está en el centro del ring | 18 s |
| 7 | Mazo | Dos | Lento y agotador; rompe guardias y tira al suelo. Está en la terraza | 18 s |
| Rueda ↑ | Escudo | La otra | Va a la espalda hasta elegirlo (ver [Escudo](#escudo)) | 30 s |

#### Dos manos y dos armas

- **Katana a dos manos:** sola se lleva en una mano. La rueda hacia arriba elige el **agarre a dos manos**: hiere un 20 % más, rompe mejor la guardia, empuja más y bloquear cuesta menos, a cambio de un 15 % más de estamina.
- **Un arma en cada mano:** con la katana, la daga o la vara corta en la principal, si llevas además una daga o una vara corta, va sola a la otra mano. El clic alterna las dos y encadena antes; **F** golpea con la secundaria, que pega un 20 % menos. La katana solo va en la principal.
- **Elegir:** la rueda hacia arriba cambia entre mano libre, agarre a dos manos (katana), daga, vara corta y escudo, según lo que lleves, telequinesis y tus habilidades. Un arma larga siempre ocupa las dos manos.

Los bots también lo hacen. Los multiplicadores son `BOTH_HANDS` y `OFF_HAND`, en [melee_catalog.gd](scripts/player/melee/melee_catalog.gd); qué arma admite cada agarre, `GRIPPABLE` y `BLADES`, en [off_hand.gd](scripts/player/off_hand.gd).

Todas usan los golpes direccionales, las estocadas, los amagues y la guardia de las varas. Los bots van a por un arma mejor que la suya, también en plena pelea si la tienen más cerca que al rival, y llevan el escudo con las de una mano.

El daño y el alcance están en `WEAPONS`, en [melee_catalog.gd](scripts/player/melee/melee_catalog.gd); el ritmo sale del peso y el balance, en [item_catalog.gd](scripts/inventory/item_catalog.gd), y la reaparición y el interés de los bots, en [shooter_catalog.gd](scripts/shooter/shooter_catalog.gd). Si cambias un alcance, ajusta también `WEAPON_REACH` en [bot_catalog.gd](scripts/bots/bot_catalog.gd). Cada objeto es un nodo de `Pickups` en la escena. Prueba: `godot --headless --fixed-fps 60 --script tools/test_melee_arena.gd`.

Las piezas del mapa se pueden mover en el editor: la malla de navegación se calcula al empezar con lo que hay bajo `Navigation/Map`. Los bots no usan escaleras de mano ni saltan huecos, así que cada zona necesita una rampa o una escalera de escalones.

Los tipos y las dificultades están en [bot_catalog.gd](scripts/bots/bot_catalog.gd), las decisiones en [bot_brain.gd](scripts/bots/bot_brain.gd) y los turnos y la reaparición en [bot_arena.gd](scripts/bots/bot_arena.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_bots.gd`.

## Arena de armas

[`scenes/gun_arena.tscn`](scenes/gun_arena.tscn): todos contra todos a tiros, contra 5 bots. Todos parten solo con la pistola y gana el primero que llega a `frag_limit` bajas (20); a los 8 s empieza otra partida, con las [mejoras](#progresión-en-las-arenas) a cero. Los objetos se recogen al pasar por encima y vuelven a aparecer. Al caer se pierde todo y el arma que se llevaba queda 15 s en el suelo.

| Tecla | Arma | Cómo pega |
| --- | --- | --- |
| 1 | Pistola | Recarga con R, sin límite de munición |
| 2 | Rifle | Un tiro fuerte y preciso |
| 5 | Escopeta | 8 perdigones; fuerte de cerca |
| 6 | Subfusil | Automático |
| 7 | Lanzacohetes | Explota: derriba, y también daña a quien dispara |
| 8 | Riel | Mucho daño y más zoom al apuntar |
| Rueda ↑ y F | Granada | Va en la mano secundaria: F la lanza hacia la mira, rebota y explota a los 2 s. Con un arma de dos manos, elegirla guarda el arma. También daña a quien la lanza. Parten sin ninguna; llevan hasta 4 |
| Rueda ↑ y F | Telequinesis | Levanta al rival o el objeto que miras y el clic lo lanza (ver [Dos manos y acceso rápido](#dos-manos-y-acceso-rápido)). La tienes siempre |
| Rueda ↑ y F | Habilidades | Las que hayas comprado; también con un arma de dos manos (ver [Progresión en las arenas](#progresión-en-las-arenas)) |

Blindajes: **chaleco** (50 puntos, detiene el 50 %), **coraza** (100, 70 %) y **barrera de energía** (150, 100 %). Solo cubren balas, explosiones y el [Relámpago](#progresión-en-las-arenas). Además hay **escudos** (van a la espalda; ver [Escudo](#escudo)), ampollas, botiquines y cajas de munición. Los bots también lanzan granadas.

Se puede disparar mientras te deslizas. Al recargar se anda y corre más lento (`reload_speed_factor`, 0,7), en este y en los demás mapas.

Las armas se balancean en [gun_catalog.gd](scripts/player/weapons/gun_catalog.gd) y lo del suelo, en [shooter_catalog.gd](scripts/shooter/shooter_catalog.gd). Cada objeto es un nodo de `Pickups` en la escena: se puede mover, duplicar o cambiar su `item` en el editor. Prueba: `godot --headless --fixed-fps 60 --script tools/test_gun_arena.gd`.

## Progresión en las arenas

En las dos arenas solo se mejora al caer: tu marcador se convierte en puntos y eliges en qué gastarlos.

**F = derribos − caídas**, contando la caída que acabas de sufrir. Cobras lo que tu F supere a la mejor con la que hayas caído antes. Con 5 derribos, tu primera caída da 4 puntos; si derribas a 3 más y vuelves a caer, F pasa a 6 y cobras otros 2. Caer sin haber mejorado tu marca no da puntos ni los quita, y con F en 0 o menos tampoco hay: el primero pide dos derribos antes de tu primera caída. Volarte con tu propio cohete o granada cuenta aquí como una caída y nada más, aunque en la clasificación también te reste un derribo. Echar a alguien del mapa cuenta como derribarlo: la baja es de quien lo golpeó, empujó o lanzó en los 8 s anteriores, y vale igual si te echan a ti. Salirse solo no cuenta, tampoco con tu propio cohete.

El menú sale 1,2 s después de caer, si te alcanza para algo, y pausa la partida. Se elige con el ratón, o con las flechas y Enter; **Esc** continúa. Las mejoras valen desde que reapareces y no se pierden al caer, y los puntos sin gastar se guardan. Bajo el marcador ves los que te tocarían ahora y, junto a cada nombre, cuántas mejoras lleva.

| Atributo | Qué mejora | Del nivel 1 al 5 |
| --- | --- | --- |
| **Fuerza** | Daño y empuje cuerpo a cuerpo, y golpes más rápidos con las armas pesadas | +14 % a +40 %; el mazo tarda de un 16 a un 32 % menos y la daga, de un 2 a un 5 % |
| **Resistencia** | Todas las acciones gastan menos estamina | −11 % a −30 % |
| **Velocidad** (Atleticismo) | La velocidad máxima del sprint, 5 m/s de base | 5,4 a 6 m/s |
| **Agilidad** | Arrancas y giras antes, recuperas antes la postura y esperas menos entre dos esquivas | +17 % a +50 %; la postura vuelve de un 8 a un 25 % más rápido |

Cada nivel cuesta **1 punto** y suma 10 al atributo, así que también trae lo que ese atributo ya daba: postura y equilibrio con Fuerza, estamina y vitalidad con Resistencia, golpes algo más rápidos con Agilidad.

| Habilidad | Qué hace | Del nivel 1 al 3 | Concentración |
| --- | --- | --- | --- |
| **Relámpago** | Un rayo al rival que miras, hasta a 18 m. No se bloquea; el blindaje absorbe su parte | 22, 26 y 30 de daño. Desde el 2 salta a otro rival y en el 3, a dos, con el 60 % de fuerza en cada salto | 35 |
| **Truco mental** | Deja quieto e indefenso al rival que miras. Pegarle no lo despierta | 2, 2,75 y 3,5 s, hasta a 10 m (14 desde el 2) | 60 |
| **Invisibilidad** | Los bots te pierden de vista, salvo que estés pegado a ellos | Hasta 6, 7,7 y 10,6 s; te notan a menos de 3, 2,2 y 1,6 m | 15 y luego 14, 11 u 8 por segundo |
| **Empuje** | Siempre activo: al correr por el suelo o esquivar apartas a quien toques, sin frenarte | Le das el 65, 80 y 95 % de tu velocidad y pierde 35, 45 y 55 de equilibrio; con Fuerza, más | — |
| **Telequinesis** | La de la mano secundaria (rueda hacia arriba y **F**). Ya la tienes sin comprarla; aquí la mejoras | Alcanza 16, 18 y 20 m, en vez de 14, y lanza un 10, 20 y 30 % más rápido | Un 15, 30 y 45 % menos |

Cada nivel cuesta **2 puntos**. Las tres primeras se eligen en la mano secundaria con la **rueda hacia arriba**, después de la telequinesis, y se lanzan con **F**; no ocupan la mano, así que valen con cualquier arma. Si hay algo que recoger al alcance, **F** lo recoge antes. Sobre tu estado se ve cuál es, lo que cuesta y, si no salió, por qué; cuatro esquinas marcan al rival al que iría.

- **Invisibilidad:** se acaba al atacar, lanzar algo, empujar o usar otra habilidad, al quedarte sin postura o sin concentración, y si pulsas **F** otra vez con ella elegida. Que te peguen no la quita. Solo se enciende si te alcanza para al menos un segundo: hacen falta 29, 26 o 23 de concentración según el nivel.
- **Empuje:** no actúa en los saltos, las volteretas ni el bunny hop. Corriendo, a la misma persona no la vuelve a empujar hasta pasados 0,8 s; con otra esquiva, sí. A quien se está levantando lo pasas sin empujarlo.
- **Telequinesis:** estrellar a alguien contra un muro cercano quita unos 13 de vida sin mejorarla y unos 18, 24 y 35 con cada nivel. Si lo lanzas contra otro y ese otro cae, el derribo también es tuyo.
- **Bots:** siguen la misma regla de puntos, pero solo mejoran atributos. Compran al reaparecer y se reparten por cuál empiezan; en la arena de armas no compran Fuerza.

En el nodo raíz de cada arena, **`Progression`** sin marcar quita las mejoras y **`Test Points`** te da puntos desde el principio, para probarlas. Con todo a nivel 0 se juega igual que sin progresión.

La regla de los puntos (`points_for`), los precios y el orden en que compran los bots están en [progression_catalog.gd](scripts/progression/progression_catalog.gd); los números de cada habilidad, en [ability_catalog.gd](scripts/player/abilities/ability_catalog.gd), y lo que da cada atributo, en [stats_catalog.gd](scripts/stats/stats_catalog.gd). Pruebas:

```bash
godot --headless --fixed-fps 60 --script tools/test_progression.gd
godot --headless --fixed-fps 60 --script tools/test_abilities.gd
```

## Carrera de tackles

Elige **Carrera de tackles** en el menú principal, o ve directo con `godot scenes/tackle_run.tscn`. Es un modo por oleadas: cruza una pista de 72 m hasta el torii esquivando a los rivales que se lanzan a por ti y los obstáculos del camino. Tienes **3 vidas**. Si te derriban, repites la misma oleada, que siempre trae la misma pista; al llegar a la meta empieza la siguiente. Las ocho primeras presentan algo nuevo cada una, y desde la novena no hay final.

Los rivales usan el cuerpo y las reglas del jugador: su tackle es una zambullida de verdad, así que fallan, chocan entre ellos y tardan en levantarse. Antes de lanzarse avisan con un **!** rojo, y desde ahí apenas corrigen el rumbo; en las oleadas avanzadas, algo más.

| Rival | Color | Cómo juega |
| --- | --- | --- |
| Guardián | Azul | Cierra el paso de lado y espera. Si lo dejas atrás, no te sigue |
| Cazador | Naranja | Va a donde vas a estar. Cambia de rumbo |
| Toro | Rojo | Corre más que tú y se lanza desde lejos, pero apunta a donde estás |

**Cómo librarse de un tackle:** esquiva lateral, rodada lateral, deslizarse por debajo o un quiebro a tiempo. También puedes **aguantarlo corriendo agachado** (Shift + C): te lo llevas por delante y puntúa, pero gasta casi la mitad del equilibrio y vas más lento, así que no sirve contra varios seguidos. En guardia y de frente lo aguantas de pie, sin puntos. En las oleadas avanzadas se lanzan de dos en dos y esperan a que termines si te deslizas demasiado pronto.

**Obstáculos:** vallas para saltar, vigas para pasar por debajo, muros con un hueco, barrida, péndulos y empujadores.

**Puntos:** cada maniobra vale entre 100 y 300. Si es distinta de la anterior, sube la cadena, que multiplica hasta ×5. Que dos rivales choquen cerca de ti suma 300, y la meta suma por oleada y por tiempo. Al caer pierdes la cadena y lo sumado en ese intento. Cada cinco oleadas recuperas una vida. El récord se guarda en `user://tackle_run.cfg`.

En el nodo `TackleRun` se ajustan las vidas, la oleada inicial, las pausas y la cámara lenta al caer. Las oleadas y los tipos de rival están en [wave_catalog.gd](scripts/tackle_run/wave_catalog.gd), el valor de cada maniobra en [technique.gd](scripts/tackle_run/technique.gd), las decisiones de los rivales en [tackler_brain.gd](scripts/tackle_run/tackler_brain.gd) y las reglas en [tackle_run.gd](scripts/tackle_run/tackle_run.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_tackle_run.gd`.

## Movimiento tumbado

Pulsa **Z** una vez para tumbarte y otra vez para levantarte. Al soltar la tecla conservas la postura. Si el techo es bajo, el personaje se agacha o permanece tumbado según el espacio disponible.

Mueve el mouse para girar sobre un costado o quedar boca arriba. **WASD** desplaza al personaje en relación con la vista sin cambiar su postura. Con **S** puedes retroceder sobre la espalda. **Z en el aire** y **Espacio + Z** siguen lanzando la zambullida. Al aterrizar puedes levantarte con **Z** o **Espacio**.

Al tumbarte con **Z** desde el suelo, el personaje retrasa un pie, apoya las rodillas y las manos y extiende las piernas: **0,75 s** de pie y **0,55 s** desde agachado. Durante ese gesto no se arrastra, pero **Z + Espacio** sigue lanzando la zambullida. Ajusta los tiempos en `Prone Get Down Duration` y `Prone Get Down Crouch Duration`.

Tumbado, **Espacio** levanta de un salto: el personaje empuja con los brazos, recoge las dos piernas bajo el cuerpo y cae de pie en **0,5 s** (`Prone Spring Up Duration`). Cuesta lo mismo que un salto (4 de estamina) y el cuerpo no gana altura, porque el salto es solo el gesto. Sin estamina, o si no hay espacio para estar de pie, Espacio se levanta con el gesto normal. También funciona tras una zambullida. **Z + Espacio** sigue lanzando la zambullida.

Al levantarte con **Z**, el personaje se apoya en las manos, pone las rodillas en el suelo, adelanta el pie izquierdo y se incorpora. Si mantienes **C**, o si no hay espacio para estar de pie, termina agachado. Mientras dura el gesto no puedes moverte ni hacer acciones: **0,9 s** de pie y **0,7 s** agachado. Ajusta los tiempos en `Prone Get Up Duration` y `Prone Get Up Crouch Duration` del Player. Para regenerar las animaciones usa `godot --headless --script tools/build_character_poses.gd -- --get-up-only`. Prueba: `godot --headless --fixed-fps 60 --script tools/test_prone_get_up.gd` (cubre ambos sentidos).

## Rodada lateral en carrera

Corre de lado con **Shift + A** o **Shift + D** y pulsa **C** al superar la velocidad de marcha. El personaje rueda de costado con el pecho al frente. El impulso comienza a **5,72 m/s** y el giro dura **0,60 s**. En suelo plano, si mantienes la carrera, recorres unos **3,15 m**. En el inspector se ajustan `Sprint Roll Speed` y `Sprint Roll Duration`.

Suelta C para levantarte al terminar o mantenla para seguir agachado. Cada giro consume la misma estamina que una esquiva (8 de base). Si no alcanza, el personaje se agacha. Desde reposo, **Shift + C + dirección** conserva la rodada normal de 0,80 s.

## Esquivas con Espacio

En el suelo, mantén **A**, **D**, **S** o cualquier diagonal (**W + A**, **W + D**, **S + A**, **S + D**) y da un toque corto de **Espacio** (hasta 0,15 s). Las diagonales tienen animación propia. Si mantienes Espacio más tiempo, saltas en esa dirección, y un bunny hop a tiempo en **W + A** o **W + D** sigue siendo un salto. Funciona con y sin Shift. La esquiva comparte animación, impulso, estamina y recuperación en todas las direcciones. Puedes anticipar la siguiente durante los últimos 0,18 s de la anterior.

La esquiva hacia delante es **Shift + W + toque de Espacio**: mismo saltito, distancia (3,6 m), duración (0,35 s), estamina, recuperación y anticipación que las demás, con su propia animación (`dodge_forward`). Sin **Shift**, **W + toque de Espacio** es el salto hacia delante. Tocar dos veces una dirección no hace nada. El antiguo dash recto de 25 m/s no tiene tecla; `start_dash()` se conserva para pruebas. Para regenerar las animaciones de esquiva: `godot --headless --script tools/build_character_poses.gd -- --dodge-only`.

La velocidad de la esquiva sigue una curva: sale con un empujón de unos 9 m/s, llega a unos 13 y baja hasta la velocidad de marcha que pidas al terminar, o casi cero si no pides ninguna. La distancia no cambia. Ajústala con `Dodge Distance` y `Dodge Duration`.

**Esquiva para arrancar el sprint.** Con **Shift + W**, un toque de **Espacio** esquiva hacia delante y sale a **8 m/s** en vez de 5. Si pulsas Espacio justo al aterrizar, enlaza con el bunny hop y sigue acelerando. Con toques perfectos se llega a 12,5 m/s en alrededor de 1,5 s; antes eran unos 2,5 s. El impulso (`Sprint Dodge Boost`, 3 m/s) no se acumula al repetir la esquiva y se pierde si no saltas a tiempo. Para saltar corriendo, mantén Espacio más de 0,15 s. Junto a un muro, el toque sigue siendo el salto que inicia la carrera por la pared.

**Esquiva corta al bloquear o apuntar.** Con el **clic derecho** mantenido, mantén **W**, **A**, **D**, **S** o cualquier diagonal (**W + A**, **W + D**, **S + A**, **S + D**) y da un toque de **Espacio** para dar un paso de **1,30 m en 0,26 s** a ras del suelo. Los puños y las varas conservan el bloqueo sin reiniciar la ventana de desvío. La pistola y el rifle mantienen la mira y el zoom. El paso cuesta **4** de estamina, la mitad que la esquiva normal, y comparte su recuperación. Puedes ajustarlo en `Defensive Step Stamina Cost`, `Defensive Step Distance` y `Defensive Step Duration`.

Mantén Espacio más tiempo para cargar el salto. El salto hacia adelante, las diagonales y los controles aéreos conservan su comportamiento. El inspector permite ajustar el umbral compartido en `Sprint Jump Tap Max Time`.

El salto sale al soltar Espacio. Si al cargar pasas la orilla, sueltas hasta 0,12 s después y todavía saltas (`Jump Coyote Time`). Mientras cargas en una orilla, el borde no te empuja al vacío. Prueba: `godot --headless --fixed-fps 60 --script tools/test_edge_jump.gd`.

## Desplazamiento por cornisas

Pulsa **E** en el aire frente al borde. Una vez colgado, mantén **A** o **D** para moverte de lado. Suelta la dirección para quedar colgado, pulsa **E** para subir desde el nuevo punto o **S** para soltarte. El personaje se detiene ante obstáculos y al terminar la cornisa. Puede pasar entre bloques contiguos a la misma altura.

El ajuste `Ledge Grab > Ledge Shimmy Speed` controla la velocidad (0,65 m/s por defecto). Los apoyos de las manos se sincronizan con la distancia recorrida. Regenera las animaciones con `godot --headless --script tools/build_character_poses.gd -- --ledge-only`.

## Vallas, rejas y equilibrio

En el mapa de movimiento, la reja de práctica está unos pasos a la izquierda y hacia adelante desde el punto inicial. La primera franja turquesa marca su borde. El muro de carrera por pared mide 40 cm de ancho.

- **E de pie** frente a una valla baja permite pasarla con apoyo de manos. La cámara conserva su distancia e inclinación al cruzar una valla, subir a una caja o pisar una viga. Recoger objetos ahora es **F**, así que **E** ya no compite con ellos.
- **E en el aire** permite agarrarse. Una vez colgado, pulsa **E** para subir al centro de un muro estrecho o **Shift + E** para pasarlo de largo. Si el borde es demasiado fino para caminar, basta con **E** para cruzar.
- Al aterrizar en una viga o baranda, el personaje mira hacia donde apunta la cámara y sale de la órbita libre. Mueve el ratón para girar sobre tu eje, incluso con los brazos extendidos.
- Si miras a lo largo de la viga, avanza o retrocede con **W y S**. Si miras hacia un costado, usa **A y D** para dar pasos laterales. La guía te mantiene en el centro. Para salir, salta en la dirección que quieras o sigue hasta el extremo.
- **Agachado en la viga:** mantén **C** para bajar el cuerpo y avanzar con pasos cortos, de frente, de espaldas o de lado. Sirve para cruzar bajo techos bajos, y también puedes pelear en esa postura. Prueba: `godot --headless --fixed-fps 60 --script tools/test_beam_crouch.gd`.
- **Combate en la viga:** puedes golpear, patear, bloquear, apuntar y disparar. Los golpes no dan pasos hacia el vacío, y el esquive en guardia solo se mueve a lo largo de la viga. Un golpe que entra sin bloquear sí te empuja y puede tirarte. Prueba: `godot --headless --fixed-fps 60 --script tools/test_beam_combat.gd`.
- Con una salida bloqueada el personaje conserva el agarre. **S** permite soltarse.

Se usan las colisiones físicas de superficies estáticas. A escala 1, el salto desde el suelo admite alturas de 0,50 a 1,45 m y espesores de hasta 46 cm. En altura, entre 24 y 70 cm de ancho se puede caminar en equilibrio. El cruce busca una superficie de caída hasta 4,5 m más abajo y comprueba el espacio para el cuerpo. La caída conserva las reglas de impacto y amortiguación del juego.

La velocidad máxima en la viga se configura en el inspector con `Beam Speed` (1,15 m/s) y, agachado, con `Beam Crouch Speed` (0,75 m/s). Para regenerar estas poses y comprobar las maniobras, ejecuta los siguientes comandos desde la raíz del proyecto.

```sh
godot --headless --script tools/build_character_poses.gd -- --traversal-only
godot --headless --fixed-fps 60 --script tools/test_traversal.gd
godot --headless --fixed-fps 60 --script tools/test_traversal_camera.gd
```

## Subir a cajas bajas

Acércate de frente a un bloque amarillo o a una caja azul del mapa de movimiento y pulsa **E** una vez. El personaje se apoya en el borde, recoge las piernas y planta los pies encima. Si mantienes **W**, continúa caminando al terminar. Si sueltas las teclas, se queda de pie sobre la caja.

Desde el suelo, la subida se activa en superficies fijas de más de 46 cm de profundidad y entre 0,30 y 1,45 m de altura a escala 1. Debe haber espacio para el cuerpo y apoyo para los dos pies. Las vallas finas mantienen el salto al otro lado.

Las cinco variantes de altura vienen incluidas. Para regenerarlas y ejecutar las pruebas desde la raíz del proyecto, usa estos comandos.

```sh
godot --headless --script tools/build_character_poses.gd -- --boxes-only
godot --headless --fixed-fps 60 --script tools/test_box_vault.gd
```

## Escalera de mano

En el mapa de movimiento, avanza por el lado derecho, pasa la escalera de escalones y busca la escalera de madera junto a la última plataforma roja. Pulsa **E** de frente para agarrarte. **W** sube y **S** baja. Al soltar la dirección, el personaje se afirma en el travesaño más cercano. Otra **E** lo suelta incluso en el aire.

Mantén **W** hasta que el personaje pase a la plataforma de 4,5 m. Para volver, acércate a la marca naranja del borde, pulsa **E** y baja con **S**. Las armas se guardan mientras las manos están ocupadas.

Con **Shift + W** subes un 60 % más rápido. Con **Shift + S** deslizas las manos por los largueros y frenas al llegar al suelo. Si sueltas **Shift** y mantienes **S**, vuelves a bajar por los travesaños. Si sueltas **S** en mitad del recorrido, te quedas sujeto. En el inspector de Player puedes ajustar `ladder_climb_speed`, `ladder_sprint_multiplier` y `ladder_slide_speed`.

La [escalera de mano](scenes/hand_ladder.tscn) se coloca con la base en el suelo, la cara accesible hacia +Z y la plataforma detrás, hacia −Z. El recorrido físico y las animaciones comparten las medidas de los travesaños y largueros. Para regenerar los clips usa `godot --headless --script tools/build_character_poses.gd -- --ladder-only`.

## Escalera de escalones

A la derecha del mapa, junto a los huecos, hay una escalera de nueve escalones de 18 cm, un descanso a 1,62 m y la bajada por el otro lado. Se sube y se baja caminando o corriendo, sin saltar.

El cuerpo del jugador es un cilindro de base plana que no puede subir un escalón vertical. Por eso la escalera tiene una rampa invisible en la capa física 3 ("Rampas de escalera"), que solo pisa el jugador y que pasa 3 cm por encima de las narices. La IK de pies ignora la rampa y apoya los pies en los peldaños. Para el resto del mundo, los peldaños son sólidos comunes: balones, cajas, balas y cámara chocan con ellos.

Para agregar otra escalera, instancia [stairs.tscn](scenes/stairs.tscn) y ajusta en el inspector la cantidad de escalones, la altura, la huella, el ancho, el descanso y si tiene bajada. La escalera avanza hacia −Z desde su origen. El código está en [stairs.gd](scripts/stairs.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_stairs.gd`.

## Pista de derribos

A la izquierda del mapa, la plataforma se extiende 29 m hacia −X con una pista estilo carrera de obstáculos de 12 m de ancho: 36 m con obstáculos y 10 m libres antes de la meta, fuera del alcance de la última barrida (`finish_length` en el inspector). Para recorrerla, entra por la franja de salida, en el extremo +Z. Los obstáculos se mueven solos:

- **Barrida baja**: una barra a 0,45 m del suelo que gira sobre un poste. Hay que saltarla.
- **Tres péndulos**: mazos que oscilan a lo ancho de la pista, desfasados entre sí.
- **Cuatro empujadores**: bloques que salen de las barandas con un golpe rápido y vuelven despacio.
- **Barrida doble**: dos barras, una baja y otra a la altura del pecho, girando en sentido contrario.

Si la parte que te toca va a más de **3 m/s**, te derriba. Cuenta el cuerpo visible: el golpe vale si el obstáculo llega a 10 cm de algún hueso del esqueleto, no basta con rozar la cápsula de colisión, que es más ancha. Esa cápsula sí te puede empujar sin derribarte. El cuerpo pasa a un **ragdoll activo**: cada articulación tiene músculos que la llevan hacia la pose que tenía al recibir el golpe. El cuerpo vuela y rueda con forma en lugar de desplomarse. Al caer, los músculos se relajan al 45 %. Cuando el cuerpo se queda quieto (mínimo 1,2 s, máximo 5 s), el personaje se levanta con una animación de **1,5 s** (`Knockdown Get Up Time`). Si quedó **boca arriba**, se sienta apoyando las manos, recoge las piernas y termina de pie mirando hacia donde estaban los pies. Si quedó **boca abajo** o de lado, empuja con las manos, apoya las rodillas y se incorpora mirando hacia la cabeza. Mientras sube, gira hacia donde mira la cámara, y al terminar recupera el arma que llevaba. Los clips están en `get_up_poses.tres` (se regeneran con `--get-up-only`); prueba: `godot --headless --fixed-fps 60 --script tools/test_get_up.gd`. Mientras está en el suelo no se controla, y la cámara sigue a la cadera. Lo que llevaba en brazos se cae.

La pista se genera desde [knockdown_course.gd](scripts/obstacles/knockdown_course.gd), un nodo `@tool`, y cada obstáculo es un [moving_obstacle.gd](scripts/obstacles/moving_obstacle.gd) (giro, péndulo o empuje). El grupo **Derribo** del Player ajusta la fuerza de los músculos y los tiempos. Cualquier cuerpo con un método `knock_down(velocidad)` puede ser derribado. Los músculos están en [ragdoll_controller.gd](scripts/ragdoll/ragdoll_controller.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_knockdown.gd`.

## Wall run

En el mapa de movimiento, busca el muro con franjas turquesa entre los escalones y las plataformas rojas. Sigue una de las líneas del suelo con **Shift + W** y salta en la marca blanca. Basta con correr en paralelo a una pared fija, a izquierda o derecha, a un mínimo de 3 m/s.

- Mantén **Shift + W** y toca **Espacio** una vez por apoyo, cada **0,40 s**. El primer apoyo es automático. Mantener la tecla pulsada no repite pasos.
- Un toque bueno añade **1 m/s** y uno perfecto **1,5 m/s**. La velocidad inicial es de al menos **6 m/s** y el tope del bunny hop es **13 m/s**. Cada apoyo cuesta **8 puntos de estamina** de base, aparte del salto. Parkour y Agilidad reducen el costo de cada apoyo.
- Para despegar, pulsa **A + Espacio** con el muro a tu derecha o **D + Espacio** con el muro a tu izquierda. Soltar Shift o dejar de avanzar interrumpe la carrera. Si pierdes el ritmo, debes aterrizar o buscar otra pared antes de volver a encadenar.
- **F3** muestra la ventana del siguiente toque, el paso y el resultado anterior. Por defecto se acepta un toque hasta 0,12 s antes del apoyo y 0,22 s después. El tramo perfecto va de 0,06 s antes a 0,12 s después.

La sección **Wall Run** del inspector ajusta el ritmo, la velocidad, la gravedad y el costo por apoyo. Las ventanas de tiempo y los aumentos de velocidad se comparten con el bunny hop.

Ejecuta la prueba con `godot --headless --fixed-fps 60 --script tools/test_wall_run.gd`. Para regenerar las dos animaciones usa `godot --headless --script tools/build_character_poses.gd -- --wall-run-only`.

## Registro de avances

### 26 de diciembre de 2026 — Progresión en las arenas

Al caer, derribos − caídas da puntos para mejorar Fuerza, Resistencia, Velocidad y Agilidad, para cuatro habilidades nuevas (relámpago, truco mental, invisibilidad y empuje) y para la telequinesis, que sin mejorarla sigue igual. Los bots también mejoran. Ver *Progresión en las arenas*.

- **Atributos:** Fuerza sube el daño y el empuje de los golpes y compensa el doble la carga de las armas pesadas; Resistencia abarata todas las acciones; Atleticismo sube el tope del sprint, y Agilidad acelera el arranque, los giros y la salida de las esquivas. A nivel 0 todo queda como estaba.
- **Teclas:** las habilidades se eligen en la mano secundaria con la rueda hacia arriba, como la telequinesis, y **F** las lanza.
- **Arena de armas:** la telequinesis se ve en la lista de abajo a la derecha y marca a quién levantaría, como en el patio.
- **Correcciones:** en las arenas, quien cae con muchas heridas ya no despierta antes de reaparecer, quien recibe el golpe de gracia mientras se levanta vuelve al suelo, en vez de quedarse inconsciente y de pie, y si lanzas a alguien contra otro y ese otro cae, el derribo se te cuenta. También cuenta echar a alguien fuera del mapa.

Pruebas: [test_progression.gd](tools/test_progression.gd), [test_abilities.gd](tools/test_abilities.gd) y [test_stats.gd](tools/test_stats.gd).

### 26 de diciembre de 2026 — Las armas rebotan en la guardia

Bloqueada, el arma seguía su arco a través del defensor; desviada, saltaba hasta 2 m en un cuadro. Ahora rebota en el punto de contacto, como en una pared, sin cambiar la recuperación ni el aturdimiento. La fuerza del rebote al desviar es `PARRY_BOUNCE`, en [melee_controller.gd](scripts/player/melee/melee_controller.gd). Prueba: [test_weapons.gd](tools/test_weapons.gd).

### 26 de diciembre de 2026 — Desvío con clic, en prueba

Atacar desde la guardia en el instante del impacto desvía y contraataca con el mismo golpe, sin soltar el clic derecho. Convive con el toque de guardia, que pasa a ser el desvío fácil. Ver *Desvío con clic*. Pruebas: [test_melee.gd](tools/test_melee.gd) y [test_combat_flow.gd](tools/test_combat_flow.gd).

### 26 de diciembre de 2026 — Más armas en el mapa de movimiento

La daga, la katana y el mazo también están en el suelo del mapa de movimiento. El subfusil y la escopeta ya estaban, pero aparecían dentro de la valla y caían al vacío: ahora toda la fila queda a su lado. Las teclas 5, 6 y 7 alternan las dos armas que comparten; antes, llevando ambas, una de ellas no salía nunca con la tecla. Prueba: [test_gun_arena.gd](tools/test_gun_arena.gd).

### 26 de diciembre de 2026 — Combate enlazado

El combate se sentía lento por las reglas que rodeaban al golpe, más que por su duración: un clic normal salía como amague, lo pulsado al esquivar se perdía y la guardia no respondía hasta acabar de recuperarse.

- **Clic y guardia:** cada clic golpea, el amague pasa al clic derecho, nada se pierde al esquivar o quedar aturdido, un toque de guardia desvía y la guardia corta la recuperación.
- **Ritmo:** la estamina vuelve a 14 por segundo (antes 8) y 0,45 s después de un golpe (antes 1 s). Atacar casi no frena y el puñetazo en carrera conserva la velocidad.
- **Animación:** el puño llega extendido al contacto y vuelve enseguida, el silbido se adelanta, el rival reacciona según la dirección del golpe y hay estelas, una pausa mayor en los golpes pesados y un leve cierre de cámara.
- **Medido** contra un bot Normal atacando sin parar: el tiempo en que nadie golpea baja del 57-59 % al 23-24 %, y los puñetazos por minuto suben de 45 a 88.

### 26 de diciembre de 2026 — Armas cuerpo a cuerpo en la arena con bots

La arena con bots tiene armas en el suelo que se recogen y reaparecen, como la arena de armas: las dos varas, el escudo y tres nuevas (daga, katana y mazo). Los bots las buscan y las usan. La katana se puede tomar con las dos manos, y las armas de una mano se combinan de a dos. Ver *Armas en el suelo*.

### 25 de diciembre de 2026 — Cuerpos que pesan

- **Aplastar:** un objeto pesado se quedaba apoyado en el aire sobre la cabeza, porque la cápsula del personaje lo sostenía como una columna. Ahora lo tira, le hace daño y lo atrapa.
- **Tackles:** las 16 piezas del rival salían a la misma velocidad y quien se lanzaba se frenaba en el aire. Ahora los dos cuerpos chocan, se agarran y caen juntos.
- **Contenedor:** en el aire caía despacio y siempre derecho. Ahora cae a su peso, se inclina y vuelve a sus ruedas.

Ver *Física de los cuerpos*. Prueba: `godot --headless --fixed-fps 60 --script tools/test_body_physics.gd`.

### 25 de diciembre de 2026 — Carrera de tackles

Modo nuevo por oleadas en el que se esquivan tackles y obstáculos hasta la meta (ver *Carrera de tackles*). Correr agachado aguanta un tackle de frente a cambio de equilibrio, en cualquier mapa (ver *Empujones, choques y tackles*). Además, un tackle de frente ya no tira dos veces: el choque quedaba pendiente y se cobraba al levantarse o al reaparecer. Pruebas: `godot --headless --fixed-fps 60 --script tools/test_tackle_run.gd` y `tools/test_main_menu.gd`.

### 25 de diciembre de 2026 — Equilibrio y bots que se defienden

- **Equilibrio:** barra nueva, aparte de la postura. Quedarse sin postura ya no tira al suelo: deja expuesto a un contraataque. Ver *Postura y equilibrio*.
- **Bots:** esquivan con el paso en guardia, guardan estamina para defenderse y rematan a quien queda abierto. Ver *Mapa con bots*.
- **Arrollamiento:** las patadas aéreas, la carga con escudo y los tackles hacen retroceder y desequilibran aunque los pares. Ver *Arrollamiento*.

### 24 de diciembre de 2026 — Los cuerpos ya no se separan en trozos

Al caminar sobre un personaje derribado, las articulaciones físicas cedían y el modelo copiaba ese estirón: se levantaba con partes del cuerpo separadas y así se quedaba. Ahora los huesos solo copian el giro de sus cuerpos, y la cadera también la posición (ver [ragdoll_controller.gd](scripts/ragdoll/ragdoll_controller.gd)). Prueba: `godot --headless --script tools/test_ragdoll.gd`.

### 24 de diciembre de 2026 — Menú principal

El juego arranca en un menú para elegir entre el mapa de movimiento y la arena con bots. La pausa (**Esc**) tiene ahora botones para continuar o volver al menú. Prueba: `godot --headless --fixed-fps 60 --script tools/test_main_menu.gd`.

### 24 de diciembre de 2026 — Mapa con bots

Primer mapa con rivales controlados por el juego, en un todos contra todos sin armas (ver *Mapa con bots*). `Player` tiene ahora `respawn(posición, rumbo)`, que lo devuelve entero tras un derribo, un desmayo o la muerte. Prueba: `godot --headless --fixed-fps 60 --script tools/test_bots.gd`.

### 24 de diciembre de 2026 — Esquiva hacia delante con salto y orillas

- **Shift + W + toque de Espacio** esquiva hacia delante y enlaza con el bunny hop (ver *Esquivas con Espacio*). Antes era un salto en carrera.
- **Orillas:** quieto en un borde, el personaje podía quedarse de pie en el aire con los dos pies fuera, porque Jolt no informa del contacto de un cuerpo parado. Ahora [edge_slip.gd](scripts/player/edge_slip.gd) lo busca debajo y el personaje cae.
- **Huecos estrechos:** el cilindro de colisión mide 1 m de ancho, más que el cuerpo. Entre dos plataformas cercanas quedaba apoyado en una orilla mientras la otra le impedía caer. Ahora se estrecha a 0,48 m, cae por el hueco y recupera su ancho al pisar donde cabe. Si el hueco es aún más estrecho, vuelve a la orilla.

Prueba: `godot --headless --fixed-fps 60 --script tools/test_sprint_dodge.gd`.

### 24 de diciembre de 2026 — Sprint humano al encadenar saltos

El sprint humano conserva el ritmo de pulsación, la altura física, la velocidad y el gasto de estamina del bunny hop.

- **Un apoyo por salto.** Los pies alternan en cada aterrizaje. La pierna que empuja sigue la velocidad del suelo. La otra se extiende según el tiempo de vuelo restante, incluso si se anticipa o se retrasa la siguiente pulsación.
- **Zancada contenida.** El modelo acompaña un 30 % de la elevación del salto. Las rodillas suben menos y los brazos describen un arco más corto. En diagonal, la cadera gira hacia el rumbo.
- **Salida del sprint.** Tras el último salto se sigue esprintando mientras dura el impulso y luego se vuelve a la carrera normal. Si el suelo se aleja al pasar un borde, el paso se convierte en un salto largo.
- **Sprint sobrehumano.** A partir de `Superhuman Speed` (12,5 m/s en *Jedi Sprint Animation* del Player) el cuerpo se lanza hacia delante sobre la misma zancada, sin cambiar los apoyos ni la mecánica. `Superhuman Lean` (34°) fija la inclinación: un tercio lo pone la pelvis y el resto la columna, mientras la cabeza sigue mirando al frente. `Jedi Blend Time` (0,25 s) es lo que tarda en inclinarse y en enderezarse. El tope del bunny hop es de 13 m/s. Con `Bhop Max Speed` en 12 m/s se mantiene el sprint humano durante toda la cadena.

El ritmo y la altura se ajustan en [sprint_cycle.gd](scripts/player/animation/sprint_cycle.gd). La toma Rushed FR de 100STYLE aporta el movimiento de pelvis y torso y las diferencias entre zancadas. El [generador](tools/build_sprint.gd) reconstruye la trayectoria de brazos y piernas. Para regenerar el clip, ejecuta `godot --headless --script tools/build_sprint.gd -- /ruta/100STYLE.zip`. Las pruebas están en `tools/test_stride_feet.gd` y `tools/test_hop_flow.gd`.

### 25 de diciembre de 2026 — Concentración para las habilidades

La telequinesis deja de gastar estamina y usa una barra propia, **concentración**. Vitalidad, postura, equilibrio, estamina y concentración se ven siempre abajo a la izquierda en los dos mapas ([status_panel.gd](scripts/status_panel.gd)), y con sus valores en el panel **F3**. Los costos no cambian, pero el peso cargado ya no los encarece. Perder la postura o la conciencia sigue soltando el objeto. Pruebas: `godot --headless --fixed-fps 60 --script tools/test_hands.gd` y `tools/test_telekinesis_characters.gd`.

### 24 de diciembre de 2026 — Bunny hop y esquivas más fluidos

- **Toques de Espacio:** con una dirección pulsada, la pose de carga solo aparece a partir de 0,15 s. Un toque pasa directo de la carrera al salto, al bunny hop o a la esquiva.
- **Aterrizaje:** la cadera cede unos centímetros al recibir el peso. La zancada del bunny hop sigue empujando durante el apoyo. Antes la pose se quedaba congelada unos 0,33 s.
- **Velocidad:** saltar con Shift conserva la velocidad de carrera, así que el salto en carrera llega más lejos que antes. El impulso de cada bunny hop entra en 0,1 s.
- **Esquiva:** velocidad con curva, la misma distancia (3,6 m) y 0,35 s en vez de 0,30 s. `Dodge Distance` reemplaza a `Dodge Speed`.

Pruebas: `godot --headless --fixed-fps 60 --script tools/test_hop_flow.gd` y `tools/test_dodge.gd`.

### 22 de diciembre de 2026 — Esquiva hacia delante

El doble toque de W ya no hace el dash recto (25 m/s, 0,2 s, con enfriamiento): ahora es una esquiva como las laterales y la de atrás, con el mismo arco, impulso, estamina, recuperación y cola para encadenarlas, y una animación nueva, `dodge_forward`, en [dodge_poses.tres](assets/animations/dodge_poses.tres). Prueba: `godot --headless --fixed-fps 60 --script tools/test_dodge.gd`.

### 22 de diciembre de 2026 — Gestos de recoger y dejar objetos

Recoger ya no es instantáneo en el suelo: el personaje da un paso, se agacha, estira la mano y toma o guarda el objeto. F con algo en brazos lo deja apoyado en el suelo delante en vez de soltarlo desde el pecho. La cadera baja en el IK de pies, que mantiene los pies en el suelo y dobla las rodillas. Las pruebas que recogían en pocos cuadros esperan ahora a que termine el gesto. Pruebas nuevas en `_test_gestures` de [test_object_carry.gd](tools/test_object_carry.gd).

### 22 de diciembre de 2026 — Recoger con la mano requiere acercarse

Antes se recogía a 2,05 m medidos en diagonal desde la cintura: un objeto en el suelo a casi 2 m ya se ofrecía. Ahora el alcance es de 1,2 m en horizontal, con hasta 1,3 m de desnivel. El balón y las cajas de práctica del inicio se acercaron un poco para seguir a mano al aparecer. La fila de objetos sueltos se corrió a la izquierda, porque sus sacos de arena quedaban delante del personaje y le quitaban el balón como objetivo.

### 22 de diciembre de 2026 — Telequinesis en vez del empujón de fuerza

La habilidad de prueba de la mano secundaria pasa a ser la telequinesis: con **F** levanta a distancia el objeto bajo la mira, lo sostiene flotando delante del personaje y lo suelta con **F** o lo lanza con **G** o el clic izquierdo (ver *Dos manos y acceso rápido*). El empujón de fuerza se quitó. Prueba: `godot --headless --fixed-fps 60 --script tools/test_hands.gd`.

### 22 de diciembre de 2026 — Tirar del contenedor con F y empuje sin parpadeo

Al empujar, el personaje se frenaba en seco contra la cara cada 5 o 6 cuadros y volvía a acelerar. Mientras tanto, las manos quedaban apoyadas en el punto de contacto anterior, hasta 13 cm por detrás del contenedor. Ahora conserva la marcha al empujar y el apoyo se guarda en el espacio del contenedor, así que lo sigue al moverse y girar. Lo mismo vale al empujar con el contenedor agarrado: la distancia de agarre (`GRIP_HOLD`, 0,45 m) deja unos centímetros entre la cápsula y la cara, y si llegan a tocarse el personaje conserva la marcha. Además, **F** agarra las barras y asas del contenedor para tirar de él, empujarlo o girarlo (ver *Contenedores empujables*). Prueba: `godot --headless --fixed-fps 60 --script tools/test_push.gd`.

### 22 de diciembre de 2026 — Dos manos, F para recoger y empuje de fuerza

Recoger, soltar y usar pasa de **E** a **F**; **E** queda solo para cornisas, vallas y subidas. La mano secundaria se elige con la rueda hacia arriba y la principal con la rueda hacia abajo (ver *Dos manos y acceso rápido*). La pistola puede ir en la mano secundaria, el botiquín y la venda se usan desde la mano, y hay una habilidad de prueba, el empuje de fuerza. Las pruebas que recogían con E ahora usan F. Prueba nueva: `tools/test_hands.gd`.

### 21 de diciembre de 2026 — Rodillas al caminar de lado en la viga

Al caminar de lado por una viga, las rodillas cambiaban de golpe el lado hacia el que se doblaban (hasta 42° en un cuadro). El IK de pies doblaba la rodilla hacia donde la ponía el clip de paso frontal, pero en la viga ese pie se desplaza de lado y la referencia quedaba casi alineada con la pierna. Ahora, en la viga, la rodilla apunta al frente y un poco hacia afuera (`BEAM_KNEE_OUTWARD` en [foot_ik.gd](scripts/player/animation/foot_ik.gd)). El cambio máximo baja a 2,6° por cuadro, y caminar de frente queda igual. Prueba: `godot --headless --fixed-fps 60 --script tools/test_beam_knees.gd`.

### 21 de diciembre de 2026 — Tumbarse y levantarse con animación

Antes, el personaje pasaba de golpe entre la pose de pie y la tumbada. Ahora se tumba y se levanta con animaciones propias, desde o hasta de pie o agachado (ver *Movimiento tumbado*). Tumbarse es el gesto de levantarse al revés. Además, **Espacio** levanta de un salto, más rápido que Z. Las rodillas, las puntas de los pies y las manos no atraviesan el piso en ningún cuadro. Un derribo durante el gesto lo interrumpe.

### 21 de diciembre de 2026 — Pista de derribos y ragdoll activo

La plataforma principal se extiende hacia la izquierda con una pista de obstáculos móviles que derriban al personaje (ver *Pista de derribos*). El ragdoll ahora tiene músculos: con fuerza 0 sigue siendo pasivo, como al morir. El proyecto pasa a **Jolt Physics**, porque con Godot Physics el ragdoll explotaba en 8 de cada 12 golpes de prueba, y antes de este cambio también al morir sobre el suelo. Se ajustaron tres puntos para Jolt: el deslizamiento de orillas recuerda el último contacto de suelo, y dos pruebas (recoger con E y recuperar un balón) dejaron de depender de por dónde rueda un objeto.

### 20 de diciembre de 2026 — Giro aéreo con C cerca del suelo

El giro o voltereta en el aire solo empieza si quedan al menos **0,30 s** de vuelo. Si pulsas C más cerca del suelo, el personaje solo se agacha para aterrizar. Antes, el giro se comprimía en el tiempo que quedaba y la animación iba hasta 2,5 veces más rápida. Ahora va como mucho 1,7 veces más rápida. El mínimo se ajusta en `Air Flip > Air Flip Min Time` del Player. Prueba: [test_player_actions.gd](tools/test_player_actions.gd).

### 20 de diciembre de 2026 — Pierna alterna al encadenar saltos

Al encadenar saltos en carrera, bunny hops o zancadas de esprint, cada salto lleva adelante la pierna contraria al anterior. Un salto cuenta como encadenado si el personaje pasó menos de **0,3 s** en el suelo. Si viene corriendo, la pierna sigue la fase de la carrera. Antes, un salto desde el aire o recién aterrizado tomaba siempre la misma pierna. La elección está en `next_takeoff` de [model_animation.gd](scripts/player/animation/model_animation.gd). Prueba: [test_stride_feet.gd](tools/test_stride_feet.gd).

### 14 de diciembre de 2026 — Inercia al cambiar de dirección

La locomoción conserva el vector de velocidad al girar: pasar de carrera hacia adelante a retroceso requiere frenar, y los cambios laterales describen una transición gradual. El bunny hop conserva el rumbo al despegar y utiliza control aéreo progresivo. El frenado sin input es uniforme en todas las direcciones.

En el inspector, `Speed Smoothing > Ground Turn Acceleration` regula la tracción para cambiar de rumbo (12 m/s² por defecto): reducirla aumenta la inercia. La aceleración de arranque, la de carrera y el frenado mantienen sus ajustes independientes. Las pruebas específicas están en [`tools/test_player_inertia.gd`](tools/test_player_inertia.gd).

### 14 de diciembre de 2026 — Modularización del controlador de personaje

Se completó la modularización de [`scripts/player.gd`](scripts/player.gd), distribuyendo sus responsabilidades en módulos dentro de [`scripts/player/`](scripts/player/): estamina y pulsaciones, bibliotecas y control de animación, cámara, acciones de suelo, saltos, bunny hop, maniobras aéreas, aterrizajes, paredes, cornisas y locomoción.

`Player` conserva la coordinación de las acciones, sus prioridades y el ciclo de física. Se mantuvieron las mecánicas y animaciones existentes, los parámetros configurables del inspector y la abstracción de entrada para futuros bots. El estado mutable de los módulos pertenece a cada personaje.

La modularización se verificó con pruebas automatizadas durante sus etapas y comparaciones de comportamiento contra el controlador inicial. Posteriormente, el usuario realizó una prueba manual y confirmó su funcionamiento. Las pruebas de regresión están disponibles en [`tools/test_dodge.gd`](tools/test_dodge.gd), [`tools/test_player_modules.gd`](tools/test_player_modules.gd), [`tools/test_player_actions.gd`](tools/test_player_actions.gd) y [`tools/trace_player.gd`](tools/trace_player.gd).
