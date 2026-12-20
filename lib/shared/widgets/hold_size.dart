import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Keeps its child at the size it last had while [hold] is true.
///
/// For something that is kept but not shown, like a terminal in a tab behind
/// another: a hidden child is still laid out, and a terminal re-wraps its
/// whole scrollback each time its size changes. Held, it is not laid out at
/// all while the window is resized or the sidebar slides; once shown again,
/// it takes the size it has then, in one go.
class HoldSize extends SingleChildRenderObjectWidget {
  const HoldSize({super.key, required this.hold, required Widget super.child});

  final bool hold;

  @override
  RenderHoldSize createRenderObject(BuildContext context) => RenderHoldSize(hold: hold);

  @override
  void updateRenderObject(BuildContext context, RenderHoldSize renderObject) => renderObject.hold = hold;
}

class RenderHoldSize extends RenderProxyBox {
  RenderHoldSize({required this._hold});

  bool _hold;
  bool get hold => _hold;
  set hold(bool value) {
    if (value == _hold) return;
    _hold = value;
    markNeedsLayout();
  }

  /// The constraints the child was last laid out with.
  BoxConstraints? _held;

  @override
  void performLayout() {
    final use = _hold && _held != null ? _held! : constraints;
    _held = use;
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    // Unchanged constraints: the child keeps its layout and is not visited.
    child.layout(use, parentUsesSize: true);
    size = constraints.constrain(child.size);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    if (child.size == size) {
      context.paintChild(child, offset);
    } else {
      // Only while held and shown anyway, for the frame it is shown in.
      context.pushClipRect(needsCompositing, offset, Offset.zero & size, (context, offset) {
        context.paintChild(child, offset);
      });
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    return super.hitTestChildren(result, position: position);
  }
}
