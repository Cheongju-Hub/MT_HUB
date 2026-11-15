import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/widgets/common.dart';

/// 진행 창은 자기만 닫는다 — 기다리는 사이 알림 배너로 다른 화면이 위에 열려도 그 화면을 닫지 않는다
void main() {
  testWidgets('기다리는 사이 열린 화면은 남고 진행 창만 닫힌다', (tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: key, home: const Scaffold(body: Text('홈'))));
    final done = Completer<void>();
    final ctx = tester.element(find.text('홈'));
    final run = runWithProgress(ctx, () => done.future, label: '처리하고 있어요');
    await tester.pump();
    expect(find.text('처리하고 있어요'), findsOneWidget);
    key.currentState!.push(MaterialPageRoute(builder: (_) => const Scaffold(body: Text('알림으로 연 화면'))));
    await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2)).catchError((_) => 0);
    done.complete();
    await run;
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('알림으로 연 화면'), findsOneWidget);
    expect(find.text('처리하고 있어요'), findsNothing);
  });

  testWidgets('평소에는 진행 창이 닫히고 결과를 돌려준다', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Text('홈'))));
    final ctx = tester.element(find.text('홈'));
    final value = runWithProgress(ctx, () async => 7);
    await tester.pump();
    expect(await value, 7);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('처리하고 있어요'), findsNothing);
    expect(find.text('홈'), findsOneWidget);
  });
}
