import 'package:flutter/foundation.dart';

String resolveDeviceName() {
  if (kIsWeb) {
    return 'web-browser';
  }

  return switch (defaultTargetPlatform) {
    TargetPlatform.android => 'android-director-app',
    TargetPlatform.iOS => 'iphone-director-app',
    TargetPlatform.macOS => 'macos-director-app',
    TargetPlatform.windows => 'windows-director-app',
    TargetPlatform.linux => 'linux-director-app',
    TargetPlatform.fuchsia => 'fuchsia-director-app',
  };
}
