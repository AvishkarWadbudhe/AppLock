import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

/// A 3x3 Android-style unlock pattern.
///
/// The widget reports a pattern once the finger is lifted. The parent is
/// responsible for verifying it and displaying any error state, so the grid is
/// immediately cleared for the next attempt.
class PatternLock extends StatefulWidget {
  const PatternLock({
    super.key,
    required this.onCompleted,
    this.enabled = true,
    this.error = false,
    this.minLength = 4,
    this.maxWidth = 300,
  });

  final ValueChanged<List<int>> onCompleted;
  final bool enabled;
  final bool error;
  final int minLength;
  final double maxWidth;

  @override
  State<PatternLock> createState() => _PatternLockState();
}

class _PatternLockState extends State<PatternLock> {
  final List<int> _selected = <int>[];
  Offset? _cursor;
  bool _dragging = false;
  double _side = 300;

  void _start(Offset position, _PatternGeometry geometry) {
    if (!widget.enabled) return;
    setState(() {
      _selected.clear();
      _cursor = position;
      _dragging = true;
    });
    _selectAt(position, geometry);
  }

  void _update(Offset position, _PatternGeometry geometry) {
    if (!widget.enabled || !_dragging) return;
    setState(() => _cursor = position);
    _selectAt(position, geometry);
  }

  void _selectAt(Offset position, _PatternGeometry geometry) {
    final int? index = geometry.indexAt(position);
    if (index == null || _selected.contains(index)) return;

    if (_selected.isNotEmpty) {
      final int? between = _middleBetween(_selected.last, index);
      if (between != null && !_selected.contains(between)) {
        _selected.add(between);
      }
    }
    _selected.add(index);
    HapticFeedback.selectionClick();
  }

  void _end() {
    if (!_dragging) return;
    final List<int> pattern = List<int>.from(_selected);
    setState(() {
      _selected.clear();
      _cursor = null;
      _dragging = false;
    });
    if (pattern.length >= widget.minLength) {
      widget.onCompleted(pattern);
    } else {
      HapticFeedback.lightImpact();
    }
  }

  void _cancel() {
    if (!_dragging) return;
    setState(() {
      _selected.clear();
      _cursor = null;
      _dragging = false;
    });
  }

  /// Automatically includes the dot between two selected dots, matching the
  /// behavior users expect from Android's pattern grid.
  static int? _middleBetween(int from, int to) {
    final int fromRow = from ~/ 3;
    final int fromColumn = from % 3;
    final int toRow = to ~/ 3;
    final int toColumn = to % 3;
    final int rowDelta = toRow - fromRow;
    final int columnDelta = toColumn - fromColumn;

    if (rowDelta.abs() == 2 && columnDelta == 0) {
      return (fromRow + rowDelta ~/ 2) * 3 + fromColumn;
    }
    if (columnDelta.abs() == 2 && rowDelta == 0) {
      return fromRow * 3 + fromColumn + columnDelta ~/ 2;
    }
    if (rowDelta.abs() == 2 && columnDelta.abs() == 2) {
      return 4;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final Color active = widget.error
        ? theme.colorScheme.error
        : theme.colorScheme.primary;
    final Color inactive = theme.brightness == Brightness.dark
        ? Colors.white.withValues(alpha: 0.24)
        : theme.colorScheme.onSurface.withValues(alpha: 0.2);
    final Color fill = theme.colorScheme.surface.withValues(alpha: 0.4);

    return Center(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double side = math.min(constraints.maxWidth, widget.maxWidth);
          _side = side;
          return SizedBox(
            width: side,
            height: side,
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: <Type, GestureRecognizerFactory>{
                _ImmediatePanRecognizer:
                    GestureRecognizerFactoryWithHandlers<
                      _ImmediatePanRecognizer
                    >(_ImmediatePanRecognizer.new, (
                      _ImmediatePanRecognizer recognizer,
                    ) {
                      recognizer.onStart = (DragStartDetails details) {
                        _start(
                          details.localPosition,
                          _PatternGeometry(Size.square(_side)),
                        );
                      };
                      recognizer.onUpdate = (DragUpdateDetails details) {
                        _update(
                          details.localPosition,
                          _PatternGeometry(Size.square(_side)),
                        );
                      };
                      recognizer.onEnd = (_) => _end();
                      recognizer.onCancel = _cancel;
                    }),
              },
              child: CustomPaint(
                painter: _PatternPainter(
                  geometry: _PatternGeometry(Size.square(side)),
                  selected: _selected,
                  cursor: _cursor,
                  dragging: _dragging,
                  activeColor: active,
                  inactiveColor: inactive,
                  fillColor: fill,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A pan recognizer that claims the gesture before a surrounding scroll view
/// can, so drawing a pattern never accidentally scrolls the page.
class _ImmediatePanRecognizer extends PanGestureRecognizer {
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
  }
}

class _PatternGeometry {
  _PatternGeometry(this.size) {
    final double padding = size.width * 0.16;
    final double usable = size.width - padding * 2;
    final double step = usable / 2;
    centers = List<Offset>.generate(9, (int index) {
      final int row = index ~/ 3;
      final int column = index % 3;
      return Offset(padding + column * step, padding + row * step);
    });
    dotRadius = (size.width * 0.032).clamp(5.0, 11.0);
    activeRadius = (size.width * 0.05).clamp(9.0, 17.0);
    hitRadius = step * 0.52;
  }

  final Size size;
  late final List<Offset> centers;
  late final double dotRadius;
  late final double activeRadius;
  late final double hitRadius;

  int? indexAt(Offset position) {
    int? closest;
    double closestDistance = double.infinity;
    for (int index = 0; index < centers.length; index++) {
      final double distance = (centers[index] - position).distance;
      if (distance < closestDistance) {
        closestDistance = distance;
        closest = index;
      }
    }
    if (closestDistance > hitRadius) return null;
    return closest;
  }
}

class _PatternPainter extends CustomPainter {
  _PatternPainter({
    required this.geometry,
    required this.selected,
    required this.cursor,
    required this.dragging,
    required this.activeColor,
    required this.inactiveColor,
    required this.fillColor,
  });

  final _PatternGeometry geometry;
  final List<int> selected;
  final Offset? cursor;
  final bool dragging;
  final Color activeColor;
  final Color inactiveColor;
  final Color fillColor;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint inactive = Paint()..color = inactiveColor;
    final Paint inner = Paint()..color = fillColor.withValues(alpha: 0.6);

    for (int index = 0; index < geometry.centers.length; index++) {
      final Offset center = geometry.centers[index];
      if (!selected.contains(index)) {
        canvas.drawCircle(center, geometry.dotRadius, inactive);
        canvas.drawCircle(center, geometry.dotRadius * 0.34, inner);
      }
    }

    if (selected.isEmpty) return;

    final Paint line = Paint()
      ..color = activeColor
      ..strokeWidth = geometry.size.width * 0.018
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final Path path = Path()
      ..moveTo(
        geometry.centers[selected.first].dx,
        geometry.centers[selected.first].dy,
      );
    for (int index = 1; index < selected.length; index++) {
      final Offset point = geometry.centers[selected[index]];
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(path, line);

    if (dragging && cursor != null) {
      final Offset last = geometry.centers[selected.last];
      final Paint trail = Paint()
        ..color = activeColor.withValues(alpha: 0.45)
        ..strokeWidth = geometry.size.width * 0.014
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(last, cursor!, trail);
    }

    for (final int index in selected) {
      final Offset center = geometry.centers[index];
      canvas.drawCircle(
        center,
        geometry.activeRadius,
        Paint()..color = activeColor.withValues(alpha: 0.2),
      );
      canvas.drawCircle(
        center,
        geometry.dotRadius * 1.2,
        Paint()..color = activeColor,
      );
      canvas.drawCircle(
        center,
        geometry.dotRadius * 0.35,
        Paint()..color = fillColor,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PatternPainter oldDelegate) => true;
}
