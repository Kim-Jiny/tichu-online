import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

enum HeaderSlot { back, title, actions }

/// A page's back button, title and actions on one line while the title can be
/// read there. When it cannot, the title takes the line underneath.
///
/// Measured rather than decided from the screen's width: how much room is left
/// depends on the language, the text size and how long a balance has grown.
class HeaderLayout
    extends SlottedMultiChildRenderObjectWidget<HeaderSlot, RenderBox> {
  const HeaderLayout({
    super.key,
    required this.back,
    required this.title,
    required this.actions,
  });

  final Widget back;

  /// Has to be able to give its natural width, and to shrink below it.
  final Widget title;
  final Widget actions;

  @override
  Iterable<HeaderSlot> get slots => HeaderSlot.values;

  @override
  Widget childForSlot(HeaderSlot slot) => switch (slot) {
    HeaderSlot.back => back,
    HeaderSlot.title => title,
    HeaderSlot.actions => actions,
  };

  @override
  SlottedContainerRenderObjectMixin<HeaderSlot, RenderBox> createRenderObject(
    BuildContext context,
  ) => _RenderHeader();
}

class _RenderHeader extends RenderBox
    with SlottedContainerRenderObjectMixin<HeaderSlot, RenderBox> {
  static const double _gap = 10;
  static const double _lineGap = 8;

  /// A title may shrink this far before it is moved to its own line.
  static const double _smallest = 0.85;

  static BoxParentData _data(RenderBox child) =>
      child.parentData! as BoxParentData;

  @override
  void performLayout() {
    final back = childForSlot(HeaderSlot.back)!;
    final title = childForSlot(HeaderSlot.title)!;
    final actions = childForSlot(HeaderSlot.actions)!;
    final width = constraints.maxWidth;

    back.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
    final beside = back.size.width + _gap;
    actions.layout(
      BoxConstraints(maxWidth: math.max(0, width - beside)),
      parentUsesSize: true,
    );
    final room = width - beside - actions.size.width;
    final wanted = title.getMaxIntrinsicWidth(double.infinity) * _smallest;
    final stacked = actions.size.width > 0 && room < wanted;
    title.layout(
      BoxConstraints(maxWidth: stacked ? width : math.max(0, room)),
      parentUsesSize: true,
    );

    final double line = math.max(
      back.size.height,
      math.max(actions.size.height, stacked ? 0 : title.size.height),
    );
    double middle(RenderBox child) => (line - child.size.height) / 2.0;
    _data(back).offset = Offset(0.0, middle(back));
    _data(actions).offset = Offset(width - actions.size.width, middle(actions));
    _data(title).offset = stacked
        ? Offset(0, line + _lineGap)
        : Offset(beside, middle(title));
    size = constraints.constrain(
      Size(width, stacked ? line + _lineGap + title.size.height : line),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in children) {
      context.paintChild(child, offset + _data(child).offset);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final child in children) {
      final hit = result.addWithPaintOffset(
        offset: _data(child).offset,
        position: position,
        hitTest: (result, transformed) =>
            child.hitTest(result, position: transformed),
      );
      if (hit) return true;
    }
    return false;
  }
}
