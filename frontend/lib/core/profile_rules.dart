import 'package:flutter/services.dart';

/// 회원정보 입력 규칙 — 이름·전화번호 (팀 테스트 11/11: "조한서;ㅏㅏㅏ", "010-5349-8719ㄹㅇㄴㄹㄴㅇ"가 그대로 저장됐다)

/// 이름: 2~20자, 완성된 한글·영문·숫자·공백만. 틀리면 안내 문구, 맞으면 null
/// [before]와 같으면(이름을 안 바꿨으면) 검사하지 않는다 — 소셜 로그인 닉네임처럼 규칙 밖의 기존 이름이어도
/// 전화번호만 바꾸는 저장이 막히면 안 된다
String? nameError(String raw, {String? before}) {
  final name = raw.trim();
  if (before != null && name == before.trim()) return null;
  if (name.isEmpty) return '이름을 입력해주세요';
  if (name.length < 2 || name.length > 20) return '이름은 2~20자로 입력해주세요';
  if (RegExp(r'[ㄱ-ㅎㅏ-ㅣ]').hasMatch(name)) return '이름에 완성되지 않은 글자(ㄱ, ㅏ 등)가 있어요';
  if (!RegExp(r'^[가-힣a-zA-Z0-9 ]+$').hasMatch(name)) return '이름은 한글·영문·숫자만 쓸 수 있어요';
  return null;
}

/// 숫자만 남긴 휴대폰 번호
String phoneDigits(String raw) => raw.replaceAll(RegExp(r'\D'), '');

/// 휴대폰 번호: 비워 두거나 01X로 시작하는 10~11자리. 틀리면 안내 문구, 맞으면 null
String? phoneError(String raw) {
  final d = phoneDigits(raw);
  if (d.isEmpty) return null; // 전화번호는 선택 입력
  if (!RegExp(r'^01[016789]\d{7,8}$').hasMatch(d)) return '휴대폰 번호를 확인해주세요 (예: 010-1234-5678)';
  return null;
}

/// 010-1234-5678 꼴로 — 숫자가 아니면 그대로 둔다
String formatPhone(String raw) {
  final d = phoneDigits(raw);
  if (d.length < 4) return d;
  if (d.length < 8) return '${d.substring(0, 3)}-${d.substring(3)}';
  final mid = d.length == 11 ? 4 : 3;
  return '${d.substring(0, 3)}-${d.substring(3, 3 + mid)}-${d.substring(3 + mid)}';
}

/// 입력하는 동안 숫자만 받고 하이픈을 자동으로 넣는다 (최대 11자리)
class PhoneInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var d = phoneDigits(newValue.text);
    if (d.length > 11) d = d.substring(0, 11);
    final text = formatPhone(d);
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}
