import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../services/api_service.dart';

class AlarmSettingsPage extends StatefulWidget {
  final VoidCallback onBack;
  const AlarmSettingsPage({super.key, required this.onBack});
  @override
  State<AlarmSettingsPage> createState() => AlarmSettingsPageState();
}

class AlarmSettingsPageState extends State<AlarmSettingsPage> {
  // ✅ 알림 토글 상태 — 백엔드는 전체 on/off 하나만 지원, 세부 카테고리는 로컬 설정
  bool _notiAll = true;
  bool _notiQuote = true;
  bool _notiChat = true;
  bool _notiReview = false;
  bool _notiMarketing = false;
  bool _notiSystem = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadSetting();
  }

  Future<void> _loadSetting() async {
    // 세부 설정은 기기에 저장된 값을 사용
    final saved = await ApiService.loadNotiPrefs();
    if (!mounted) return;
    setState(() {
      _notiQuote = saved['quote']!;
      _notiChat = saved['chat']!;
      _notiReview = saved['review']!;
      _notiMarketing = saved['marketing']!;
      _notiSystem = saved['system']!;
    });
    _syncAll();
    try {
      final enabled = await ApiService.fetchNotificationsEnabled();
      // 서버에서 전체 꺼짐이면 그대로 반영 (켜짐이면 로컬 세부 설정 유지)
      if (mounted && !enabled) _toggleAll(false);
    } catch (_) {
      // 조회 실패 시 로컬 값 유지
    }
  }

  void _toggleAll(bool val) => setState(() {
    _notiAll = val;
    _notiQuote = val; _notiChat = val;
    _notiReview = val; _notiMarketing = val; _notiSystem = val;
  });

  void _syncAll() {
    final allOn = _notiQuote && _notiChat && _notiReview && _notiMarketing && _notiSystem;
    if (allOn != _notiAll) setState(() => _notiAll = allOn);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: AppColors.surface,
              padding: const EdgeInsets.fromLTRB(4, 8, 18, 8),
              child: Row(
                children: [
                  IconButton(icon: const Icon(Icons.chevron_left, color: AppColors.mid, size: 26), onPressed: widget.onBack),
                  const Text('알림 설정', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
                ],
              ),
            ),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: ListView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.all(18),
                children: [
                  // 전체 알림
                  _buildAlarmSection('전체 알림', [
                    _buildAlarmTile('전체 알림 켜기', '모든 알림을 한 번에 설정해요', _notiAll, (v) => _toggleAll(v)),
                  ]),
                  const SizedBox(height: 12),
                  // 활동 알림
                  _buildAlarmSection('활동 알림', [
                    _buildAlarmTile('견적 알림', '새 견적 도착 및 마감 알림', _notiQuote, (v) { setState(() => _notiQuote = v); _syncAll(); }),
                    _buildAlarmTile('채팅 알림', '새 메시지 도착 알림', _notiChat, (v) { setState(() => _notiChat = v); _syncAll(); }),
                    _buildAlarmTile('리뷰 알림', '리뷰 작성 요청 알림', _notiReview, (v) { setState(() => _notiReview = v); _syncAll(); }),
                  ]),
                  const SizedBox(height: 12),
                  // 기타 알림
                  _buildAlarmSection('기타 알림', [
                    _buildAlarmTile('마케팅 알림', '이벤트 및 혜택 소식', _notiMarketing, (v) { setState(() => _notiMarketing = v); _syncAll(); }),
                    _buildAlarmTile('시스템 알림', '공지 및 서비스 업데이트', _notiSystem, (v) { setState(() => _notiSystem = v); _syncAll(); }),
                  ]),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: _isSaving ? null : () async {
                      setState(() => _isSaving = true);
                      try {
                        await ApiService.saveNotiPrefs({
                          'quote': _notiQuote, 'chat': _notiChat, 'review': _notiReview,
                          'marketing': _notiMarketing, 'system': _notiSystem,
                        });
                        await ApiService.updateNotificationsEnabled(_notiAll);
                      } catch (e) {
                        if (!mounted) return;
                        setState(() => _isSaving = false);
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text('알림 설정 저장에 실패했어요: $e'),
                          behavior: SnackBarBehavior.floating,
                          backgroundColor: AppColors.orange,
                          duration: const Duration(seconds: 2),
                        ));
                        return;
                      }
                      if (!mounted) return;
                      widget.onBack();
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('알림 설정이 저장됐어요! 🔔'),
                        behavior: SnackBarBehavior.floating,
                        backgroundColor: AppColors.green,
                        duration: Duration(seconds: 2),
                      ));
                    },
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: _isSaving
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                        : const Text('저장하기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Colors.white)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAlarmSection(String title, List<Widget> items) {
    return Container(
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border, width: 1.5)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.mid, letterSpacing: 0.2)),
          ),
          ...items,
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  Widget _buildAlarmTile(String title, String subtitle, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.dark)),
                const SizedBox(height: 2),
                Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            thumbColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected) ? AppColors.primary : AppColors.light),
            trackColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.selected) ? AppColors.primary3 : AppColors.border),
          ),
        ],
      ),
    );
  }
}

// 채팅방 더미 데이터
