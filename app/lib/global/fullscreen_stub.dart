import 'package:flutter/foundation.dart';

bool get isTouchPrimary => false;

final ValueNotifier<bool> isFullscreen = ValueNotifier(false);

bool fullscreenEverEntered = false;

Future<bool> enterFullscreenLandscape() async => true;
