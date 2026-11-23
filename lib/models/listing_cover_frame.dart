class ListingCoverFrame {
  const ListingCoverFrame({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  static const aspectRatio = 16 / 9;

  final double left;
  final double top;
  final double width;
  final double height;

  Map<String, double> toMap() => {
    'left': left,
    'top': top,
    'width': width,
    'height': height,
  };

  static ListingCoverFrame? fromMap(Object? value) {
    if (value is! Map) return null;
    final left = value['left'];
    final top = value['top'];
    final width = value['width'];
    final height = value['height'];
    if (left is! num ||
        top is! num ||
        width is! num ||
        height is! num ||
        ![left, top, width, height].every((part) => part.isFinite) ||
        left < 0 ||
        top < 0 ||
        width < .0005 ||
        height < .0005 ||
        left + width > 1.000001 ||
        top + height > 1.000001) {
      return null;
    }

    return ListingCoverFrame(
      left: left.toDouble(),
      top: top.toDouble(),
      width: width.toDouble(),
      height: height.toDouble(),
    );
  }
}
