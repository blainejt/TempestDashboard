// Tempest Console
// FB Changed (20261212): created this file. It exposes the app controller to
// the widgets. The real instance is injected in main().

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_controller.dart';

final appControllerProvider = ChangeNotifierProvider<AppController>(
  (ref) => throw UnimplementedError('AppController must be provided in main()'),
);
