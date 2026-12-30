# Oni Academy

Oni Academy es un prototipo 3D desarrollado en **Godot 4.6**, centrado en el movimiento de un personaje en tercera persona y la sincronización de sus animaciones. Incluye un escenario de pruebas para experimentar con desplazamientos, saltos, obstáculos y transiciones entre acciones.

Las mecánicas actuales incluyen:

- Caminata, carrera y control del movimiento en pendientes.
- Saltos normales y cargados, bunny hop y gestión de estamina.
- Esquivas hacia delante, a los lados y hacia atrás, [rodadas en carrera](#rodada-en-carrera), y [deslizamiento con barrida](#deslizamiento-y-barrida) desde el bunny hop.
- Posturas de pie, agachado y tumbado, giros aéreos y zambullida.
- Tropiezo al correr contra obstáculos bajos, con rodada de recuperación y caída a alta velocidad.
- Wall run por pasos, saltos de pared, agarre y subida de cornisas.
- Gancho de balanceo para llegar a lugares altos.
- Súper dash, golpes lanzados desde la esquiva o el bunny hop, y armas iguales por pares.
- [Munición por tipo de arma](#munición-por-tipo-de-arma) y [escudo antidisturbios](#escudo-antidisturbios).
- [Armadura por piezas](#armadura-por-piezas) y [modo ogro](#modo-ogro) en las arenas.
- Arenas con varios pisos y un modo **Último en pie**, con una zona que se va cerrando.
- Progresión en las arenas: al caer, tu marcador da puntos para mejorar atributos, combate y habilidades.
- [Personajes](#personajes) a tu gusto, tú y cada bot: skin, cuerpo, mano y arma favoritas, y comportamiento.
- Cámara con órbita y efectos de movimiento, y un panel de depuración que se muestra u oculta con **F3**.

El proyecto usa **Jolt Physics** (`physics/3d/physics_engine` en `project.godot`). El ragdoll lo necesita: con Godot Physics, las articulaciones entran en resonancia al golpear el suelo y el cuerpo sale disparado.

**F5** abre el [menú principal](scenes/main_menu.tscn), donde se elige entre el **mapa de movimiento** ([`scenes/movement_test.tscn`](scenes/movement_test.tscn), sin bots), la [**arena**](#arena-configurable), que se juega contra bots y con las reglas que elijas, [**Último en pie**](#último-en-pie), con una sola vida y una zona que se cierra, y la [**carrera de tackles**](#carrera-de-tackles). Se maneja con el ratón o con las flechas y Enter, y se vuelve a él desde la pausa (**Esc**). Para ir directo a un mapa, abre su escena y pulsa **F6**. Los mapas del menú están en la lista `MAPS` de [main_menu.gd](scripts/main_menu.gd).

En el **mapa de movimiento** empiezas con las diez habilidades al máximo (Acrobacias al nivel 4 y las demás al 3). La **rueda hacia arriba** selecciona el poder y **F** lo activa. Empuje funciona automáticamente al correr, esquivar o hacer bunny hop, y Superreflejo, al cubrirte. Pulsa **T** para practicar con un rival. Puedes cambiar el nivel de prueba en `CombatPractice > Ability Rank` de la escena. **B** pone o quita un **tirador** delante que dispara con pistola cada 1,2 s, para probar Superreflejo con los puños o con un arma cuerpo a cuerpo (mantén el clic derecho); sus balas no matan. En las arenas se siguen comprando los poderes.

Los parámetros del personaje se ajustan desde el inspector. La interfaz [`MovementInput`](scripts/movement_input.gd) separa las acciones de su fuente de entrada y es la que usan los [bots](#mapa-con-bots).

## Tropiezo

Tropezar sin caer no suelta lo que se lleva en brazos.

Correr contra algo que llega entre 8 y 50 cm sobre los pies engancha el pie: el personaje pasa por encima trastabillando, pierde equilibrio y durante un momento no puede girar, saltar ni atacar. **C** al volver a apoyar lo convierte en una rodada, que salva parte del equilibrio. Caminando o agachado no se tropieza, y un salto apurado todavía libra el obstáculo.

**Esquivar** contra un obstáculo bajo (Espacio, también hacia los lados o en el aire) es lo mismo que correr contra él: corta la esquiva, cuesta **equilibrio** y no postura, y sigues adelante trastabillando. Por la velocidad de la esquiva sola no te caes; sin equilibrio, sí. Contra una pared o algo más alto sigue siendo un choque, que cuesta postura.

Se cae (ragdoll) desde 7,5 m/s, sin equilibrio o al engancharse otra vez antes de recuperarse. Los límites se ajustan en los grupos **Tropiezo** y **Empujones** del inspector.

### Empujones, choques y tackles

El mismo desequilibrio responde a los golpes: el torso se encorva hacia donde lo empujan, los brazos manotean y la mano se apoya en la pared que tenga cerca. Se puede seguir avanzando un poco mientras tanto.

- **Paredes y obstáculos móviles:** los lentos hacen trastabillar; los rápidos derriban. Rebotar de un lado a otro agota el equilibrio y termina en caída.
- **Choques:** chocar corriendo hace rebotar y quita postura; desde 11 m/s se cae. En pleno **bunny hop** también quita equilibrio, y si se agota, se cae. Se ajusta con `Collision Balance Per Speed` en el Player.
- **Tackle:** los dos cuerpos chocan pieza contra pieza y caen agarrados (ver *Física de los cuerpos*). En guardia y de frente el rival aguanta de pie, pero el tackle lo arrolla: a 7 m/s retrocede 1,6 m y pierde 31 de equilibrio. Quien se lanzó se estrella contra la guardia y cae a sus pies. Si al rival no le queda tanto equilibrio, cae.
- **Correr agachado (Shift + C):** aguanta un tackle de frente con el hombro. Trastabilla medio segundo, sigue adelante y quien se lanzó sale despedido. Cuesta 46 de equilibrio a 7 m/s y 59 a 9 m/s. Sin equilibrio suficiente, de lado, por la espalda o todavía trastabillando, cae. Se ajusta con `RAM_BALANCE`, `RAM_STUMBLE_TIME` y `RAM_THROW` en [player.gd](scripts/player.gd).
- **Empuje:** con esa [habilidad](#progresión-en-las-arenas), correr, esquivar o encadenar saltos aparta a quien toques en vez de chocar con él.

### Física de los cuerpos

Al caer, cada personaje son 16 piezas con su masa (72 kg en total), que chocan con el escenario, con los objetos sueltos y con las piezas de los demás.

- **Tackle:** el hombro entra por la parte más cercana, casi siempre la cintura, y los brazos la rodean durante un segundo o menos. La velocidad se reparte entre los dos según su masa y la que llevaba cada uno: quien está quieto se dobla sobre el hombro, quien corre de frente se frena en seco y quien huye cae hacia delante. Quien se lanza también cae, pero se levanta antes, no cuenta como derribado y no recupera el equilibrio gastado. El agarre está en [grapple.gd](scripts/ragdoll/grapple.gd) (`SHOULDER_FORCE`, `HAND_FORCE`, `HOLD_TIME`).
- **Objetos que caen o se lanzan:** cuenta el impulso (masa × velocidad). Un contenedor de 90 kg soltado sobre alguien lo tira, le hace unos 30 de trauma si cae desde poco más de un metro sobre la cabeza y lo deja atrapado. Una caja de 10 kg solo hace trastabillar. Sobre la cabeza se aguantan hasta **40 kg** (más con Fuerza); con más, ceden las piernas.
- **Atrapado:** con algo de más de 15 kg encima no se puede levantar. Consciente, lo aparta con las manos, cada vez con más fuerza, y a los 9 s sale en cualquier caso. Inconsciente, se queda debajo.
- **Cuerpos lanzados:** un personaje arrojado con telequinesis tira a quien encuentre.
- **Músculos:** el golpe los afloja una décima de segundo, reaccionan y luego se relajan. Cada pieza sale con el movimiento que llevaba en la animación.

Se ajusta en el grupo **Objetos que golpean** del Player. La detección está en [loose_impact.gd](scripts/player/loose_impact.gd). Para que un `RigidBody3D` nuevo note el peso de los caídos, su `collision_mask` debe incluir la capa 4, como las cajas y el contenedor. Comprobación: `godot --headless --fixed-fps 60 --script tools/test_body_physics.gd`.

En el mapa, la pista de tropiezos está al oeste del recorrido principal, con vallas de 15 a 45 cm. Comprobación: `godot --headless --fixed-fps 60 --script tools/test_stumble.gd`.

## Motion Matching de locomoción

En el mapa de movimiento, camina con **WASD**, corre con **Shift** y cambia de dirección sin soltar Shift. Para comparar, desmarca **Motion Matching Enabled** en el nodo Player. El interruptor también funciona en el inspector remoto durante la partida. Las acciones especiales y la guardia conservan sus propias animaciones.

El controlador sigue moviendo el cuerpo. [Motion Matching](scripts/player/animation/motion_matching.gd) predice el desplazamiento a 0,2, 0,4 y 0,6 segundos y consulta la [búsqueda en C++](native/motion_matching/search.hpp) hasta 15 veces por segundo en marcha, con consultas inmediatas al cambiar el objetivo. Compara la trayectoria, la orientación, la velocidad y la postura de los pies. Continuar la toma actual tiene preferencia si el cambio apenas mejora el resultado. La toma de transiciones (`TR1`) lleva una penalización de 0,4 frente a la marcha estable: entra sobre todo al invertir la dirección. La animación se reproduce entre consultas. En el AnimationPlayer se ve la toma real (`neutral/FW`, por ejemplo). El estado lógico del jugador mantiene los nombres de siempre.

Durante la importación, la columna compensa parte del balanceo lateral y el cuello acompaña suavemente el giro de los hombros. La mirada sigue al frente del personaje incluso al correr hacia atrás con **Shift + S**.

Las velocidades del jugador son mayores que las grabadas. El importador amplía la zancada y el reproductor limita el ritmo de la captura. El [ajuste de los apoyos](scripts/player/animation/motion_contacts.gd) orienta el paso en diagonal y mantiene el pie apoyado mientras la IK se adapta al suelo. El ancla del pie apoyado vale también mientras el cuerpo acelera o pasa por velocidad cero al invertir, y el pie que cambia de sitio deprisa se levanta un poco más. Al frenar, los pies se quedan donde pisaron y pasan al reposo con un paso corto cada uno. La toma de carrera lateral se grabó con los brazos estirados, así que ahí [los brazos](scripts/player/animation/motion_arms.gd) vienen del clip de correr del juego, al ritmo de las piernas. Al arrancar corriendo y en giros de 90° caminando todavía puede haber algo de deslizamiento.

De pie, la velocidad depende de la dirección: hacia delante se anda a 2,5 m/s y se corre a 5; de lado se conserva el 80 % (2 y 4 m/s) y hacia atrás el 70 % (1,75 y 3,5 m/s). Las diagonales quedan entre ambas. Ajústalo con `Strafe Speed Factor` y `Backward Speed Factor` del Player. Agachado, tumbado y en guardia no cambia.

Con **C + WASD**, la marcha agachada usa las tomas de 100STYLE `crouched/FW` (adelante), `crouched/BW` (atrás) y `crouched/SW` (laterales). La IK orienta los pasos en diagonal. La pelvis se mantiene a unos 71 cm del suelo en el modelo base. Al detenerte vuelves a apoyar una rodilla. Mantén **Shift** mientras avanzas agachado para pasar a las tomas de carrera `crouched/FR`, `crouched/BR` o `crouched/SR`. El torso se inclina más al avanzar y el braceo acompaña la zancada. Suelta **Shift** para volver a caminar sin levantarte.

Se incluyen las bibliotecas Neutral (19.731 poses) y Crouched (14.291 poses) a 30 Hz y los binarios x86-64. Si falta la extensión o la biblioteca, el jugador usa los clips anteriores. Al instalar la extensión por primera vez, vuelve a abrir el proyecto si el editor estaba abierto.

Para reconstruir desde la raíz en Linux, con Godot 4.6 y un compilador C++17, ejecuta los siguientes comandos. Añade `--windows` al primero para generar también la DLL con Clang y LLD. Para regenerar las animaciones usa el ZIP original de [Zenodo](https://zenodo.org/records/8127870) o una carpeta con los BVH del estilo correspondiente.

```bash
native/motion_matching/build.sh
godot --headless --import
godot --headless --script tools/build_neutral.gd -- /ruta/100STYLE.zip
godot --headless --script tools/build_neutral.gd -- /ruta/100STYLE.zip --crouched
godot --headless --fixed-fps 60 --script tools/test_motion_matching.gd
```

**Créditos de captura.** [The 100STYLE Dataset](https://www.ianxmason.com/100style/), Ian Mason, Sebastian Starke y Taku Komura (2022), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). [Conversión](tools/build_neutral.gd) de las tomas Neutral ID, FW, BW, SW, FR, BR, SR y TR1 y de las tomas Crouched FW, BW, SW, FR, BR y SR. En Crouched se ajustaron la pelvis, la flexión de las piernas y el braceo. Se recortaron según Frame_Cuts.csv, se adaptaron a Mixamo, se muestrearon a 30 Hz y se separó la trayectoria del movimiento de la cadera. El [sprint](tools/build_sprint.gd) usa además la toma Rushed FR. Conservar este crédito en la distribución del juego.

## Prueba de armas

En el mapa de movimiento, recoge las armas del suelo, gira unos 90° a la derecha y busca los dos blancos rojos. El disco se inclina al recibir un impacto y vuelve a su sitio. Para comparar el alcance de las armas, ponte a un metro y medio del blanco y prueba ambas sin moverte.

En la misma fila, más a la izquierda, están la **daga**, la **katana** y la **alabarda** de la [arena con bots](#armas-en-el-suelo). Detrás, junto a la valla, las armas de la [arena de armas](#arena-de-armas): subfusil (el automático), escopeta, lanzagranadas, riel y **6 granadas**, además del **redentor** y la **minigun**. Las teclas **5**, **6** y **7** sirven para dos armas cada una (daga y escopeta, katana y subfusil, alabarda y lanzagranadas): si llevas las dos, cada pulsación pasa a la otra. Recógelas con **F**; las granadas se eligen con la rueda hacia arriba y se lanzan con **F**.

| Tecla | Equipo | Manos | Clic izquierdo | Clic derecho |
| --- | --- | --- | --- | --- |
| 1 | Pistola | Una | Disparar, 10 cartuchos | Apuntar |
| 2 | Rifle semiautomático | Dos | Disparar, 5 cartuchos | Apuntar |
| 3 | Maza | Una | Barrido rápido, 8 de estamina base por golpe | Guardia o amague |
| 4 | Montante | Dos | Barrido largo, 13 de estamina base por golpe | Guardia o amague |
| 0 | Sin arma | Libres | Puño | Guardia o amague |

Al pulsar un número, la mano principal busca el arma en su sitio del cuerpo y la saca hasta el agarre en **0,55 s**: la pistola desde la funda de la cadera derecha, la maza desde la izquierda, y el rifle y el montante desde la espalda. La segunda mano se suma al final. Al cambiar de arma, primero guarda la que llevas (**0,45 s**); **0** solo la guarda. Mientras tanto no se dispara, apunta ni golpea. Si cambias de idea a medio guardar, pulsar la misma arma la vuelve a sacar. Si empieza una maniobra (rodada, slide, trepada...) el cambio se completa de golpe. Recoger un objeto, abrir el inventario, ser derribado o lanzar el arma la guardan al instante, como antes. Los tiempos están en `DRAW_TIME` y `HOLSTER_TIME` de [weapon_controller.gd](scripts/player/weapons/weapon_controller.gd), y el gesto en `_draw_motion` de [weapon_pose.gd](scripts/player/animation/weapon_pose.gd).

**Q** pasa la cámara y el hombro adelantado al otro lado; cada arma sigue en su mano (ver [mano dominante](#dos-manos-y-acceso-rápido)). Con el rifle o el montante, la otra mano sostiene el extremo delantero del agarre. **F** guarda el arma al recoger un objeto. Mientras lo llevas, conserva los controles de lanzamiento y deja las armas guardadas. Al rodar, girar en el aire, hacer slide o trepar, el arma sigue en la mano principal y acompaña la animación, pero no se puede usar. Al terminar, vuelve al agarre normal.

**Armas tumbado.** Con **Z** puedes sacar, cambiar, apuntar, disparar, recargar y lanzar (**G**) la pistola y el rifle boca abajo, de costado o boca arriba, según hacia dónde mires. La mano secundaria también funciona. Al arrastrarte, el arma va en la mano. Un clic o el clic derecho la encara, y vuelve al arrastre 0,6 s después de usarla. Las armas cuerpo a cuerpo se pueden llevar y lanzar, pero tumbado no hay golpes ni guardia. Al tumbarte y al levantarte las armas esperan a que termine el gesto. La posición en cada postura está en `LYING_OFFSETS` de [weapon_pose.gd](scripts/player/animation/weapon_pose.gd).

**Apoyarse en una pared.** Quieto y de pie junto a una pared, **Q** inclina el cuerpo hasta apoyar en ella el hombro o la espalda, según hacia dónde mires. La cámara y el hombro adelantado pasan al lado libre, el arma sigue en su mano, y puedes apuntar, disparar y recargar. Otra **Q** te separa y cambia de hombro. También te separas al moverte, saltar, agacharte, golpear, cubrirte o mirar de frente a la pared. La inclinación termina en el primer contacto: con la mochila o un arma larga a la espalda te recuestas menos. Lejos de una pared, de frente a ella o junto a un muro más bajo que los hombros, **Q** solo cambia de hombro. El alcance está en [wall_lean.gd](scripts/player/wall_lean.gd) y la pose en [wall_lean_pose.gd](scripts/player/animation/wall_lean_pose.gd).

Ambas armas de fuego disparan una vez por pulsación. Mantén el clic derecho para acercar la cámara y reducir el paso. **R** recarga con la [munición del inventario](#munición-por-tipo-de-arma). Cambiar de arma interrumpe la recarga y conserva la munición de cada cargador. La mira indica el punto al que apunta la cámara. Si una pared tapa el cañón, el disparo se detiene en ella. Los disparos causan heridas, restan postura y hacen reaccionar al torso según el lado del impacto. También empujan objetos físicos. Puedes anticipar el siguiente clic hasta 85 ms antes de que termine la espera entre disparos.

Con un arma cuerpo a cuerpo, cada clic izquierdo es un golpe, y el clic derecho durante la preparación lo convierte en amague. Sin dirección, el arma barre desde el lado de la mano que la lleva. Invierte el recorrido con **A** o **D**. **W** corta desde arriba, **S** desde abajo y las diagonales combinan ambos ejes. La maza se prepara antes; el montante llega más lejos y quita más postura.

**Vueltas al encadenar.** Con el montante (**4**) o la alabarda, encadena dos golpes laterales pulsando solo **A** o **D**: desde el segundo, el personaje da una vuelta entera hacia ese lado, con un paso lateral, y alcanza a todos los que lo rodean. Con **W**, **S**, diagonales o sin dirección no hay vuelta. Las patadas giran desde la segunda encadenada; **A** y **D** eligen el sentido y **W** o **S** mantienen la altura. La vuelta tarda más, pega más y cansa más.

**Patadas en salto.** En el aire la patada lanza el cuerpo al frente (con **S** no) y sostiene un poco el salto. Cabe una segunda patada en el mismo salto, que sale con vuelta. Patada en el suelo, salto y patada también gira en el aire.

**Patada en carrera.** **Shift + W** y patada: la pierna cae delante, la cadera baja y el personaje derrapa hasta parar, aunque sigas pulsando. El frenado es `KICK_BRAKE` en [melee_controller.gd](scripts/player/melee/melee_controller.gd), junto a los ajustes de la patada aérea; los de las vueltas están en `_SPIN` de [melee_catalog.gd](scripts/player/melee/melee_catalog.gd) y el giro del cuerpo, en [spin_pose.gd](scripts/player/animation/spin_pose.gd). Comprobación: `godot --headless --fixed-fps 60 --script tools/test_spin.gd`.

**Apoyos al golpear.** Con la maza (**3**), el pie que recibe el peso se adelanta o se abre y vuelve a guardia, mientras el otro pivota sobre la punta. Este gesto deja al personaje en su sitio. Con el montante (**4**), la cadera gira más y el pie de atrás sigue al primero durante el paso. En ambos casos, las piernas se flexionan al preparar el ascendente o al terminar el descendente. El giro, la transferencia de peso y los pivotes se ajustan en [rod_pose.gd](scripts/player/animation/rod_pose.gd).

**Estocada.** De pie, avanza con **Shift + W** y pulsa el **clic izquierdo**. Funciona desde el primer paso. El personaje recoge el codo, se impulsa desde la punta del pie trasero y planta el delantero al extender el brazo. En carrera aprovecha la zancada en curso. Si sueltas **W** al atacar, el paso aporta hasta 30 cm de avance según la duración del golpe.

Para amagar, pulsa el **clic derecho** durante la preparación. El personaje carga el peso sin completar la zancada. Vuelve a pulsar el clic izquierdo con **Shift + W** durante el amague para completar la estocada desde esa posición, o cambia de dirección para enlazar otro golpe.

**Paso con el montante (4).** La alabarda usa el mismo. De pie, el personaje carga el peso sobre una pierna y da un paso corto al soltar el golpe. El primer pie se planta durante el barrido y el otro recupera la separación de guardia. Sin dirección o con **W** avanza hasta 24 cm, con **A/D** se desplaza hasta 20 cm y con **S** retrocede hasta 15 cm. Las diagonales combinan ambos ejes. Se conserva la dirección al pulsar aunque sueltes la tecla. El amague solo transfiere el peso. Caminar reduce el avance adicional y correr aprovecha la propia zancada. Los ajustes están en [staff_footwork.gd](scripts/player/melee/staff_footwork.gd).

**Paso de arrastre en guardia.** De pie, mantén el **clic derecho** y avanza con **W**. Con los puños (**0**) y la maza (**3**) se adelanta el pie del lado del hombro principal. Con el montante (**4**) se adelanta el del lado de la mano de apoyo. **Q** invierte los pies en los tres casos, sin cambiar el arma de mano.

Los tobillos quedan casi alineados. El pie delantero inicia el paso y el trasero empieza a seguirlo antes de que el primero termine de avanzar. Con **Shift** se elevan los talones, aumenta la cadencia y se acorta el desfase entre los pies. Al retroceder abre el pie trasero. De lado o en diagonal abre el pie de ese lado mientras el otro sostiene el peso, y después se cierra la base: los apoyos se alternan y no patinan. La longitud del paso, el desfase y la elevación de los talones se ajustan en [guard_steps.gd](scripts/player/animation/guard_steps.gd).

**Caminar y correr de lado.** Sin guardia, la cadera gira hacia el avance, los pies cruzan y el pecho sigue al frente. Con **Shift** se usa una zancada de carrera propia. La cadencia sigue la velocidad real, también al apuntar. Para regenerar los clips laterales y diagonales usa `godot --headless --script tools/build_character_poses.gd -- --diagonal-only`.

**Giro en guardia.** Con el **clic derecho** mantenido, suelta **WASD** y gira con el mouse. Los ajustes pequeños conservan el apoyo y los giros amplios alternan pasos cortos en el sitio. Se mantiene el mismo pie adelantado al girar y al retomar el paso de arrastre.

Si el arma toca una pared, un poste, una caja o el suelo, rebota desde el punto de contacto y el golpe termina ahí. La estocada pierde el impulso al chocar. Las cajas reciben un empujón y los balones salen despedidos sin cortar el barrido. También rebota en la **guardia de otro personaje**: bloqueada, vuelve desde donde tocó; desviada, con más fuerza y mientras dura el aturdimiento. El golpe termina ahí, así que quien se cubre protege a quien tiene detrás. Los tiempos no cambian. Si la guardia cede por falta de estamina, el golpe entra y no rebota. Para probarlo, equipa el montante con **4** y pulsa **W + clic izquierdo** sobre terreno plano. Después prueba **S + clic izquierdo** para golpear hacia arriba.

Ajusta los disparos en [weapon_controller.gd](scripts/player/weapons/weapon_controller.gd), las armas cuerpo a cuerpo en [melee_catalog.gd](scripts/player/melee/melee_catalog.gd) y los agarres en [weapon_pose.gd](scripts/player/animation/weapon_pose.gd). Después de importar el proyecto, ejecuta la prueba con `godot --headless --fixed-fps 60 --script tools/test_weapons.gd`.

**Lanzar.** **G** mantenido carga y al soltarlo se lanza lo que llevas en la mano; con **F** sale la granada de la mano secundaria. El brazo carga por encima del hombro, pasa como un látigo y sigue de largo, y el objeto sale a los 0,25 s de pedirlo. Si te aturden o te tiran antes, no llega a salir y conservas el objeto. El gesto está en [throw_pose.gd](scripts/player/animation/throw_pose.gd) y [throw_arm.gd](scripts/player/animation/throw_arm.gd).

### Munición por tipo de arma

Cada arma gasta la de su tipo, y ninguna otra le sirve:

| Munición | Armas | Peso por unidad |
| --- | --- | --- |
| De pistola | Pistola y subfusil | 0,012 kg |
| De rifle | Rifle y las dos carabinas | 0,025 kg |
| Cartuchos | Escopeta | 0,045 kg |
| Virotes | Ballesta | 0,05 kg |
| Flechas | Arco | 0,03 kg |
| Celdas de riel | Riel | 0,12 kg |
| Granadas de lanzador | Lanzagranadas | 0,23 kg |
| Cinta | Minigun | 0,012 kg |
| Misiles | Redentor | 1,8 kg |

- **En el mapa de movimiento** la llevas en el inventario y **R** saca de ahí lo que falte; si queda menos de un cargador, entra lo que haya. Las armas aparecen cargadas, y hay una pila de cada tipo en el suelo, detrás de las armas. El panel muestra `en el arma/en el inventario`.
- **En las arenas** cada caja trae la de un tipo, el de alguna de las armas que hay en el mapa, y al volver a aparecer pasa al siguiente. Solo se recoge si llevas un arma que la use. La pistola sigue sin gastar.
- En los demás mapas la reserva no se acaba. Se cambia con **`Ammo From Inventory`** en el nodo Player.

Qué gasta cada arma es `ammo`, en [gun_catalog.gd](scripts/player/weapons/gun_catalog.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_arsenal.gd`.

### Arco, ballesta, carabinas y bastón

Están en la fila más alejada del suelo del mapa de movimiento, junto a una segunda pistola, katana, daga y maza para llevar [armas iguales por pares](#dos-manos-y-acceso-rápido), y repartidas por las arenas. Comparten tecla con otras: cada pulsación pasa a la siguiente que lleves.

| Tecla | Arma | Cómo pega |
| --- | --- | --- |
| 2 | Carabina | 12 cartuchos, ligera y seguida: 21 de daño cada 0,2 s |
| 2 | Carabina de palanca | 8 cartuchos: 32 de daño, pero hay que accionar la palanca entre tiros |
| 8 | Ballesta | 64 de daño; el virote sale recto y rápido, y montarla lleva 1,35 s |
| 8 | Arco | Mantén el clic para tensar (0,8 s) y suelta. Cuanto más tenso, más lejos, más recta y más fuerte sale: hasta 58 |
| 4 | Bastón | A dos manos, ligero y largo: hiere poco y desequilibra mucho |

Las **flechas y los virotes vuelan**: caen con la distancia, así que hay que apuntar por encima y adelantarse a quien corre. Se quedan clavados donde dan, también en los cuerpos.

El **subfusil** se puede llevar en una mano con algo en la otra, pero abre el tiro 2,6 veces más (`single`, en [gun_catalog.gd](scripts/player/weapons/gun_catalog.gd)). El vuelo de las flechas está en [arrow.gd](scripts/player/weapons/arrow.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_new_weapons.gd`.

## Armas pesadas

El **montante**, la **alabarda**, el **redentor** y la **minigun** pesan al girar: por rápido que muevas el ratón, el personaje no gira más deprisa que esto, y lo que sobra se pierde. Vale también para los bots, así que rodearlos sirve. El escudo tiene su propio límite; este límite solo afecta al giro, no a mirar arriba o abajo.

| En la mano | Grados por segundo |
| --- | --- |
| Montante | 218 (141 en pleno golpe) |
| Alabarda | 172 (112 en pleno golpe) |
| Redentor | 149 |
| Minigun | 120 |
| Escudo | 206 bajado, 149 levantado y 80 en plena carga |

En el **mapa de movimiento** esas cuatro armas no se pueden guardar en el cuerpo: recogerlas es empuñarlas, y caen al suelo al cambiar de arma, abrir el inventario (**Tab**), usar una escalera de mano, colgarte del [gancho](#gancho), ser derribado o morir. Se apaga con `Heavy In Hands Only` en el nodo Player de la escena.

| Arma | Cómo dispara |
| --- | --- |
| Lanzagranadas | 6 granadas en arco que explotan al dar en alguien o a los 2 s |
| Redentor | El tubo del antiguo lanzacohetes: un cohete cada vez, lento, enorme, con 10 m de explosión |
| Minigun | Automática, 150 balas; los cañones tardan 0,6 s en girar antes del primer disparo |

La **minigun** pesa 28 kg y se lleva a la altura de la cadera, colgando de sus dos asas; se dispara desde ahí también al apuntar. Con la fuerza normal te deja en sobrecarga: andas a un 73 % de la velocidad, saltas menos, gastas más estamina y no puedes correr. La mochila no la alivia mientras va en las manos, pero la **Fuerza** sí. El peso está en [item_catalog.gd](scripts/inventory/item_catalog.gd) y la altura, en `HIP_OFFSET` de [weapon_pose.gd](scripts/player/animation/weapon_pose.gd).

El **redentor** se recarga por detrás, como un mortero: el personaje baja el tubo con la boca trasera hacia arriba, saca un misil de la cadera, lo deja caer dentro y lo empuja hasta el fondo. Son 4 segundos y, si algo corta la recarga, hay que empezar de nuevo. Tumbado se recarga como las demás armas. Los tiempos son las constantes `BREECH_*` de [weapon_pose.gd](scripts/player/animation/weapon_pose.gd).

Los límites de giro están en [turn_weight.gd](scripts/player/turn_weight.gd) y las armas, en [gun_catalog.gd](scripts/player/weapons/gun_catalog.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_stealth_heavy.gd`.

## Dos manos y acceso rápido

Cada mano tiene su propia selección. **Rueda hacia abajo** (o **0–4**) cambia el arma de la mano principal; **rueda hacia arriba** recorre la mano secundaria: *mano libre*, pistola, granada, [escudo](#escudo), [cuerda con gancho](#gancho), botiquín, venda y las [habilidades](#progresión-en-las-arenas) que hayas comprado en una arena. El panel de abajo a la derecha muestra las dos manos y la munición o la cantidad.

- **Mano dominante:** cada personaje es diestro o zurdo (`dominant_hand`, grupo **Combate** del inspector; diestro si no se toca). El arma principal va siempre en esa mano y la secundaria en la otra. **Q** solo cambia la cámara y la orientación del cuerpo.
- El **rifle** y el **montante** ocupan las dos manos: elegir algo para la secundaria los guarda, y sacarlos vuelve a dejar la secundaria libre. La **maza** usa una mano.
- La **pistola** es versátil: con la otra mano libre se empuña a dos manos; con algo en la otra mano, a una. Puede ir en la secundaria junto a la maza.
- **Armas iguales por pares:** con dos pistolas, katanas, dagas, cuchillas, mazas o lumas en el inventario, va una en cada mano. Con dos pistolas, el clic dispara la que esté lista y **F**, la otra; se dispara el doble, con menos puntería. Con las de mano, el clic golpea con la principal y **F** con la secundaria. La segunda katana solo va con otra katana.
- **F** hace todo. Primero recoge, suelta o interactúa con lo que haya al alcance. Si no hay nada: con la mano libre da un **puñetazo** con ella (los ganchos entran hacia dentro); con las dos manos en el arma (rifle, montante, alabarda, katana a dos manos…) **empuja** con ella, casi sin herir, para apartar y desequilibrar; con una habilidad elegida, la usa; y con telequinesis, levanta lo que hay bajo la mira. Con la pistola en la secundaria, F apunta y dispara; con daga o maza, golpea con ella (es la única forma: el clic nunca usa la secundaria); con escudo, golpe de escudo; con la cuerda, carga y lanza el gancho; con botiquín o venda, los usa (1,2 s y 0,8 s). El botiquín detiene el sangrado y cura 40; la venda solo detiene el sangrado.
- **Telequinesis**. Una vez desbloqueada, apunta con la mira a un objeto suelto (caja, balón, objeto del suelo) a menos de **16 m** en el primer nivel y de hasta **120 kg**, y pulsa **F**. Mientras está elegida se ve el punto de mira en el centro de la pantalla. Se pone turquesa y aparece una marca sobre lo que se puede levantar. El objeto flota delante de ti, entre 2,2 y 4,5 m, a donde mire la cámara, rodeado de dos anillos de luz, y la mano secundaria lo apunta. Sostenerlo y lanzarlo cuesta **concentración**, no estamina: es el recurso de las [habilidades](#progresión-en-las-arenas) (100 de base, recupera 8 por segundo tras 1 s sin usarlas, en el grupo **Concentración** del inspector). El coste por segundo depende de la masa. Lanzar cuesta 13,6 / 11,2 / 8,8 según el nivel. **F** lo suelta y **G** o el **clic izquierdo** lo lanzan hacia la mira (hasta 18,7 m/s en el primer nivel, menos si pesan mucho), aunque lleves el rifle. También levanta a otros personajes, estén de pie, derribados o muertos: el cuerpo queda suspendido, no puede actuar y no se levanta hasta que lo sueltas. Al lanzarlo sale a 13,2 m/s en el primer nivel y estrellarse le hace daño y le resta postura con las mismas reglas que un choque. Sostener 75 kg cuesta 13,6 / 11,2 / 8,8 de concentración por segundo. Se suelta solo si cambias la mano secundaria, recoges algo en brazos, te quedas sin concentración o se atasca. En las arenas se le puede subir el alcance, la fuerza y el ahorro (ver [Progresión en las arenas](#progresión-en-las-arenas)). Está en [telekinesis.gd](scripts/player/telekinesis.gd).
- Recoger cualquier objeto en brazos sigue guardando el arma principal.

La lógica está en [off_hand.gd](scripts/player/off_hand.gd), la pose en [off_hand_pose.gd](scripts/player/animation/off_hand_pose.gd) y la conexión en la sección `MANOS` de [player.gd](scripts/player.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_hands.gd`.

### Rueda de inventario

**Mantén el botón central del ratón** para abrirla: el juego sigue a velocidad normal, el ratón apunta a un sector sin girar la cámara y **al soltar** se elige. Puedes seguir caminando.

- Tiene tres páginas: **Arma** (mano principal), **Mano secundaria** y **Poderes** (solo si ya tienes alguno). Con la rueda abierta, **girarla** cambia de página.
- El centro muestra el nombre, la munición o la cantidad y el peso. Lo que no se puede elegir ahora sale apagado y dice por qué.
- **Clic derecho** o **Esc** cancelan. Soltar sin apuntar no cambia nada.

Está en [weapon_wheel.gd](scripts/weapon_wheel.gd) y la usan las mismas reglas de manos que el giro de la rueda. Prueba: `godot --headless --fixed-fps 60 --script tools/test_weapon_wheel.gd`.

## Escudo

El **escudo** (3,5 kg) va colgado a la espalda, por fuera de la mochila. En el mapa de movimiento hay que recogerlo del suelo. **Rueda hacia arriba** lo pasa a la mano secundaria; también se puede elegir desde el menú de **Tab**. Va con los puños, la pistola o la maza. El rifle y las armas largas ocupan las dos manos y lo devuelven a la espalda.

- **Bloquear (clic derecho).** Levanta el escudo, adelanta su hombro y pie, y permite avanzar con el paso de arrastre. Con la pistola, el mismo clic apunta y cubre a la vez.
- **Parry.** Pulsar justo antes del impacto (0,16 s; sin escudo son 0,20 s) aturde al atacante.
- **Golpe de escudo (F).** Empuja y quita mucha postura con poco daño. Corriendo con **Shift + W** es una **carga**.
- **Atacar cubierto.** Con el escudo levantado puedes golpear sin bajarlo (menos la patada).
- **Cansa.** Romper la defensa de un escudo cuesta, pero quien lo lleva se queda pronto sin estamina: parar golpes y balas gasta mucha, la carga todavía más y, con el escudo en alto, se recupera al 35 %.

| | Brazos | Escudo |
| --- | --- | --- |
| Arco cubierto a cada lado | ~100° | ~115° |
| Daño que pasa al bloquear | 20 % | 0 % |
| Estamina que cuesta parar (parte de la postura del golpe) | 25 % | 50 % |
| Postura que cuesta un puño o la maza | 60 % | 14 % |
| Postura que cuesta una patada o el montante | 60 % | 30 % |
| Balas | No | Solo las que dan en la plancha |
| Golpes bajos | Solo agachado | Solo agachado |
| Golpes desde arriba | Solo de pie | De pie y agachado |
| Recargo por la espalda | ×1,5 | ×2 |

Cada bloqueo gasta estamina; sin ella, la guardia cede y el golpe entra completo. Tumbado no se puede bloquear.

**Balas.** El escudo detiene las que atraviesan su silueta antes de llegar al cuerpo, esté donde esté: levantado tapa torso y vientre y deja fuera la cabeza y las piernas; bajado, solo el costado; a la espalda, protege por detrás. Levantado, cada bala cuesta estamina y algo de postura; a la espalda, nada. No cubre explosiones. La silueta es `rows`, en [shield_catalog.gd](scripts/player/shield_catalog.gd).

**La cabeza es el punto débil:** una bala ahí hace el doble de daño (`HEAD_MULTIPLIER` y `HEAD_RADIUS` en [player.gd](scripts/player.gd)). En la arena de armas avisa con «¡A la cabeza!».

En la práctica de **T**, **Y** le da un escudo al rival (o se lo quita).

El poder **Escudo de energía** hace lo mismo sin llevar nada, a cambio de concentración: ver [Progresión en las arenas](#progresión-en-las-arenas).

Las reglas están en [melee_guard.gd](scripts/player/melee/melee_guard.gd) y [melee_controller.gd](scripts/player/melee/melee_controller.gd), los tiempos del golpe en [melee_catalog.gd](scripts/player/melee/melee_catalog.gd), la pose en [off_hand_pose.gd](scripts/player/animation/off_hand_pose.gd) y el modelo en [item_models.gd](scripts/inventory/item_models.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_shield.gd`.

### Escudo antidisturbios

Es una lámina transparente de 2,6 kg, más alta que el escudo de acero (1,03 m): tapa desde la cabeza hasta los muslos y deja ver a través. Se maneja igual. Frente al de acero:

| | Antidisturbios |
| --- | --- |
| Giro con él en la mano | Un 35 % más rápido |
| Estamina que cuesta parar un golpe | Un 25 % menos |
| Estamina y postura que cuesta parar una bala | Un 70 % más |
| Empuje y desequilibrio del golpe de escudo | Un 25 % menos |

Los dos están en [shield_catalog.gd](scripts/player/shield_catalog.gd), con la silueta que tapa cada uno.

## Inventario

El personaje lleva sus objetos en un inventario con peso. Las teclas 1–4 solo equipan un arma si está en él; si el arma equipada sale del inventario, el personaje vuelve a **0**. En el mapa de movimiento, la esquina inferior izquierda muestra la carga y **Tab** abre el menú de inventario.

**Tab** funciona también tumbado. Tumbado, **C** sube a agachado y **Z** se pone de pie.

En ese mapa el personaje aparece **sin nada encima**. Su equipo (montante, rifle, maza, pistola, escudo, mochila y cuerda con gancho) está en fila en el suelo, a la izquierda del punto de partida: recógelo con **F** o desde el menú. Lo que hay en la fila se cambia en `items` del nodo `LooseGear` de [movement_test.tscn](scenes/movement_test.tscn). Para volver a aparecer equipado, restablece *Starting Items* en el nodo Player de esa escena.

| Objeto | Peso |
| --- | --- |
| Pistola | 0,9 kg |
| Rifle semiautomático | 3,8 kg |
| Maza | 0,9 kg |
| Luma | 0,7 kg, pila de 2 |
| Cuchilla | 0,8 kg, pila de 2 |
| Vibrokatana | 1,2 kg |
| Espada de dos manos | 1,5 kg |
| Montante | 2,6 kg |
| Alabarda | 2,8 kg |
| Escudo antidisturbios | 2,6 kg |
| Mochila | 1,4 kg, +15 kg de capacidad |
| Cuerda con gancho | 1,6 kg |
| Venda | 0,05 kg, pila de 20 |
| Botiquín | 0,6 kg, pila de 3 |
| Munición de pistola | 0,012 kg por bala, pila de 120 |
| Munición de rifle | 0,025 kg por bala, pila de 90 |
| Las demás | Ver [Munición por tipo de arma](#munición-por-tipo-de-arma) |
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

Las armas que no están en la mano se ven sobre el cuerpo: la pistola en una funda en la cadera derecha, la maza colgada a la izquierda, y el rifle y el montante cruzados en la espalda junto a la mochila. Siguen la animación de la columna y la cadera. Las posiciones se ajustan en [body_gear.gd](scripts/player/animation/body_gear.gd).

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
| V | Patada. |
| Clic izquierdo, V o F con escudo, en el aire | Golpe aéreo, uno por salto. Ver *Golpes aéreos*. |
| Salto cargado hacia adelante y, en el aire, W + clic (montante, alabarda o maza) | Caída: el arma se estrella en el suelo con todo el peso detrás. Ver *Ataques de salto*. |
| Salto cargado hacia adelante y, en el aire, W + clic (katana o daga) | Voltereta por encima del rival con un corte. Ver *Ataques de salto*. |
| C + V | Barrido bajo desde la posición agachada. |
| Clic derecho | Pulsado a tiempo es un parry y mantenido bloquea. Durante la preparación del puño o del arma, amaga. Mientras lo mantienes no atacas, salvo con escudo o con daga o maza en la secundaria: entonces atacas sin bajar la guardia, y el clic derecho ya no amaga. |
| Clic izquierdo con la guardia mantenida | No ataca. Justo antes de un impacto, lo desvía; con **A** o **D**, además rodeas al rival. |
| R con un arma de una mano o a puños, pegado a la espalda de un rival | Agarre y muerte en sigilo. Ver *Sigilo*. |
| F, sin nada que recoger ni usar | Puñetazo con la mano libre. Con las dos manos en el arma, empujón con ella. |
| U | En el mapa de movimiento, cambia entre el combate enlazado y las reglas anteriores para comparar. |
| C + clic derecho | Guardia baja para cubrir las piernas. Los ataques desde arriba y los golpes aéreos la superan. |
| Q | Cambia el hombro y el pie adelantados y mueve la cámara a ese lado. Las armas no cambian de mano. |
| Q junto a una pared | Quieto y de pie, apoya el hombro o la espalda en ella. Otra Q se separa y cambia de hombro. |

El **amague** inicia el arco elegido, frena antes de golpear y devuelve el 70 % de la estamina del ataque. Mientras el personaje recoge el brazo puedes volver a pulsar el clic; si no, el amague termina en guardia. Repetir la dirección aprovecha la preparación que queda. Si cambias de dirección, el nuevo golpe parte de la pose actual. También puedes enlazar una patada con **V**.

Para verlo, equipa el montante con **4**. Mantén **A**, pulsa el clic izquierdo, enseguida el derecho y otra vez el izquierdo. Luego repite cambiando de **A** a **D** para el segundo ataque. Prueba la misma secuencia con **3** y **0**.

El ritmo depende de la fuerza, la agilidad y la habilidad cuerpo a cuerpo. La fuerza compensa la carga del arma: cuanto más pesada, más se nota (ver [Progresión en las arenas](#progresión-en-las-arenas)). Las armas usan el peso y la distancia del agarre al centro de masa definidos en [item_catalog.gd](scripts/inventory/item_catalog.gd). Con los atributos en cero, un recto se prepara en unos 0,115 s y un barrido normal, en unos 0,17 s con la maza, 0,28 s con el montante o 0,42 s con la alabarda.

### Ataques direccionales

Elige la trayectoria con **WASD** al pulsar el botón de ataque. Cada pulsación conserva su dirección aunque después sueltes las teclas. Puedes repetir el mismo golpe o cambiar de dirección mientras tengas estamina. El orden de los ataques no modifica el daño, la recuperación ni el costo.

| Movimiento al atacar | Puño o arma | Patada |
| --- | --- | --- |
| Sin dirección | Puño recto o barrido del arma desde el hombro adelantado | Frontal |
| W | Descendente | Baja |
| S | Ascendente | Alta |
| A | Cruza de derecha a izquierda | Circular hacia la izquierda |
| D | Cruza de izquierda a derecha | Circular hacia la derecha |
| W + A / W + D | Diagonal descendente hacia la izquierda / derecha | Circular baja |
| S + A / S + D | Diagonal ascendente hacia la izquierda / derecha | Circular alta |
| En carrera hacia delante | Estocada | Patada con impulso |

Para probarlo con **T**, da varios puños rectos y pulsa **S + clic** cuando quieras lanzar el ascendente. Con un arma, alterna **A + clic** y **D + clic** para ir y volver. Las patadas aéreas también admiten dirección y los barridos agachados conservan el sentido lateral.

**Alcance efectivo.** Con un arma importa con qué parte das. Con el extremo el golpe entra entero; con el palo, o con la hoja junto a la guarda, solo hace una parte del daño y empuja menos.

| Arma | Golpe entero a partir de | Más cerca |
| --- | --- | --- |
| Alabarda | 1,6 m | 30 %: es el palo |
| Montante | 1,5 m | Baja poco a poco hasta un 60 % pegado al rival |
| Katana | 1,2 m | Casi igual: baja a un 98 % |
| Maza y daga | Siempre | Son tan cortas que siempre llegan con la cabeza o la hoja |

Las distancias son entre los centros de los dos cuerpos. Se ajusta por arma con `root`, `sweet` y `weak` en `WEAPONS`, de [melee_catalog.gd](scripts/player/melee/melee_catalog.gd). Con el rival encima de su arma larga, los bots lo apartan de una patada.

Se recuerda **una** pulsación anticipada: durante tu propio golpe, hasta que pueda salir; si esquivas o estás aturdido, 0,38 s. Sale en cuanto puedes moverte, hacia donde mires entonces. Conectar permite iniciar antes el siguiente ataque. Fallar exige más recuperación, y un bloqueo la alarga 0,08 s y retrasa el enlace, sin cortar el intercambio. Un golpe limpio devuelve la mitad de su estamina. Los puños y pies siguen el mismo arco que se usa para comprobar los impactos. Los barridos empujan en el sentido del golpe y cada ataque hiere **a un solo rival**, el primero que alcanza; si toca a dos a la vez, al más cercano.

Levantar la guardia y mantenerla sin recibir golpes es gratis. Al pulsarla tienes **0,20 s** para hacer **parry** sin gastar estamina, aunque la sueltes enseguida. Si fallas, hay que esperar 0,60 s para volver a intentarlo; si aciertas, no. Si absorbes un impacto con la guardia mantenida, pierdes postura y estamina y recibes el 20 % del trauma. La guardia no cubre la espalda. Mientras te cubres, la cámara se acerca igual que al apuntar con un arma de fuego.

**Por la espalda.** Un golpe que llega desde más de 120° de tu mirada quita **1,5 veces** su vida, postura y equilibrio, y aturde un 25 % más. Con el **escudo en la mano**, levantado o no, son **2 veces** y un 50 % más. Balas y objetos lanzados llevan la mitad del recargo: ×1,25 y ×1,5. El escudo colgado a la espalda no agrava nada y sigue parando balas. El recargo se multiplica con el de estar expuesto; en la cabeza, una bala usa solo el mayor de los dos. Las explosiones y el relámpago no cambian. Se ajusta con `BACK_DAMAGE`, `SHIELD_BACK_DAMAGE`, `BACK_STUN` y `BACK_RANGED` en [melee_controller.gd](scripts/player/melee/melee_controller.gd), y el ángulo con `BACK_COS` en [melee_guard.gd](scripts/player/melee/melee_guard.gd).

**Parry y desvío.** Hay dos formas de parar un golpe a tiempo:

| | Cómo | Qué le pasa al atacante | Qué ganas |
| --- | --- | --- | --- |
| **Parry** | Pulsar la guardia justo antes del impacto (0,20 s) | Aturdido 0,65 s, pierde 30 de postura | Réplica: el siguiente golpe prepara antes y pega un 25 % más |
| **Desvío** | Con la guardia mantenida, clic de ataque justo antes del impacto (0,15 s) | Aturdido 0,45 s, pierde 16 de postura | Con **A** o **D**, rodeas al rival hasta su espalda |

El **desvío** es la mecánica de *Movie Duels 2*: mientras bloqueas **no puedes atacar** con el arma ni con los puños, así que el clic solo sirve para desviar (patear, empujar y agarrar sí: ver *Desde la guardia*). Hay que mirar al atacante (60° a cada lado) y respetar la altura: de pie no para las patadas a las piernas; agachado, sí. Fuera de tiempo solo bloqueas, y tras fallar hay que esperar 0,60 s. Si al acertar mantienes **A** o **D**, das un paso en arco de 0,4 s hacia ese lado, mirando siempre al rival, y acabas a unos 125° de su frente: desde ahí, al soltar la guardia, le pegas por la espalda. Los bots hacen parry, no desvío. Se apaga con `Combate > Click Deflect` del Player; la ventana se ajusta en `Click Deflect Window` y el ángulo en `Deflect Step Angle`. El paso está en [deflect_step.gd](scripts/player/melee/deflect_step.gd). Con pistola y escudo, el clic dispara.

**Desde la guardia.** Sin soltar el clic derecho:

- **V** patea. La guardia baja mientras dura la patada y vuelve sola.
- **F** empuja: con el arma, sumando la mano libre, o con las dos palmas si no llevas ninguna. Con escudo sigue siendo el golpe de escudo, y con daga o maza en la secundaria, su golpe. Con una habilidad elegida F la usa (salvo el relámpago, que en guardia no se lanza).
- **R** agarra de frente y lanza al suelo. Las manos se cierran a los 0,22 s: si no hay nadie a 1,10 m delante, o está esquivando, quedas vendido hasta los 0,65 s. Si lo atrapas, el lanzamiento sale a los 0,62 s hacia donde pidas: sin tecla o **W** hacia delante, **A**/**D** a un lado y **S** por encima del hombro. La guardia del rival no lo para; un golpe antes de lanzar sí. Quita 14 de vida y 40 de postura, cuesta 18 de estamina y vale a manos limpias, con armas cuerpo a cuerpo (con las largas, atravesándolas ante su pecho) y con escudo, no con armas de fuego. Pegado a la espalda, **R** sigue siendo el agarre de sigilo. Está en [takedown.gd](scripts/player/melee/takedown.gd) y [takedown_pose.gd](scripts/player/animation/takedown_pose.gd).

**Media espada.** Con el montante o la alabarda, la guardia se hace con una mano en la empuñadura y la otra en la hoja o el asta (`HALF_SWORD` en [weapon_pose.gd](scripts/player/animation/weapon_pose.gd)): cruzada ante el pecho, vertical por el lado del golpe, atravesada sobre la cabeza o baja ante las piernas.

**Bloqueo por dirección.** La guardia se mueve hacia donde viene el golpe mientras el rival lo prepara: arriba sobre la cabeza, abajo ante las piernas, o a un lado. Lo hacen los brazos, las armas y el escudo, con el tronco acompañando. Es solo la imagen: la guardia sigue cubriendo todo el frente. El parry sale al encuentro del golpe y el desvío lo acompaña hacia fuera.

La guardia también **sale de tu propia recuperación**: desde el 15 % si tocaste algo, el 35 % si fallaste. Puedes pulsarla hasta 0,20 s antes (0,10 s si estás aturdido). La fase activa del golpe no se cancela, y cubrirse no adelanta el siguiente ataque.

Todo esto es el **combate enlazado** (`Fluid Combat` en el grupo **Combate** del Player). En el mismo grupo, `Hit Fov Pulse` ajusta el cierre del campo de visión al conectar; nunca mueve la mira y con 0 se apaga. Las estelas están en [strike_trail.gd](scripts/player/animation/strike_trail.gd).

### Sigilo

**R** pegado a la espalda de un rival que está de pie lo agarra del cuello y lo mata. Con la **daga** tarda 0,9 s, con la cuchilla 1,1 s, con la vibrokatana 1,2 s, con la maza, la luma o la katana 1,4 s y a manos limpias 2,4 s. La daga y la cuchilla sirven también desde la secundaria. No se puede con escudo, con un arma a dos manos ni con un arma de fuego. Cuesta 20 de estamina, y cualquier golpe que recibas mientras tanto lo suelta.

Los bots **ven y oyen**:

- **Ruido:** los pasos se oyen a 5 m andando y a 10 m corriendo; agachado y sin correr, nada. Las caídas suenan según su velocidad y una pared deja pasar la mitad. Con mucha carga suenas un 30 % más. Los disparos, a 26 m; el arco y la ballesta, mucho menos.
- **Distraer:** cualquier objeto o arma que lances suena **donde golpea**, y van a mirar ahí. Depende de dónde lo mandes.
- **Vista:** tardan en reconocerte. A 9 m y con dificultad normal, 0,9 s de pie y 2,3 s agachado; tumbado o quieto, más, y de lejos también. Agachado te ven hasta el 75 % de la distancia, y tumbado, hasta la mitad.
- **Aviso:** un arco alrededor de la mira señala a quién te está viendo y se llena hasta que te reconoce. Si te escondes con más de la mitad, va a mirar.

La mejora **Sigilo** baja un 36 % lo lejos que se te oye y alarga un 33 % lo que tardan en reconocerte. El ruido está en [noise.gd](scripts/player/noise.gd) y lo que perciben los bots, en [bot_brain.gd](scripts/bots/bot_brain.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_stealth.gd`.

El agarre está en [takedown.gd](scripts/player/melee/takedown.gd) y su pose en [takedown_pose.gd](scripts/player/animation/takedown_pose.gd).

### Arma en la secundaria

Con **daga** o **maza** en la mano secundaria se ataca y se bloquea a la vez, como con el escudo, pero al revés en el coste: parar un golpe gasta poca estamina (10 %) y mucha postura (90 %), así que la guardia se rompe pronto.

La **daga** se empuña de frente en la mano dominante e invertida, con la hoja hacia abajo, en la secundaria: ahí corta y clava desde arriba.

### Postura y equilibrio

Son dos barras distintas. La **postura** es la defensa y el **equilibrio**, lo que mantiene en pie.

| | Postura | Equilibrio |
| --- | --- | --- |
| La gastan | Golpes, bloqueos, que te desvíen, caídas de altura y choques contra paredes | Patadas, armas largas, escudo, tropiezos, empujones, tackles y, un poco, los puños |
| Al llegar a 0 | Quedas **expuesto** unos 2 s: de pie y tambaleándote, sin atacar, cubrirte ni esquivar | Caes al suelo (ragdoll) |
| Vuelve | 25 por segundo tras 1 s; el doble de rápido si está rota | 25 por segundo tras 1 s |

A un rival expuesto cada golpe le hace un **50 % más de daño** y le quita **4 veces más equilibrio**. Los puños aprovechan para herir. Una patada tira a quien ya venía tambaleándose, y dos, a cualquiera. Los golpes no alargan la ventana, y quien se levanta del suelo lo hace con las dos barras llenas.

| Golpe | Postura | Equilibrio |
| --- | --- | --- |
| Puño | 14 | 3 |
| Maza | 27 | 9 |
| Montante | 35 | 13 |
| Alabarda, con la cabeza / con el palo | 52 / 30 | 30 / 17 |
| Patada recta / baja | 26 / 39 | 15 / 18 |
| Golpe de escudo | 38 | 18 |
| Patada aérea | 35 | 22 |

Los valores por golpe (`posture` y `topple`) están en [melee_catalog.gd](scripts/player/melee/melee_catalog.gd); la recuperación y el multiplicador, en los grupos **Postura** y **Equilibrio** del inspector.

**Cómo se ve.** Al romperse la postura, el golpe te abre: el torso cede hacia donde empujaba y los brazos salen despedidos. Enseguida te desplomas, encorvado y jadeando, con las rodillas flojas; las manos libres se apoyan en los muslos y las ocupadas dejan caer el arma. Te enderezas a medida que la postura vuelve. Vale igual para los bots. Con el truco mental solo quedas lacio, y el relámpago conserva sus sacudidas. Está en [guard_break_pose.gd](scripts/player/animation/guard_break_pose.gd).

### De dónde viene el daño

Al recibir un golpe, una bala, una explosión, un poder o un objeto, aparece un **arco rojo** alrededor de la mira hacia el lado del que vino: arriba es delante, y abajo, detrás. Es más ancho cuanto más duele, gira con la cámara y se apaga en un segundo y medio. Lo que paran la guardia o el escudo deja un arco **fino y pálido**. Las caídas, los choques contra paredes y el sangrado no marcan nada. Está en todos los mapas con barras de estado ([damage_indicator.gd](scripts/damage_indicator.gd)).

### Golpes aéreos

En un salto o un bunny hop puedes dar **un golpe por salto** con lo que lleves: puños, armas, escudo o patada. Sin dirección, o con **W**, las manos y las armas descargan hacia abajo; **A**, **D** y **S** lanzan los cortes laterales y el ascendente.

- **Pegan más que en el suelo:** de un 20 a un 50 % más de daño los puños, las armas y el escudo, y también quitan más postura y equilibrio. Cuestan más estamina, tardan más en recuperarse y atraviesan parte de la guardia.
- **La velocidad cuenta:** cuanto más rápido avanzas o caes, más hieren, a partir de 4 m/s y hasta un 50 % más a 11 m/s. También vale para la patada.
- **Al aterrizar** el golpe sigue su arco. Si ya gastaste el del salto, el siguiente que pulses poco antes de caer sale en el suelo.
- **Despegar** a mitad de un puñetazo o de un golpe de arma ya no lo corta. Las patadas y las embestidas sí se cortan.

Una caída que obliga a rodar o a frenar el aterrizaje interrumpe el golpe. Los bots esquivan los tuyos y también atacan en el aire (ver [Cómo pelean los bots](#cómo-pelean-los-bots)). Los valores están en `_AERIAL` de [melee_catalog.gd](scripts/player/melee/melee_catalog.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_air_strikes.gd`.

### Golpes lanzados

Un golpe pedido en plena **esquiva**, [**Súper dash**](#habilidades-de-movimiento) o **bunny hop** sale en el acto y se lleva el impulso: el cuerpo entra con él y frena derrapando al terminar.

- Arma un 25 % antes, desequilibra un 70 % más y hiere más cuanto más rápido vas. Un 35 % del empuje atraviesa la guardia.
- A cambio cuesta un 30 % más de estamina y se tarda más en recuperar: si fallas, pasas de largo y quedas vendido.
- Desde el paso corto en guardia no hay golpe lanzado: el clic espera a que termine.

Los valores están en `_CHARGE` de [melee_catalog.gd](scripts/player/melee/melee_catalog.gd) y la frenada, en [skid.gd](scripts/player/skid.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_momentum.gd`.

### Ataques de salto

Inspirados en *Jedi Outcast*. Mantén **Espacio** para cargar el salto al menos un 60 % (unos 0,4 s), salta y en el aire pulsa **W + clic**. Lo que sale depende del arma:

| Arma | Ataque | Daño medido, en llano | Después |
| --- | --- | --- | --- |
| Alabarda | Caída | 52 | Clavada 0,9 s |
| Montante | Caída | 46 | Clavado 0,75 s |
| Maza | Caída | 32 | Clavada 0,6 s |
| Katana | Voltereta | 25 | Lista al caer |
| Daga | Voltereta | 17 | Lista al caer |

Ninguno busca al rival: sales hacia donde miras, a 4,5 m/s o más rápido si ya lo ibas, y no se cambia de rumbo. Con un salto normal, en diagonal o a puños sale el golpe aéreo de siempre.

**Caída (armas pesadas).**

- **El arma espera en alto** y baja justo antes de tocar el suelo, saltes desde donde saltes.
- **Cuanto más rápido caes, más hiere:** el montante pasa de 46 a 72 desde 3 m de altura, y desde ahí también tira al rival. Combina con el **Supersalto**.
- **Bloquearla** para casi todo el daño, pero arrolla: la del montante quita unos 28 de equilibrio. Cubrirse agachado no sirve. Desviarla sí la corta.
- **Es un compromiso:** cuesta más estamina y, con el arma clavada, no puedes saltar, esquivar ni cubrirte.
- **Clavar el arma amortigua la caída:** recibes el 40 % del daño y no hay aterrizaje forzoso. Se ajusta con `plunge_landing_factor` del Player.
- Con la alabarda, si caes pegado al rival solo le das con el palo.

**Voltereta (armas ligeras).**

- **Pasa por encima del rival** y cae unos 2,5 m detrás de él. Alcanza a quien esté entre 1 y unos 3,3 m al empezar el salto con la katana, y hasta unos 2,7 m con la daga.
- **Puedes girar la vista en el aire** para caer mirando a su espalda, donde los golpes hieren más (ver *Por la espalda*).
- **Vuelve a impulsarte** hacia arriba, salvo si ya caes a más de 2 m/s: no sirve para frenar una caída. Si caes deprisa y cerca del suelo, sale el golpe aéreo normal.
- **Bloqueada** hiere muy poco, pero pasas igual al otro lado. Desviada, se corta. Mientras giras no puedes amagar, esquivar ni cubrirte.
- Con un arma en cada mano, salta la principal.

Los dos hieren a uno solo y solo con la hoja; el polvo es un efecto. Los bots también los usan. Los valores están en `LEAPS` de [melee_catalog.gd](scripts/player/melee/melee_catalog.gd). Prueba: secciones `caida`, `pesadas` y `voltereta` de [test_air_strikes.gd](tools/test_air_strikes.gd).

### Arrollamiento

Los golpes que se lanzan con todo el cuerpo empujan aunque se paren. Cada uno tiene un valor `trample` de 0 a 1: la parte de su empuje y de su desequilibrio que atraviesa la guardia. Desviarlo deja pasar la mitad, no hace daño y aturde igual al atacante.

| Golpe | `trample` | Sin cubrirse | Bloqueado | Desviado |
| --- | --- | --- | --- | --- |
| Puños, armas y patadas desde el suelo | 0 | Según el golpe | No mueve | No mueve |
| Patada aérea | 0,4 | 0,9 m | 0,4 m y 9 de equilibrio | 0,2 m y 4 |
| Caída de la maza, el montante o la alabarda | 0,5 / 0,6 / 0,7 | Según la velocidad; desde alto, derriba | Con el montante, 28 de equilibrio en llano | La mitad que bloqueado |
| Golpe de escudo en el aire | 0,4 | Según la velocidad | Parte del empuje | La mitad que bloqueado |
| Montante o alabarda en el aire | 0,3 | Según la velocidad | Parte del empuje | La mitad que bloqueado |
| Puños y armas de una mano en el aire, también en voltereta | 0,2 | Según la velocidad | Parte del empuje | La mitad que bloqueado |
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

Es la combinación **Academia** de la [arena configurable](#arena-configurable); la escena suelta se abre con `godot scenes/bot_arena.tscn`. Es un patio de la academia con un ring central, una terraza con escalera y rampa, un almacén y coberturas ([`scenes/bot_arena.tscn`](scenes/bot_arena.tscn)).

Es un **todos contra todos**: tú y cinco bots, cada uno por su cuenta. Se empieza a puños y patadas, y las armas cuerpo a cuerpo están en el suelo (ver *Armas en el suelo*). Los bots rondan el patio y van a por el rival más cercano que ven, que los golpea o que oyen disparar; si lo pierden, lo buscan un rato. Cuando a uno le pega otro que tiene más cerca, cambia de rival. Cada bot tiene un color, que es también su nombre en el marcador.

Gana el primero que llega a `frag_limit` derribos (30); a los 8 s empieza otra partida, con las [mejoras](#progresión-en-las-arenas) a cero y las armas de vuelta en su sitio.

- **Mismas reglas:** los bots usan el cuerpo del jugador y pulsan las mismas acciones. Se cansan, pierden la postura, caen y se pueden levantar con telequinesis.
- **Defensa:** ven venir los golpes de cualquiera que tengan delante, no solo de su rival. Responden con el paso en guardia, hacia atrás o en diagonal, que cuesta la mitad que la esquiva. La esquiva larga queda para embestidas, golpes aéreos y patadas bajas, y solo si les sobra estamina.
- **Estamina:** no alargan un combo por debajo del 35 % y se retiran cubiertos por debajo del 20 %.
- **Remate:** si a su rival se le rompe la postura, se lanzan sin esperar su descanso (35, 75 o 100 % de las veces según la dificultad).
- **Más recursos:** saltan, encadenan vueltas, agarran, se acercan por la espalda y usan poderes (ver *Cómo pelean los bots*).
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
| Maza | Azul | Golpes direccionales y estocadas en carrera |
| Montante | Morado | Lo mismo, con más alcance |
| Escudero | Verde | Espera cubierto, empuja con el escudo para abrir tu guardia y carga con él para arrollarte |
| Tirador | Rojo | Apunta, dispara y recarga guardando la distancia. Muévete para que falle |

### Cómo pelean los bots

Usan las mismas mecánicas que tú, con las mismas reglas y costes: apuntan, cargan y pueden fallar. La frecuencia depende de la dificultad.

| Recurso | Cuándo lo usan | Fácil | Normal | Difícil |
| --- | --- | --- | --- | --- |
| **Salto** | Con su turno y sin nada en medio, cargan el salto y descargan el arma: caída con las pesadas (2,4 a 4 m), voltereta con katana y daga (1,7 a 2,9 m) y golpe aéreo a puños (1,6 a 2,5 m) | 0 % | 25 % | 50 % |
| **Vueltas** | Alternan de lado al encadenar, para dar la vuelta completa | 15 % | 50 % | 80 % |
| **Agarre** (R) | Si te cubres pegado a ellos: la guardia no lo para | 10 % | 30 % | 50 % |
| **Empujón** (F) | Si te pegas a ellos y no les toca atacar | 10 % | 30 % | 45 % |
| **Sigilo** | Si no los miras, se agachan, se acercan por detrás y te agarran del cuello. Date la vuelta y lo dejan | 15 % | 50 % | 90 % |
| **Rodada** | Con Acrobacias, para salir de un tropiezo | 10 % | 40 % | 80 % |
| **Poderes** | Los que tengan, cuando sirven de algo; descansan entre uno y otro | 25 %, cada 9–14 s | 55 %, cada 5–9 s | 90 %, cada 2,5–5 s |

- **Relámpago y truco mental:** buscan al rival con la mira antes de lanzarlos, así que moverse o ponerse a cubierto sirve.
- **Curación:** por debajo del 60 % de vida y sin nadie a menos de 5,5 m. Un golpe se la corta.
- **Telequinesis:** levantan al rival y lo lanzan contra otro o contra la pared más cercana.
- **Escudo de energía:** lo eligen si no llevan nada mejor en la otra mano, y lo dejan cuando casi no les queda concentración.
- **Disparos:** si les disparan de lejos y llevan un escudo que para balas, avanzan cubiertos.

Los poderes están en [bot_powers.gd](scripts/bots/bot_powers.gd), lo demás en [bot_brain.gd](scripts/bots/bot_brain.gd), y las frecuencias en `LEVELS`, de [bot_catalog.gd](scripts/bots/bot_catalog.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_bot_powers.gd`.

### Armas en el suelo

Se recogen al pasar por encima y vuelven a aparecer. A puño limpio, la primera sale sola a la mano; las demás se guardan y se eligen con su tecla o con la rueda hacia abajo. **0** vuelve a los puños, y se puede patear con cualquiera. Quien cae **deja en el suelo todo lo que llevaba**, bots incluidos: el arma de la mano a sus pies y el resto alrededor, con las balas y los puntos de armadura que quedaban ([spoils.gd](scripts/bots/spoils.gd)).

| Tecla | Arma | Manos | Cómo pega | Vuelve en |
| --- | --- | --- | --- | --- |
| 3 | Maza | Una | Corta y rápida; pega con la cabeza y castiga la guardia | 8 s |
| 3 | Luma | Una | Más barata y ligera que la maza: hiere poco, pero desequilibra y aturde más | 8 s |
| 4 | Montante | Dos | Corta en arcos amplios y llega lejos; pegado al rival pierde fuerza | 12 s |
| 4 | Bastón | Dos | Ligero y largo: hiere poco y desequilibra mucho. Está al norte | 10 s |
| 4 | Espada de dos manos | Dos | Tan rápida como la katana, más larga y con más peso detrás. No frena el giro | 15 s |
| 5 | Daga | Una | Rápida y gasta poca estamina, pero hay que pegarse al rival | 8 s |
| 5 | Cuchilla | Una | De muy cerca, hiere casi como la katana | 8 s |
| 6 | Katana | Una o dos | La que más hiere de una mano; rompe poco la guardia. Está en el centro del ring | 18 s |
| 6 | Vibrokatana | Una o dos | Negra, con el filo encendido. Se salta el 70 % de lo que pararía la armadura y castiga más la guardia. Está en la terraza | 25 s |
| 7 | Alabarda | Dos | La de más alcance, lenta y agotadora; rompe guardias y tira al suelo, pero solo con la punta. Está en la terraza | 18 s |
| Rueda ↑ | Escudo, o antidisturbios | La otra | Va a la espalda hasta elegirlo (ver [Escudo](#escudo)) | 30 s |

#### Dos manos y dos armas

- **Katana y vibrokatana a dos manos:** solas se llevan en una mano. La rueda hacia arriba elige el **agarre a dos manos**: hiere un 20 % más, rompe mejor la guardia, empuja más y bloquear cuesta menos, a cambio de un 15 % más de estamina.
- **Un arma en cada mano:** con un arma de una mano en la principal, si llevas además una daga, una cuchilla, una maza o una luma, va sola a la otra mano. El clic golpea solo con la principal; **F** golpea con la secundaria, que pega un 20 % menos, y alternarlos encadena antes. La katana solo va en la secundaria si la principal es otra katana.
- **Elegir:** la rueda hacia arriba cambia entre mano libre, agarre a dos manos (katanas), armas cortas y escudo, según lo que lleves, y las habilidades compradas. Un arma larga siempre ocupa las dos manos.

Los bots también lo hacen. Los multiplicadores son `BOTH_HANDS` y `OFF_HAND`, en [melee_catalog.gd](scripts/player/melee/melee_catalog.gd); qué arma admite cada agarre, `GRIPPABLE` y `BLADES`, en [off_hand.gd](scripts/player/off_hand.gd).

Todas usan los golpes direccionales, las estocadas, los amagues y la guardia. Los bots van a por un arma mejor que la suya, también en plena pelea si la tienen más cerca que al rival, y llevan el escudo con las de una mano.

El daño y el alcance están en `WEAPONS`, en [melee_catalog.gd](scripts/player/melee/melee_catalog.gd); el ritmo sale del peso y el balance, en [item_catalog.gd](scripts/inventory/item_catalog.gd), y la reaparición y el interés de los bots, en [shooter_catalog.gd](scripts/shooter/shooter_catalog.gd). Si cambias un alcance, ajusta también `WEAPON_REACH` en [bot_catalog.gd](scripts/bots/bot_catalog.gd). Cada objeto es un nodo de `Pickups` en la escena. Prueba: `godot --headless --fixed-fps 60 --script tools/test_melee_arena.gd`.

Las piezas del mapa se pueden mover en el editor: la malla de navegación se calcula al empezar con lo que hay bajo `Navigation/Map`. Los bots no usan escaleras de mano ni saltan huecos, así que cada zona necesita una rampa o una escalera de escalones.

Los tipos y las dificultades están en [bot_catalog.gd](scripts/bots/bot_catalog.gd), las decisiones en [bot_brain.gd](scripts/bots/bot_brain.gd) y los turnos y la reaparición en [bot_arena.gd](scripts/bots/bot_arena.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_bots.gd`.

## Arena de armas

Es la combinación **Tiroteo** de la [arena configurable](#arena-configurable); la escena suelta es [`scenes/gun_arena.tscn`](scenes/gun_arena.tscn). Todos contra todos a tiros, contra 5 bots. Todos parten solo con la pistola y gana el primero que llega a `frag_limit` bajas (20); a los 8 s empieza otra partida, con las [mejoras](#progresión-en-las-arenas) a cero. Los objetos se recogen al pasar por encima y vuelven a aparecer. Al caer se pierde todo, y queda en el suelo para quien lo recoja.

| Tecla | Arma | Cómo pega |
| --- | --- | --- |
| 1 | Pistola | Recarga con R, sin límite de munición |
| 2 | Rifle | Un tiro fuerte y preciso |
| 5 | Escopeta | 8 perdigones; fuerte de cerca |
| 6 | Subfusil | Automático |
| 7 | Lanzagranadas | Granadas en arco que explotan al dar en alguien o a los 2 s; también dañan a quien dispara |
| 8 | Riel | Se carga: mantén el clic (1,1 s) y suelta. A tope hiere 115; más zoom al apuntar |
| Rueda ↑ y F | Granada | Va en la mano secundaria: F la lanza hacia la mira, rebota y explota a los 2 s. Con un arma de dos manos, elegirla guarda el arma. También daña a quien la lanza. Parten sin ninguna; llevan hasta 4 |
| Rueda ↑ y F | Telequinesis | Levanta al rival o el objeto que miras y el clic lo lanza (ver [Dos manos y acceso rápido](#dos-manos-y-acceso-rápido)). Requiere comprar el primer nivel |
| Rueda ↑ y F | Habilidades | Las que hayas comprado; también con un arma de dos manos (ver [Progresión en las arenas](#progresión-en-las-arenas)) |

También hay [armadura por piezas](#armadura-por-piezas). Además hay **escudos** (van a la espalda; ver [Escudo](#escudo)), ampollas, botiquines y cajas de [munición por tipo de arma](#munición-por-tipo-de-arma). Los bots también lanzan granadas.

Se puede disparar mientras te deslizas. Al recargar se anda y corre más lento (`reload_speed_factor`, 0,7), en este y en los demás mapas.

Las armas se balancean en [gun_catalog.gd](scripts/player/weapons/gun_catalog.gd) y lo del suelo, en [shooter_catalog.gd](scripts/shooter/shooter_catalog.gd). Cada objeto es un nodo de `Pickups` en la escena: se puede mover, duplicar o cambiar su `item` en el editor. Prueba: `godot --headless --fixed-fps 60 --script tools/test_gun_arena.gd`.

## Arena configurable

Al elegir **Arena** en el menú se abre una pantalla con las reglas de la partida. Arriba y abajo cambian de fila; izquierda y derecha, o un clic en las flechas, cambian el valor. Lo elegido se guarda para la próxima vez.

| Regla | Opciones |
| --- | --- |
| **Mapa** | Patio, Torre, Pagoda, Barranco o Ciudadela |
| **Armas** | Todas, solo de fuego, solo cuerpo a cuerpo o solo puños |
| **Poderes** | Sí o no, para ti y para los bots. Sin poderes quedan las Acrobacias |
| **Progresión** | Sí: todos parten débiles y mejoran al caer. No: todos con la fuerza completa y, si hay poderes, todos al nivel 2 |
| **Inventario** | Libre o realista |
| **Modo ogro** | No, tú o uno de los bots: todos contra él (ver [Modo ogro](#modo-ogro)) |
| **Armaduras** | Por piezas o ninguna |
| **Bots**, **Dificultad** | De 1 a 8; fácil, normal o difícil |
| **Rivales** | Todos contra todos, o los bots contra ti. Con modo ogro no se elige |
| **Gana quien llegue a** | 5 a 50 derribos |

Cómo es cada bot (cuerpo, arma favorita, estilo de pelea) se elige aparte, en [Personajes](#personajes).

La fila **Combinación** trae cinco ya hechas, que no tocan los bots ni su dificultad:

| Combinación | Mapa | Armas | Poderes | Progresión | Inventario | Derribos |
| --- | --- | --- | --- | --- | --- | --- |
| Academia | Patio | Cuerpo a cuerpo | Sí | Sí | Libre | 30 |
| Tiroteo | Torre | De fuego | Sí | Sí | Libre | 20 |
| Batalla total | Torre | Todas | Sí | No | Libre | 20 |
| Supervivencia | Patio | Todas | No | No | Realista | 10 |
| Puño limpio | Patio | Puños | No | No | Libre | 15 |

Los mapas, del más llano al más grande:

| Mapa | Tamaño | Alturas | Cómo es |
| --- | --- | --- | --- |
| Patio | 47 × 47 m | 0 / 2 m | Abierto, con almacén y terraza |
| Torre | 44 × 44 m | 0 / 2,5 m | Una torre baja y líneas de tiro largas |
| **Pagoda** | 47 × 47 m | 0 / 3,2 / 6,4 / 9,6 m | Una pagoda de cuatro pisos rodeada de adarves, unidos por puentes |
| **Barranco** | 44 × 44 m | 0 / 3 / 6 m | Terrazas y puentes a los dos lados de un precipicio: quien cae, no vuelve |
| **Ciudadela** | 84 × 84 m | −3 a 9,6 m | Aldea con tejados que se pisan, cantera escalonada, río seco y una pagoda en el centro |

A todos los pisos se sube por rampas y escaleras, y también trepando, con el gancho o corriendo por la pared. Los **bots** suben por las rampas y bajan dejándose caer por el borde cuando ataja (los `NavigationLink3D` de `Drops`); en cambio, delante de un precipicio se frenan, así que al vacío hay que echarlos. Se añaden `Drops` y puntos de ronda moviendo nodos en la escena, como el resto del mapa.

**Inventario realista.** Las cosas del suelo se recogen con **F** y pesan: armas, munición, blindaje y botiquines. **Tab** abre el inventario y **G** lanza el arma.

- **Capacidad:** 12 kg en vez de 25, más lo que dé Fuerza. Hay tres **mochilas** por el mapa, con 15 kg más cada una.
- **Recarga:** todas las armas de fuego usan su cargador. La munición que recoges va suelta, separada por tipo, y **R** rellena con ella el cargador (si se vacía, se recarga solo). El panel muestra lo que queda en el cargador y lo suelto: `5 / 15`. La pistola también recarga, pero su munición no se acaba. Con el inventario libre sigue recargando solo la pistola.
- **En el suelo:** armas, munición y equipo están tirados, a su tamaño real y sin la base de color, también lo que suelta quien cae.
- **Movilidad:** se aplica la tabla de [Efectos de la carga](#efectos-de-la-carga): desde el 40 % andas y saltas menos y te cansas antes. Al mirar algo ves cómo te dejaría.
- **Armadura:** cada pieza pesa lo suyo, de 0,6 kg el casco ligero a 8 la coraza.
- **Botiquín:** se guarda y se usa cuando haga falta, no al recogerlo.
- **Los bots** cuentan el peso al elegir qué recoger, buscan mochilas y sueltan lo que les sobra.

Las reglas y las combinaciones están en [arena_rules.gd](scripts/arena/arena_rules.gd), la pantalla en [arena_setup.gd](scripts/arena/arena_setup.gd) y lo que cambia en la partida, en [configured_arena.gd](scripts/arena/configured_arena.gd). Para añadir una combinación basta una fila en `PRESETS`. [`arena_patio.tscn`](scenes/arena_patio.tscn) y [`arena_tower.tscn`](scenes/arena_tower.tscn) heredan de las dos arenas anteriores: un cambio en ellas se ve también aquí. [`arena_pagoda.tscn`](scenes/arena_pagoda.tscn), [`arena_gorge.tscn`](scenes/arena_gorge.tscn) y [`arena_citadel.tscn`](scenes/arena_citadel.tscn) son mapas propios. Prueba: `godot --headless --fixed-fps 60 --script tools/test_arena_rules.gd`.

## Arena en equipos

Tu equipo, el azul, contra el rojo, de 2 a 4 por lado; de fábrica, 3, porque con 4 el juego ya va más lento. Cada equipo aparece en su mitad del mapa y sus derribos se suman; tumbar a un compañero no puntúa, pero los golpes le duelen. Los brazaletes son del color del equipo. Usa las reglas de *Arena configurable*, con tres combinaciones propias.

En **Escuadras** se elige quién acompaña al capitán:

| | Bot (capitán) | NPC (tropa) |
| --- | --- | --- |
| Equipo | Lo que encuentra | El de su clase: escudero, piquero, espadachín, fusilero, asaltante, escopetero o púgil |
| Aprende | Sí | No |
| Poderes y mejoras | Sí | No |
| Decide | El plan de todos | Obedece |

Con **Todos por igual** no hay tropa: todos son bots.

- **Planes:** avanzar juntos, rodear o aguantar. El capitán cambia de plan cada 25 s, o antes si pierde terreno, y repite el que mejor le ha ido en esa partida. Con dos menos en pie, repliega.
- **Lo que saben:** solo lo que alguno de ellos ha visto en los últimos 7 s.
- **Sin capitán:** la tropa sigue con la última orden hasta que vuelva. Tumbarlo primero sirve.
- **Tu capitán:** lo que manda sale arriba al centro; tú vas por libre.

### Capturar la bandera

La bandera se roba tocándola y puntúa en tu base, con la tuya en su sitio. Se cae si derriban a quien la lleva; ahí la devuelve cualquiera de los suyos al tocarla o vuelve sola a los 20 s. Con ella no se puede ser invisible. Cada captura vale 2 puntos para mejoras.

### Lo que aprende un bot

Vale en todas las arenas. Se borra al empezar otra partida y no lo hace la tropa. Pesa un 25 % en fácil, un 60 % en normal y todo en difícil.

- **Tus golpes:** si repites siempre el mismo, lo para y lo esquiva más. Si varías, no te adivina nada.
- **Tu guardia:** cuanto más te cubres, más te agarra.
- **Quién gana:** si lo tumbas varias veces seguidas, deja de ir de frente: busca tu espalda y pelea de lejos si tiene con qué.
- **Su vida:** malherido, corta la pelea para ir por salud si la tiene cerca.

Los equipos están en [teams.gd](scripts/arena/teams.gd), los planes en [squad.gd](scripts/arena/squad.gd), las banderas en [flags.gd](scripts/arena/flags.gd) y la memoria en [bot_memory.gd](scripts/bots/bot_memory.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_teams.gd`.

### ¿Un modo RTS?

Se puede, a pequeña escala. Las órdenes ya existen: `squad.gd` reparte avanzar, aguantar, robar, perseguir y escoltar. Faltaría que las diera el jugador (cámara cenital, selección y clic en el mapa) y algo por lo que pelear, como puntos de control.

El límite es el coste de cada personaje, unos 1,5 ms por paso de física, casi todo en cuerpo y animación y no en decidir. Medido sin pantalla en la Ciudadela, con 16,7 ms disponibles a 60 Hz:

| Equipos | Con cerebros | Sin cerebros |
| --- | --- | --- |
| 4 contra 4 | 17,8 ms | |
| 8 contra 8 | 29,7 ms | 25,8 ms |
| 16 contra 16 | 55,9 ms | 48,1 ms |

- **Con lo que hay:** un modo de comandante de hasta 4 contra 4, en el que das las órdenes a tu tropa.
- **Un RTS con decenas de unidades:** pide antes una unidad simplificada, sin las poses ni la física completas del personaje.

## Armadura por piezas

Cada pieza cubre su zona y solo esa. Se combinan como quieras, se gastan con lo que paran y al quedarse sin puntos se rompen. Se ven puestas sobre el cuerpo y el panel muestra lo que le queda a cada una.

| Zona | Ligera | Pesada |
| --- | --- | --- |
| Cabeza | Casco ligero: 25 puntos, detiene el 45 % | Yelmo: 50, 70 % |
| Torso | Chaleco: 50, 50 % | Coraza: 100, 70 % |
| Brazos | Brazales: 25, 45 % | Hombreras: 50, 65 % |
| Piernas | Rodilleras: 25, 45 % | Grebas: 50, 65 % |

La **barrera de energía** (150, 100 %) va en el torso. Contra balas cuenta la zona exacta donde dan. Contra golpes detienen la mitad que contra balas: los que vienen por alto van a la cabeza, los bajos a las piernas y el resto al torso. Una explosión o un [Relámpago](#progresión-en-las-arenas) los para sobre todo el torso, y las demás piezas ayudan un poco.

Las piezas están en [armor_catalog.gd](scripts/player/armor/armor_catalog.gd), lo que se lleva puesto en [body_armor.gd](scripts/player/armor/body_armor.gd) y los modelos en [armor_models.gd](scripts/player/armor/armor_models.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_armor.gd`.

## Modo ogro

Una mole de 2,6 m: lenta, sobre todo al girarse, y muy fuerte. Se elige en la [arena](#arena-configurable) y en *Último en pie*: **Tú** o **Un bot**.

**Todos contra el ogro.** Los demás forman un solo bando, tú incluido si no eres el ogro, y no se atacan entre ellos (un golpe perdido sí hace daño). Con el ogro, la regla *Rivales* desaparece del menú.

- **Gana** el ogro si llega a la meta de derribos, o los demás si llegan entre todos. Derribar al ogro puntúa a todo el bando, también para mejorar; derribar a un aliado, a nadie.
- En **Último en pie** se acaba cuando cae el ogro o cuando no queda nadie más. Si caes tú, tu bando todavía puede ganar.
- **En pantalla,** el nombre del ogro sale en rojo y el de los aliados en turquesa. Bajo la clasificación está el total de cada bando.
- El ogro aguanta más cuantos más van contra él, y más si hay armas de fuego. Sin progresión parte además con más fuerza y velocidad. Se ajusta en `GRIT_*` y `FULL_LEVELS` de [ogre_catalog.gd](scripts/player/ogre/ogre_catalog.gd).

| | Ogro | Persona |
| --- | --- | --- |
| Giro | 86° por segundo; 40° a medio golpe | Sin límite con las manos vacías |
| Carrera | Un 26 % más lenta | — |
| Vida, postura y equilibrio | 2,8, 2,4 y 2,6 veces; en la arena, vida y postura cambian con los rivales | — |

- **Clic, zarpazo:** barre a todos los que tiene delante, a la altura de la cabeza. **A** o **D** eligen el lado; sin ellas, alterna de mano. Quien se agacha a tiempo lo esquiva.
- **V, mazazo:** los dos puños al suelo. Atraviesa buena parte de la guardia y la onda aparta y desequilibra a quien pisa cerca; saltando no llega.
- Los golpes sueltos no lo interrumpen. Un golpe que quite mucha postura, sí, y un desvío lo deja abierto más tiempo que a una persona.
- **Espacio, salto alto:** mantenlo. El primer tramo del indicador es el salto normal (1 m); el segundo, 0,6 s más, llega a unos 5 m y gasta hasta 20 puntos más de estamina. En el aire se dirige con el movimiento. Aguanta caídas un 40 % más rápidas que una persona, así que su propio salto no le hace daño. Un bot lo usa para caer junto a quien tiene a entre 4,5 y 8,5 m, o en otro piso, si hay techo de sobra; se le ve encogerse antes.
- **R, agarre:** alarga la mano libre y levanta por el pecho a quien pille delante. Con alguien en la mano, **mantén el clic** para medir la fuerza (0,8 s hasta el tope) y suéltalo para lanzarlo hacia donde miras, de 5 a 15 m/s. Contra un muro o contra otro rival hace daño a los dos.
  - Puede fallar dos veces: la mano tarda 0,34 s en cerrarse, tiempo de sobra para apartarse, y el tiro va donde apuntes. La guardia no lo para.
  - Lo sostiene 3,5 s como mucho y anda más lento. Se le quita al agarrado rompiéndole la postura o derribándolo.
- No lleva poderes, y no esquiva, rueda, se tumba ni se cubre. Tampoco se lo puede agarrar por la espalda.

**Juggernaut.** Donde hay armas de fuego, el ogro va con una minigun que recarga pero no se acaba, y con la armadura pesada entera: yelmo, coraza, hombreras y grebas, con el doble de puntos cada una. Mientras dispara gira a 54° por segundo. Conserva el mazazo y el agarre, y al quedarse sin placas vuelve a ser el ogro de siempre. Se le gana por los lados, y arrancándole las piezas. Un bot avanza disparando hasta 3 m y ahí agarra o golpea. Está en `GUN`, `PLATING` y `PLATING_FACTOR` de [ogre_catalog.gd](scripts/player/ogre/ogre_catalog.gd), y el agarre, en [ogre_grab.gd](scripts/player/ogre/ogre_grab.gd).

**Animaciones.** Son suyas: no usa los clips de andar ni los puños de una persona. El cuerpo se calcula entero en [ogre_pose.gd](scripts/player/ogre/ogre_pose.gd), y la IK de pies lo adapta después a rampas y escaleras.

- **Pisadas:** cada pie se queda clavado donde pisa hasta que le toca dar el paso, así que no patina. Al girar sobre sí mismo recoloca los pies de uno en uno, y de lado un pie pasa por delante del otro. Están en [ogre_feet.gd](scripts/player/ogre/ogre_feet.gd): largo de zancada, tiempo en el suelo y cuánto aguanta un pie fuera de sitio.
- **Peso:** el cuerpo cae sobre el pie que pisa y rebota con cada pisada; los brazos cuelgan y llegan tarde. A la carrera se echa encima. Quieto respira con todo el pecho, y cansado resuella.
- **Zarpazo:** echa atrás la pierna y el brazo, y entra con los dos a la vez, con la garra abierta. **Mazazo:** se encoge, se estira con los puños en alto y cae entero hasta el suelo. La mano sigue el mismo recorrido con el que hiere.
- **Reacciones:** encoge las piernas al saltar, se hunde al caer y se tambalea si le desvían un golpe. Derribarse, levantarse, trepar y cargar objetos siguen siendo los de una persona.

`_stand`, `_carry_on`, `_fly`, `_reel`, `_maul` y `_slam` dan forma a cada momento, y los muelles `LOOSE`, `ARMING` y `SNAP`, la inercia.

Los números están en [ogre_catalog.gd](scripts/player/ogre/ogre_catalog.gd) y sus golpes, en `Kind.MAUL` y `_MAUL_CUTS` de [melee_catalog.gd](scripts/player/melee/melee_catalog.gd). Para poner un ogro en otra escena, marca **`Is Ogre`** en el nodo Player, y también **`Is Juggernaut`** para darle la minigun. Prueba: `godot --headless --fixed-fps 60 --script tools/test_ogre.gd`; admite secciones, como `-- agarre salto`.

## Personajes

**Personajes**, en el menú principal, cambia cómo eres tú y cómo es cada uno de los ocho bots. A la derecha se ve el resultado; el muñeco se gira arrastrándolo. Se guarda al salir, en `user://personajes.cfg`, y **Como al principio** deja a ese personaje como venía.

- **Aspecto y preferencias.** Trece skins: cinco ropas (entrenamiento, deportiva, de calle, de taller y traje) y ocho especiales (Aprendiz, Shinobi, Oni, Oni azul, Jade, Estatua, Autómata y Brasa). **Color de la ropa**: si no eliges, un bot lleva el suyo, con el que se lo reconoce; Jade, Estatua, Autómata y Brasa son de un solo material y no se tiñen. **Peinado** (ocho y rapado) y **color del pelo**. **Mano favorita**: con cuál empuñas. **Arma favorita**: al recogerla pasa sola a la mano, y los bots se desvían a por ella. **Perfil de progreso**: en qué se especializa (equilibrado, guerrero, tirador, acróbata, sombra, místico o guardián). Los bots compran primero lo de su perfil; a ti, el menú de mejoras te da un botón que gasta los puntos así. Los perfiles son `PROFILES`, en [progression_catalog.gd](scripts/progression/progression_catalog.gd).
- **Cuerpo.** Sexo, con un modelo para cada uno, y cuatro tonos de piel. Siete tipos ya hechos (medio, delgado, atlético, musculoso, corpulento, gordo y espigado), altura, peso y gordura.
  - La **altura** (1,60 a 1,96 m) cambia el cuerpo de verdad: alcance, ojos y el blanco que ofreces.
  - El **peso** (50 a 120 kg) hace más difícil tirarte y más lento arrancar.
  - La **gordura** solo se ve.
- **Medidas.** Trece, de −5 a +5: alto y ancho de la cabeza, largo y ancho del cuello, alto y ancho de los hombros, pecho, cintura, tamaño y largo de los brazos, largo de las piernas, muslos y pantorrillas. No cambian la cápsula con la que chocas; la armadura se adapta a ellas.
- **Comportamiento**, solo de los bots y sobre la dificultad de la partida:

| Ajuste | Qué hace |
| --- | --- |
| **Estilo de pelea** | Normal, agresivo, defensivo, escurridizo o por la espalda |
| **Saltarín** | No deja de saltar mientras pelea |
| **Destreza** | Lo acerca al nivel de dificultad de arriba o al de abajo |
| **Puntería** | Cuánto se le van los tiros |
| **Atención** | Lo que tarda en verte y desde dónde te oye |
| **Acampar** | Cuánto se queda vigilando en vez de buscarte |
| **Desplazamiento lateral** | Cuánto se mueve de lado mientras pelea |

El ogro tiene su propio aspecto: ni el tuyo ni el de ningún bot. Sin tocar nada, cada uno sale ya con una cara distinta.

Lo que se puede elegir está en [character_look.gd](scripts/character/character_look.gd): una barra nueva es una fila de `SLIDERS`, y un tipo de cuerpo, una de `BUILDS`. Las skins están en [skin_catalog.gd](scripts/character/skin_catalog.gd), [person.gd](scripts/character/person.gd) las viste y las pinta, las medidas se aplican en [body_shape.gd](scripts/character/body_shape.gd) y la pantalla es [look_menu.gd](scripts/character/look_menu.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_character_look.gd`.

### Los modelos

Estética de PS2: unos 4300 triángulos por personaje (el maniquí tenía 49 000), texturas de 32 a 256 píxeles con pocos colores y luz por vértice. El maniquí de Mixamo sigue dentro, escondido, porque su esqueleto es el de todas las animaciones, el ragdoll y las poses; las personas van sobre él.

- `assets/models/people/`: un archivo por sexo, con una malla por ropa, zapatos y peinado.
- `assets/textures/people/`: la parte de la ropa que se tiñe y el pelo van en gris; el color lo pone el juego.

Los hace [build_people.py](tools/people/build_people.py) a partir de [MPFB](https://static.makehumancommunity.org/mpfb.html) (MakeHuman para Blender) y su paquete de recursos *system assets*, que no están en el repositorio. Con los dos instalados en una carpeta de Blender aparte:

```bash
BLENDER_USER_RESOURCES=<carpeta> blender -b --python-exit-code 3 --python tools/people/build_people.py
```

Una ropa nueva es una fila de `OUTFITS` y otra de `CLOTH` en ese archivo (qué parte se tiñe), y otra de `WEAR` en `person.gd`. **Créditos:** cuerpos, ropa, pelo y pieles de [MakeHuman](http://www.makehumancommunity.org) (Data Collection AB, Joel Palmius y Jonas Hauquier), CC0.

## Último en pie

Una sola vida por cabeza: gana quien queda. Se elige en el menú y se configura como la arena, con sus propias reglas guardadas; no hay progresión ni meta de derribos. De partida se juega en la **Ciudadela**, el mapa más grande, con todas las armas, inventario realista y cinco bots. Las combinaciones son **Último en pie** (Ciudadela), **Al borde** (Barranco, cuerpo a cuerpo y poderes) y **La cima** (Pagoda, armas de fuego y poderes).

- **La zona** empieza cubriendo todo el mapa. Espera, se cierra hacia un círculo más pequeño dentro de ella y vuelve a esperar, cinco veces, hasta desaparecer. En la Ciudadela tarda unos tres minutos; en los mapas menores va más deprisa. Fuera se pierde vida, cada vez más: de 1,5 a 12 por segundo. Solo cuenta la distancia en planta, no la altura.
- **En pantalla:** el muro violeta es el borde de la zona. El minimapa enseña el mapa (más claro, más alto), la zona en violeta, la siguiente en blanco y dónde estás, pero no a los rivales. Arriba, cuántos quedan y cuánto falta. Fuera de la zona la pantalla se tiñe y una línea de puntos marca por dónde volver.
- **Lo que hay en el suelo no vuelve a salir.** El arma de quien cae dura 90 s.
- **Al caer** ves en qué puesto quedaste y la cámara pasa a quien te derribó: el ratón la gira, **clic** cambia de rival y **Espacio** empieza otra partida. Caerse al vacío también elimina. Si caen los últimos a la vez, gana el último en hacerlo.
- **Los bots** salen hacia el círculo siguiente con tiempo según lo lejos que estén, no van a por cosas que van a quedar fuera y, si ya se queman, dejan la pelea para entrar. Con un rival encima se defienden un momento antes de irse.

Con **más de cinco bots** el juego va más lento al empezar, hasta que caen los primeros: cada personaje cuesta lo mismo esté donde esté.

Los tiempos, radios y daños están en `PHASES`, en [safe_zone.gd](scripts/arena/safe_zone.gd); la partida y la cámara, en [last_standing.gd](scripts/arena/last_standing.gd); los bots, en [survivor_brain.gd](scripts/arena/survivor_brain.gd), y el minimapa, en [zone_map.gd](scripts/arena/zone_map.gd). Las combinaciones se añaden en `LAST_PRESETS`. Prueba: `godot --headless --fixed-fps 60 --script tools/test_last_standing.gd`, que también recorre los mapas nuevos; admite secciones, como `-- partida`.

## Progresión en las arenas

En las dos arenas solo se mejora al caer: tu marcador se convierte en puntos y eliges en qué gastarlos.

**F = derribos − caídas**, contando la caída que acabas de sufrir. Cobras lo que tu F supere a la mejor con la que hayas caído antes. Con 5 derribos, tu primera caída da 4 puntos; si derribas a 3 más y vuelves a caer, F pasa a 6 y cobras otros 2. Caer sin haber mejorado tu marca no da puntos ni los quita, y con F en 0 o menos tampoco hay: el primero pide dos derribos antes de tu primera caída. Volarte con tu propio cohete o granada cuenta aquí como una caída y nada más, aunque en la clasificación también te reste un derribo. Echar a alguien del mapa cuenta como derribarlo: la baja es de quien lo golpeó, empujó o lanzó en los 8 s anteriores, y vale igual si te echan a ti. Salirse solo no cuenta, tampoco con tu propio cohete.

El menú sale 1,2 s después de caer, si te alcanza para algo, y pausa la partida. Se elige con el ratón, o con las flechas y Enter; **Esc** continúa. Las mejoras valen desde que reapareces y no se pierden al caer, y los puntos sin gastar se guardan. Bajo el marcador ves los que te tocarían ahora y, junto a cada nombre, cuántas mejoras lleva.

| Atributo | Qué mejora | Del nivel 1 al 5 |
| --- | --- | --- |
| **Fuerza** | Daño y empuje cuerpo a cuerpo, y golpes más rápidos con las armas pesadas | +14 % a +40 %; la alabarda tarda de un 16 a un 32 % menos y la daga, de un 2 a un 5 % |
| **Resistencia** | Todas las acciones gastan menos estamina | −11 % a −30 % |
| **Velocidad** (Atleticismo) | La velocidad máxima del sprint, 4,2 m/s de base | 4,5 a 5 m/s |
| **Agilidad** | Arrancas y giras antes, recuperas antes la postura y esperas menos entre dos esquivas | +17 % a +50 %; la postura vuelve de un 8 a un 25 % más rápido |

**Combate.** Cuatro ramas aparte. Solo salen las que sirven con las reglas de la partida: sin armas de fuego no se ofrece la suya, ni Armaduras si no las hay.

| Rama | Qué mejora | Del nivel 1 al 5 |
| --- | --- | --- |
| **Cuerpo a cuerpo** | Rompes antes la postura ajena, cubrirte cuesta menos y el parry da más margen | +10 a +30 % de postura; −8 a −25 % al cubrirte; ventana +8 a +25 % |
| **Armas de fuego** | Menos dispersión, recargas y apuntas antes, y las granadas llegan más lejos y abarcan más | −18 a −50 % de dispersión; −13 a −35 % de recarga; +18 a +50 % al apuntar; granadas, +11 a +30 % de alcance y +7 a +20 % de radio |
| **Armaduras** | Las piezas se gastan menos, pesan menos y paran más de los golpes | −14 a −40 % de desgaste; −18 a −50 % de peso; +11 a +30 % contra golpes |
| **Sigilo** | Se te oye desde menos lejos y tardan más en reconocerte. Ver *Sigilo* | −12 a −36 % de ruido; +9 a +33 % de tiempo |

Cada nivel cuesta **1 punto** y suma 10 al atributo, así que también trae lo que ese atributo ya daba: postura y equilibrio con Fuerza, estamina y vitalidad con Resistencia, golpes algo más rápidos con Agilidad.

| Habilidad | Qué hace | Del nivel 1 al 3 | Concentración |
| --- | --- | --- | --- |
| **Relámpago** | Un rayo hacia donde miras, hasta a 18 m. Aturde: durante un momento no puede moverse, atacar ni cubrirse. No se bloquea; el blindaje absorbe su parte | 22, 26 y 30 de daño; aturde 0,8, 1 y 1,2 s. Desde el 2 salta a otro rival y en el 3, a dos, con el 60 % de fuerza en cada salto | 35 |
| **Truco mental** | Deja quieto e indefenso al rival que miras. Pegarle no lo despierta | 2, 2,75 y 3,5 s, hasta a 10 m (14 desde el 2) | 60 |
| **Invisibilidad** | Los bots te pierden de vista, salvo que estés pegado a ellos | Hasta 6, 7,7 y 10,6 s; te notan a menos de 3, 2,2 y 1,6 m | 15 y luego 14, 11 u 8 por segundo |
| **Empuje** | Siempre activo: al correr, esquivar o hacer bunny hop apartas a quien toques, sin frenarte | Le das el 65, 80 y 95 % de tu velocidad y pierde 35, 45 y 55 de equilibrio; con Fuerza, más | — |
| **Telequinesis** | Requiere desbloqueo. Sostén objetos o rivales con F y lánzalos con el clic izquierdo | Alcance de 16, 18 y 20 m. Velocidad de lanzamiento +10, +20 y +30 % | 13,6 / 11,2 / 8,8 al lanzar, más el coste de sostener según la masa; 4 si no hay nada en la mira |
| **Curación** | Mantén F para curarte: primero heridas y después trauma. No detiene el sangrado ni gasta concentración con la vida completa | 10, 17,5 y 25 de vida por segundo | 25 por segundo; hacen falta 5 para empezar |
| **Superreflejo** | Siempre activo: con la guardia alta desvías balas, cohetes, granadas y objetos lanzados | En el 1 los apartas; desde el 2 vuelven a quien los lanzó, las balas con el 50 y el 100 % de su daño | Según lo que llegue: una bala de pistola, 9, 6,75 y 4,5; un cohete del redentor, 42, 31,5 y 21 |
| **Escudo de energía** | Mantén el clic derecho: cubre como el [escudo](#escudo), pero gasta concentración en vez de estamina y no pesa. F golpea con él | Gasta menos en cada nivel | 8, 6 y 4 por segundo levantado, más lo que pare: una bala de pistola, 12, 9 y 6. Golpear con él, 8 |

Cada nivel cuesta **2 puntos**. Empuje, Supersalto y Acrobacias funcionan con los controles de movimiento, y Superreflejo, con la guardia. Las otras habilidades compradas se eligen con la **rueda hacia arriba** y se activan con **F**. Estas habilidades no ocupan la mano, así que valen con cualquier arma. Si hay algo que recoger al alcance, **F** lo recoge antes. Sobre tu estado se ve cuál es, lo que cuesta y, si no salió, por qué; cuatro esquinas marcan al rival al que iría.

**Sin objetivo** también salen: el relámpago cruza el aire o da en la pared, el truco mental se pierde y la telequinesis estira la mano al vacío. Fallar cuesta lo mismo que acertar, salvo con la telequinesis.

- **Aura:** la mano secundaria muestra el poder elegido: chispas con el relámpago, luz verde que sube con la curación, espirales violetas con el truco mental, bruma con la invisibilidad y dos aros con la telequinesis. Se aviva al usarlo y casi se apaga si no te alcanza la concentración. No se ve estando invisible. Se ajusta en [hand_aura.gd](scripts/player/abilities/hand_aura.gd).
- **Aturdimiento:** tras un relámpago, pasan 2,5 s antes de que el mismo rival pueda volver a quedar aturdido, para que encadenar rayos no lo inmovilice.
- **Escudo de energía:** para lo mismo que el de acero y tiene su mismo punto débil, la cabeza y las piernas. Con el escudo abajo no protege ni gasta. Sin concentración se apaga y te cubres con los brazos.
- **Curación:** dura mientras mantengas **F**, con la palma en el pecho y caminando a la mitad de velocidad. La cortan recibir un golpe, atacar, esquivar, saltar, cambiar de poder o quedarte sin concentración; el sangrado, no. Con la concentración llena recuperas en total 40, 70 y 100 de vida según el nivel.
- **Invisibilidad:** se acaba al atacar, lanzar algo, empujar o usar otra habilidad, al quedarte sin postura o sin concentración, y si pulsas **F** otra vez con ella elegida. Que te peguen no la quita. Solo se enciende si te alcanza para al menos un segundo: hacen falta 29, 26 o 23 de concentración según el nivel.
- **Empuje:** en un bunny hop actúa en el aire y en los apoyos. No actúa en un salto suelto ni en las volteretas. Corriendo o saltando, a la misma persona no la vuelve a empujar hasta pasados 0,8 s; con otra esquiva, sí. A quien se está levantando lo pasas sin empujarlo.
- **Telequinesis:** estrellar a alguien contra un muro cercano quita unos 18, 24 y 35 de vida con cada nivel. Si lo lanzas contra otro y ese otro cae, el derribo también es tuyo.
- **Superreflejo:** mantén el **clic derecho** con los puños, un arma cuerpo a cuerpo o el escudo. Cubre el mismo arco que la guardia, también la cabeza y las piernas. Con un arma de fuego ese clic apunta, así que hace falta llevar además el escudo. Con un arma pesada en las manos (montante, alabarda, redentor o minigun) las **balas no se bloquean**; cohetes, granadas y objetos sí. Lo pesado cuesta más de lo que tienes y te golpea igual. Sin concentración, el escudo sigue parando balas como siempre. Lo que devuelves cuenta como tuyo. No detiene el relámpago ni una explosión al lado.
- **Bots:** siguen la misma regla de puntos y compran atributos y poderes, alternándolos y ahorrando para el siguiente de su lista. Compran al reaparecer y se reparten por cuál empiezan; en la arena de armas no compran Fuerza. No compran Supersalto.

### Habilidades de movimiento

**Supersalto**. Mantén **Espacio** de pie. El primer tramo del indicador muestra la carga natural (unos 0,67 s). El segundo añade impulso durante 0,6 s más. Suelta para saltar. La parte natural usa estamina. Solo el impulso adicional gasta concentración al despegar, hasta 30 puntos, en proporción a la carga. Si tienes menos, el impulso se limita a lo que puedas pagar. Sin suficiente estamina para completar el salto natural, el salto se ajusta a tu estamina y conserva la concentración.

Con los valores iniciales y sin penalización por peso, el salto natural alcanza 5 m/s verticales. Los niveles 1, 2 y 3 del Supersalto permiten alcanzar 6, 7 y 8 m/s. Usar el impulso extra termina la invisibilidad.

El supersalto sigue las reglas normales de caída. Cuenta la velocidad vertical al aterrizar. Por encima de 10 m/s pierdes vitalidad por trauma y por encima de 18 m/s también sufres heridas. El nivel 3 es seguro al volver al mismo suelo con los ajustes iniciales, pero aterrizar más abajo puede superar esos límites. Una rodada a tiempo reduce el daño.

**Súper dash**. Se elige con la **rueda hacia arriba** y va en la mano secundaria. Mantén **F** para cargarlo (0,7 s) y suéltalo: sales disparado en línea recta hacia donde miras, también en el aire. Un toque recorre 3,5 m y la carga completa, 10, 13 y 16 m según el nivel. Gasta de 12 a 40, 34 y 28 de concentración. Aparta a quien pilla y, si hay un muro antes, te estrellas. Un clic durante el impulso suelta un [golpe lanzado](#golpes-lanzados). Está en [super_dash.gd](scripts/player/abilities/super_dash.gd).

**Acrobacias**. Cada nivel conserva las maniobras anteriores. Esta habilidad desbloquea movimientos y el atributo de Destreza del mismo nombre sigue influyendo en el esfuerzo y las caídas.

| Nivel | Maniobra nueva | Cómo probarla |
| --- | --- | --- |
| 1 | Rodadas en el suelo, recuperación y aterrizaje | Desde reposo, mantén C y usa Shift con una dirección. Para amortiguar una caída, pulsa C antes de aterrizar. |
| 2 | Salto de pared | Pulsa Espacio en el aire junto a un muro. |
| 3 | Giros aéreos | Salta en carrera y pulsa C con la dirección elegida mientras quede tiempo de vuelo. |
| 4 | Carrera por la pared | Salta junto al muro con Shift + W y pulsa Espacio al ritmo de los apoyos. |

El salto normal, el bunny hop, el deslizamiento y las esquivas siguen disponibles desde el inicio.

En el nodo raíz de cada arena, **`Progression`** sin marcar quita las mejoras y **`Test Points`** te da puntos desde el principio, para probarlas. Con todo a nivel 0 se juega igual que sin progresión.

En las dos arenas **todos parten más débiles** que en el mapa de movimiento: caminan a 2,1 m/s (antes 2,5) y corren a 4,2 (antes 5), arrancan, giran y se recuperan más despacio, y tienen 80 de vida y de estamina en vez de 100. Los bots de la arena cuerpo a cuerpo parten con 36, 52 o 72 de vida según la dificultad. Está en `BASE`, en [progression_catalog.gd](scripts/progression/progression_catalog.gd).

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

**Cómo librarse de un tackle:** esquiva lateral, rodada en carrera, deslizarse por debajo tras un bunny hop o un quiebro a tiempo. Aquí tienes todas las [Acrobacias](#habilidades-de-movimiento) desde el principio. También puedes **aguantarlo corriendo agachado** (Shift + C): te lo llevas por delante y puntúa, pero gasta casi la mitad del equilibrio y vas más lento, así que no sirve contra varios seguidos. En guardia y de frente lo aguantas de pie, sin puntos. En las oleadas avanzadas se lanzan de dos en dos y esperan a que termines si te deslizas demasiado pronto.

**Obstáculos:** vallas para saltar, vigas para pasar por debajo, muros con un hueco, barrida, péndulos y empujadores.

**Puntos:** cada maniobra vale entre 100 y 300. Si es distinta de la anterior, sube la cadena, que multiplica hasta ×5. Que dos rivales choquen cerca de ti suma 300, y la meta suma por oleada y por tiempo. Al caer pierdes la cadena y lo sumado en ese intento. Cada cinco oleadas recuperas una vida. El récord se guarda en `user://tackle_run.cfg`.

En el nodo `TackleRun` se ajustan las vidas, la oleada inicial, las pausas y la cámara lenta al caer. Las oleadas y los tipos de rival están en [wave_catalog.gd](scripts/tackle_run/wave_catalog.gd), el valor de cada maniobra en [technique.gd](scripts/tackle_run/technique.gd), las decisiones de los rivales en [tackler_brain.gd](scripts/tackle_run/tackler_brain.gd) y las reglas en [tackle_run.gd](scripts/tackle_run/tackle_run.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_tackle_run.gd`.

## Movimiento tumbado

Pulsa **Z** una vez para tumbarte y otra vez para levantarte. Al soltar la tecla conservas la postura. Si el techo es bajo, el personaje se agacha o permanece tumbado según el espacio disponible.

Mueve el mouse para girar sobre un costado o quedar boca arriba. **WASD** desplaza al personaje en relación con la vista sin cambiar su postura. Con **S** puedes retroceder sobre la espalda. **Z en el aire** y **Espacio + Z** siguen lanzando la zambullida. Al aterrizar puedes levantarte con **Z** o **Espacio**.

Al tumbarte con **Z** desde el suelo, el personaje retrasa un pie, apoya las rodillas y las manos y extiende las piernas: **0,75 s** de pie y **0,55 s** desde agachado. Durante ese gesto no se arrastra, pero **Z + Espacio** sigue lanzando la zambullida. Ajusta los tiempos en `Prone Get Down Duration` y `Prone Get Down Crouch Duration`.

Tumbado, **Espacio** levanta de un salto: el personaje empuja con los brazos, recoge las dos piernas bajo el cuerpo y cae de pie en **0,5 s** (`Prone Spring Up Duration`). Cuesta lo mismo que un salto (4 de estamina) y el cuerpo no gana altura, porque el salto es solo el gesto. Sin estamina, o si no hay espacio para estar de pie, Espacio se levanta con el gesto normal. También funciona tras una zambullida. **Z + Espacio** sigue lanzando la zambullida.

Al levantarte con **Z**, el personaje se apoya en las manos, pone las rodillas en el suelo, adelanta el pie izquierdo y se incorpora. Si mantienes **C**, o si no hay espacio para estar de pie, termina agachado. Mientras dura el gesto no puedes moverte ni hacer acciones: **0,9 s** de pie y **0,7 s** agachado. Ajusta los tiempos en `Prone Get Up Duration` y `Prone Get Up Crouch Duration` del Player. Para regenerar las animaciones usa `godot --headless --script tools/build_character_poses.gd -- --get-up-only`. Prueba: `godot --headless --fixed-fps 60 --script tools/test_prone_get_up.gd` (cubre ambos sentidos).

## Rodada en carrera

Corre con **Shift** y pulsa **C** al superar la velocidad de marcha: el personaje rueda hacia donde iba, también de frente y en diagonal. De lado rueda de costado, con el pecho al frente. Está disponible desde el principio, sin Acrobacias. El impulso comienza a **5,72 m/s** y el giro dura **0,60 s**. En suelo plano, si mantienes la carrera, recorres unos **3,15 m**. En el inspector se ajustan `Sprint Roll Speed` y `Sprint Roll Duration`.

Suelta C para levantarte al terminar o mantenla para seguir agachado. Cada giro consume la misma estamina que una esquiva (8 de base). Si no alcanza, el personaje se agacha. Desde reposo, **Shift + C + dirección** conserva la rodada normal de 0,80 s.

## Deslizamiento y barrida

Correr ya no desliza: solo se llega al slide desde un **bunny hop**. Encadena un salto a tiempo y pulsa **C** al tocar el suelo, o mantenla desde el aire. El slide se lleva la velocidad de la cadena y la gasta: al terminar no queda impulso de bunny hop.

**Barrida.** Durante el slide, el **clic izquierdo** (sin arma de fuego en la mano) o **V** lanza una pierna a ras de suelo.

- Hay **un intento por slide** y la pierna solo hiere durante 0,3 s, 1,1 m por delante. No busca a nadie: hay que medir cuándo llegas.
- Cuanto más rápido vienes, más equilibrio quita: de 80 a 125. A buena velocidad derriba.
- Se esquiva **saltando** y se para con la **guardia baja** (C + clic derecho). Si te la paran, te frena en seco.
- Cuesta 10 de estamina.

Está en [slide_kick.gd](scripts/player/melee/slide_kick.gd) y su pose, en [slide_kick_pose.gd](scripts/player/animation/slide_kick_pose.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_slide.gd`.

## Esquivas con Espacio

En el suelo, mantén **A**, **D**, **S** o cualquier diagonal (**W + A**, **W + D**, **S + A**, **S + D**) y da un toque corto de **Espacio** (hasta 0,15 s). Las diagonales tienen animación propia. Si mantienes Espacio más tiempo, saltas en esa dirección, y un bunny hop a tiempo en **W + A** o **W + D** sigue siendo un salto. Funciona con y sin Shift. La esquiva comparte animación, impulso, estamina y recuperación en todas las direcciones. Puedes anticipar la siguiente durante los últimos 0,18 s de la anterior.

La esquiva hacia delante es **Shift + W + toque de Espacio**: mismo saltito, distancia (3,6 m), duración (0,35 s), estamina, recuperación y anticipación que las demás, con su propia animación (`dodge_forward`). Sin **Shift**, **W + toque de Espacio** es el salto hacia delante. Tocar dos veces una dirección no hace nada. El antiguo dash recto de 25 m/s no tiene tecla; `start_dash()` se conserva para pruebas. Para regenerar las animaciones de esquiva: `godot --headless --script tools/build_character_poses.gd -- --dodge-only`.

La velocidad de la esquiva sigue una curva: sale con un empujón de unos 9 m/s, llega a unos 13 y baja hasta la velocidad de marcha que pidas al terminar, o casi cero si no pides ninguna. La distancia no cambia. Ajústala con `Dodge Distance` y `Dodge Duration`.

**Esquiva para arrancar el sprint.** Con **Shift + W**, un toque de **Espacio** esquiva hacia delante y sale a **8 m/s** en vez de 5. Si pulsas Espacio justo al aterrizar, enlaza con el bunny hop y sigue acelerando. Con toques perfectos se llega a 12,5 m/s en alrededor de 1,5 s; antes eran unos 2,5 s. El impulso (`Sprint Dodge Boost`, 3 m/s) no se acumula al repetir la esquiva y se pierde si no saltas a tiempo. Para saltar corriendo, mantén Espacio más de 0,15 s. Junto a un muro, el toque sigue siendo el salto que inicia la carrera por la pared.

**Esquiva corta al bloquear o apuntar.** Con el **clic derecho** mantenido, mantén **W**, **A**, **D**, **S** o cualquier diagonal (**W + A**, **W + D**, **S + A**, **S + D**) y da un toque de **Espacio** para dar un paso de **1,30 m en 0,26 s** a ras del suelo. Los puños y las armas conservan el bloqueo sin reiniciar la ventana de desvío. La pistola y el rifle mantienen la mira y el zoom. El paso cuesta **4** de estamina, la mitad que la esquiva normal, y comparte su recuperación. Puedes ajustarlo en `Defensive Step Stamina Cost`, `Defensive Step Distance` y `Defensive Step Duration`.

Mantén Espacio más tiempo para cargar el salto. El salto hacia adelante, las diagonales y los controles aéreos conservan su comportamiento. El inspector permite ajustar el umbral compartido en `Sprint Jump Tap Max Time`.

El salto sale al soltar Espacio. Si al cargar pasas la orilla, sueltas hasta 0,12 s después y todavía saltas (`Jump Coyote Time`). Mientras cargas en una orilla, el borde no te empuja al vacío. Prueba: `godot --headless --fixed-fps 60 --script tools/test_edge_jump.gd`.

## Desplazamiento por cornisas

**Con equipo se sube más despacio.** Trepar cornisas, saltar a cajas, moverse colgado, la escalera de mano y recogerse por la cuerda tardan 1,2 veces más, y un 3 % extra por kg, hasta 1,8. Menos de 0,5 kg no cuenta, y lo que se lleva en brazos sí. Se ajusta en `Equipped Climb Time`, `Climb Time Per Kg` y `Climb Time Max` del Player.

Pulsa **E** en el aire frente al borde. Una vez colgado, mantén **A** o **D** para moverte de lado. Suelta la dirección para quedar colgado, pulsa **E** para subir desde el nuevo punto o **S** para soltarte. El personaje se detiene ante obstáculos y al terminar la cornisa. Puede pasar entre bloques contiguos a la misma altura.

**Rampas.** También se trepa por sus costados, desde el suelo o en el aire, mientras la cara de arriba se pueda andar (hasta 45°). Colgado, el cuerpo y las manos siguen la inclinación del borde. Prueba: `godot --headless --fixed-fps 60 --script tools/test_ramp_climb.gd`.

**Colgado con pistola.** Con la pistola en la mano (**1**), una mano se queda en el borde y la otra apunta; **0** la guarda y vuelve a las dos manos. Sirve en cornisas y vigas.

- El ratón gira el cuerpo colgando de esa mano: hasta 165° hacia el lado del arma y 80° hacia el otro. Las armas se disparan y recargan como siempre.
- De cara a la pared el arma cuelga junto a la cadera. Al apuntar o disparar, el personaje se aúpa 55 cm para asomarla sobre el borde, y queda más expuesto. El tiro sale cuando el cañón ya está arriba.
- De espaldas la cámara se arrima al hombro. **A** y **D** siguen la pantalla y el desplazamiento es un 30 % más lento. **E** sube y **S** suelta desde cualquier ángulo.

Las armas largas siguen usando las dos manos. Los ajustes están en [ledge_gun.gd](scripts/player/ledge_gun.gd) y [hang_pose.gd](scripts/player/animation/hang_pose.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_ledge_gun.gd`.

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

## Obstáculos que derriban

Pista estilo carrera de obstáculos. **Ya no está en el mapa de movimiento**; la [carrera de tackles](#carrera-de-tackles) usa sus obstáculos. Para ponerla en otra escena, añade un nodo con [knockdown_course.gd](scripts/obstacles/knockdown_course.gd). Los obstáculos se mueven solos:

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

## Gancho

El gancho va en una **cuerda** (1,6 kg) que se lleva en la mano secundaria. Recógela del suelo con **F**, elígela con la **rueda hacia arriba** o desde el menú de **Tab**, mantén **F** para cargar la fuerza y suéltala para lanzar. Al cargar, la cámara se acerca, caminas más despacio y bajo la mira sale el **medidor de fuerza**, con la altura a la que llegaría el gancho con esa inclinación.

El juego no elige el blanco ni avisa de si vas a acertar: el gancho sale hacia la mira, cae en arco y puede fallar. Si se queda corto, pasa de lado o da en una pared lisa, rebota y tarda un momento en volver a la mano.

| Control | Acción |
| --- | --- |
| F mantenida | Cargar la fuerza: 1,2 s hasta el tope. Al soltarla sale el gancho. |
| Clic derecho | Dejar de apuntar sin lanzar. |
| F, ya clavado | Mantenida, subes por la cuerda. |
| WASD | Balancearte. Empuja a favor del vaivén para ganar altura. |
| C | Dar más cuerda y bajar. En el suelo, soltar el gancho. |
| Espacio | Soltarte con un impulso hacia arriba. Conservas la velocidad del balanceo. |
| E | Agarrarte a un borde que tengas delante. |

- **Subir a un sitio alto:** apunta por encima del borde y lanza con fuerza para que el gancho caiga detrás. La cuerda queda sobre el borde y lo trae hasta él. Vuelve a mantener **F** para subir; al llegar arriba te agarras y subes.
- **Dónde agarra:** en bordes, travesaños y techos por encima de tus manos. También si da en la pared a menos de 25 cm del borde. No en paredes lisas, personajes ni objetos sueltos.
- **Cuerda:** 22 m. Si se acaba en el aire, el gancho se frena y cae.
- **Impulso:** lanzar corriendo suma tu velocidad.
- **Desde el suelo** la cuerda corre libre: puedes clavarlo, tomar carrera y saltar al vacío.
- **Estamina:** 6 por lanzarlo, aunque falle, y 8 por segundo al subir; colgar no cuesta. Parkour y Fuerza lo abaratan.
- **Con qué se lleva:** con los puños, la pistola o un arma de una mano. Un arma de dos manos la guarda en la cadera, y elegir la cuerda guarda el arma.
- Guardar o soltar la cuerda recoge el gancho.
- Al colgarte, las dos manos van a la cuerda: el arma se guarda y vuelve al soltarte. Un derribo o perder la postura te hacen caer.
- La cuerda no rodea esquinas.

La zona de práctica está al este del mapa, pasada la escalera de escalones: una torre de 6 m, un hueco que se cruza colgado de un travesaño y un mirador de 12 m.

En el mapa de movimiento hay una cuerda al final de la fila de equipo del inicio y otra a la entrada de la zona de práctica. En las arenas y en la carrera de tackles no aparece; para llevarla en otra escena, añade `rope` a *Starting Items* del Player. Los costos están en su grupo **Gancho**. La fuerza (`MIN_SPEED`, `MAX_THROW`, `CHARGE_TIME`), la cuerda y el vuelo están en [swing_hook.gd](scripts/player/swing_hook.gd), la pose y la cuerda en [hook_pose.gd](scripts/player/animation/hook_pose.gd) y la zona en [hook_course.gd](scripts/obstacles/hook_course.gd). Prueba: `godot --headless --fixed-fps 60 --script tools/test_hook.gd`; con nombres al final (`-- item map`) corre solo esas partes.

## Registro de avances

### 30 de diciembre de 2026 — Equipos, banderas, sigilo y personajes

- **Arena en equipos** y **Capturar la bandera:** dos modos nuevos en el menú, que pasa a dos columnas. Ver *Arena en equipos*.
- **Bots y NPC:** el bot aprende de sus rivales y manda; el NPC pelea con su equipo y obedece. Ver *Lo que aprende un bot*.
- **Sigilo:** ruido, distracciones, reconocimiento gradual con aviso en pantalla y una mejora nueva. Ver *Sigilo*.
- **Personajes:** personas en lugar del maniquí, con ropa, peinado, color y tono de piel a elegir; sexo y perfil de progreso. Ver *Personajes*.
- **Zurdos:** la guardia, la cámara y el equipo colgado ya salen reflejados; antes se quedaban como los de un diestro.
- **RTS:** valoración con medidas. Ver *¿Un modo RTS?*.

```bash
godot --headless --fixed-fps 60 --script tools/test_teams.gd
godot --headless --fixed-fps 60 --script tools/test_stealth.gd
godot --headless --fixed-fps 60 --script tools/test_character_look.gd
```

### 30 de diciembre de 2026 — Riel cargado y salto alto del ogro

- **Riel:** más grande y largo (1,7 m), y hay que cargarlo antes de disparar. Ver *Arena de armas*.
- **Ogro:** salta hasta 5 m manteniendo Espacio. Ver *Modo ogro*.

```bash
godot --headless --fixed-fps 60 --script tools/test_new_weapons.gd
godot --headless --fixed-fps 60 --script tools/test_ogre.gd -- salto
```

### 29 de diciembre de 2026 — Personajes, progresión de combate, barrida y juggernaut

- **Personajes:** skins, cuerpo, mano y arma favoritas, y comportamiento de cada bot. Ver *Personajes*.
- **Progresión de combate:** ramas de cuerpo a cuerpo, armas de fuego y armaduras. Ver *Progresión en las arenas*.
- **Correr y C rueda**, en cualquier dirección; el slide sale solo del bunny hop. Ver *Rodada en carrera*.
- **Barrida** desde el slide. Ver *Deslizamiento y barrida*.
- **Ogro:** agarra y lanza a sus rivales con R, y con armas de fuego es un juggernaut. Ver *Modo ogro*.
- **Rendimiento:** cada objeto del suelo se dibuja como una sola malla ([model_bake.gd](scripts/inventory/model_bake.gd)) en vez de caja a caja. En la Ciudadela con ocho bots se pasa de 4.500 a 2.600 dibujos por cuadro.

```bash
godot --headless --fixed-fps 60 --script tools/test_character_look.gd
godot --headless --fixed-fps 60 --script tools/test_slide.gd
```

### 29 de diciembre de 2026 — Súper dash, armas nuevas, armadura por piezas y modo ogro

- **Súper dash:** poder nuevo de la mano secundaria. Ver *Habilidades de movimiento*.
- **Armas nuevas:** arco, ballesta, dos carabinas y bastón; el subfusil cabe en una mano. Ver *Arco, ballesta, carabinas y bastón*.
- **Espada de dos manos, luma, cuchilla y vibrokatana.** Ver *Armas en el suelo*.
- **Escudo antidisturbios:** transparente, alto y ligero. Ver *Escudo antidisturbios*.
- **Munición por tipo de arma:** en el mapa de movimiento se gasta del inventario, y en las arenas cada caja trae la de un tipo. Ver *Munición por tipo de arma*.
- **Armas iguales por pares:** pistolas, katanas, dagas, cuchillas, mazas y lumas. Ver *Dos manos y acceso rápido*.
- **Golpes lanzados** desde la esquiva, el Súper dash y el bunny hop. Ver *Golpes lanzados*.
- **Botín:** quien cae en una arena deja todo su inventario. Ver *Armas en el suelo*.
- **Armadura por piezas** para cabeza, torso, brazos y piernas. Ver *Armadura por piezas*.
- **Modo ogro**, con su propia forma de andar, girar, pegar y tambalearse, y todos los demás en un bando contra él. Ver *Modo ogro*.
- **Rampas:** no se podía trepar por el costado de las de más de 20°, como la de acceso del circuito alto. Ver *Rampas* en el agarre de bordes.
- **Lanzar** el arma o la granada tiene su gesto. Ver *Prueba de armas*.
- **Tumbado** se puede abrir el inventario y pasar a agachado.

```bash
godot --headless --fixed-fps 60 --script tools/test_new_weapons.gd
godot --headless --fixed-fps 60 --script tools/test_arsenal.gd
godot --headless --fixed-fps 60 --script tools/test_momentum.gd
godot --headless --fixed-fps 60 --script tools/test_armor.gd
godot --headless --fixed-fps 60 --script tools/test_ogre.gd
```

### 28 de diciembre de 2026 — Mapas con varios pisos y Último en pie

- **Pagoda, Barranco y Ciudadela:** tres mapas con hasta cuatro alturas, puentes y tejados. Los bots también se dejan caer de un piso a otro y se frenan ante un precipicio. Ver *Arena configurable*.
- **Último en pie:** modo nuevo del menú, con una sola vida y una zona que se cierra. Ver *Último en pie*.
- **Esquivar contra una valla** cuesta equilibrio, como corriendo o con bunny hop, y ya no postura. Ver *Tropiezo*.

```bash
godot --headless --fixed-fps 60 --script tools/test_last_standing.gd
godot --headless --fixed-fps 60 --script tools/test_stumble.gd
```

### 28 de diciembre de 2026 — Minigun a la cadera y recarga del redentor

- **Minigun:** se lleva colgando a la altura de la cadera, pesa 28 kg en vez de 12 y no deja correr. Ver *Armas pesadas*.
- **Recoger con F:** lo que se guarda o se empuña ya no tiene límite de peso; los 15 kg solo cuentan para cargar cosas en brazos.
- **Redentor:** se recarga metiendo el misil por detrás del tubo.

```bash
godot --headless --fixed-fps 60 --script tools/test_stealth_heavy.gd
```

### 27 de diciembre de 2026 — Recarga y cosas tiradas con el inventario realista

- **Recarga:** con el inventario realista, todas las armas de fuego tienen cargador y se recargan con la munición recogida, también las de los bots. Ver *Arena configurable*.
- **En el suelo:** las armas y el equipo ya no flotan en ese modo; están tirados.

```bash
godot --headless --fixed-fps 60 --script tools/test_arena_rules.gd -- cargadores
```

### 27 de diciembre de 2026 — Dirección del daño, postura rota y mano dominante

- **Dirección del daño:** un arco alrededor de la mira señala de dónde vino. Ver *De dónde viene el daño*.
- **Postura rota:** tiene animación propia, también en los bots. Ver *Postura y equilibrio*.
- **Mano dominante:** **Q** ya no cambia las armas de mano, solo la cámara y la orientación. Ver *Dos manos y acceso rápido*.
- **Daga:** de frente en la mano dominante e invertida en la secundaria.

```bash
godot --headless --fixed-fps 60 --script tools/test_hurt_feedback.gd
```

### 27 de diciembre de 2026 — Arena configurable, escudo de energía y bots con poderes

- **Arena configurable:** el menú tiene una sola arena y sus reglas se eligen antes de jugar, con cinco combinaciones hechas y un **inventario realista** donde todo pesa. Ver *Arena configurable*.
- **Escudo de energía:** poder nuevo, que cubre como el escudo y gasta concentración. Ver *Progresión en las arenas*.
- **Relámpago:** ahora aturde.
- **Poderes sin objetivo:** se pueden usar aunque no haya nadie en la mira.
- **Bots:** compran y usan poderes, saltan, encadenan vueltas, agarran, empujan y atacan por la espalda. Ver *Cómo pelean los bots*.

```bash
godot --headless --fixed-fps 60 --script tools/test_arena_rules.gd
godot --headless --fixed-fps 60 --script tools/test_bot_powers.gd
godot --headless --fixed-fps 60 --script tools/test_abilities.gd -- barrera
```

### 27 de diciembre de 2026 — Media espada, agarre desde la guardia y arma al costado

El montante y la alabarda bloquean a **media espada**. Desde la guardia se patea (**V**), se empuja (**F**) y se agarra y lanza (**R**). De pie, andando o corriendo, el arma cuerpo a cuerpo de una mano va al costado, con la hoja larga inclinada hacia delante; corriendo, el brazo se abre y se mece desde el hombro. Tras golpear o cubrirte, sigue al frente 1,5 s antes de bajar. La pistola baja al costado solo al correr. La esquiva hacia delante ya no sacude el brazo. Con equipo se trepa más despacio y con armas pesadas no se bloquean balas. Ver *Desde la guardia* y *Desplazamiento por cornisas*.

### 27 de diciembre de 2026 — Gancho de balanceo

- **Cuerda con gancho:** objeto nuevo para la mano secundaria. **F** carga la fuerza al mantenerla y lanza al soltarla, en arco y con posibilidad de fallar, para subir a sitios altos o balancearse. Ver *Gancho*.
- **Mapa de movimiento:** zona de práctica nueva al este.

### 27 de diciembre de 2026 — Armas pesadas, daga en la secundaria y sigilo

- **Giro lento** con montante, alabarda, redentor, minigun y escudo. Ver *Armas pesadas*.
- **Escudo:** cuesta más romperle la postura, gasta mucha más estamina y deja atacar sin bajarlo.
- **Daga y maza en la secundaria:** atacan solo con **F**, también bloqueando.
- **Sigilo:** **R** por la espalda. Ver *Sigilo*.
- **Mapa de movimiento:** las armas pesadas solo se llevan en las manos. Armas nuevas: **minigun** y **redentor**; el lanzacohetes es ahora un **lanzagranadas**.

### 27 de diciembre de 2026 — Ataques de salto según el arma

- **Alabarda y maza** también tienen la caída del montante, cada una con su peso.
- **Katana y daga** tienen una voltereta por encima del rival, con un corte al pasar. Ver *Ataques de salto*.

### 26 de diciembre de 2026 — Caída del montante

- **Ataque nuevo:** salto cargado hacia adelante y **W + clic** en el aire. Ver *Ataques de salto*.

### 26 de diciembre de 2026 — Curación mantenida, aura en la mano y golpes aéreos

- **Curación:** ya no es instantánea. Se mantiene **F** y la concentración se va convirtiendo en vida. Ver *Progresión en las arenas*.
- **Aura:** la mano secundaria muestra el poder elegido.
- **Golpes aéreos** con puños, armas y escudo, no solo con la patada. Ver *Golpes aéreos*. Prueba: [test_air_strikes.gd](tools/test_air_strikes.gd).

### 26 de diciembre de 2026 — Montante, alabarda y maza

- **Armas nuevas:** la vara larga es ahora un **montante**, la corta una **maza** de una mano y el mazo una **alabarda**, en todos los mapas.
- **Alcance efectivo** y **un solo rival por ataque**. Ver *Ataques direccionales*.
- **Empuje** también en el bunny hop, y **chocar** en pleno bunny hop quita equilibrio además de postura.
- **Arenas:** todos parten más lentos y con menos vida y estamina. Ver *Progresión en las arenas*.
- **Mapa de movimiento:** sin la pista de obstáculos móviles ni el pasillo de paredes que empujan.


### 26 de diciembre de 2026 — Espalda, cámara al cubrirse y Superreflejo

- **Por la espalda** los golpes, las balas y lo lanzado hacen más daño, sobre todo a quien lleva el escudo en la mano. Vale también para los bots. Ver *Por la espalda*.
- **Cámara:** cubrirse la acerca igual que apuntar.
- **Superreflejo:** habilidad nueva que desvía balas y proyectiles con la guardia alta. Ver *Progresión en las arenas*.

Pruebas: [test_shield.gd](tools/test_shield.gd) y [test_abilities.gd](tools/test_abilities.gd) (sección `reflejo`).

### 26 de diciembre de 2026 — Progresión en las arenas

Al caer, derribos − caídas da puntos para mejorar Fuerza, Resistencia, Velocidad y Agilidad, y para comprar habilidades, incluidas Curación y Telequinesis. Los bots también mejoran. Ver *Progresión en las arenas*.

- **Atributos:** Fuerza sube el daño y el empuje de los golpes y compensa el doble la carga de las armas pesadas; Resistencia abarata todas las acciones; Atleticismo sube el tope del sprint, y Agilidad acelera el arranque, los giros y la salida de las esquivas. A nivel 0 todo queda como estaba.
- **Teclas:** las habilidades se eligen en la mano secundaria con la rueda hacia arriba, como la telequinesis, y **F** las lanza.
- **Arena de armas:** la telequinesis se ve en la lista de abajo a la derecha y marca a quién levantaría, como en el patio.
- **Correcciones:** en las arenas, quien cae con muchas heridas ya no despierta antes de reaparecer, quien recibe el golpe de gracia mientras se levanta vuelve al suelo, en vez de quedarse inconsciente y de pie, y si lanzas a alguien contra otro y ese otro cae, el derribo se te cuenta. También cuenta echar a alguien fuera del mapa.

Pruebas: [test_progression.gd](tools/test_progression.gd), [test_abilities.gd](tools/test_abilities.gd) y [test_stats.gd](tools/test_stats.gd).

### 26 de diciembre de 2026 — Las armas rebotan en la guardia

Bloqueada, el arma seguía su arco a través del defensor; desviada, saltaba hasta 2 m en un cuadro. Ahora rebota en el punto de contacto, como en una pared, sin cambiar la recuperación ni el aturdimiento. La fuerza del rebote al desviar es `PARRY_BOUNCE`, en [melee_controller.gd](scripts/player/melee/melee_controller.gd). Prueba: [test_weapons.gd](tools/test_weapons.gd).

### 27 de diciembre de 2026 — Parry, desvío, bloqueo por dirección y F para golpear

El toque de guardia es ahora el **parry**, que castiga más, y el clic de ataque mientras se bloquea es el **desvío**, que con **A** o **D** rodea al rival hacia su espalda. Bloqueando ya no se ataca. La guardia se mueve hacia donde viene el golpe. Sin nada que recoger ni usar, **F** da un puñetazo con la mano libre o empuja con el arma. Ver *Parry y desvío*. Reemplaza al desvío con clic del día anterior. Pruebas: [test_melee.gd](tools/test_melee.gd).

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
