import 'package:lexstream/core/commons/platform_info.dart';

import 'package:lexstream/ui/models/widgets/player/desktopControls/desktopControls.dart';
import 'package:lexstream/ui/models/widgets/player/mobileControls/mobileControls.dart';
import 'package:material_ui/material_ui.dart';

/// A wrapper class for selecting platform-specific controls
class Controls extends StatelessWidget {
  const Controls({super.key});

  @override
  Widget build(BuildContext context) {
    return PlatformInfo.isAndroid || PlatformInfo.isIOS
        ? const MobileControls()
        : const DesktopControls();
  }
}
