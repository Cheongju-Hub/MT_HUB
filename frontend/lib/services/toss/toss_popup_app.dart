import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../core/theme.dart';
import '../../main.dart' show rootNavigatorKey;
import '../../models/payment.dart';
import '../../widgets/common.dart';
import 'toss_result.dart';

/// 결제창 페이지(web/toss_pay.html)가 배포된 주소
const _webBase = String.fromEnvironment('WEB_BASE_URL', defaultValue: 'https://mthubtest.vercel.app');

/// 앱에서는 배포된 결제창 페이지를 WebView로 열고, 인증이 끝나면 paymentKey를 돌려준다
/// 사용자가 취소하면 PaymentException(canceled: true), 실패하면 PaymentException.
Future<String> openTossPayment(PaymentPrepare prepare, PayMethod method) async {
  final navigator = rootNavigatorKey.currentState;
  if (navigator == null) throw const PaymentException('결제창을 열지 못했어요. 다시 시도해주세요');
  final url = Uri.parse('$_webBase/toss_pay.html').replace(queryParameters: {
    'clientKey': prepare.clientKey ?? '',
    'customerKey': prepare.customerKey ?? '',
    'orderId': prepare.paymentId,
    'orderName': prepare.orderName,
    'amount': '${prepare.amount}',
    'method': method.code,
  });
  final result = await navigator.push<Map<String, dynamic>>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => TossPaymentPage(url: url),
  ));
  if (result == null) throw const PaymentException('결제를 취소했어요', canceled: true);
  return paymentKeyFromResult(result, prepare);
}

class TossPaymentPage extends StatefulWidget {
  final Uri url;
  const TossPaymentPage({super.key, required this.url});

  @override
  State<TossPaymentPage> createState() => _TossPaymentPageState();
}

class _TossPaymentPageState extends State<TossPaymentPage> {
  late final WebViewController _web;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('SpaceHubToss', onMessageReceived: _onResult)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: _onNavigation,
        onPageFinished: (_) {
          if (mounted) setState(() => _loading = false);
        },
        onWebResourceError: (e) {
          if (e.isForMainFrame == true && mounted) setState(() { _failed = true; _loading = false; });
        },
      ));
    _web.loadRequest(widget.url);
  }

  void _onResult(JavaScriptMessage message) {
    if (!mounted) return;
    try {
      Navigator.of(context).pop(jsonDecode(message.message) as Map<String, dynamic>);
    } catch (_) {
      Navigator.of(context).pop(<String, dynamic>{'status': 'fail'});
    }
  }

  /// http가 아닌 주소는 카드사·간편결제 앱 호출이다 — WebView 대신 그 앱을 연다
  NavigationDecision _onNavigation(NavigationRequest request) {
    final scheme = Uri.tryParse(request.url)?.scheme;
    if (scheme == 'http' || scheme == 'https' || scheme == 'about' || scheme == 'blob' || scheme == 'data') {
      return NavigationDecision.navigate;
    }
    _openApp(request.url);
    return NavigationDecision.prevent;
  }

  Future<void> _openApp(String url) async {
    final link = parseAppLink(url);
    var opened = false;
    if (link != null) {
      opened = await _launch(link.uri);
      if (!opened && link.package != null) {
        opened = await _launch(Uri.parse('market://details?id=${link.package}'));
      }
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('결제 앱을 열지 못했어요. 앱이 설치돼 있는지 확인해주세요'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
      ));
    }
  }

  Future<bool> _launch(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  Future<void> _confirmCancel() async {
    final navigator = Navigator.of(context);
    final cancel = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('결제를 취소할까요?', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        content: const Text('진행 중인 결제가 중단돼요.', style: TextStyle(fontSize: 13, color: AppColors.mid)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('계속 결제', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('결제 취소', style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w900))),
        ],
      ),
    );
    if (cancel == true && mounted) navigator.pop();
  }

  void _retry() {
    setState(() { _failed = false; _loading = true; });
    _web.loadRequest(widget.url);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) _confirmCancel(); },
      child: Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          backgroundColor: AppColors.surface,
          elevation: 0,
          title: const Text('결제', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
          leading: IconButton(tooltip: '닫기', icon: const Icon(Icons.close_rounded, color: AppColors.mid), onPressed: _confirmCancel),
        ),
        body: _failed
            ? ErrorView(message: '결제창을 불러오지 못했어요', onRetry: _retry)
            : Stack(
                children: [
                  WebViewWidget(controller: _web),
                  if (_loading) const Center(child: CircularProgressIndicator(color: AppColors.primary)),
                ],
              ),
      ),
    );
  }
}
