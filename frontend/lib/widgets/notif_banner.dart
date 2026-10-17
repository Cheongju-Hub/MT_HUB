import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';

// ════════════════════════════════════════════════
// 앱 안 알림 배너 — 위에서 내려오는 반투명 카드 (iOS 알림 스타일)
//  · 앱이 켜져 있을 때 들어온 알림을 보여준다.
//  · 앱이 꺼져 있을 때(잠금화면) 알림은 FCM 푸시가 붙어야 가능 — docs/ai_pick_api.md 참고
// ════════════════════════════════════════════════
OverlayEntry? _current;
Timer? _timer;

void showNotifBanner(
  BuildContext context, {
  required String title,
  required String body,
  String appName = 'SPACE HUB',
  VoidCallback? onTap,
  Duration duration = const Duration(seconds: 5),
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _dismiss();
  final key = GlobalKey<_NotifBannerState>();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _NotifBanner(
      key: key,
      appName: appName,
      title: title,
      body: body,
      onTap: () {
        _dismiss();
        onTap?.call();
      },
      onClosed: () {
        if (_current == entry) _dismiss();
      },
    ),
  );
  _current = entry;
  overlay.insert(entry);
  _timer = Timer(duration, () => key.currentState?.close());
}

void _dismiss() {
  _timer?.cancel();
  _timer = null;
  _current?.remove();
  _current = null;
}

class _NotifBanner extends StatefulWidget {
  final String appName;
  final String title;
  final String body;
  final VoidCallback onTap;
  final VoidCallback onClosed;
  const _NotifBanner({super.key, required this.appName, required this.title, required this.body, required this.onTap, required this.onClosed});

  @override
  State<_NotifBanner> createState() => _NotifBannerState();
}

class _NotifBannerState extends State<_NotifBanner> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 320))..forward();
  late final _slide = Tween(begin: const Offset(0, -1.3), end: Offset.zero)
      .chain(CurveTween(curve: Curves.easeOutCubic))
      .animate(_anim);

  Future<void> close() async {
    if (!mounted) return;
    await _anim.reverse();
    widget.onClosed();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: SafeArea(
        child: SlideTransition(
          position: _slide,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: GestureDetector(
                  onTap: widget.onTap,
                  onVerticalDragEnd: (d) {
                    if ((d.primaryVelocity ?? 0) < 0) close();
                  },
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                      child: Material(
                        color: const Color(0xCC3A2370),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(22),
                            border: Border.all(color: const Color(0x33FFFFFF)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      gradient: const LinearGradient(colors: [Color(0xFFF56CC0), Color(0xFFB24DF0)]),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Icon(Icons.auto_awesome, size: 13, color: Colors.white),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(widget.appName,
                                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white)),
                                  ),
                                  const Text('지금', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400, color: Color(0xB3FFFFFF))),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(widget.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: Colors.white)),
                              const SizedBox(height: 3),
                              Text(widget.body,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: Color(0xCCFFFFFF), height: 1.4)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
