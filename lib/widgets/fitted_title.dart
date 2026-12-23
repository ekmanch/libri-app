import 'package:material_ui/material_ui.dart';

/// A one-line title that steps down through [sizes] until the text fits, and
/// cuts off with an ellipsis at the smallest size (Plans › Halloween touches to
/// Christmas, long plan name).
class FittedTitle extends StatelessWidget {
  const FittedTitle(
    this.text, {
    super.key,
    required this.style,
    required this.sizes,
  });

  final String text;
  final TextStyle style;

  /// Font sizes to try, largest first.
  final List<double> sizes;

  static TextStyle _styled(TextStyle style, double size) =>
      style.copyWith(fontSize: size, letterSpacing: -0.02 * size);

  /// The width [text] needs on one line at [size], as this widget draws it,
  /// with a pixel to spare so a borderline fit cannot come out as an
  /// ellipsis. For a neighbor that shows only when the title still fits.
  static double widthAt(
    BuildContext context,
    String text,
    TextStyle style,
    double size,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: _styled(style, size)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width + 1;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        TextStyle styled(double size) => _styled(style, size);
        var chosen = sizes.last;
        for (final size in sizes) {
          // Measure exactly what will be drawn.
          if (widthAt(context, text, style, size) <= constraints.maxWidth) {
            chosen = size;
            break;
          }
        }
        return Text(
          text,
          style: styled(chosen),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      },
    );
  }
}
