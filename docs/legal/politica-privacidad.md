# Política de privacidad

*Última actualización: 2026-12-18 · Se aplica a Pastelia para Android e iOS (todas las versiones).*

Pastelia es una galería sin fin de fondos de pantalla pastel abstractos que se dibujan en tu dispositivo a partir de una semilla. Es gratuita y funciona por completo en tu dispositivo. Su código fuente está publicado con licencia GPL-3.0 en [github.com/dferrandizmont/pastelia](https://github.com/dferrandizmont/pastelia).

El responsable de los datos que se describen aquí es Daniel Mont Ferrandiz (DanielMF), España. Contacto: pastelia@mainshai.com.

## Qué hace la app con tus datos

| Datos | Para qué | Adónde van |
| --- | --- | --- |
| Favoritos | Recordar los fondos que marcas con el corazón y en qué orden los quieres | Cada favorito se guarda como una «receta» (un código corto que describe cómo dibujar el fondo, no una imagen) junto con la fecha en que lo añadiste. Si el fondo lo hiciste con tus propios colores, la receta incluye esos colores. Se guardan en un archivo en el almacenamiento privado de la app en tu dispositivo (ninguna otra app puede leerlo). Si el archivo se daña, la app empieza una lista nueva y conserva el original en ese mismo almacenamiento privado. Nunca se envían. |
| Ajustes | Recordar cómo quieres la app: tema, idioma, si ya viste la bienvenida y las preferencias de dos funciones que aún no están activas (el cambio automático del fondo y los colores del sistema); en Android, también el último fondo que aplicaste (su receta) y si fue en la pantalla de inicio, en la de bloqueo o en las dos | Se guardan en otro archivo en el almacenamiento privado de la app. Nunca se envían. |
| Miniaturas | Que la galería vaya fluida sin volver a dibujar cada fondo | Se guardan como imágenes en la caché de la app, con un tope de 64 MiB; la app borra las más antiguas y el sistema puede vaciar la caché cuando quiera. Solo contienen fondos dibujados por la app. Nunca se envían ni entran en copias de seguridad de la app. |
| Imagen que guardas | Tener el fondo como foto en tu dispositivo | Al tocar «Guardar imagen» (o «Guardar en Fotos» en iOS), la app dibuja el fondo a la resolución de tu pantalla y lo añade a tu galería: en Android, a la carpeta *Imágenes*; en iOS, a Fotos. Desde ahí es una foto más de tu dispositivo: la ven tu galería y las apps a las que hayas dado acceso a tus fotos, y si usas un servicio de copia de fotos, lo copia según tus ajustes y sus condiciones. La imagen solo contiene el fondo dibujado, sin marcas ni datos tuyos. |
| Fondo de pantalla (Android) | Poner el fondo en la pantalla de inicio, en la de bloqueo o en las dos | La app dibuja el fondo en un archivo temporal, se lo entrega a Android, que lo guarda y lo gestiona como cualquier otro fondo de pantalla, y después borra el archivo temporal. |
| Foto de la que sacas un color | Tomar colores de una foto tuya en «Tus colores» | Solo si usas el cuentagotas. Eliges la foto en el selector de fotos del sistema, que entrega a la app únicamente esa foto. La app recibe una copia temporal en su almacenamiento temporal privado (ninguna otra app puede leerla), la lee en tu dispositivo a tamaño reducido para que toques el color y borra la copia en cuanto la ha leído; mientras eliges el color, la foto solo está en la memoria de la app. La app no analiza qué aparece en la foto ni usa su fecha o su ubicación. De la foto solo se queda el color que eliges, que pasa a la receta del fondo. Si la app se cierra justo mientras recibe la foto, la copia puede quedarse en ese almacenamiento temporal privado: en Android, la app la busca y la borra la próxima vez que se abre; si no la encuentra, y en iOS, la borra el sistema cuando limpia los archivos temporales, o tú al borrar la caché o los datos de la app o al desinstalarla. Nunca se envía. |

En iOS no se puede poner un fondo de pantalla desde una app, así que Pastelia lo guarda en Fotos y te explica cómo ponerlo desde los Ajustes de iOS.

Para borrar los favoritos, quítalos desde la pantalla *Favoritos*. También puedes borrar los datos de la app desde los ajustes de Android; desinstalar la app borra todo lo que guarda en su almacenamiento privado y en su caché. En iOS, las copias de seguridad del dispositivo que ya hayas hecho con iCloud o con tu ordenador conservan los archivos de favoritos y de ajustes hasta que borres esas copias (ver *Copias de seguridad y cambio de dispositivo*). Las imágenes que guardaste en tu galería o en Fotos son tuyas y se quedan ahí hasta que las borres tú.

## Permisos

- **Android:** solo pide el permiso de poner el fondo de pantalla (`SET_WALLPAPER`). Es un permiso normal que Android concede al instalar, sin preguntarte. Para guardar imágenes en tu galería no necesita ningún permiso. Para elegir una foto en «Tus colores» usa el selector de fotos de Android, que tampoco necesita permiso: solo te deja elegir y entrega a la app la foto que eliges. Si la foto que eliges está en la nube, quien la descarga es el selector del sistema, no la app.
- **iOS:** la primera vez que guardas un fondo, iOS te pide permiso para que Pastelia *añada* fotos a tu fototeca. Es un permiso solo para añadir: la app no puede ver, leer ni borrar tus fotos. Puedes quitarlo cuando quieras en los Ajustes de iOS; entonces la app no podrá guardar fondos en Fotos. Para elegir una foto en «Tus colores» usa el selector de fotos de iOS, que no pide permiso y solo da a la app la foto que eliges; la app no puede ver el resto de tu fototeca. Si la foto que eliges está en la nube, quien la descarga es el selector del sistema, no la app.

## Lo que la app no hace

- No tiene cuentas, ni anuncios, ni compras, ni analítica, ni rastreadores, ni informes de fallos, ni bibliotecas de terceros que recojan datos.
- En Android no declara el permiso `INTERNET`, así que la app no tiene acceso a la red. En iOS no tiene código que se conecte a internet: todo se dibuja en tu dispositivo.
- No lee tus fotos, salvo la que eliges tú para sacar un color, ni tus contactos, tu ubicación ni ningún otro dato de tu dispositivo.
- No comparte datos con nadie.

## Copias de seguridad y cambio de dispositivo

- **Android:** la app pide a Android que excluya todos sus datos de la copia de seguridad en la nube. Solo permite que los archivos de favoritos y de ajustes pasen a un dispositivo nuevo en una transferencia directa entre dispositivos (por cable o de móvil a móvil, cuando configuras uno nuevo). Esa transferencia la hace Android, sin pasar por la app ni por nosotros. La caché de miniaturas y la copia temporal de una foto nunca se copian.
- **iOS:** como los de cualquier app, los archivos de favoritos y de ajustes entran en las copias de seguridad del dispositivo que hagas con iCloud o con tu ordenador, si las tienes activadas. Las gestiona Apple según sus condiciones; nosotros no tenemos acceso a ellas. La caché de miniaturas y la copia temporal de una foto no entran.

## Enlaces

En *Ajustes › Acerca de* hay un enlace a esta política de privacidad, otro para apoyar el proyecto con una donación (solo en Android) y, en las versiones de la app que lo incluyan, otro al repositorio de su código fuente en GitHub. El de donaciones abre nuestra página en un servicio de donaciones externo: Buy Me a Coffee (https://buymeacoffee.com/danielmf.dev) o, en las versiones de la app anteriores al cambio de servicio, Ko-fi. Al tocarlos, el enlace se abre en otra app de tu dispositivo, normalmente tu navegador, y a partir de ahí se aplican las condiciones de esa web. La app no envía nada al abrirlos. *Licencias* muestra dentro de la app las licencias del software que usa, sin conectarse a nada.

## Donaciones

Donar es voluntario y no desbloquea nada en la app. Si donas, lo haces en la web del servicio de donaciones, y tanto ese servicio como quien procesa el pago tratan tus datos según su propia política de privacidad:

- **Buy Me a Coffee** (Publisherr, Inc., Estados Unidos) es el servicio que usamos ahora. El pago lo procesa Stripe. De cada donación recibimos el nombre que indiques, tu correo, el mensaje si escribes uno, el importe y la fecha. Según su política, Buy Me a Coffee muestra por defecto en nuestra página pública el nombre y el mensaje de quien dona (puedes cambiarlo en los ajustes de Buy Me a Coffee), y trata los datos en Estados Unidos y en otros países donde operan sus proveedores, con cláusulas contractuales tipo para las transferencias desde la UE.
- **Ko-fi** es el servicio anterior: lo enlazan las versiones de la app anteriores al cambio de servicio. El pago lo procesa PayPal o Stripe. De cada donación recibimos el nombre que indiques, el importe, la fecha, el mensaje si escribes uno y, según el medio de pago, tu nombre y tu correo.

Usamos esos datos solo para gestionar la donación y agradecértela. Los conservamos hasta cuatro años después de que termine el plazo para declarar el impuesto del año de la donación, que es el tiempo en que Hacienda puede revisarla. La base es la relación que inicias al donar (art. 6.1.b del RGPD) y el cumplimiento de nuestras obligaciones fiscales (art. 6.1.c). No los combinamos con nada de la app, que no tiene datos tuyos.

## La web

La web [pastelia.mainshai.com](https://pastelia.mainshai.com/), donde se publica esta política, no usa analítica ni cookies. La sirve Cloudflare.

## Si nos escribes

La app no envía nada. Si escribes a [pastelia@mainshai.com](mailto:pastelia@mainshai.com), usamos tu dirección de correo, tu nombre si lo pones y lo que nos cuentes (incluido lo que adjuntes) para contestarte y resolver lo que nos preguntas. Si ejerces un derecho de protección de datos, tratamos tu solicitud para cumplir las obligaciones que nos impone el RGPD (art. 6.1.c). Si necesitamos conservar una conversación por una reclamación, lo hacemos por nuestro interés legítimo en formularla, ejercerla o defendernos frente a ella (art. 6.1.f), durante el tiempo necesario para ello. Por el camino intervienen estos proveedores:

- **Cloudflare** (Cloudflare, Inc., Estados Unidos) recibe tu mensaje en nuestro dominio y lo reenvía al momento a nuestro buzón. No conserva los mensajes una vez entregados, pero sí un registro técnico de cada reenvío (remitente, destinatario, asunto, fecha, comprobaciones de autenticación y resultado de la entrega). Nosotros podemos consultar ese registro durante 30 días; Cloudflare no publica cuánto tiempo lo conserva ni si se puede borrar antes. Si nos pides la supresión, trasladaremos también la solicitud a Cloudflare y te informaremos del resultado. Cloudflare trata el correo también en Estados Unidos.
- **Google** (Gmail; Google Ireland Limited) es el buzón donde leemos tu mensaje, guardamos nuestras respuestas y conservamos la conversación. Un filtro de Gmail envía una copia de los mensajes que recibimos a Proton. Google puede tratar estos datos también en Estados Unidos.
- **Proton** (Proton AG, Suiza) guarda esa copia de los mensajes que recibimos, como respaldo. Desde ahí no respondemos.
- **Resend** (Plus Five Five, Inc., Estados Unidos) envía nuestras respuestas: las escribimos en el programa de correo de nuestro ordenador y salen por su servidor de envío. Según su documentación, guarda en Estados Unidos el contenido de cada respuesta y su registro de envío durante 30 días y después los borra; no se pueden borrar antes salvo pidiéndoselo a Resend. Si nos pides la supresión, se lo pediremos también y te informaremos del resultado.

No añadimos a nuestras respuestas imágenes invisibles ni enlaces que registren si las abres o las pulsas: tenemos desactivado el seguimiento de aperturas y clics de Resend.

Para las consultas ordinarias, la base es nuestro interés legítimo en responderte. No añadimos tu dirección a listas de distribución. Guardamos la conversación en Gmail (y en el programa de correo de nuestro ordenador, que se sincroniza con Gmail) y la copia en Proton como máximo un año desde el último mensaje de la conversación, salvo que necesitemos conservarlas más tiempo para atender una reclamación. Hacemos una limpieza cada tres meses y en cada una borramos lo que cumpliría el año antes de la siguiente. Si dejamos de usar alguno de esos servicios, borramos lo que haya en él. Si nos pides que borremos tus mensajes antes y procede la supresión, los borramos de todos ellos. Si debemos conservar algún dato, te explicaremos cuál y por qué.

Cloudflare, Google y Resend pueden tratar datos en Estados Unidos. Cloudflare, Inc. y Google LLC están adheridas al Marco de Privacidad de Datos UE-EE. UU. (decisión de adecuación de la Comisión Europea de 10 de julio de 2023); el acuerdo de tratamiento de datos de Cloudflare incluye además cláusulas contractuales tipo. El acuerdo de tratamiento de datos de Resend incluye las cláusulas contractuales tipo de la Comisión Europea, y Resend declara estar adherida también al Marco de Privacidad de Datos UE-EE. UU. Proton está en Suiza, país con decisión de adecuación de la Comisión Europea.

Puedes escribir a pastelia@mainshai.com para acceder a tus datos, rectificarlos, solicitar su supresión o la limitación del tratamiento, u oponerte al tratamiento basado en nuestro interés legítimo. Si donaste, puedes pedir además la portabilidad de los datos de tu donación. Asimismo, puedes reclamar ante la Agencia Española de Protección de Datos.

El repositorio del proyecto en GitHub es público: si abres una incidencia en él, lo que escribas será público y se aplicará la política de privacidad de GitHub.

## Menores

La app no recoge datos personales de nadie, incluidos los menores. Si tienes menos de 14 años y quieres escribirnos, pide a tu madre, tu padre o tu tutor que lo haga por ti. Para donar tienes que ser mayor de edad: Buy Me a Coffee solo admite a personas de 18 años o más. Si eres menor, no dones; si quieres apoyar el proyecto, díselo a tu madre, tu padre o tu tutor para que, si quiere, done en su propio nombre.

## Cambios y contacto

Esta política se publica en [pastelia.mainshai.com/privacy](https://pastelia.mainshai.com/privacy/). Los cambios aparecerán ahí y en las notas de cada versión. Si tienes dudas, escribe a [pastelia@mainshai.com](mailto:pastelia@mainshai.com).
