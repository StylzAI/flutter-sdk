import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'demo_catalogue.dart';

/// Pictures drawn in code, so demo mode needs no photos and adds nothing to a partner's released app.
@immutable
class StylzDemoImage extends ImageProvider<StylzDemoImage> {
  const StylzDemoImage._(this.product, {required this.worn});

  /// Draws `stylz-demo://product/<handle>` and `stylz-demo://try-on/<handle>`. Null for any other address.
  static StylzDemoImage? forUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'stylz-demo') return null;
    final product = DemoProduct.find(url) ?? demoCatalogue.first;
    return StylzDemoImage._(product, worn: uri.host == 'try-on');
  }

  final DemoProduct product;
  final bool worn;

  @override
  Future<StylzDemoImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(StylzDemoImage key, ImageDecoderCallback decode) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(2);
    worn ? paintDemoShopper(canvas, wearing: product) : _paintProduct(canvas, product);
    final picture = recorder.endRecording();
    final image = picture.toImageSync(600, 800);
    picture.dispose();
    return OneFrameImageStreamCompleter(SynchronousFuture(ImageInfo(image: image)));
  }

  @override
  bool operator ==(Object other) =>
      other is StylzDemoImage && other.product == product && other.worn == worn;

  @override
  int get hashCode => Object.hash(product, worn);
}

const _size = Size(300, 400);

void _paintProduct(Canvas canvas, DemoProduct product) {
  _background(canvas, const Color(0xFFF3EEE7), const Color(0xFFE9E1D6));
  final outline = _laidOut(product.garment) ?? _outline(product.garment);
  final bounds = outline.getBounds();
  final scale = (210 / bounds.width).clamp(0.0, 280 / bounds.height);
  canvas
    ..save()
    ..translate(_size.width / 2, _size.height / 2)
    ..scale(scale)
    ..translate(-bounds.center.dx, -bounds.center.dy);
  _garment(canvas, product, outline);
  canvas.restore();
}

/// A person on a 300 by 400 canvas, wearing [wearing] over plain clothes.
void paintDemoShopper(Canvas canvas, {DemoProduct? wearing}) {
  _background(canvas, const Color(0xFFE6E9E4), const Color(0xFFD5DBD3));
  final skin = Paint()..color = const Color(0xFFB9805A);
  final hair = Paint()..color = const Color(0xFF33231C);
  final limb = Paint()
    ..color = skin.color
    ..strokeWidth = 17
    ..strokeCap = StrokeCap.round
    ..style = PaintingStyle.stroke;
  canvas
    ..drawOval(const Rect.fromLTWH(119, 14, 62, 82), hair)
    ..drawPath(
        _mirrored(const [Offset(150, 74), Offset(140, 76), Offset(138, 98), Offset(150, 108)]),
        skin)
    ..drawPath(
      Path()
        ..moveTo(116, 104)
        ..quadraticBezierTo(98, 160, 92, 212)
        ..moveTo(184, 104)
        ..quadraticBezierTo(202, 160, 208, 212)
        ..moveTo(135, 210)
        ..lineTo(132, 370)
        ..moveTo(165, 210)
        ..lineTo(168, 370),
      limb,
    )
    ..drawOval(const Rect.fromLTWH(126, 24, 48, 58), skin)
    ..drawArc(const Rect.fromLTWH(124, 16, 52, 44), 3.14, 3.14, true, hair);

  final garment = wearing?.garment;
  final wholeBody = garment == DemoGarment.dress || garment == DemoGarment.saree;
  const trousers = DemoProduct('', '', 0, DemoGarment.trousers, 0xFF5A5C63, 0);
  const top = DemoProduct('', '', 0, DemoGarment.top, 0xFFEDEBE6, 0);
  if (!wholeBody && garment?.category != 'Bottoms') _garment(canvas, trousers);
  const covered = {'Tops', 'Kurtas', 'Dresses', 'Sarees', 'Jackets'};
  if (!covered.contains(garment?.category)) _garment(canvas, top);
  if (wearing != null) _garment(canvas, wearing);
}

void _background(Canvas canvas, Color top, Color bottom) => canvas.drawRect(
      Offset.zero & _size,
      Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 400), [top, bottom]),
    );

void _garment(Canvas canvas, DemoProduct product, [Path? laidOut]) {
  final colour = Color(product.colour);
  final outline = laidOut ?? _outline(product.garment);
  final darker = Color.lerp(colour, const Color(0xFF000000), 0.28)!;
  final lighter = Color.lerp(colour, const Color(0xFFFFFFFF), 0.38)!;
  final seam = Paint()
    ..color = darker
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2;
  canvas
    ..drawPath(outline, Paint()..color = colour)
    ..save()
    ..clipPath(outline);
  _pattern(canvas, product.pattern, lighter);
  _details(canvas, product.garment, seam, Paint()..color = darker, Paint()..color = lighter);
  canvas
    ..restore()
    ..drawPath(outline, seam);
}

void _pattern(Canvas canvas, DemoPattern pattern, Color colour) {
  final paint = Paint()
    ..color = colour
    ..strokeWidth = 1.6;
  if (pattern == DemoPattern.dots) {
    for (var row = 0; row < 36; row++) {
      for (var x = row.isEven ? 60.0 : 66.0; x < 240; x += 12) {
        canvas.drawCircle(Offset(x, 60 + row * 10), 1.9, paint);
      }
    }
  }
  if (pattern == DemoPattern.stripes || pattern == DemoPattern.checks) {
    for (var x = 60.0; x < 240; x += 10) {
      canvas.drawLine(Offset(x, 60), Offset(x, 400), paint);
    }
  }
  if (pattern == DemoPattern.checks) {
    for (var y = 60.0; y < 400; y += 10) {
      canvas.drawLine(Offset(60, y), Offset(240, y), paint);
    }
  }
}

void _details(Canvas canvas, DemoGarment garment, Paint seam, Paint dark, Paint light) {
  void line(double x1, double y1, double x2, double y2) =>
      canvas.drawLine(Offset(x1, y1), Offset(x2, y2), seam);
  switch (garment) {
    case DemoGarment.shirt:
    case DemoGarment.kurta:
      line(150, 98, 150, garment == DemoGarment.kurta ? 165 : 230);
      for (var y = 112.0; y < 165; y += 13) {
        canvas.drawCircle(Offset(150, y), 1.8, dark);
      }
    case DemoGarment.jacket:
      line(150, 135, 150, 240);
      line(138, 94, 150, 135);
      line(162, 94, 150, 135);
      line(122, 200, 140, 200);
      line(160, 200, 178, 200);
    case DemoGarment.top:
      line(168, 96, 128, 176);
      line(124, 178, 176, 178);
    case DemoGarment.dress:
      line(126, 178, 174, 178);
      line(112, 235, 188, 235);
      line(102, 285, 198, 285);
    case DemoGarment.trousers:
    case DemoGarment.palazzo:
      line(150, 186, 150, 226);
      line(120, 196, 180, 196);
    case DemoGarment.skirt:
      line(120, 196, 180, 196);
    case DemoGarment.saree:
      canvas.drawPath(
        Path()
          ..moveTo(166, 92)
          ..lineTo(186, 96)
          ..lineTo(140, 214)
          ..lineTo(112, 206)
          ..close(),
        light,
      );
      for (var x = 138.0; x <= 162; x += 6) {
        line(x, 210, x - (150 - x) * 0.6, 376);
      }
      line(96, 366, 204, 366);
    case DemoGarment.bag:
      line(196, 236, 246, 236);
      canvas.drawCircle(const Offset(221, 242), 3, light);
    case DemoGarment.shoes:
      canvas
        ..drawOval(const Rect.fromLTRB(116, 330, 138, 372), dark)
        ..drawOval(const Rect.fromLTRB(162, 330, 184, 372), dark);
    case DemoGarment.earrings:
      break;
  }
}

Path _outline(DemoGarment garment) => switch (garment) {
      DemoGarment.top => _mirrored(const [
          Offset(150, 112), Offset(136, 92), Offset(114, 96), Offset(94, 142), Offset(112, 150),
          Offset(120, 130), Offset(123, 176), Offset(117, 214), Offset(150, 216), //
        ]),
      DemoGarment.shirt => _mirrored(const [
          Offset(150, 100), Offset(137, 91), Offset(113, 97), Offset(82, 206), Offset(99, 211),
          Offset(120, 138), Offset(121, 180), Offset(116, 228), Offset(150, 232), //
        ]),
      DemoGarment.kurta => _mirrored(const [
          Offset(150, 102), Offset(137, 91), Offset(113, 97), Offset(85, 190), Offset(103, 196),
          Offset(120, 138), Offset(122, 180), Offset(103, 306), Offset(150, 310), //
        ]),
      DemoGarment.jacket => _mirrored(const [
          Offset(150, 98), Offset(138, 90), Offset(110, 96), Offset(78, 208), Offset(98, 214),
          Offset(118, 142), Offset(117, 238), Offset(150, 240), //
        ]),
      DemoGarment.dress => _mirrored(const [
          Offset(150, 122), Offset(132, 92), Offset(122, 94), Offset(118, 130), Offset(126, 178),
          Offset(96, 322), Offset(150, 328), //
        ]),
      DemoGarment.saree => _mirrored(const [
          Offset(150, 114), Offset(136, 92), Offset(114, 96), Offset(100, 138), Offset(116, 144),
          Offset(122, 132), Offset(120, 190), Offset(94, 376), Offset(150, 380), //
        ]),
      DemoGarment.trousers => _mirrored(const [
          Offset(150, 186), Offset(120, 186), Offset(114, 226), Offset(120, 370), Offset(144, 370),
          Offset(149, 236), Offset(150, 234), //
        ]),
      DemoGarment.palazzo => _mirrored(const [
          Offset(150, 186), Offset(121, 186), Offset(112, 226), Offset(92, 370), Offset(146, 372),
          Offset(149, 240), Offset(150, 238), //
        ]),
      DemoGarment.skirt => _mirrored(const [
          Offset(150, 186), Offset(121, 186), Offset(110, 226), Offset(92, 316),
          Offset(150, 322), //
        ]),
      DemoGarment.shoes => Path()
        ..addOval(const Rect.fromLTRB(116, 374, 144, 394))
        ..addOval(const Rect.fromLTRB(156, 374, 184, 394)),
      DemoGarment.earrings => _pair(const [
          Offset(124, 62), Offset(129, 74), Offset(124, 86), Offset(119, 74), //
        ]),
      DemoGarment.bag => Path.combine(
          PathOperation.union,
          Path()..addRRect(RRect.fromLTRBR(192, 218, 250, 268, const Radius.circular(9))),
          Path.combine(
            PathOperation.difference,
            Path()..addOval(const Rect.fromLTRB(201, 184, 241, 250)),
            Path()..addOval(const Rect.fromLTRB(206, 189, 236, 245)),
          ),
        ),
    };

/// How small things are arranged for a product picture, where worn positions would look odd.
Path? _laidOut(DemoGarment garment) => switch (garment) {
      DemoGarment.shoes => _pair(const [
          Offset(127, 290), Offset(140, 318), Offset(144, 350), Offset(138, 380), Offset(127, 388),
          Offset(116, 380), Offset(110, 350), Offset(114, 318), //
        ]),
      DemoGarment.earrings => _pair(const [
          Offset(136, 58), Offset(144, 78), Offset(136, 98), Offset(128, 78), //
        ]),
      _ => null,
    };

Offset _flip(Offset point) => Offset(300 - point.dx, point.dy);

/// A symmetrical shape from its left half, listed from the top centre down to the bottom centre.
Path _mirrored(List<Offset> left) =>
    Path()..addPolygon([...left, ...left.reversed.map(_flip)], true);

Path _pair(List<Offset> left) => Path()
  ..addPolygon(left, true)
  ..addPolygon(left.map(_flip).toList(), true);
