import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Keeps [content] centered even when [footer] appears asynchronously.
/// When the two no longer fit, use the available space above the content
/// before allowing the whole group to scroll.
class CenteredContent extends StatelessWidget {
  const CenteredContent({
    super.key,
    required this.content,
    this.footer = const SizedBox.shrink(),
    this.topInset = 0,
  });

  final Widget content;
  final Widget footer;

  /// Height of chrome above the viewport with no matching bar below it.
  /// Balance it only when there's room, without adding blank scroll extent.
  final double topInset;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight),
        child: _ContentLayout(topInset: topInset, children: [content, footer]),
      ),
    ),
  );
}

class _ContentLayout extends MultiChildRenderObjectWidget {
  const _ContentLayout({required this.topInset, required super.children});

  final double topInset;

  @override
  _RenderContent createRenderObject(BuildContext context) => _RenderContent(topInset);

  @override
  void updateRenderObject(BuildContext context, _RenderContent renderObject) {
    renderObject.topInset = topInset;
  }
}

class _ContentParentData extends ContainerBoxParentData<RenderBox> {}

// Measure both children once. The footer can wrap or disappear, so a fixed
// bottom inset or an estimate from the window width cannot center this.
class _RenderContent extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _ContentParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _ContentParentData> {
  _RenderContent(this._topInset);
  double _topInset;

  set topInset(double value) {
    if (value == _topInset) return;
    _topInset = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ContentParentData) {
      child.parentData = _ContentParentData();
    }
  }

  @override
  void performLayout() {
    final body = firstChild!..layout(constraints.loosen(), parentUsesSize: true);
    final footer = lastChild!..layout(constraints.loosen(), parentUsesSize: true);
    final total = body.size.height + footer.size.height;
    size = constraints.constrain(Size(constraints.maxWidth, total));
    final top = ((size.height - body.size.height - _topInset) / 2).clamp(
      0.0,
      size.height - total,
    );
    void place(RenderBox child, double y) {
      final data = child.parentData! as _ContentParentData;
      data.offset = Offset((size.width - child.size.width) / 2, y);
    }

    place(body, top);
    place(footer, top + body.size.height);
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
