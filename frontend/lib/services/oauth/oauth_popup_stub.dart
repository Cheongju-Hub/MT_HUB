// 웹이 아닌 플랫폼에서는 팝업 기반 소셜 로그인을 지원하지 않음
Future<Map<String, dynamic>?> openOAuthPopup(String url) async {
  throw UnsupportedError('소셜 로그인 팝업은 웹에서만 지원돼요');
}
