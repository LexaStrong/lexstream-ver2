import 'package:flutter/widgets.dart';

enum TitleBarStyle { normal, hidden }

class _WindowManagerStub {
  Future<void> ensureInitialized() async {}
  Future<void> setTitleBarStyle(TitleBarStyle titleBarStyle, {bool windowButtonVisibility = true}) async {}
  Future<void> setResizable(bool isResizable) async {}
  Future<void> setAlwaysOnTop(bool isAlwaysOnTop) async {}
  Future<void> setSize(Size size) async {}
  Future<void> setPosition(Offset position) async {}
  Future<void> maximize() async {}
  Future<void> unmaximize() async {}
  Future<bool> isMaximized() async => false;
  Future<Size> getSize() async => Size.zero;
  Future<Offset> getPosition() async => Offset.zero;
  Future<void> setAlignment(Alignment alignment) async {}
  Future<void> setFullScreen(bool isFullScreen) async {}
  Future<void> minimize() async {}
  Future<void> close() async {}
  Future<void> startDragging() async {}
}

class DragToMoveArea extends StatelessWidget {
  final Widget child;
  const DragToMoveArea({super.key, required this.child});

  @override
  Widget build(BuildContext context) => child;
}

final windowManager = _WindowManagerStub();
