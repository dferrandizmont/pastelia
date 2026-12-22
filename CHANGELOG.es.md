[English](CHANGELOG.md) · **Español**

# Registro de cambios

## 1.4.1 · 2026-12-22

### Arreglado

- En el detalle, el botón de aplicar el fondo (o de guardarlo en Fotos) queda siempre a la vista debajo de las opciones. En los móviles más estrechos solo asomaba el borde hasta desplazar la tarjeta. Para hacer sitio, «Volver al anterior» es ahora un icono junto a «Conservar estos colores».
- Con un estilo oculto, la galería mantiene juntos el filtro y «Sorpréndeme» («Sin 1 estilo») en vez de ponerlos uno encima del otro y tapar más fondo.
- El texto de «Estilos que no quiero ver» aclara que tus favoritos siguen rotando, aunque sean de un estilo oculto. En iPhone ya no menciona la rotación, que solo existe en Android.
- «Volver al anterior» se anuncia a los lectores de pantalla como un botón atenuado mientras no hay nada a lo que volver.
- Al generar los fondos de la rotación en Android, la interfaz tiene más margen para responder.

## 1.4.0 · 2026-12-18

### Añadido

- Tres estilos nuevos: Cantos (piedras de cerámica suaves, con volumen), Prisma (cristal acanalado sobre color suave) y Terrazo (piedra pulida con esquirlas minerales). Quince estilos en total, cada uno con sus destacados.
- «Ver todos» junto a la tira de estilos del detalle: una cuadrícula con todos los estilos dibujados con tus colores y tu semilla. Toca uno para volver al fondo con ese estilo; si la cierras sin elegir, no cambia nada.
- «Volver al original» en la pestaña Retocar: recupera el fondo exactamente como estaba al abrirlo (estilo, versión, colores y ajustes), por mucho que lo hayas cambiado después.
- En la galería, los cuadros de color son ahora un acceso directo a «Tus colores» para el fondo que ves. Si lo cierras sin confirmar, la galería se queda donde estaba.
- La galería recuerda dónde dejaste cada filtro. Al volver a un estilo o a un color encuentra su sitio, no el primer fondo, y «Volver al principio» en el panel de filtros te lleva a los destacados.
- «Estilos que no quiero ver» en el filtro de la galería, bajo «Todos los estilos»: desmarca los estilos que prefieres no ver (por ejemplo «todos menos Terrazo»). Quedan fuera de la galería mezclada, de «Sorpréndeme» y de la rotación Sorpresa de Android; siempre queda un estilo activo. «Ver todos» en el detalle sigue mostrando todos los estilos. La galería dice «Todos menos 2» en su filtro y guarda un sitio para ese filtro, aparte de «Todos».

### Arreglado

- La lupa del selector de colores de una foto muestra los colores reales de la foto, sin oscurecerlos con su sombra.
- Los cuadros de color de la cabecera del detalle coinciden con los colores que elegiste en «Tus colores» (tres colores, tres cuadros), sin un cuarto derivado de ellos.
- Los botones de texto («Empezar», «Abrir», «Sorpréndeme», «Volver al anterior»…) anuncian su nombre como un solo botón a los lectores de pantalla.
- Dos toques rápidos en «Otra versión» siempre hacen dos versiones, aunque la primera aún se esté dibujando.
- En la tarjeta de la galería, con texto muy grande el nombre del estilo (por ejemplo «Composición») ya no se parte por la mitad: «Abrir» pasa debajo del nombre cuando no caben juntos.

## 1.3.0 · 2026-12-14

- Rotación muestra los últimos fondos que ha puesto el móvil (hasta seis, el más reciente primero). Toca uno para abrirlo y guardarlo en favoritos, retocarlo o ponerlo. Un corazón marca los que ya tienes guardados.
- El botón de generar de Rotación se ajusta a tu origen: fondos nuevos con Sorpresa, renovar las versiones extra con uno o dos favoritos y, con tres o más, una explicación y un acceso a tus favoritos, porque saldrían los mismos.
- «Conservar estos colores» junto a «Otra versión» en el detalle: con él activado, otra versión cambia solo la composición y mantiene los colores, también en los fondos de la galería.
- Desde una foto ya puedes elegir hasta 4 colores de una vez, entre los principales de la foto o donde toques, y usarlos como tu paleta.
- La rotación de Android mantiene un fondo visible al guardar el primer favorito o quitar el último.
- Rotación indica cuándo el fondo animado está solo en Inicio o solo en Bloqueo (Android 14 o posterior).
- El archivo de la copia de favoritos se nombra en el idioma de la app (por ejemplo, pastelia-favoritos-2026-12-14.json).
- Después de poner el fondo animado, el icono de Pastelia vuelve a abrir la app y no la vista previa de fondos del sistema (pasaba en OxygenOS).
- La pista RGB bajo el código de color muestra el color actual, y en Ajustes «favoritos» va en minúscula.
- Dos toques rápidos en «Otra versión» ya no desmarcan «Conservar estos colores»: «Volver al anterior» mantiene su sitio, atenuado hasta que haya algo a lo que volver.
- Salir del selector de colores de una foto con colores sin usar pregunta antes de descartarlos.

## 1.2.2 · 2026-12-11

- Al subir el número de fondos de la rotación, la barra cuenta el total (por ejemplo, 15 de 20) y se conservan los fondos ya hechos aunque cambies el número mientras se generan.
- En iPhone, los botones de filtro y «Sorpréndeme» de la galería ya no parten palabras cuando el filtro tiene un nombre largo (en Android llegó con la 1.1.0).

## 1.2.1 · 2026-12-11

- Rotación: elige cuántos fondos se generan (de 5 a 50) y genera una tanda nueva cuando te canses de los actuales.
- Una barra muestra cuántos fondos lleva y cuántos faltan mientras se generan.
- La rotación también está en Ajustes, y al guardar tu primer favorito la app te avisa de que puedes rotarlos.

## 1.2.0 · 2026-12-10

- En Android, activa desde Favoritos un fondo animado que cambia al desbloquear o cada día, con tus favoritos o con Sorpresa.

## 1.1.1 · 2026-12-10

- El enlace de donaciones de Ajustes (Android) ahora abre Buy Me a Coffee.

## 1.1.0 · 2026-12-09

- Guarda una copia de tus Favoritos en un archivo y recupérala en otro dispositivo, también entre Android e iPhone (Ajustes › Favoritos y recetas). Al importar se avisa de cuántos se añaden y cuántos ya estaban.
- Copia la receta de un fondo (estilo, versión, paleta y retoques) y ábrela en otro dispositivo o guárdala en una nota. La app nunca lee el portapapeles por su cuenta.
- «Volver al anterior» deshace la última «Otra versión», con su paleta y «Tus colores».
- La vista previa del detalle muestra el reloj y los iconos claros u oscuros para comprobar que se leen.
- «Tus colores»: el cuentagotas tiene lupa y muestras de la foto que se recorren con TalkBack y VoiceOver, y avisa si la foto solo está en iCloud.
- Destacados nuevos de Composición.
- «Valorar Pastelia» en Ajustes, y de vez en cuando la tienda pide una valoración (nunca en la bienvenida ni tras importar).
- Galería y miniaturas más ligeras, y la imagen guardada tiene un nombre más corto.
- Accesibilidad: los favoritos parecidos se distinguen con el lector de pantalla y la tira de estilos se usa con teclado.

- Pide una reseña en Google Play y en la App Store, con la ventana del sistema y solo después de usar la app unos días.

## 1.0.0 · 2026-12-08

- Primera versión para iPhone (iOS 16 o posterior), en la App Store.
- «Usar» ya no se parte en las ideas de paleta, y «Sorpréndeme» y los nombres de la tira de estilos se leen enteros con texto grande.
- En el móvil la app se queda en vertical; en tablets el detalle muestra la tarjeta a un lado en horizontal.
- «Guardar imagen» guarda `pastelia-<código>.png` en el álbum Pastelia (Android).
- Un arrastre lento en la galería también cambia de fondo, y los botones de quitar de Favoritos nombran su fondo.
- El detalle vuelve tras un cambio de tema o de letra del sistema.
- «Otra versión» cambia al menos un pigmento del fondo, conserva los fondos claros de Composición y comprueba la vecindad de colores al comparar con Malla.
- En Favoritos, «Deshacer» solo restaura el último borrado si la lista sigue como quedó tras quitar el fondo.

## 0.2.0

2026-12-05

- Explora 12 estilos abstractos en una interfaz nueva. La galería a pantalla completa mezcla estilos desde la primera vuelta e intercala los fondos destacados.
- Crea una paleta con «Tus colores». Introduce de uno a cuatro colores por HEX o RGB, elígelos en la rueda o tómalos de una foto con el cuentagotas. Ajusta la versión pastel de cada color y explora paletas sugeridas.
- Las muestras de la galería y del detalle reflejan los pigmentos del fondo. La tira del detalle conserva la paleta y la semilla cuando comparas estilos.
- «Otra versión» combina una composición nueva con colores armónicos y conserva las paletas personalizadas.
- «Tus colores» recuerda tus colores de origen y su nivel de pastel mientras estás en el detalle. Confirmar sin cambios conserva el fondo.
- La galería recuerda el fondo y los filtros que estabas explorando. «Sorpréndeme» respeta el estilo y la familia de color que elegiste.
- Los favoritos compatibles siguen disponibles si el archivo también contiene recetas de una versión más reciente.
- La bienvenida presenta los 12 estilos y «Tus colores».

## 0.1.0 · 2026-12-04 (prueba interna)

- Icono nuevo: un móvil con una malla pastel sobre fondo lila.
- Ajustes: enlace a la política de privacidad.
- Primera versión en desarrollo: estilo «Malla» (mallas de degradado pastel generadas en el móvil), exportación a PNG a la resolución de la pantalla.
- Interfaz «Melocotón»: galería sin fin con filtros de estilo y color, detalle con retoque (suavidad, grano y cantidad), «Otra versión», aplicar en inicio, bloqueo o ambas (Android) o guardar en Fotos con instrucciones (iOS), favoritos con reordenar, ajustes (tema claro, oscuro o del sistema; español e inglés; Ko-fi) y bienvenida.
