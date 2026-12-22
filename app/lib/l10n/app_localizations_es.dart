// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppL10nEs extends AppL10n {
  AppL10nEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'Pastelia';

  @override
  String get back => 'Volver';

  @override
  String get done => 'Listo';

  @override
  String get surpriseMe => 'Sorpréndeme';

  @override
  String get favoritesTooltip => 'Favoritos';

  @override
  String get settingsTooltip => 'Ajustes';

  @override
  String get styleMalla => 'Malla';

  @override
  String styleComingSoon(String style) {
    return '$style, próximamente';
  }

  @override
  String get wallpaperStylePending => 'Este estilo estará disponible pronto.';

  @override
  String get familyLilac => 'Lila';

  @override
  String get familyPink => 'Rosa';

  @override
  String get familyPeach => 'Melocotón';

  @override
  String get familySand => 'Mantequilla';

  @override
  String get familyMint => 'Menta';

  @override
  String get familyAqua => 'Azul';

  @override
  String get familyNeutral => 'Neutro';

  @override
  String get familyTerrosa => 'Terrosa';

  @override
  String get previewToggle => 'Vista previa de reloj e iconos';

  @override
  String get hideCard => 'Apartar la tarjeta';

  @override
  String get showCard => 'Recuperar la tarjeta';

  @override
  String get addFavorite => 'Añadir a favoritos';

  @override
  String get removeFavorite => 'Quitar de favoritos';

  @override
  String get favoriteRemoved => 'Quitado de favoritos';

  @override
  String get undo => 'Deshacer';

  @override
  String get favoriteUpdateFailed =>
      'Ahora mismo no se pueden guardar los favoritos.';

  @override
  String seedLabel(int seed) {
    return 'Semilla $seed';
  }

  @override
  String seedVersionLabel(int seed, int version) {
    return 'Semilla $seed · versión $version';
  }

  @override
  String get anotherVersion => 'Otra versión';

  @override
  String get retouch => 'Retocar';

  @override
  String get saveImage => 'Guardar imagen';

  @override
  String get applyTo => 'Aplicar en';

  @override
  String get targetHome => 'Inicio';

  @override
  String get targetLock => 'Bloqueo';

  @override
  String get targetBoth => 'Ambas';

  @override
  String get applying => 'Aplicando…';

  @override
  String get saveToPhotos => 'Guardar en Fotos';

  @override
  String get savingToPhotos => 'Guardando…';

  @override
  String get appliedHome => 'Aplicado en la pantalla de inicio.';

  @override
  String get appliedLock => 'Aplicado en la pantalla de bloqueo.';

  @override
  String get appliedBoth => 'Aplicado en las pantallas de inicio y bloqueo.';

  @override
  String get appliedNotRecorded =>
      'Aplicado, pero Pastelia no pudo anotarlo, así que el estado puede no estar al día.';

  @override
  String get imageSaved => 'Imagen guardada en tu galería.';

  @override
  String get noMoreVersions => 'Este fondo no tiene más versiones válidas.';

  @override
  String get errorDenied =>
      'Pastelia no tiene permiso para hacerlo. Revisa los permisos en los ajustes del dispositivo.';

  @override
  String get errorIo =>
      'No se pudo escribir la imagen. Comprueba que al dispositivo le queda espacio.';

  @override
  String get errorUnsupported => 'Tu dispositivo no admite esta acción.';

  @override
  String get errorUnavailable =>
      'Esta función no está disponible en este dispositivo.';

  @override
  String get errorUnknown => 'Algo ha fallado. Inténtalo de nuevo.';

  @override
  String get softness => 'Suavidad';

  @override
  String get grain => 'Grano';

  @override
  String get amount => 'Cantidad';

  @override
  String get reset => 'Restablecer';

  @override
  String get sampleCamera => 'Cámara';

  @override
  String get sampleMessages => 'Mensajes';

  @override
  String get samplePhone => 'Teléfono';

  @override
  String get samplePhotos => 'Fotos';

  @override
  String get savedTitle => 'Guardado en Fotos';

  @override
  String get savedSubtitle => 'Ahora ponlo de fondo desde Ajustes.';

  @override
  String get savedStep1 =>
      'Abre **Ajustes** de iOS y entra en **Fondo de pantalla**.';

  @override
  String get savedStep2 => 'Toca **Añadir fondo nuevo** y elige **Fotos**.';

  @override
  String get savedStep3 => 'Escoge esta imagen y toca **Añadir**.';

  @override
  String get favoritesTitle => 'Favoritos';

  @override
  String get favoritesNote =>
      'Pastelia guarda tus favoritos en el dispositivo.';

  @override
  String get favoritesEmptyTitle => 'Aún no tienes favoritos';

  @override
  String get favoritesEmptyBody =>
      'Toca el corazón de cualquier fondo para guardarlo aquí. Se guarda como receta, así que casi no ocupa espacio.';

  @override
  String get goToGallery => 'Ir a la galería';

  @override
  String get favoritesEdit => 'Editar';

  @override
  String get favoritesReorderHint =>
      'Mantén pulsado un fondo y arrástralo para reordenar.';

  @override
  String removeFromFavorites(String style, int seed) {
    return 'Quitar de favoritos el fondo $style, semilla $seed';
  }

  @override
  String get moveEarlier => 'Mover antes';

  @override
  String get moveLater => 'Mover después';

  @override
  String get favoritesRecovered =>
      'El archivo de favoritos estaba dañado y Pastelia ha empezado una lista nueva. El original se conserva en este dispositivo.';

  @override
  String get storageReadOnly =>
      'Ahora mismo Pastelia no puede guardar datos en este dispositivo. Puedes seguir mirando.';

  @override
  String get rotationTitle => 'Rotación';

  @override
  String get rotationIntroTitle => 'Un fondo que cambia solo';

  @override
  String get rotationIntroBody =>
      'Es un fondo animado de Android: pasa de un fondo a otro con un fundido suave.';

  @override
  String get rotationStep1 =>
      'Elige abajo cuándo cambia y de dónde salen los fondos.';

  @override
  String get rotationStep2 =>
      'Pon el fondo animado de Pastelia desde los ajustes de fondo de pantalla del móvil.';

  @override
  String get rotationSetWallpaper => 'Poner el fondo animado';

  @override
  String get rotationPreparing => 'Preparando tus primeros fondos…';

  @override
  String get rotationPickerFailed =>
      'No se ha podido abrir el selector de fondos';

  @override
  String get rotationStateOff => 'La rotación está desactivada';

  @override
  String get rotationStateOffBody => 'Elige cuándo cambia para activarla.';

  @override
  String get rotationStateOn => 'La rotación está activada';

  @override
  String get rotationStateOnlyHome =>
      'Solo en Inicio. La pantalla de bloqueo mantiene su propio fondo.';

  @override
  String get rotationStateOnlyLock =>
      'Solo en Bloqueo. La pantalla de inicio mantiene su propio fondo.';

  @override
  String get backupFileBaseName => 'pastelia-favoritos';

  @override
  String rotationStateOnBody(String frequency, String summary) {
    return '$frequency · $summary';
  }

  @override
  String get rotationStatePending => 'Falta poner el fondo animado';

  @override
  String rotationStatePendingBody(String frequency) {
    return '$frequency. Tu móvil sigue con otro fondo, así que nada cambiará hasta que pongas el fondo animado de Pastelia.';
  }

  @override
  String get rotationStateChecking => 'Comprobando tu fondo';

  @override
  String get rotationStateCheckingBody =>
      'Buscando el fondo animado de Pastelia en tu móvil.';

  @override
  String get rotationStateUnknown => 'No se ha podido confirmar el fondo';

  @override
  String get rotationStateUnknownBody =>
      'Mira en Inicio y en Bloqueo si sigue puesto el fondo animado de Pastelia. Si no está, vuelve a elegirlo.';

  @override
  String rotationCountFavorites(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fondos de tus favoritos',
      one: '1 fondo de tus favoritos',
    );
    return '$_temp0';
  }

  @override
  String rotationCountFavoritesPadded(int count) {
    return 'Hasta $count fondos: tus favoritos y otras versiones suyas';
  }

  @override
  String rotationCountSurprise(int count) {
    return '$count fondos nuevos de Sorpresa';
  }

  @override
  String rotationCountNoFavorites(int count) {
    return '$count fondos nuevos de Sorpresa, porque aún no tienes favoritos';
  }

  @override
  String get rotationChange => 'Cuándo cambia';

  @override
  String get rotationNever => 'Nunca';

  @override
  String get rotationNeverDesc => 'El fondo se queda como está.';

  @override
  String get rotationDaily => 'Cada día';

  @override
  String get rotationDailyDesc => 'Uno distinto cada día.';

  @override
  String get rotationOnUnlock => 'Cada desbloqueo';

  @override
  String get rotationOnUnlockDesc =>
      'Uno nuevo cada vez que desbloqueas el móvil.';

  @override
  String get rotationSource => 'De dónde salen los fondos';

  @override
  String get rotationSourceFavorites => 'Mis favoritos';

  @override
  String get rotationSourceFavoritesDesc =>
      'Tus favoritos, en bucle. Con 1 o 2, se completa hasta 3 con otras versiones suyas, si las hay. Sin favoritos, usa Sorpresa.';

  @override
  String get rotationSourceSurprise => 'Sorpresa con tus filtros';

  @override
  String rotationSourceSurpriseDesc(int count) {
    return '$count fondos nuevos de la galería, con los filtros de estilo y color que tengas puestos.';
  }

  @override
  String get rotationCountTitle => 'Número de fondos';

  @override
  String rotationCountValue(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fondos',
      one: '1 fondo',
    );
    return '$_temp0';
  }

  @override
  String get rotationCountHint =>
      'Más fondos dan más variedad, pero tardan más en prepararse y ocupan más espacio.';

  @override
  String get rotationCountNoFavoritesNote =>
      'Se usa mientras no tengas favoritos.';

  @override
  String get rotationGenerateTitle => 'Fondos';

  @override
  String get rotationGenerate => 'Generar fondos nuevos';

  @override
  String get rotationGenerateDesc =>
      'Sustituye todos los fondos hechos hasta ahora por un conjunto nuevo.';

  @override
  String get rotationGenerateNeedsRotation =>
      'Elige cuándo cambia para poder generar fondos.';

  @override
  String get rotationGenerateConfirmTitle => '¿Generar fondos nuevos?';

  @override
  String get rotationGenerateConfirmBody =>
      'Se descartarán todos los fondos generados hasta ahora y se crearán otros nuevos. Puede tardar un poco.';

  @override
  String get rotationGenerateConfirm => 'Generar';

  @override
  String get rotationRenewVersions => 'Renovar las versiones extra';

  @override
  String get rotationRenewDesc =>
      'Tus favoritos se quedan como están. Solo cambian las versiones extra que completan la rotación.';

  @override
  String get rotationRenewConfirmTitle => '¿Renovar las versiones extra?';

  @override
  String get rotationRenewConfirmBody =>
      'Tus favoritos no cambian. Se crearán versiones nuevas. Puede tardar un poco.';

  @override
  String get rotationRenewConfirm => 'Renovar';

  @override
  String get rotationNothingToRenew =>
      'La rotación usa tus favoritos tal cual, así que no hay nada nuevo que generar.';

  @override
  String get rotationNothingToRenewHint =>
      'Para cambiar los fondos, edita tus favoritos o elige Sorpresa.';

  @override
  String get rotationEditFavorites => 'Cambiar favoritos';

  @override
  String get rotationRecentTitle => 'Recientes';

  @override
  String get rotationRecentDesc =>
      'Los últimos fondos que ha mostrado el móvil, el más reciente primero. Toca uno para guardarlo, retocarlo o ponerlo.';

  @override
  String rotationRecentOpenFavorite(String style, int seed) {
    return 'Abrir fondo $style, semilla $seed, ya en tus favoritos';
  }

  @override
  String rotationRecentOpenFavoriteAmong(
    String style,
    int seed,
    String detail,
  ) {
    return 'Abrir fondo $style, semilla $seed, $detail, ya en tus favoritos';
  }

  @override
  String get rotationRegenerateFailed =>
      'No se pudieron crear los fondos nuevos. Prueba otra vez en un momento.';

  @override
  String get rotationProgressTitle => 'Preparando tus fondos';

  @override
  String rotationProgressCount(int done, int total) {
    return '$done de $total';
  }

  @override
  String get rotationHint => 'Puedes rotar tus favoritos como fondo';

  @override
  String get rotationHintAction => 'Configurar';

  @override
  String rotationFiltersNow(String filters) {
    return 'Ahora mismo: $filters';
  }

  @override
  String get rotationFiltersNone => 'Ahora mismo: todos los estilos y colores';

  @override
  String get rotationRowOff => 'Desactivada';

  @override
  String rotationRowDaily(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fondos',
      one: '1 fondo',
    );
    return 'Cada día · $_temp0';
  }

  @override
  String rotationRowOnUnlock(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count fondos',
      one: '1 fondo',
    );
    return 'Cada desbloqueo · $_temp0';
  }

  @override
  String get settingsTitle => 'Ajustes';

  @override
  String get settingsAppearance => 'Apariencia';

  @override
  String get settingsTheme => 'Tema';

  @override
  String get themeLight => 'Claro';

  @override
  String get themeDark => 'Oscuro';

  @override
  String get themeSystem => 'Sistema';

  @override
  String get settingsLanguage => 'Idioma';

  @override
  String get languageSystem => 'Sistema';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languageEnglish => 'English';

  @override
  String get settingsAbout => 'Acerca de';

  @override
  String get aboutPastelia => 'Acerca de Pastelia';

  @override
  String aboutVersion(String version) {
    return 'Versión $version';
  }

  @override
  String get aboutDescription =>
      'Fondos pastel dibujados en tu dispositivo a partir de una semilla. Gratis, sin anuncios y sin cuenta.';

  @override
  String get aboutClose => 'Cerrar';

  @override
  String get settingsLicenses => 'Licencias';

  @override
  String get settingsPrivacy => 'Política de privacidad';

  @override
  String get settingsPrivacyDesc => 'Cómo trata Pastelia tus datos';

  @override
  String get settingsDonate => 'Invítame a un café';

  @override
  String get settingsDonateDesc => 'Donación voluntaria';

  @override
  String get settingsGithub => 'Código en GitHub';

  @override
  String get settingsGithubDesc => 'GPL-3.0';

  @override
  String get linkOpenFailed => 'No se pudo abrir el enlace.';

  @override
  String get settingsFootnote => 'Sin anuncios, sin cuenta y sin internet.';

  @override
  String get welcomeTitle => 'Fondos pastel que se dibujan en tu dispositivo';

  @override
  String get welcomeBrowseTitle => 'Hojea sin fin';

  @override
  String get welcomeBrowseBody =>
      'Explora 15 estilos y descubre fondos con distintas formas, texturas y paletas.';

  @override
  String get welcomeTweakTitle => 'Toca uno y retócalo';

  @override
  String get welcomeTweakBody =>
      'Ajusta la suavidad, el grano o la cantidad y crea tu paleta con «Tus colores».';

  @override
  String get welcomeApplyTitle => 'Aplícalo o guárdalo';

  @override
  String get welcomeApplyBody =>
      'En inicio, en bloqueo o en ambas. También puedes guardar la imagen.';

  @override
  String get welcomeApplyBodyIos => 'Guárdalo en Fotos y ponlo desde Ajustes.';

  @override
  String get welcomeNoPermissions =>
      'Puedes explorar sin dar permisos, crear una cuenta ni conectarte a internet.';

  @override
  String get welcomeStart => 'Empezar';

  @override
  String get openWallpaperButton => 'Abrir';

  @override
  String showWallpaper(String style, int seed) {
    return 'Ver el fondo $style, semilla $seed';
  }

  @override
  String galleryFilter(String filter) {
    return 'Filtro: $filter';
  }

  @override
  String get filterTitle => 'Filtrar';

  @override
  String get filterStyles => 'Estilo';

  @override
  String get filterColors => 'Familia de color';

  @override
  String get filterAllStyles => 'Todos los estilos';

  @override
  String get familyAll => 'Todos los colores';

  @override
  String get filterAll => 'Todos';

  @override
  String filterAllBut(int count) {
    return 'Todos menos $count';
  }

  @override
  String filterAllButShort(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Sin $count estilos',
      one: 'Sin $count estilo',
    );
    return '$_temp0';
  }

  @override
  String filterAllButStyle(String style) {
    return 'Todos menos $style';
  }

  @override
  String filterHideStylesOne(String style) {
    return 'Estilos que no quiero ver: $style';
  }

  @override
  String get filterHideStyles => 'Estilos que no quiero ver';

  @override
  String filterHideStylesCount(int count) {
    return 'Estilos que no quiero ver: $count';
  }

  @override
  String get filterHideStylesNeedsAll =>
      'Estilos que no quiero ver. Elige antes Todos los estilos.';

  @override
  String get excludeTitle => 'Estilos que quiero ver';

  @override
  String get excludeHint =>
      'Desmarca los estilos que no quieres ver en la galería y en Sorpréndeme. Siempre queda uno activo.';

  @override
  String get excludeHintRotation =>
      'Desmarca los estilos que no quieres ver en la galería, en Sorpréndeme y en la rotación Sorpresa. Tus favoritos siguen rotando. Siempre queda uno activo.';

  @override
  String get excludeLastOne =>
      'Este se queda activo: tiene que haber al menos un estilo.';

  @override
  String get excludeShowAll => 'Ver todos los estilos';

  @override
  String wallpaperCaption(String family, int seed) {
    return '$family · Semilla $seed';
  }

  @override
  String get nextWallpaper => 'Fondo siguiente';

  @override
  String get previousWallpaper => 'Fondo anterior';

  @override
  String get styleRecorte => 'Recorte';

  @override
  String get styleModulo => 'Módulo';

  @override
  String get styleRelieve => 'Relieve';

  @override
  String get styleEsmerilado => 'Esmerilado';

  @override
  String get styleTinta => 'Tinta';

  @override
  String get styleSeda => 'Seda';

  @override
  String get styleCapas => 'Capas';

  @override
  String get styleDunas => 'Dunas';

  @override
  String get styleComposicion => 'Composición';

  @override
  String get styleBloques => 'Bloques';

  @override
  String get styleOrganico => 'Orgánico';

  @override
  String get styleCantos => 'Cantos';

  @override
  String get stylePrisma => 'Prisma';

  @override
  String get styleTerrazo => 'Terrazo';

  @override
  String get styleSoon => 'Pronto';

  @override
  String get styleStripTitle => 'Estilo · cambia al tocar';

  @override
  String styleStripPosition(String name, int n, int total) {
    return '$name · $n de $total';
  }

  @override
  String get styleStripNote =>
      'Al cambiar de estilo se conservan la paleta y la semilla.';

  @override
  String get styleStripLabel => 'Estilos de fondo';

  @override
  String get styleTab => 'Estilo';

  @override
  String get applyHome => 'Aplicar en Inicio';

  @override
  String get applyLock => 'Aplicar en Bloqueo';

  @override
  String get applyBoth => 'Aplicar en ambas';

  @override
  String get wallpaperLoadFailed => 'No se pudo dibujar este fondo.';

  @override
  String get retry => 'Reintentar';

  @override
  String get yourColors => 'Tus colores';

  @override
  String get colorsHeading => 'De 1 a 4 colores';

  @override
  String colorsCount(int n, int total) {
    return '$n de $total';
  }

  @override
  String colorsPreviewTag(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Vista previa · $n colores',
      one: 'Vista previa · 1 color',
    );
    return '$_temp0';
  }

  @override
  String colorSlotLabel(int index, String hex, String pastel) {
    return 'Color $index: $hex, pastel $pastel';
  }

  @override
  String get addColor => 'Añadir un color';

  @override
  String removeColor(int index) {
    return 'Quitar el color $index';
  }

  @override
  String get removeColorShort => 'Quitar';

  @override
  String colorFieldLabel(int index) {
    return 'Color $index · código HEX o RGB';
  }

  @override
  String colorFieldHelp(String rgb) {
    return 'También vale en RGB: $rgb';
  }

  @override
  String get colorFieldError =>
      'Eso no es un color. Prueba #D56AA4 o 213, 106, 164.';

  @override
  String get pickOnWheel => 'Elegir en la rueda de color';

  @override
  String get fromPhoto => 'Desde una foto';

  @override
  String get fromPhotoHelp =>
      'Elige una foto tuya y toca hasta 4 colores. Si eliges varios, sustituyen tu paleta. No pide permisos.';

  @override
  String get photoFailed =>
      'No se pudo abrir esa foto. Si está en la nube, prueba con conexión o elige otra.';

  @override
  String get photoInCloud =>
      'Esa foto está en iCloud y no se pudo descargar. Prueba con conexión o elige otra.';

  @override
  String get pairYours => 'Tu color';

  @override
  String get pairPastel => 'Su pastel';

  @override
  String get pastelLess => 'Menos pastel';

  @override
  String get pastelMore => 'Más pastel';

  @override
  String pastelLevelLabel(int index) {
    return 'Nivel de pastel del color $index';
  }

  @override
  String useColors(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Usar estos $n colores',
      one: 'Usar este color',
    );
    return '$_temp0';
  }

  @override
  String get wheelTitle => 'Rueda de color';

  @override
  String get wheelLabel =>
      'Rueda de color. Arrastra para elegir el tono y la intensidad.';

  @override
  String get wheelLightness => 'Luminosidad';

  @override
  String get wheelUse => 'Usar este color';

  @override
  String get photoTitle => 'Elige tus colores';

  @override
  String get photoHint => 'Toca o arrastra sobre tu foto y añade el color.';

  @override
  String get photoHintSwatches =>
      'Toca la foto y añade el color, o elige una muestra.';

  @override
  String get photoPaletteTitle => 'Tu paleta';

  @override
  String photoPaletteRemove(int index, String name, String hex) {
    return 'Quitar el color $index: $name, $hex';
  }

  @override
  String get photoAdd => 'Añadir';

  @override
  String get photoAddLabel => 'Añadir este color a tu paleta';

  @override
  String get photoAdded => 'Añadido';

  @override
  String get photoPaletteFull =>
      'Tu paleta está completa. Toca uno de sus colores para quitarlo.';

  @override
  String get photoDiscardTitle => '¿Descartar estos colores?';

  @override
  String get photoDiscardBody =>
      'Has elegido colores de esta foto y aún no los has usado.';

  @override
  String get photoDiscardKeep => 'Seguir eligiendo';

  @override
  String get photoDiscardConfirm => 'Descartar';

  @override
  String get photoSwatchesTitle => 'Colores de tu foto';

  @override
  String photoSwatchLabel(int index, int count, String name, String hex) {
    return 'Muestra $index de $count: $name, $hex';
  }

  @override
  String photoPickedLabel(String name, String hex) {
    return 'Color elegido: $name, $hex';
  }

  @override
  String get colorNameWhite => 'blanco';

  @override
  String get colorNameBlack => 'negro';

  @override
  String get colorNameGray => 'gris';

  @override
  String get colorNamePink => 'rosa';

  @override
  String get colorNameRed => 'rojo';

  @override
  String get colorNameOrange => 'naranja';

  @override
  String get colorNameBrown => 'marrón';

  @override
  String get colorNameYellow => 'amarillo';

  @override
  String get colorNameGreen => 'verde';

  @override
  String get colorNameTurquoise => 'turquesa';

  @override
  String get colorNameBlue => 'azul';

  @override
  String get colorNameViolet => 'violeta';

  @override
  String get colorNameMagenta => 'magenta';

  @override
  String colorNameLight(String name) {
    return '$name claro';
  }

  @override
  String colorNameDark(String name) {
    return '$name oscuro';
  }

  @override
  String get photoImageLabel => 'Tu foto. Toca para elegir un color.';

  @override
  String get photoUsePalette => 'Usar esta paleta';

  @override
  String get cancel => 'Cancelar';

  @override
  String get suggestionsTitle => 'Sugerencias';

  @override
  String get suggestionsOpen => 'Ideas de paleta';

  @override
  String get suggestionsFrom => 'A partir de tu color';

  @override
  String get suggestionsChange => 'Cambiar';

  @override
  String get suggestionsOrder => 'De más a menos pastel';

  @override
  String suggestionsPreviewTag(String name) {
    return 'Vista previa · $name';
  }

  @override
  String get harmonyMono => 'Un solo tono';

  @override
  String get harmonyMonoDesc => 'Tu color, de más a menos luz';

  @override
  String get harmonyNeighbors => 'Vecinos';

  @override
  String get harmonyNeighborsDesc => 'Tu color con los tonos de al lado';

  @override
  String get harmonySoftOpposite => 'Contrario suave';

  @override
  String get harmonySoftOppositeDesc => 'Tu color y un contrario apagado';

  @override
  String get harmonyTrio => 'Trío';

  @override
  String get harmonyTrioDesc => 'Tres tonos a partes iguales';

  @override
  String get harmonyQuartet => 'Cuarteto';

  @override
  String get harmonyQuartetDesc => 'Cuatro tonos, el más vivo';

  @override
  String useSuggestion(String name) {
    return 'Usar la paleta $name';
  }

  @override
  String get useShort => 'Usar';

  @override
  String swatchesLabel(String list) {
    return 'Muestras: $list';
  }

  @override
  String openWallpaper(String style, int seed) {
    return 'Abrir fondo $style, semilla $seed';
  }

  @override
  String get settingsBackupSection => 'Favoritos y recetas';

  @override
  String get backupExport => 'Exportar favoritos';

  @override
  String get backupExportDesc => 'Guarda una copia en un archivo';

  @override
  String get backupExportEmpty =>
      'Aún no hay nada que exportar: marca antes algún fondo con el corazón';

  @override
  String get backupImport => 'Importar favoritos';

  @override
  String get backupImportDesc => 'Recupera favoritos desde un archivo de copia';

  @override
  String get backupSaved => 'Copia guardada.';

  @override
  String get backupSaveFailed =>
      'No se pudo guardar la copia. Inténtalo de nuevo.';

  @override
  String get backupReadFailed =>
      'No se pudo leer el archivo. Inténtalo de nuevo.';

  @override
  String get backupPickerUnavailable =>
      'El selector de archivos no está disponible ahora. Inténtalo de nuevo en un momento.';

  @override
  String get backupInvalid =>
      'Ese archivo no es una copia de Favoritos de Pastelia, así que no se ha cambiado nada.';

  @override
  String get backupTooLarge =>
      'Ese archivo es demasiado grande para ser una copia de Favoritos, así que no se ha cambiado nada.';

  @override
  String get backupExportTooLarge =>
      'La copia de Favoritos supera el límite de 2 MiB y no se ha podido guardar.';

  @override
  String get backupImportEmpty => 'Esa copia no tiene ningún favorito.';

  @override
  String backupImportAdded(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: '$n favoritos recuperados.',
      one: '1 favorito recuperado.',
    );
    return '$_temp0';
  }

  @override
  String backupImportDuplicates(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other: 'Se omitieron $n duplicados.',
      one: 'Se omitió 1 duplicado.',
    );
    return '$_temp0';
  }

  @override
  String backupImportNewer(int n) {
    String _temp0 = intl.Intl.pluralLogic(
      n,
      locale: localeName,
      other:
          '$n vienen de una versión más nueva de Pastelia: se conservan y aparecerán cuando actualices.',
      one: '1 viene de una versión más nueva de Pastelia: se conserva y aparecerá cuando actualices.',
    );
    return '$_temp0';
  }

  @override
  String get rateApp => 'Valorar Pastelia';

  @override
  String get rateAppDesc => 'Abre su ficha en la tienda';

  @override
  String get openRecipe => 'Abrir receta';

  @override
  String get openRecipeDesc => 'Pega el código de un fondo';

  @override
  String get openRecipeBody =>
      'Pega el código que copiaste en Pastelia. Recupera el estilo, la versión, los colores y los retoques.';

  @override
  String get recipeCodeField => 'Código de la receta';

  @override
  String get recipeEmpty => 'Pega primero un código.';

  @override
  String get recipeInvalid =>
      'Eso no es una receta válida. Vuelve a copiar el código completo.';

  @override
  String get recipeNewer =>
      'Esta receta viene de una versión más nueva de Pastelia. Actualiza la app para abrirla.';

  @override
  String get copyRecipe => 'Copiar receta';

  @override
  String get recipeCopied =>
      'Receta copiada. Pégala donde quieras guardarla; Ajustes › Abrir receta la recupera.';

  @override
  String get recipeCopyFailed => 'No se pudo copiar la receta.';

  @override
  String get backToPrevious => 'Volver al anterior';

  @override
  String get keepColors => 'Conservar estos colores';

  @override
  String get keepColorsOnHint =>
      'Activado. Otra versión cambia solo la composición.';

  @override
  String get keepColorsOffHint =>
      'Desactivado. Otra versión cambia también los colores.';

  @override
  String get previewToneLight => 'Reloj e iconos claros';

  @override
  String recipeHintVersion(int n) {
    return 'versión $n';
  }

  @override
  String get recipeHintOwnColors => 'colores propios';

  @override
  String get recipeHintAdjusted => 'retocado';

  @override
  String favoritePosition(int position, int total) {
    return '$position de $total';
  }

  @override
  String openWallpaperAmong(String style, int seed, String detail) {
    return 'Abrir fondo $style, semilla $seed, $detail';
  }

  @override
  String removeFromFavoritesAmong(String style, int seed, String detail) {
    return 'Quitar de favoritos el fondo $style, semilla $seed, $detail';
  }

  @override
  String get allStylesAction => 'Ver todos';

  @override
  String get allStylesActionLabel => 'Ver todos los estilos con estos colores';

  @override
  String get allStylesTitle => 'Todos los estilos';

  @override
  String get allStylesColors => 'Con estos colores';

  @override
  String get allStylesNote =>
      'Toca uno para volver al fondo con ese estilo. Los colores y la semilla no cambian.';

  @override
  String get backToOriginal => 'Volver al original';

  @override
  String get backToOriginalHint =>
      'Recupera el fondo tal como lo abriste, con su estilo, colores y ajustes.';

  @override
  String get galleryColorsHint => 'Cambia los colores de este fondo';

  @override
  String get galleryToStart => 'Volver al principio';
}
