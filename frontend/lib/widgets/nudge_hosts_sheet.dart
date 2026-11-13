import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../core/korean_text.dart';
import '../models/models.dart';
import '../models/reverse_data.dart';
import '../models/user_session.dart';
import '../services/api_service.dart';
import 'common.dart';

/// 요청 보여 주기 — 제안을 기다리는 손님이 맞는 사장님들에게 "내 요청 봐 주세요"를 보낸다.
///
/// 역매칭은 사장님이 요청 보드를 열어야 시작되는데, 실서버에서는 키워드를 등록한 사장님에게만 새 요청 알림이 간다.
/// 손님이 그냥 기다리면 아무 일도 안 일어날 수 있어서, 손님이 직접 맞는 곳을 골라 알린다.
/// 서버는 AI 픽 알림(`POST /ai-pick/notifications`)을 그대로 쓴다 — 요청 ID도 함께 보내 두어
/// 서버가 알림 대상을 이 요청으로 잡으면(backend_todo) 사장님이 알림을 누르자마자 이 요청이 열린다.

/// 요청별로 이미 보낸 서비스 — 같은 사장님께 두 번 보내지 않는다 (이번 실행 동안)
final nudgedServices = ValueNotifier<Map<String, Set<String>>>(const {});

Set<String> nudgedFor(String postId) => nudgedServices.value[postId] ?? const {};

/// 한 번에 고를 수 있는 최대 곳 수 — 알림이 스팸처럼 느껴지지 않게
const kNudgeMax = 5;

/// 이 요청을 보여 줄 만한 서비스 — 같은 카테고리, 내 서비스·이 요청에 이미 제안한·거절한 사장님 제외,
/// 사장님당 한 곳. 인원 수용 > 예산 안 > 지역 > 평점 순 (홈 "내 요청에 맞는 곳"과 같은 기준에 지역을 더함)
List<NudgeCandidate> nudgeCandidates(PostData post) {
  final me = UserSession.instance.userId;
  final mine = ApiService.isMockMode ? ApiService.mockMyServiceIds : const <String>{};
  final bidHostIds = {for (final b in post.bids) if (b.hostId != null) b.hostId};
  final bidHostNames = {for (final b in post.bids) b.hostName};
  final list = <NudgeCandidate>[];
  final seenHosts = <String>{};
  final all = kServices
      .where((s) => s.category == post.cat && !mine.contains(s.id) && (me == null || s.hostId != me))
      .where((s) => !myRejectedHostIds.contains(s.hostId) && !bidHostIds.contains(s.hostId) && !bidHostNames.contains(s.hostName) && !bidHostNames.contains(s.title))
      .map((s) => NudgeCandidate.of(s, post))
      .toList()
    ..sort((a, b) => b.rank.compareTo(a.rank));
  for (final c in all) {
    if (seenHosts.add('${c.item.hostId ?? c.item.hostName}')) list.add(c);
  }
  return list;
}

/// 아직 안 보낸 맞는 곳 수 — 버튼 문구에 쓴다
int nudgeRemaining(PostData post) {
  final sent = nudgedFor(post.id);
  return nudgeCandidates(post).where((c) => !sent.contains(c.item.id)).length;
}

class NudgeCandidate {
  final ServiceItem item;
  final bool fitsPeople, inBudget, sameRegion;
  const NudgeCandidate(this.item, {required this.fitsPeople, required this.inBudget, required this.sameRegion});

  factory NudgeCandidate.of(ServiceItem s, PostData post) {
    final people = parseWon(post.count);
    final budget = parseWon(post.budget);
    final prices = s.options.map((o) => o.price).where((p) => p > 0).toList();
    final minPrice = prices.isEmpty ? parseWon(s.price) : prices.reduce((a, b) => a < b ? a : b);
    final perPerson = needSpec(s.category).any((f) => f.key == 'budget' && f.perPerson);
    final total = perPerson ? minPrice * (people > 0 ? people : 1) : minPrice;
    final region = post.loc.trim().split(RegExp(r'\s+')).first;
    return NudgeCandidate(
      s,
      fitsPeople: people > 0 && s.options.any((o) => o.capacity >= people),
      inBudget: budget > 0 && minPrice > 0 && total <= budget,
      sameRegion: region.length >= 2 && region != '전국' && s.location.contains(region),
    );
  }

  double get rank => (fitsPeople ? 100 : 0) + (inBudget ? 10 : 0) + (sameRegion ? 5 : 0) + (double.tryParse(item.score) ?? 0);

  /// 맞는 이유 한 줄 — 손님이 왜 이 곳을 권하는지 알 수 있게
  String get reason {
    final r = [if (sameRegion) '지역', if (fitsPeople) '인원', if (inBudget) '예산'];
    return r.isEmpty ? '같은 카테고리' : '${r.join('·')} 맞음';
  }
}

/// 보낸 곳 수를 돌려준다 (안 보냈으면 null)
Future<int?> showNudgeHostsSheet(BuildContext context, PostData post) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _NudgeSheet(post: post),
  );
}

class _NudgeSheet extends StatefulWidget {
  final PostData post;
  const _NudgeSheet({required this.post});
  @override
  State<_NudgeSheet> createState() => _NudgeSheetState();
}

class _NudgeSheetState extends State<_NudgeSheet> {
  late final List<NudgeCandidate> _list;
  late final Set<String> _sent;
  final _picked = <String>{};
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _sent = nudgedFor(widget.post.id);
    _list = nudgeCandidates(widget.post).take(8).toList();
    _picked.addAll(_list.where((c) => !_sent.contains(c.item.id)).take(3).map((c) => c.item.id));
  }

  Map<String, dynamic> get _conditions => {
        'postId': widget.post.id,
        'title': widget.post.title,
        'region': widget.post.loc,
        'headcount': parseWon(widget.post.count),
        'budget': parseWon(widget.post.budget),
        if (widget.post.schedule != null) 'schedule': widget.post.schedule,
      };

  Future<void> _send() async {
    if (_sending || _picked.isEmpty) return;
    setState(() { _sending = true; _error = null; });
    try {
      final ids = _list.where((c) => _picked.contains(c.item.id)).map((c) => c.item.id).toList();
      final count = await ApiService.sendAiPickNotifications(
        query: widget.post.title,
        category: widget.post.cat,
        conditions: _conditions,
        serviceIds: ids,
        postId: widget.post.id,
      );
      final next = Map<String, Set<String>>.from(nudgedServices.value);
      next[widget.post.id] = {...nudgedFor(widget.post.id), ...ids};
      nudgedServices.value = next;
      if (mounted) Navigator.of(context).pop(count);
    } catch (e) {
      if (mounted) setState(() { _sending = false; _error = ApiService.errorMessage(e, fallback: '보내지 못했어요. 잠시 후 다시 시도해주세요'); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final left = _list.where((c) => !_sent.contains(c.item.id)).length;
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.88),
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + MediaQuery.paddingOf(context).bottom),
      decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 18),
          const Text('맞는 사장님께 내 요청 보내기', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.dark)),
          const SizedBox(height: 6),
          Text(
            keepWords('고른 사장님께 "${widget.post.title}" 요청 알림이 가요. 사장님이 보고 마음에 들면 제안을 보내요.'),
            style: const TextStyle(fontSize: 13, color: AppColors.mid, fontWeight: FontWeight.w600, height: 1.5),
          ),
          const SizedBox(height: 14),
          if (_list.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text('지금은 보낼 수 있는 곳이 없어요', style: TextStyle(fontSize: 13, color: AppColors.mid, fontWeight: FontWeight.w700))),
            )
          else
            Flexible(
              child: SingleChildScrollView(
                child: Column(children: [for (final c in _list) _row(c)]),
              ),
            ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.orange, fontWeight: FontWeight.w700)),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _picked.isEmpty || _sending ? null : _send,
              style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: _sending
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                  : Text(_picked.isEmpty ? (left == 0 ? '모두 보냈어요' : '보낼 곳을 골라주세요') : '${_picked.length}곳에 내 요청 보내기',
                      style: const TextStyle(fontWeight: FontWeight.w900)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(NudgeCandidate c) {
    final s = c.item;
    final sent = _sent.contains(s.id);
    final on = _picked.contains(s.id);
    final full = !on && _picked.length >= kNudgeMax;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: sent || _sending
          ? null
          : () {
              if (full) {
                setState(() => _error = '한 번에 $kNudgeMax곳까지 보낼 수 있어요');
                return;
              }
              setState(() {
                _error = null;
                on ? _picked.remove(s.id) : _picked.add(s.id);
              });
            },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
        decoration: BoxDecoration(
          color: on ? AppColors.primary3 : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? AppColors.primary : AppColors.border, width: on ? 1.5 : 1),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 44, height: 44,
                child: (s.imageUrl ?? '').trim().isEmpty
                    ? Container(color: s.cardColor, child: Icon(s.icon, size: 22, color: s.tagColor))
                    : AppImage(s.imageUrl!),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.dark)),
                  const SizedBox(height: 2),
                  Text(
                    '${s.location} · ${(int.tryParse(s.reviewCount) ?? 0) == 0 ? '신규' : '★${s.score}'} · ${c.reason}',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (sent)
              const Text('보냄 ✓', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: AppColors.green))
            else
              Icon(on ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, size: 24, color: on ? AppColors.primary : AppColors.light),
          ],
        ),
      ),
    );
  }
}
