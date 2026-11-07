// 앱·웹 아이콘 생성기 — 디자인을 바꿀 때만 직접 실행한다
// flutter test test/tools/gen_app_icons_test.dart
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

const _top = ui.Color(0xFF2B50FF);
const _bottom = ui.Color(0xFF6D84FF);
const _white = ui.Color(0xFFFFFFFF);

/// 파란 배경 위의 허브 — 가운데 원에서 네 방향 노드로 이어진다
void _paint(ui.Canvas canvas, double size, {required bool rounded, required double scale}) {
  final rect = ui.Rect.fromLTWH(0, 0, size, size);
  final bg = ui.Paint()
    ..shader = ui.Gradient.linear(ui.Offset.zero, ui.Offset(size, size), const [_top, _bottom]);
  if (rounded) {
    canvas.drawRRect(ui.RRect.fromRectAndRadius(rect, ui.Radius.circular(size * 0.22)), bg);
  } else {
    canvas.drawRect(rect, bg);
  }

  final c = ui.Offset(size / 2, size / 2);
  final reach = size * 0.29 * scale;
  final line = ui.Paint()
    ..color = _white
    ..strokeWidth = size * 0.052 * scale
    ..strokeCap = ui.StrokeCap.round;
  final dot = ui.Paint()..color = _white;
  for (var i = 0; i < 4; i++) {
    final a = math.pi / 4 + i * math.pi / 2;
    final p = c + ui.Offset(math.cos(a), math.sin(a)) * reach;
    canvas.drawLine(c, p, line);
    canvas.drawCircle(p, size * 0.082 * scale, dot);
  }
  canvas.drawCircle(c, size * 0.15 * scale, dot);
  canvas.drawCircle(c, size * 0.062 * scale, ui.Paint()..color = _top);
}

Future<void> _write(String path, int size, {bool rounded = true, double scale = 1}) async {
  final recorder = ui.PictureRecorder();
  _paint(ui.Canvas(recorder), size.toDouble(), rounded: rounded, scale: scale);
  final image = await recorder.endRecording().toImage(size, size);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(bytes!.buffer.asUint8List());
}

void main() {
  test('아이콘 생성', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const android = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
    for (final e in android.entries) {
      await _write('android/app/src/main/res/mipmap-${e.key}/ic_launcher.png', e.value);
    }
    await _write('web/favicon.png', 64);
    await _write('web/icons/Icon-192.png', 192);
    await _write('web/icons/Icon-512.png', 512);
    // 마스크 아이콘은 잘려도 되도록 꽉 채우고 그림을 안쪽으로 줄인다
    await _write('web/icons/Icon-maskable-192.png', 192, rounded: false, scale: 0.72);
    await _write('web/icons/Icon-maskable-512.png', 512, rounded: false, scale: 0.72);
  });
}
