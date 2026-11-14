import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:space_hub/main.dart';

// 웹(전시 노트북)에서 마우스로 끌어도 가로 칩·사진 줄이 넘어가야 한다 — Flutter 기본값은 터치만 끌기 허용
void main() {
  testWidgets('앱 전체 스크롤은 마우스·트랙패드 끌기도 받는다', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const SpaceHubApp());
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    final ctx = tester.element(find.byType(Scaffold).first);
    final devices = app.scrollBehavior!.dragDevices;
    expect(devices, containsAll([PointerDeviceKind.touch, PointerDeviceKind.mouse, PointerDeviceKind.trackpad]));
    expect(ScrollConfiguration.of(ctx).dragDevices, contains(PointerDeviceKind.mouse));
  });
}
