import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../core/platform/platform_info.dart';

/// Decides between the desktop and the phone layout.
class Layout {
  const Layout._();

  /// Below this width a sidebar, a list and a detail pane no longer fit.
  static const phoneWidth = 700.0;

  /// True on a phone in either orientation, and in any very narrow window.
  /// Tablets and desktops use the sidebar layout.
  static bool isPhone(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return size.width < phoneWidth || (PlatformInfo.isAndroid && size.shortestSide < 600);
  }

  /// True when controls must be large enough for a finger and nothing may
  /// depend on hovering, right-clicking or a keyboard.
  static bool isTouch(BuildContext context) => PlatformInfo.isAndroid || isPhone(context);
}
