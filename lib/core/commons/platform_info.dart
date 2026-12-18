import 'dart:io' as io;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Safe platform and responsive layout helpers that work on Web and Native.
class PlatformInfo {
  static bool get isWeb => kIsWeb;
  static bool get isAndroid => !kIsWeb && io.Platform.isAndroid;
  static bool get isIOS => !kIsWeb && io.Platform.isIOS;
  static bool get isWindows => !kIsWeb && io.Platform.isWindows;
  static bool get isLinux => !kIsWeb && io.Platform.isLinux;
  static bool get isMacOS => !kIsWeb && io.Platform.isMacOS;
  static bool get isDesktop => isWindows || isLinux || isMacOS;
  static bool get isMobile => isAndroid || isIOS;
  static String get pathSeparator => kIsWeb ? '/' : io.Platform.pathSeparator;
  static Map<String, String> get environment => kIsWeb ? const {} : io.Platform.environment;

  /// Returns true on native mobile or narrow/touch web viewports (mobile web).
  static bool isMobileLayout(BuildContext context) {
    if (isMobile) return true;
    if (isWeb) {
      return MediaQuery.sizeOf(context).width < 768;
    }
    return false;
  }
}
