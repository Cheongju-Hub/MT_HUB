import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/widgets/common.dart';

TextEditingValue _type(TextInputFormatter f, String before, String after, {int? cursor}) => f.formatEditUpdate(
      TextEditingValue(text: before, selection: TextSelection.collapsed(offset: before.length)),
      TextEditingValue(text: after, selection: TextSelection.collapsed(offset: cursor ?? after.length)),
    );

void main() {
  test('금액 입력: 콤마를 넣고 문자는 버린다', () {
    expect(_type(NumberInputFormatter.won, '', '1430000').text, '1,430,000');
    expect(_type(NumberInputFormatter.won, '', '1.5만').text, '15');
    expect(_type(NumberInputFormatter.won, '', 'abc').text, '');
    expect(_type(NumberInputFormatter.won, '', '0012').text, '12');
  });

  test('금액 입력: 서버 Integer를 넘는 자릿수는 받지 않는다', () {
    expect(_type(NumberInputFormatter.won, '999,999,999', '9999999990').text, '999,999,999');
    expect(digitsOf('999,999,999'), 999999999);
  });

  test('금액 입력: 가운데를 고쳐도 커서가 같은 숫자 뒤에 남는다', () {
    // 1,430,000에서 "4" 뒤에 5를 넣음 → 14,530,000, 커서는 5 뒤
    final v = _type(NumberInputFormatter.won, '1,430,000', '1,4530,000', cursor: 4);
    expect(v.text, '14,530,000');
    expect(v.selection.baseOffset, 4);
  });

  test('금액 입력: 콤마 바로 뒤에서 지우면 그 앞 숫자가 지워진다', () {
    // "1,|430,000"에서 지우기 → 콤마만 빠져 다시 같은 글로 돌아오면 아무리 눌러도 안 지워졌다
    final v = NumberInputFormatter.won.formatEditUpdate(
      const TextEditingValue(text: '1,430,000', selection: TextSelection.collapsed(offset: 2)),
      const TextEditingValue(text: '1430,000', selection: TextSelection.collapsed(offset: 1)),
    );
    expect(v.text, '430,000');
    expect(v.selection.baseOffset, 0);
  });

  test('금액 입력: 콤마 앞에서 Delete 키 → 그 뒤 숫자가 지워진다(앞 숫자 아님)', () {
    final v = NumberInputFormatter.won.formatEditUpdate(
      const TextEditingValue(text: '1,234,000', selection: TextSelection.collapsed(offset: 1)),
      const TextEditingValue(text: '1234,000', selection: TextSelection.collapsed(offset: 1)),
    );
    expect(v.text, '134,000');
    expect(v.selection.baseOffset, 1);
  });

  test('금액 입력: 전체 선택 뒤 같은 숫자를 콤마 없이 붙여넣어도 그대로', () {
    final v = NumberInputFormatter.won.formatEditUpdate(
      const TextEditingValue(text: '1,000', selection: TextSelection(baseOffset: 0, extentOffset: 5)),
      const TextEditingValue(text: '1000', selection: TextSelection.collapsed(offset: 4)),
    );
    expect(v.text, '1,000');
  });

  test('인원 입력: 숫자 4자리까지', () {
    expect(_type(NumberInputFormatter.people, '', '20명').text, '20');
    expect(_type(NumberInputFormatter.people, '1000', '10000').text, '1000');
  });

  test('digitsOf', () {
    expect(digitsOf(''), isNull);
    expect(digitsOf('1,140,000'), 1140000);
  });
}
