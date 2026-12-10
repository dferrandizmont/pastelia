# Seguridad de los datos y Contenido de la app (Google Play Console)

*Comprobado contra el código el 2026-12-04, en el commit `a72c1fa` (el código de `app/` es el mismo que en `53ce738`: desde entonces solo han cambiado el icono y los gráficos de la ficha). El manifiesto fusionado de release citado se generó el 2026-12-04 a las 22:45, después del último cambio del manifiesto y de `pubspec.lock` (commit `8941f4d`, 20:07). Repásalo si cambian el manifiesto, las dependencias, lo que se guarda o se activa la rotación (`app/lib/ui/config.dart:3`).*

*Actualizado el 2026-12-05 para el rediseño D (rama `feat/rediseno-d`): «Tus colores» y su cuentagotas de foto con `image_picker`. Las líneas citadas de antes del rediseño hay que repasarlas tras integrar, y el manifiesto fusionado y los permisos hay que comprobarlos de nuevo con `aapt2` sobre el APK de release.*

*Pendiente de probar «Guardar imagen» en Android 10 (API 29), la versión mínima: es donde `gal` guarda en `Pictures/` sin permiso y no se ha probado en un dispositivo con esa versión.*

Respuestas para *Contenido de la app* de `es.pastelia.app`. Las rutas son relativas a la raíz del repositorio.

## Resumen de respuestas de *Seguridad de los datos*

| Pregunta del formulario | Respuesta |
| --- | --- |
| ¿Tu app recoge o comparte alguno de los tipos de datos de usuario obligatorios? | **No** |
| ¿Se cifran todos los datos de usuario que recoge tu app en tránsito? | No se pregunta si la respuesta anterior es «No». Si apareciera: no hay datos en tránsito (la app no tiene acceso a la red). |
| ¿Ofreces una forma de que los usuarios soliciten que se eliminen sus datos? | No se pregunta si la respuesta anterior es «No». Si apareciera: los datos solo están en el dispositivo; se borran quitando favoritos, borrando los datos de la app o desinstalándola. No hay cuentas, así que no hace falta URL de eliminación de cuenta. |
| URL de la política de privacidad | `https://pastelia.mainshai.com/privacy/` |

Resultado esperado en la ficha: «No se recogen datos» y «No se comparten datos con terceros».

## Por qué «No recoge ni comparte»

Google Play no considera «recogidos» los datos que se tratan solo en el dispositivo y nunca salen de él hacia el desarrollador ni hacia terceros. Pastelia solo trata datos en el dispositivo:

1. **No tiene acceso a la red.**
   - `app/android/app/src/main/AndroidManifest.xml:2`: el único permiso es `SET_WALLPAPER` (normal, sin diálogo). No hay `INTERNET`.
   - Manifiesto fusionado de release (incluye lo que añaden las bibliotecas), `app/build/app/intermediates/merged_manifests/release/processReleaseManifest/AndroidManifest.xml:11` `SET_WALLPAPER` y `:38` `es.pastelia.app.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`, que es un permiso propio de nivel `signature` que añade AndroidX (`:34-36`) y no da acceso a nada fuera de la app. No hay `INTERNET`, `ACCESS_NETWORK_STATE` ni `com.google.android.gms.permission.AD_ID`.
   - `INTERNET` solo está en `app/android/app/src/debug/AndroidManifest.xml:6` y `app/android/app/src/profile/AndroidManifest.xml:6`, que Flutter usa para depurar y no entran en la build de release.
   - El código Dart no usa red: ninguna referencia a `HttpClient`, `package:http`, `Socket`, `WebSocket` ni URL `http://` en `app/lib/`. El Kotlin (`app/android/app/src/main/kotlin/es/pastelia/app/MainActivity.kt`) solo pone el fondo.
2. **Sin SDK de terceros que recojan datos.** `app/pubspec.yaml:9-18`: `flutter_localizations`, `intl`, `crypto` (hash local), `gal` (guardar en la galería), `path_provider` (rutas locales), `url_launcher` (entrega un enlace al navegador) e `image_picker` (abre el selector de fotos del sistema). Ninguna abre conexiones desde la app. Lo que añaden al manifiesto fusionado (`androidx.startup` con `exported="false"` en `:94-104` y `ProfileInstallReceiver` protegido por `DUMP` en `:106-124`) no trata datos de usuario. `image_picker_android` añade además un `ImagePickerFileProvider` no exportado (solo lo usa la captura con cámara, que la app no ofrece) y un `<service>` desactivado y no exportado, `com.google.android.gms.metadata.ModuleDependencies`, con `photopicker_activity:0:required`: es una marca para que Google Play Services instale el selector de fotos del sistema en Android 10-12; no incluye código de Google en la app ni abre conexiones desde ella. No hay Firebase, Crashlytics, analítica, anuncios ni SDK de Google Play Services.
3. **No comparte con otras apps.** No hay `ACTION_SEND` ni proveedores de contenido exportados (el `ImagePickerFileProvider` de `image_picker` no está exportado y la app no entrega ninguna URI con él). Lo único que sale de la app es:
   - El enlace fijo de donaciones a Buy Me a Coffee, `https://buymeacoffee.com/danielmf.dev`, que se abre en el navegador y solo aparece en Android (oculto en iOS por la directriz 3.1.1). La constante `kDonationUrl` está en `app/lib/ui/config.dart:10`; se abre con `launchUrl` y `LaunchMode.externalApplication` en `app/lib/ui/screens/settings_screen.dart:23-24` y la fila está en `:378-384`, tras el `if (defaultTargetPlatform != TargetPlatform.iOS)` de `:378`. La URL no lleva datos del usuario. El enlace a esta política se abre igual (`kPrivacyUrl` en `config.dart:13`, fila en `settings_screen.dart:371-376`). El enlace a GitHub está oculto mientras `kSourceUrl` sea `null` (`config.dart:7`, `settings_screen.dart:385`). La consulta `<queries>` de `https` (`AndroidManifest.xml:42-47`) solo sirve para estos enlaces.
   - La imagen PNG del fondo, que se entrega al sistema: a `WallpaperManager` para ponerla de fondo (`MainActivity.kt:31-49`) o a la galería con `gal` (`app/lib/platform/wallpaper_applier.dart:88-89`). Solo contiene el fondo dibujado.

## Tipo por tipo

| Tipo de dato (categoría de Play) | ¿Lo usa la app? | ¿Recogido? | Justificación |
| --- | --- | --- | --- |
| Favoritos (recetas y fecha en que se añadieron) | Sí | No (solo en el dispositivo) | `favorites.json` en el directorio privado de documentos de la app: `app/lib/app/app_scope.dart:44`, `app/lib/data/favorites_store.dart:29`. Contenido: código de receta y `addedAt` (`favorites_store.dart:43,79-85`). No es información personal: describe cómo dibujar un fondo. Si Play lo considerase «Otro contenido generado por el usuario», sigue sin salir del dispositivo. |
| Ajustes (tema, idioma, bienvenida vista, último fondo aplicado y su pantalla, preferencias aún inactivas de rotación y de colores del sistema) | Sí | No | `settings.json` en el mismo directorio: `app/lib/data/settings_store.dart:69,84-98`. El último fondo aplicado lo anota solo Android (`app_scope.dart:71-73`). |
| Fotos y vídeos | Solo la foto que elige el usuario, en el dispositivo | No (no sale del dispositivo) | Con el cuentagotas de «Tus colores», el usuario elige una foto en el selector del sistema (`app/lib/platform/photo_color_source.dart`, `image_picker` con `useAndroidPhotoPicker` y `requestFullMetadata: false`). El selector entrega a la app solo esa foto, como copia temporal en su caché privada (Android, `cacheDir/<UUID>/`) o en su carpeta temporal (iOS, `NSTemporaryDirectory()`); la app la decodifica reducida en memoria, toma el color que toca el usuario y borra la copia y su carpeta en cuanto la ha leído. Al arrancar, en Android, borra también la que pudiera quedar si el sistema cerró la app durante la selección (`retrieveLostData`). Riesgo residual: si Android recrea la actividad durante la copia, o en iOS si la app se cierra antes del borrado, puede quedar un temporal huérfano en ese almacenamiento privado hasta que lo limpie el sistema o el usuario borre la caché. Solo se conserva el color elegido, dentro de la receta. Por lo demás, la app solo **escribe** en la galería el fondo que dibuja (`wallpaper_applier.dart:88-89`; en Android va a `Pictures/` por MediaStore, sin permiso desde API 29, `minSdk = 29` en `app/android/app/build.gradle.kts:31`). No pide `READ_MEDIA_IMAGES`, `READ_MEDIA_VISUAL_USER_SELECTED`, `READ_EXTERNAL_STORAGE` ni `CAMERA`: el selector de fotos de Android no necesita permisos, así que tampoco hay que rellenar la declaración de permisos de fotos y vídeos. Comprobarlo en el manifiesto fusionado de cada build. |
| Archivos y documentos | No | No | Solo archivos propios en su almacenamiento privado y su caché. La caché de miniaturas (`app/lib/render/thumbnail_service.dart:49,53,250`, tope de 64 MiB) y el PNG temporal del fondo (`app/lib/render/png_export.dart:46-55`, se borra al terminar) solo contienen imágenes generadas. |
| Ubicación, información personal, financiera, salud y forma física, mensajes, audio, calendario, contactos | No | No | La app no pide permisos para ellos ni tiene código que los lea. |
| Actividad en la app, historial web, información y rendimiento de la app (registros de fallos, diagnóstico) | No | No | Sin analítica ni informes de fallos. |
| ID de dispositivo u otros identificadores | No | No | Sin identificador de publicidad (no hay permiso `AD_ID` en el manifiesto fusionado) ni de instalación. |

## Borrado

- Quitar un favorito desde *Favoritos* o desde el detalle lo elimina de `favorites.json`: `app/lib/ui/screens/favorites_screen.dart:152`, `app/lib/ui/screens/detail_screen.dart:76`, `favorites_store.dart:46-50`.
- Borrar los datos de la app o desinstalarla elimina `favorites.json`, `settings.json` y la caché.
- Las imágenes guardadas en la galería son del usuario y se borran desde la galería.
- La copia temporal de la foto del cuentagotas se borra al leerla; si quedara alguna por un cierre de la app, en Android se borra al arrancar cuando el plugin la devuelve (`retrieveLostData`), y si no, y en iOS, cuando el sistema limpia la caché o los temporales o el usuario borra la caché; siempre al borrar los datos o desinstalar.

## Copias de seguridad

- `app/android/app/src/main/AndroidManifest.xml:4-5` declara las dos reglas.
- Android 12 o superior: `app/android/app/src/main/res/xml/data_extraction_rules.xml:3-13` excluye todos los dominios de `cloud-backup`, y `:14-17` solo incluye `app_flutter/favorites.json` y `app_flutter/settings.json` en `device-transfer`.
- Android 10 y 11 (API 29-30): `app/android/app/src/main/res/xml/backup_rules.xml:3-6` solo incluye esos dos archivos y con `requireFlags="deviceToDeviceTransfer"`, así que la copia en la nube va vacía.
- La transferencia directa entre dispositivos la hace Android de un dispositivo a otro del mismo usuario: los datos no llegan ni al desarrollador ni a terceros, así que no cuentan como recogidos.

## Otros apartados de *Contenido de la app*

| Apartado | Respuesta | Por qué |
| --- | --- | --- |
| Política de privacidad | `https://pastelia.mainshai.com/privacy/` | Texto de `docs/legal/politica-privacidad.md` (y `.en.md`). Tiene que estar publicada antes de enviar. |
| Enlace a la política dentro de la app | Sí, en *Ajustes › Acerca de* | `kPrivacyUrl = 'https://pastelia.mainshai.com/privacy/'` en `app/lib/ui/config.dart:13` y una fila en `app/lib/ui/screens/settings_screen.dart:371-376` que lo abre en el navegador, como el de donaciones (comprobado en `5f0d292`). Comprobar que está en la build que se suba. |
| Acceso a la app | **Todas las funciones están disponibles sin acceso especial** | Sin cuenta, sin inicio de sesión, sin contenido de pago ni restringido por ubicación. |
| Anuncios | **No, mi app no contiene anuncios** | Sin SDK de anuncios. El enlace de donaciones (Buy Me a Coffee) no es publicidad de terceros: es la donación al propio desarrollador. |
| Clasificación de contenido | Cuestionario IARC (ver abajo) | Previsto: IARC 3+, PEGI 3, ESRB Everyone, USK 0, ClassInd L. |
| Público objetivo y contenido | **13-15, 16-17 y 18 o más** (sin las franjas de menores de 13). «¿Podría atraer a niños sin querer?»: **No** | Ver abajo. Mismo criterio que Sky Hours («13 años o más»). |
| Apps de noticias | **No** | No publica noticias. |
| Apps gubernamentales | **No** | No es de ninguna administración ni actúa en su nombre. |
| Funciones financieras | **Mi app no ofrece ninguna función financiera** | Sin pagos, préstamos, inversión ni cripto. La donación se hace en la web de Buy Me a Coffee y no desbloquea nada. |
| Pagos (política de Pagos de Play; no es un formulario, pero se revisa) | Sin compras ni Google Play Billing. La donación en Buy Me a Coffee es voluntaria y fuera de la app | El enlace de *Ajustes* abre la web de Buy Me a Coffee en el navegador (`kDonationUrl` en `app/lib/ui/config.dart:10`, fila en `app/lib/ui/screens/settings_screen.dart:378-384`); la donación no desbloquea nada. La ficha no menciona el servicio de donaciones. Si Play lo cuestiona, se quita el enlace de la app y queda solo en la web y en GitHub (`docs/SPEC.md` §3). |
| Salud | **Mi app no tiene funciones de salud** | Ni salud, ni forma física, ni Health Connect. |
| ID de publicidad | **No** usa el ID de publicidad | Sin `com.google.android.gms.permission.AD_ID` en el manifiesto fusionado y sin Google Play Services. |
| VPN | **No** | No declara `VpnService`. |
| Seguridad de los datos | Ver arriba | — |
| Eliminación de cuentas | No aplica | No hay cuentas. |
| Declaraciones ligadas a permisos (fotos y vídeos, ubicación en segundo plano, todos los archivos, SMS y llamadas, servicio en primer plano, intents de pantalla completa, alarmas exactas, API de accesibilidad) | No aparecen o **No aplica** | El manifiesto fusionado de release solo declara `SET_WALLPAPER` y el permiso interno `signature` de AndroidX, y no hay `<service>` ni `<receiver>` propios. **Ojo**: cuando entre el servicio de fondo animado de la rotación (`docs/SPEC.md` §7) habrá que revisar si Play pide alguna declaración nueva. |
| Apps de rastreo de contactos o estado de COVID-19 (si aún aparece) | **Mi app no es una app de rastreo de contactos ni de estado de COVID-19** | — |
| Cualquier otra pregunta nueva que aparezca | Responder según lo de arriba: no recoge datos, sin red, sin cuenta, sin anuncios ni compras, solo `SET_WALLPAPER` | Si algo no encaja, consultarlo antes de enviar. |

### Clasificación de contenido (cuestionario IARC)

- **Correo de contacto:** `pastelia@mainshai.com`.
- **Categoría:** **Utilidad, productividad, comunicación u otras** (*Utility, Productivity, Communication, or Other*). No es un juego, ni una red social, ni una tienda o servicio de streaming, ni una app de noticias o educativa. Las apps de fondos de pantalla encajan en «otras».
- **Respuestas** (el texto exacto de cada pregunta puede variar; todas son **No**):

| Pregunta | Respuesta | Motivo |
| --- | --- | --- |
| Violencia, sangre, contenido que da miedo | No | Solo degradados abstractos. |
| Contenido sexual o desnudos | No | — |
| Lenguaje soez o humor grosero | No | Textos propios, tono neutro. |
| Drogas, alcohol o tabaco | No | — |
| Apuestas o juegos de azar simulados | No | «Sorpréndeme» elige un fondo al azar: no hay apuesta, premio ni dinero. |
| Contenido que promueve el odio o la discriminación | No | — |
| Símbolos nacionalsocialistas u otros símbolos prohibidos (pregunta de Alemania) | No | — |
| ¿Los usuarios pueden interactuar o intercambiar contenido con otros (voz, texto, imágenes)? | No | Sin red ni funciones sociales. |
| ¿La app comparte la ubicación física del usuario con otros usuarios? | No | No usa la ubicación. |
| ¿La app permite comprar bienes digitales? | No | Sin compras. La donación en Buy Me a Coffee se hace fuera de la app y no da nada a cambio. |
| ¿Es un navegador web o un buscador? | No | Solo abre un enlace fijo en el navegador del sistema. |
| ¿Contenido generado por usuarios o acceso sin restricciones a internet? | No | — |

### Público objetivo

- **Franjas elegidas:** 13-15, 16-17 y 18 o más.
- **Por qué no incluir menores de 13:** la app es apta para todos (no tiene nada inadecuado, ni datos, ni anuncios, ni compras), pero no está diseñada para niños: no hay personajes, ni juego, ni textos pensados para ellos. Si se marca una franja de menores de 13, la app queda sujeta a la política de Familias (revisión adicional, requisitos de SDK y de contenido, y la pregunta de si se dirige principalmente a niños) sin que eso aporte nada al producto. Es el mismo criterio que Sky Hours.
- **«¿Podría tu ficha de Play Store atraer a niños sin querer?»:** **No.** La ficha muestra fondos abstractos de colores suaves, sin personajes, animales, dibujos animados, juguetes ni lenguaje infantil, y el texto habla de fondos de pantalla para el móvil. Los colores pastel no bastan para que la ficha se dirija a niños. Si Google lo marcase en la revisión, la salida es incluir la franja correspondiente y cumplir la política de Familias, cosa que la app ya cumple en la práctica (sin datos ni anuncios).

## Datos de la ficha (Configuración de la ficha de Play Store)

- **Categoría:** Personalización.
- **Correo:** `pastelia@mainshai.com`. **Web:** `https://pastelia.mainshai.com/`.
- **Contiene anuncios:** No. **Compras en la app:** No.

## Privacidad en App Store (para más adelante)

- **Privacidad de la app › Recogida de datos:** **No, no recogemos datos de esta app** → «Datos no recogidos». Mismas razones que en Android: en iOS no hay código de red ni SDK de terceros que recojan datos; favoritos y ajustes se quedan en el contenedor de la app.
- **Rastreo:** No. No hay que mostrar el aviso de App Tracking Transparency.
- **Permisos:** solo «añadir a Fotos», `NSPhotoLibraryAddUsageDescription` en `app/ios/Runner/Info.plist`, traducido en `app/ios/Runner/es.lproj/InfoPlist.strings` y `en.lproj/InfoPlist.strings`. El cuentagotas usa PHPicker (`image_picker` con `requestFullMetadata: false`), que no pide permiso ni da acceso al resto de la fototeca. `Info.plist` lleva también `NSPhotoLibraryUsageDescription` porque la documentación del plugin lo pide (el binario enlaza la API de Fotos y App Store Connect rechaza la build sin esa clave), pero con esa opción iOS no muestra el aviso. La foto no sale del dispositivo, así que sigue siendo «Datos no recogidos».
- **URL de la política de privacidad:** `https://pastelia.mainshai.com/privacy/`.
- **Clasificación por edad:** todas las respuestas «Ninguno» / «No» → **4+**. **Hecha para niños:** No.
- **Manifiesto de privacidad:** en `app/ios/Runner/` no hay `PrivacyInfo.xcprivacy` propio. Antes de subir la build, comprobar en el informe de privacidad de Xcode que los de Flutter y los plugins (`path_provider`, `url_launcher`, `gal`) cubren las API de motivo obligatorio que se usan (ahora también `image_picker_ios`).
- **Cifrado (exportación):** la app no usa cifrado propio. Conviene añadir `ITSAppUsesNonExemptEncryption = NO` a `Info.plist`, que hoy no lo tiene.

## Correo de soporte

Lo que llega a `pastelia@mainshai.com` no lo recoge la app, así que no entra en el formulario de *Seguridad de los datos*; está cubierto en la política de privacidad. Igual con las donaciones en Buy Me a Coffee (y en Ko-fi, el servicio anterior), que se hacen fuera de la app.
