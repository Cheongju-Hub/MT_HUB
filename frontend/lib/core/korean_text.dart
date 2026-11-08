import 'package:flutter/widgets.dart';

/// 한글은 글자마다 줄을 바꿀 수 있어, 큰 글씨 설정이나 좁은 화면에서 "보세/요"처럼 끝 글자만 다음 줄로 떨어진다.
/// 단어 안 글자 사이에 단어 결합 문자(U+2060, 폭 0)를 넣어 띄어쓰기에서만 줄을 바꾸게 한다.
/// 화면 폭보다 긴 한 단어는 Flutter가 알아서 글자 단위로 끊는다. 큰 제목·부제·빈 화면 안내처럼 짧은 문장에만 쓴다.
String keepWords(String s) => s.splitMapJoin(
      RegExp(r'\s+'),
      onMatch: (m) => m[0]!,
      onNonMatch: (word) => word.characters.join('⁠'),
    );
