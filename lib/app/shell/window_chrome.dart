import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Room the native window buttons take at the top-left of the window.
///
/// On macOS the title bar is transparent and the content runs underneath it
/// (`macos/Runner/MainFlutterWindow.swift`), so the close, minimise and zoom
/// buttons sit over the app: the top 28 px of the left edge stay free of
/// controls, and the buttons span about 72 px from the left. Elsewhere the
/// title bar is native and takes no room inside the app.
abstract final class WindowChrome {
  static double topInset(BuildContext context) =>
      Theme.of(context).platform == TargetPlatform.macOS ? 28 : 0;

  /// Width the macOS buttons need, so a compact sidebar never cuts them.
  static double controlsWidth(BuildContext context) =>
      Theme.of(context).platform == TargetPlatform.macOS ? 80 : 0;

  /// Talks to `MainFlutterWindow.swift`.
  static const channel = MethodChannel('floresta/window');

  /// Whether the app draws its own title bar area: the macOS desktop app.
  /// Windows and Linux keep the native title bar; the web build has none.
  static bool get drawsTitleBar =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  /// Does what a double-click on a title bar does on this Mac (System
  /// Settings > Desktop & Dock: zoom, minimise or nothing). The native
  /// side reads that setting.
  static Future<void> titleBarDoubleClick() async {
    try {
      await channel.invokeMethod<void>('titleBarDoubleClick');
    } on MissingPluginException {
      // An older native shell: nothing to do.
    } on PlatformException {
      // The window refused; a title bar gesture is never worth an error.
    }
  }
}

/// Pointers that went down on a control inside a [TitleBarArea]; the area
/// ignores those. Listeners deeper in the tree see an event first, so a
/// control marks its pointer before the area looks at it.
final _onControls = <int>{};

/// A part of the app that stands in for the macOS title bar (the page
/// header, the sidebar logo): a double-click there zooms the window like a
/// native title bar. Single clicks pass through untouched, so buttons inside
/// keep reacting at once; mark them with [TitleBarControl] so a quick double
/// click on a button never zooms. Does nothing outside the macOS app.
class TitleBarArea extends StatelessWidget {
  const TitleBarArea({super.key, required this.child});

  final Widget child;

  /// Longest gap between the two clicks, as macOS's default.
  static const doubleClickTime = Duration(milliseconds: 500);

  /// How far the pointer may move between the two clicks.
  static const doubleClickSlop = 4.0;

  @override
  Widget build(BuildContext context) => WindowChrome.drawsTitleBar
      ? Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _TitleBarClicks.down,
          child: child,
        )
      : child;
}

/// One double-click tracker for every [TitleBarArea]: areas can overlap
/// (the top-edge strip over the page header), and a click seen by two of
/// them must count once, or the window would zoom and zoom back.
abstract final class _TitleBarClicks {
  static int? _lastPointer;
  static Duration? _lastTime;
  static Offset? _lastPosition;

  static void down(PointerDownEvent e) {
    if (e.pointer == _lastPointer) return;
    _lastPointer = e.pointer;
    final onControl = _onControls.remove(e.pointer);
    if (onControl ||
        e.kind != PointerDeviceKind.mouse ||
        e.buttons != kPrimaryMouseButton) {
      _lastTime = null;
      return;
    }
    final gap = _lastTime == null ? null : e.timeStamp - _lastTime!;
    final isDouble =
        gap != null &&
        gap >= Duration.zero &&
        gap <= TitleBarArea.doubleClickTime &&
        (e.position - _lastPosition!).distance <= TitleBarArea.doubleClickSlop;
    if (isDouble) {
      _lastTime = null;
      WindowChrome.titleBarDoubleClick();
    } else {
      _lastTime = e.timeStamp;
      _lastPosition = e.position;
    }
  }
}

/// A control inside a [TitleBarArea] (a button): clicks on it never count
/// towards a title bar double-click.
class TitleBarControl extends StatelessWidget {
  const TitleBarControl({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => WindowChrome.drawsTitleBar
      ? Listener(onPointerDown: (e) => _onControls.add(e.pointer), child: child)
      : child;
}

/// The window's top edge, where macOS's (transparent) title bar is: a
/// double-click anywhere along it acts like a title bar double-click, on
/// every screen (sidebar, header, setup). Lets every click through to what
/// is below, and covers only the [WindowChrome.topInset] strip, which the
/// app keeps free of controls.
class TitleBarStrip extends StatelessWidget {
  const TitleBarStrip({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!WindowChrome.drawsTitleBar) return child;
    return Stack(
      children: [
        child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: WindowChrome.topInset(context),
          child: const TitleBarArea(child: SizedBox.expand()),
        ),
      ],
    );
  }
}
