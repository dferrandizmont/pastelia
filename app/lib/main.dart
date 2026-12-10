import 'package:flutter/material.dart';

import 'app/app_scope.dart';
import 'ui/app.dart';
import 'ui/orientation_policy.dart';
import 'ui/theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicenses();
  runApp(
    const PasteliaBootstrap(
      load: AppServices.load,
      onOrientations: OrientationPolicy.setSystem,
    ),
  );
}
