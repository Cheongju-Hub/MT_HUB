// 홈 검색 예시·탐색 인기 키워드가 시연 데이터에서 결과 0건이 되지 않는지
// (검색은 단어를 모두 포함하는 서비스만 보여준다 — search_page _svcMatches와 같은 규칙)
import 'package:flutter_test/flutter_test.dart';
import 'package:space_hub/models/reverse_data.dart';
import 'package:space_hub/services/demo_catalog.dart';

void main() {
  int hits(String query) {
    final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    return demoServices.where((s) {
      final hay = [s.title, s.region, s.category, s.host, s.description, ...s.highlights].join(' ').toLowerCase();
      return words.every(hay.contains);
    }).length;
  }

  for (final q in [...kSearchExamples, ...kPopularKeywords]) {
    test('"$q"로 찾으면 시연 서비스가 나온다', () => expect(hits(q), greaterThan(0)));
  }
}
