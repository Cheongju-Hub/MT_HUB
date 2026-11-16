import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../core/theme.dart';
import '../core/korean_text.dart';
import '../models/models.dart';
import '../models/reverse_data.dart' show openMySubPage, postsRevision;
import '../models/user_session.dart';
import '../services/api_service.dart';
import '../services/app_mode.dart' show savedHostMode, setHostMode;
import '../widgets/common.dart';
import '../widgets/photo_widgets.dart';
import 'service_detail_page.dart';

const _kCategoryLabels = ['펜션', '식당', '전세버스', '워크숍', '파티룸'];
const _amenitySuggestions = ['바비큐', '주차', '와이파이', '취사 가능', '노래방', '빔프로젝터'];
const _maxAmenities = 20; // 백엔드 규칙과 같음

class HostServicesPage extends StatefulWidget {
  final VoidCallback onBack;
  const HostServicesPage({super.key, required this.onBack});
  @override
  State<HostServicesPage> createState() => _HostServicesPageState();
}

class _HostServicesPageState extends State<HostServicesPage> {
  List<ServiceItem> _services = [];
  bool _loading = true;
  bool _loadError = false;
  final ImagePicker _picker = ImagePicker();
  final Set<String> _photoBusy = {}; // 사진 업로드·삭제 중인 서비스
  bool _picking = false; // 갤러리를 여는 중

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _loadError = false; });
    try {
      final services = await ApiService.fetchMyServices();
      _syncPublicServices(services);
      if (!mounted) return;
      setState(() { _services = services; _loading = false; });
    } catch (_) {
      if (!mounted) return;
      setState(() { _loadError = true; _loading = false; });
    }
  }

  /// 실서버에서 "사장님인지·맞는 요청·견적 버튼"은 공개 서비스 목록(kServices) 속 내 서비스로 정해진다.
  /// 그 목록은 홈·탐색에서만 받아, 첫 서비스를 등록해도 앱을 다시 켜기 전까지 견적을 보낼 수 없었다(종류 수정·삭제도 같은 문제)
  /// → 내 서비스 목록을 받을 때마다 공개 목록 속 내 것을 바꿔 끼우고, 바뀌었으면 홈·요청 보드에 알린다
  static void _syncPublicServices(List<ServiceItem> mine) {
    final me = UserSession.instance.userId;
    if (ApiService.isMockMode || me == null) return; // Mock은 myServiceCategories가 Mock 목록을 바로 읽는다
    // 공개 목록을 아직 못 받았으면(로그아웃 직후 홈 불러오기 실패 등) 끼우지 않는다 — 내 서비스만 들어가면 목록이 "받은 것"으로 보여
    // 탐색이 다시 불러오지 않고, 내 서비스는 탐색에서 빠지므로 빈 화면만 남았다. 다음 홈·탐색 불러오기에 내 것도 함께 온다.
    // "비어 있음"이 아니라 "받았는지"로 본다 — 서비스가 0개인 새 DB에서 첫 서비스를 등록하면 바로 끼워야 견적 버튼이 나온다
    if (!kServicesLoaded) return;
    String sig(Iterable<ServiceItem> list) => (list.map((s) => '${s.id}:${s.category}:${s.title}:${s.location}:${s.price}').toList()..sort()).join('|');
    if (sig(kServices.where((s) => s.hostId == me)) == sig(mine)) return;
    kServices
      ..removeWhere((s) => s.hostId == me)
      ..insertAll(0, mine);
    postsRevision.value++;
  }

  void _openDetail(ServiceItem s) {
    Navigator.of(context).push(SlideRoute(
      page: ServiceDetailPage(
        item: s,
        isOwnerView: true,
        onBack: () => Navigator.of(context).pop(),
        onRequestQuote: () => Navigator.of(context).pop(),
      ),
    ));
  }

  void _snack(String message, {Color color = AppColors.orange}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      backgroundColor: color,
      duration: const Duration(seconds: 3),
    ));
  }

  /// 서버가 준 안내는 그대로, 네트워크 오류 등은 일반 문구로
  String _messageOf(Object e, String fallback) => e is ApiException ? e.message : fallback;

  /// 갤러리에서 여러 장 고른다 — 남은 장수까지만
  Future<List<XFile>> _pickImages(int remaining) async {
    if (remaining <= 0) {
      _snack('사진은 최대 ${ApiService.maxImages}장까지 올릴 수 있어요');
      return [];
    }
    // pickMultiImage의 limit은 2 이상이어야 한다
    if (_picking) return []; // 갤러리가 열리는 사이 한 번 더 누르면 already_active 오류가 났다
    _picking = true;
    final List<XFile> files;
    try {
      files = remaining == 1
          // 폰 사진은 수 MB라 서버 제한(장당 10MB)과 업로드 시간을 넘기기 쉽다 — 긴 변 1920px로 줄여 보낸다
          ? [?await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85, maxWidth: 1920, maxHeight: 1920)]
          : await _picker.pickMultiImage(imageQuality: 85, maxWidth: 1920, maxHeight: 1920, limit: remaining);
    } catch (_) {
      // 사진 접근 권한 거절 등 — 아무 반응 없이 끝나지 않게 알린다
      _snack('사진을 가져오지 못했어요. 설정에서 사진 접근을 허용했는지 확인해주세요');
      return [];
    } finally {
      _picking = false;
    }
    if (files.length > remaining) {
      _snack('최대 ${ApiService.maxImages}장까지라 앞의 $remaining장만 올릴게요');
      return files.take(remaining).toList();
    }
    return files;
  }

  /// 서비스 사진을 바꾸는 공통 흐름 — 서버가 돌려준 목록으로 카드만 갱신한다
  Future<void> _runServicePhotoOp(ServiceItem s, Future<List<ImageItem>> Function() op) async {
    setState(() => _photoBusy.add(s.id));
    try {
      final images = await op();
      if (!mounted) return;
      setState(() {
        final i = _services.indexWhere((e) => e.id == s.id);
        if (i >= 0) _services[i] = _services[i].copyWith(images: images);
      });
    } catch (e) {
      _snack(_messageOf(e, '사진을 저장하지 못했어요. 다시 시도해주세요'));
    } finally {
      if (mounted) setState(() => _photoBusy.remove(s.id));
    }
  }

  Future<void> _addServicePhotos(ServiceItem s) async {
    final files = await _pickImages(ApiService.maxImages - s.images.length);
    if (files.isEmpty) return;
    await _runServicePhotoOp(s, () => ApiService.addServiceImages(s.id, files));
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
                  IconButton(
  tooltip: '뒤로',icon: const Icon(Icons.chevron_left, color: AppColors.mid, size: 26), onPressed: widget.onBack),
                  const Text('내 서비스 관리', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark, letterSpacing: -0.5)),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () => _showServiceForm(),
                    icon: const Icon(Icons.add_rounded, size: 18, color: AppColors.primary),
                    label: const Text('새 서비스', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.primary)),
                  ),
                ],
              ),
            ),
            Container(height: 1, color: AppColors.border),
            Expanded(
              child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _loadError
                  ? _buildError()
                  : _services.isEmpty
                  ? _buildEmpty()
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                        padding: const EdgeInsets.all(18),
                        itemCount: _services.length,
                        itemBuilder: (_, i) => _buildServiceCard(_services[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildError() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      children: [
        const SizedBox(height: 100),
        const Icon(Icons.wifi_off_rounded, size: 48, color: AppColors.light),
        const SizedBox(height: 12),
        const Center(child: Text('서비스 목록을 불러오지 못했어요', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.mid))),
        const SizedBox(height: 4),
        const Center(child: Text('네트워크 상태를 확인하고 다시 시도해주세요', style: TextStyle(fontSize: 12, color: AppColors.light, fontWeight: FontWeight.w600))),
        const SizedBox(height: 20),
        Center(
          child: ElevatedButton(
            onPressed: _load,
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14)),
            child: const Text('다시 시도', style: TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
          ),
        ),
      ],
    );
  }

  Widget _buildEmpty() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
      children: [
        const SizedBox(height: 100),
        const Icon(Icons.store_mall_directory_outlined, size: 48, color: AppColors.light),
        const SizedBox(height: 12),
        const Center(child: Text('등록한 서비스가 없어요', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.mid))),
        const SizedBox(height: 4),
        // 사장님 쪽 역매칭 설명 — 등록하면 손님 요청에 견적을 보내고, 바로 예약도 받는다
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 32),
          child: Text(keepWords('서비스를 등록하면 손님이 올린 요청에 견적을 보낼 수 있고, 바로 예약도 받을 수 있어요'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.mid, fontWeight: FontWeight.w600, height: 1.5)),
        ),
        const SizedBox(height: 20),
        Center(
          child: ElevatedButton(
            onPressed: () => _showServiceForm(),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14)),
            child: const Text('서비스 등록하기', style: TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
          ),
        ),
      ],
    );
  }

  Widget _buildServiceCard(ServiceItem s) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border, width: 1.5)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48, height: 48,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: s.cardColor, borderRadius: BorderRadius.circular(12)),
                  child: s.imageUrl != null ? AppImage(s.imageUrl!) : Icon(s.icon, color: s.tagColor, size: 22),
                ),
                const SizedBox(width: 10),
                // ✅ 제목 영역 탭 → 게스트에게 보이는 서비스 상세 페이지
                Expanded(
                  child: GestureDetector(
                    onTap: () => _openDetail(s),
                    behavior: HitTestBehavior.opaque,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            // 수정·삭제 버튼 옆이라 폭이 좁다 — 작은 폰·큰 글씨에서 "청주 숲속 …"로 잘리지 않게 두 줄까지
                            Flexible(child: Text(keepWords(s.title), maxLines: 2, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.dark), overflow: TextOverflow.ellipsis)),
                            const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.light),
                          ],
                        ),
                        Text('${s.category} · ${s.location.isEmpty ? '지역 미지정' : s.location}', style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
                IconButton(
  tooltip: '수정',
                  onPressed: () => _showServiceForm(existing: s),
                  icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.mid),
                  style: IconButton.styleFrom(padding: const EdgeInsets.all(6), backgroundColor: AppColors.bg, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                ),
                const SizedBox(width: 6),
                IconButton(
  tooltip: '삭제',
                  onPressed: () => _confirmDeleteService(s),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.orange),
                  style: IconButton.styleFrom(padding: const EdgeInsets.all(6), backgroundColor: AppColors.orangeBg, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                ),
              ],
            ),
            if (s.description.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(s.description, style: const TextStyle(fontSize: 12, color: AppColors.mid, height: 1.5)),
            ],
            const SizedBox(height: 12),
            PhotoStrip(
              images: s.images,
              maxCount: ApiService.maxImages,
              busy: _photoBusy.contains(s.id),
              onAdd: () => _addServicePhotos(s),
              onDelete: (image) => _runServicePhotoOp(s, () => ApiService.deleteServiceImage(s.id, image.id)),
              onReorder: (ordered) => _runServicePhotoOp(s, () => ApiService.reorderServiceImages(s.id, ordered)),
            ),
            const SizedBox(height: 12),
            const Divider(height: 1, color: AppColors.border),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('옵션', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                GestureDetector(
                  onTap: () => _showOptionForm(s),
                  child: const Row(
                    children: [
                      Icon(Icons.add_circle_outline_rounded, size: 15, color: AppColors.primary),
                      SizedBox(width: 4),
                      Text('옵션 추가', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (s.options.isEmpty)
              // 옵션이 없으면 손님 화면에 "가격 문의"로 보이고 바로 예약도 안 된다 — 사장님이 왜 추가해야 하는지 알게
              const Text('가격 옵션이 없어 손님에게 "가격 문의"로 보이고 바로 예약을 받을 수 없어요. 옵션을 추가해 주세요', style: TextStyle(fontSize: 11, color: AppColors.orange, fontWeight: FontWeight.w700, height: 1.4))
            else
              ...s.options.map((o) => InkWell(
                onTap: () => _showOptionForm(s, existing: o),
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Container(
                        width: 40, height: 40,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(10)),
                        child: o.imageUrl != null ? AppImage(o.imageUrl!) : const Icon(Icons.image_outlined, size: 18, color: AppColors.light),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(o.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                            const SizedBox(height: 1),
                            Text(
                              ['₩${formatWon(o.price)}', if (o.baseCapacity != null) '기준 ${o.baseCapacity}명', '최대 ${o.capacity}명', if (o.images.isNotEmpty) '사진 ${o.images.length}장'].join(' · '),
                              maxLines: 2, overflow: TextOverflow.ellipsis, // 작은 폰·큰 글씨에서 "최대 20명"이 잘렸다
                              style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.edit_outlined, size: 15, color: AppColors.light),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: () => _confirmDeleteOption(s, o),
                        child: const Icon(Icons.close_rounded, size: 17, color: AppColors.light),
                      ),
                    ],
                  ),
                ),
              )),
          ],
        ),
      ),
    );
  }


  void _confirmDeleteService(ServiceItem s) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('서비스 삭제', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Text('"${s.title}" 서비스를 삭제할까요? 예약이 있는 경우 삭제할 수 없어요.', style: const TextStyle(fontSize: 13, color: AppColors.mid)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700))),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              // 실패 이유는 서버 말 그대로 (전에는 오프라인이어도 "예약이 있는 서비스는 삭제할 수 없어요"라고 했다)
              try {
                await ApiService.deleteService(s.id);
              } catch (e) {
                _snack(_messageOf(e, '삭제하지 못했어요. 네트워크를 확인하고 다시 시도해주세요'));
                return;
              }
              if (!mounted) return;
              setState(() => _services.removeWhere((e) => e.id == s.id));
              _syncPublicServices(_services);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                content: Text('서비스를 삭제했어요'),
                behavior: SnackBarBehavior.floating,
                backgroundColor: AppColors.mid,
                duration: Duration(seconds: 2),
              ));
            },
            child: const Text('삭제하기', style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
  }

  /// 이 옵션에 예약 기록(취소 포함)이 있는지 — 서버는 예약 기록이 있는 옵션을 지우지 못해 이유 없는 오류가 났다 (통합테스트 I-24)
  /// 확인하지 못하면 null (그때는 그냥 삭제를 시도한다)
  Future<int?> _reservationCountOf(ServiceOptionData o) async {
    try {
      final list = await ApiService.fetchHostReservations();
      return list.where((r) => '${r['optionId']}' == o.id).length;
    } catch (_) {
      return null;
    }
  }

  Future<void> _confirmDeleteOption(ServiceItem s, ServiceOptionData o) async {
    final booked = await _reservationCountOf(o);
    if (!mounted) return;
    if (booked != null && booked > 0) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('삭제할 수 없는 옵션이에요', style: TextStyle(fontWeight: FontWeight.w900)),
          content: Text(
            keepWords('"${o.name}"에는 예약 기록 $booked건이 있어요. 손님의 예약·결제 내역이 이 옵션을 가리키고 있어서 지울 수 없어요.\n\n'
                '더 받지 않으려면 옵션 이름이나 설명에 "예약 마감"이라고 적어 두세요.'),
            style: const TextStyle(fontSize: 13, color: AppColors.mid, height: 1.6),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('확인', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900))),
          ],
        ),
      );
      return;
    }
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('옵션 삭제', style: TextStyle(fontWeight: FontWeight.w900)),
        content: Text('"${o.name}" 옵션을 삭제할까요?', style: const TextStyle(fontSize: 13, color: AppColors.mid)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700))),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await ApiService.deleteServiceOption(serviceId: s.id, optionId: o.id);
              } catch (e) {
                _snack(_messageOf(e, '옵션을 삭제하지 못했어요. 네트워크를 확인하고 다시 시도해주세요'));
                return;
              }
              if (mounted) await _load();
            },
            child: const Text('삭제하기', style: TextStyle(color: AppColors.orange, fontWeight: FontWeight.w900)),
          ),
        ],
      ),
    );
  }

  // ── 서비스 등록/수정 폼 ─────────────────────────
  void _showServiceForm({ServiceItem? existing}) {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final regionCtrl = TextEditingController(text: existing?.location ?? '');
    String category = existing?.category ?? _kCategoryLabels.first;
    bool submitting = false;
    String? error;
    final picked = <_PickedPhoto>[]; // 새 서비스 사진 — 등록 후 한 번에 올린다 (수정은 카드의 사진 칸에서)

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom),
          child: Container(
            // 다른 시트처럼 화면의 90%까지만 — 작은 폰에서 시트 윗부분이 상태 표시줄 밑으로 들어갔다
            constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetCtx).size.height * 0.9),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
            // 작은 폰·큰 글씨에서도 취소·등록 버튼은 늘 보이게 스크롤 밖 아래에 둔다
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              Flexible(child: SingleChildScrollView(child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 20),
                Text(existing == null ? '새 서비스 등록' : '서비스 수정', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
                const SizedBox(height: 18),
                if (existing == null) ...[
                  _buildNewPhotos(picked, setSheetState),
                  const SizedBox(height: 14),
                ],
                const Text('카테고리', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: _kCategoryLabels.map((c) => ChoiceChip(
                    label: Text(c, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: category == c ? Colors.white : AppColors.mid)),
                    selected: category == c,
                    selectedColor: AppColors.primary,
                    checkmarkColor: Colors.white, // 파란 바탕에서 체크가 보이게
                    backgroundColor: AppColors.bg,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide.none),
                    onSelected: (_) => setSheetState(() => category = c),
                  )).toList(),
                ),
                const SizedBox(height: 14),
                const Text('제목', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                const SizedBox(height: 8),
                TextField(
                  controller: titleCtrl,
                  textInputAction: TextInputAction.next,
                  maxLength: 200, // 서버 칸 길이 — 넘으면 "서버 오류"만 떴다
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '예: 대청호 프라이빗 펜션',
                    filled: true, fillColor: AppColors.bg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('지역', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                const SizedBox(height: 8),
                TextField(
                  controller: regionCtrl,
                  textInputAction: TextInputAction.next,
                  maxLength: 100,
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '예: 충북 청주',
                    filled: true, fillColor: AppColors.bg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('설명', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                const SizedBox(height: 8),
                TextField(
                  controller: descCtrl,
                  maxLines: 4,
                  decoration: InputDecoration(
                    hintText: keepWords('시설, 편의사항, 특이사항 등을 적어주세요'),
                    filled: true, fillColor: AppColors.bg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.all(14),
                  ),
                ),
              ],
              ))),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Text(error!, style: const TextStyle(fontSize: 12, color: AppColors.orange, fontWeight: FontWeight.w700)),
                ],
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: submitting ? null : () => Navigator.pop(sheetCtx),
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), side: const BorderSide(color: AppColors.border, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                        child: const Text('취소', style: TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: submitting ? null : () async {
                          if (titleCtrl.text.trim().isEmpty) {
                            setSheetState(() => error = '제목을 입력해주세요');
                            return;
                          }
                          setSheetState(() { submitting = true; error = null; });
                          final String serviceId;
                          try {
                            if (existing == null) {
                              serviceId = await ApiService.createService(title: titleCtrl.text.trim(), description: descCtrl.text.trim(), region: regionCtrl.text.trim(), categoryLabel: category);
                            } else {
                              await ApiService.updateService(serviceId: existing.id, title: titleCtrl.text.trim(), description: descCtrl.text.trim(), region: regionCtrl.text.trim(), categoryLabel: category);
                              serviceId = existing.id;
                            }
                          } catch (e) {
                            // 서버가 준 이유(글자 수 등)를 그대로 — 전에는 무엇이든 "다시 시도해주세요"라 다시 해도 같았다
                            if (sheetCtx.mounted) setSheetState(() { submitting = false; error = _messageOf(e, '저장에 실패했어요. 네트워크를 확인하고 다시 시도해주세요'); });
                            return;
                          }
                          // "서비스 등록하고 사장님 시작하기" — 모드를 직접 고른 적 없으면 첫 등록에서 사장님 모드로. 전에는 마이만 사장님 화면이 되고
                          // 아래 탭바는 손님 탭(탐색·AI픽)이 남았다 (서비스가 생겨 기본 모드가 바뀐 걸 탭바가 몰랐다, 전시 투어 11/14)
                          if (existing == null && savedHostMode.value == null) await setHostMode(true);
                          // 서비스는 이미 저장됐으니, 사진이 실패해도 폼을 닫고 이유만 알려준다
                          String? photoError;
                          if (picked.isNotEmpty) {
                            try {
                              await ApiService.addServiceImages(serviceId, picked.map((p) => p.file).toList());
                            } catch (e) {
                              photoError = _messageOf(e, '사진을 올리지 못했어요');
                            }
                          }
                          // 저장 중에 시트를 내려 닫았어도 저장은 됐다 — 목록은 늘 다시 받는다 (전에는 새 서비스·옵션이 안 보였다)
                          if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                          if (!mounted) return;
                          await _load();
                          if (photoError != null) {
                            _snack('서비스는 등록했지만 사진은 올리지 못했어요. $photoError');
                          } else if (existing == null) {
                            _showNextSteps(serviceId); // 새 서비스는 다음 할 일(가격 옵션, 손님 요청)로 이어 준다
                          } else {
                            _snack('서비스를 수정했어요', color: AppColors.successGreen);
                          }
                        },
                        style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0),
                        child: submitting
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                          : Text(existing == null ? '등록하기' : '수정하기', style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── 새로 고른 사진 미리보기 (아직 서버에 올리기 전) ──────────
  Widget _buildNewPhotos(List<_PickedPhoto> picked, StateSetter setSheetState) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('사진 ${picked.length}/${ApiService.maxImages}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
        const SizedBox(height: 8),
        SizedBox(
          height: 72,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              if (picked.length < ApiService.maxImages)
                GestureDetector(
                  onTap: () async {
                    final files = await _pickImages(ApiService.maxImages - picked.length);
                    final added = <_PickedPhoto>[];
                    for (final f in files) {
                      added.add(_PickedPhoto(f, await f.readAsBytes()));
                    }
                    setSheetState(() => picked.addAll(added));
                  },
                  child: Container(
                    width: 72,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.border, width: 1.5)),
                    child: const Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_photo_alternate_outlined, size: 22, color: AppColors.mid),
                        SizedBox(height: 2),
                        Text('사진 추가', style: TextStyle(fontSize: 10, color: AppColors.mid, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ...picked.map((p) => Container(
                width: 72,
                margin: const EdgeInsets.only(right: 8),
                child: Stack(
                  children: [
                    Positioned.fill(child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(p.bytes, fit: BoxFit.cover))),
                    Positioned(
                      right: 2, top: 2,
                      child: GestureDetector(
                        onTap: () => setSheetState(() => picked.remove(p)),
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                          child: const Icon(Icons.close_rounded, size: 12, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              )),
            ],
          ),
        ),
      ],
    );
  }

  InputDecoration _fieldDecoration(String hint, {String? suffix, EdgeInsets? padding}) => InputDecoration(
    hintText: hint,
    suffixText: suffix,
    filled: true, fillColor: AppColors.bg,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
    contentPadding: padding ?? const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  );

  Widget _fieldLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
  );

  /// 새 서비스를 등록한 직후 — 가격 옵션이 없으면 손님 화면에 "가격 문의"로 보이고 바로 예약도 안 된다.
  /// 그래서 옵션 추가와, 역매칭의 다른 길인 손님 요청 보기를 바로 고를 수 있게 한다
  void _showNextSteps(String serviceId) {
    final s = _services.where((e) => e.id == serviceId).firstOrNull;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('서비스를 등록했어요', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.dark)),
              const SizedBox(height: 6),
              const Text('가격 옵션을 추가하면 손님이 가격을 보고 바로 예약할 수 있어요. 요청 보드에서 맞는 손님 요청에 견적을 보낼 수도 있어요.',
                  style: TextStyle(fontSize: 13, color: AppColors.mid, height: 1.5)),
              const SizedBox(height: 18),
              if (s != null) ...[
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _showOptionForm(s);
                  },
                  style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(50), backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0),
                  child: const Text('가격 옵션 추가하기', style: TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
                ),
                const SizedBox(height: 8),
              ],
              OutlinedButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  widget.onBack();
                  openMySubPage.value = 'hostBoard';
                },
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50), side: const BorderSide(color: AppColors.primary), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                child: const Text('맞는 손님 요청 보기', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── 옵션 추가·수정 폼 ─────────────────────────────
  void _showOptionForm(ServiceItem s, {ServiceOptionData? existing}) {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final priceCtrl = TextEditingController(text: existing == null ? '' : formatWon(existing.price));
    final capacityCtrl = TextEditingController(text: existing?.capacity.toString() ?? '');
    final baseCtrl = TextEditingController(text: existing?.baseCapacity?.toString() ?? '');
    final amenityCtrl = TextEditingController();
    final amenities = <String>[...?existing?.amenities];
    final picked = <_PickedPhoto>[]; // 새 옵션 사진 — 등록 후 한 번에 올린다
    var images = existing?.images ?? const <ImageItem>[]; // 기존 옵션 사진 — 바로 서버에 반영한다
    bool submitting = false;
    bool photoBusy = false;
    String? error;

    void addAmenity(StateSetter setSheetState, String raw) {
      final value = raw.trim();
      amenityCtrl.clear();
      if (value.isEmpty) return;
      // 서버 규칙과 같게: 최대 20개, 30자, 대소문자 무시 중복 제거
      if (amenities.length >= _maxAmenities) {
        setSheetState(() => error = '편의시설은 최대 $_maxAmenities개까지 넣을 수 있어요');
        return;
      }
      if (amenities.any((a) => a.toLowerCase() == value.toLowerCase())) return;
      setSheetState(() { error = null; amenities.add(value.length > 30 ? value.substring(0, 30) : value); });
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          // 기존 옵션 사진 조작 — 서버가 돌려준 목록으로 폼과 카드를 함께 갱신
          Future<void> photoOp(Future<List<ImageItem>> Function() op) async {
            setSheetState(() => photoBusy = true);
            try {
              final next = await op();
              if (sheetCtx.mounted) setSheetState(() => images = next);
            } catch (e) {
              _snack(_messageOf(e, '사진을 저장하지 못했어요. 다시 시도해주세요'));
            } finally {
              if (sheetCtx.mounted) setSheetState(() => photoBusy = false);
            }
          }

          return Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom),
          child: Container(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetCtx).size.height * 0.9),
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
            // 칸이 많아 작은 폰에서는 버튼이 한참 아래에 있었다 — 버튼(과 입력 오류)은 스크롤 밖 아래에 둔다
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              Flexible(child: SingleChildScrollView(child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 20),
                Text('${s.title} ·${existing == null ? '옵션 추가' : '옵션 수정'}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
                const SizedBox(height: 18),
                if (existing == null)
                  _buildNewPhotos(picked, setSheetState)
                else
                  PhotoStrip(
                    images: images,
                    maxCount: ApiService.maxImages,
                    busy: photoBusy,
                    onAdd: () async {
                      final files = await _pickImages(ApiService.maxImages - images.length);
                      if (files.isEmpty) return;
                      await photoOp(() => ApiService.addOptionImages(s.id, existing.id, files));
                    },
                    onDelete: (image) => photoOp(() => ApiService.deleteOptionImage(s.id, existing.id, image.id)),
                    onReorder: (ordered) => photoOp(() => ApiService.reorderOptionImages(s.id, existing.id, ordered)),
                  ),
                const SizedBox(height: 14),
                _fieldLabel('옵션명'),
                TextField(controller: nameCtrl, textInputAction: TextInputAction.next, maxLength: 100, decoration: _fieldDecoration('예: 큰방 (복층)').copyWith(counterText: '')),
                const SizedBox(height: 14),
                _fieldLabel('가격 (${priceUnitOf(s.category).isEmpty ? '기본' : priceUnitOf(s.category)} 기준)'),
                TextField(controller: priceCtrl, textInputAction: TextInputAction.next, keyboardType: TextInputType.number, inputFormatters: const [NumberInputFormatter.won], decoration: _fieldDecoration('예: 300,000', suffix: '원')),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _fieldLabel('기준 인원 (선택)'),
                          TextField(controller: baseCtrl, textInputAction: TextInputAction.next, keyboardType: TextInputType.number, inputFormatters: const [NumberInputFormatter.people], decoration: _fieldDecoration('예: 12', suffix: '명')),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _fieldLabel('최대 인원'),
                          TextField(controller: capacityCtrl, textInputAction: TextInputAction.next, keyboardType: TextInputType.number, inputFormatters: const [NumberInputFormatter.people], decoration: _fieldDecoration('예: 20', suffix: '명')),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _fieldLabel('편의시설 (선택)'),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: amenityCtrl,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (v) => addAmenity(setSheetState, v),
                        decoration: _fieldDecoration('직접 입력 후 추가'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 46,
                      child: OutlinedButton(
                        onPressed: () => addAmenity(setSheetState, amenityCtrl.text),
                        style: OutlinedButton.styleFrom(side: const BorderSide(color: AppColors.primary, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                        child: const Text('추가', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ...amenities.map((a) => GestureDetector(
                      onTap: () => setSheetState(() => amenities.remove(a)),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 5, 7, 5),
                        decoration: BoxDecoration(color: AppColors.primary3, borderRadius: BorderRadius.circular(10)),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(a, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                            const SizedBox(width: 3),
                            const Icon(Icons.close_rounded, size: 13, color: AppColors.primary),
                          ],
                        ),
                      ),
                    )),
                    // 자주 쓰는 항목은 눌러서 바로 추가
                    ..._amenitySuggestions.where((a) => !amenities.contains(a)).map((a) => GestureDetector(
                      onTap: () => addAmenity(setSheetState, a),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.border)),
                        child: Text('+ $a', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.mid)),
                      ),
                    )),
                  ],
                ),
                const SizedBox(height: 14),
                _fieldLabel('설명'),
                TextField(controller: descCtrl, maxLines: 3, decoration: _fieldDecoration('포함 내역 등을 적어주세요 (선택)', padding: const EdgeInsets.all(14))),
              ],
              ))),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Text(error!, style: const TextStyle(fontSize: 12, color: AppColors.orange, fontWeight: FontWeight.w700)),
                ],
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: submitting ? null : () => Navigator.pop(sheetCtx),
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52), side: const BorderSide(color: AppColors.border, width: 1.5), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                        child: Text(existing == null ? '취소' : '닫기', style: const TextStyle(color: AppColors.mid, fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: submitting || photoBusy ? null : () async {
                          int? digits(TextEditingController c) => int.tryParse(c.text.replaceAll(RegExp(r'[^\d]'), ''));
                          final price = digits(priceCtrl);
                          final capacity = digits(capacityCtrl);
                          final base = baseCtrl.text.trim().isEmpty ? null : digits(baseCtrl);
                          if (nameCtrl.text.trim().isEmpty) {
                            setSheetState(() => error = '옵션명을 입력해주세요');
                            return;
                          }
                          if (price == null || price <= 0) {
                            setSheetState(() => error = '가격을 올바르게 입력해주세요');
                            return;
                          }
                          if (capacity == null || capacity <= 0) {
                            setSheetState(() => error = '최대 인원을 올바르게 입력해주세요');
                            return;
                          }
                          if (base != null && (base <= 0 || base > capacity)) {
                            setSheetState(() => error = '기준 인원은 1명 이상, 최대 인원 이하로 입력해주세요');
                            return;
                          }
                          setSheetState(() { submitting = true; error = null; });
                          String? photoError;
                          try {
                            if (existing == null) {
                              final optionId = await ApiService.addServiceOption(serviceId: s.id, name: nameCtrl.text.trim(), description: descCtrl.text.trim(), price: price, capacity: capacity, baseCapacity: base, amenities: amenities);
                              if (picked.isNotEmpty) {
                                try {
                                  await ApiService.addOptionImages(s.id, optionId, picked.map((p) => p.file).toList());
                                } catch (e) {
                                  photoError = _messageOf(e, '사진을 올리지 못했어요');
                                }
                              }
                            } else {
                              await ApiService.updateServiceOption(serviceId: s.id, optionId: existing.id, name: nameCtrl.text.trim(), description: descCtrl.text.trim(), price: price, capacity: capacity, baseCapacity: base, amenities: amenities);
                            }
                          } catch (e) {
                            // 예약이 있는 옵션의 가격 변경처럼, 서버가 준 이유를 폼에 그대로 보여준다
                            if (sheetCtx.mounted) setSheetState(() { submitting = false; error = _messageOf(e, '저장에 실패했어요. 다시 시도해주세요'); });
                            return;
                          }
                          // 저장 중에 시트를 내려 닫았어도 저장은 됐다 — 목록은 늘 다시 받는다 (전에는 새 서비스·옵션이 안 보였다)
                          if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                          if (!mounted) return;
                          await _load();
                          if (photoError != null) {
                            _snack('옵션은 추가했지만 사진은 올리지 못했어요. $photoError');
                          } else {
                            _snack(existing == null ? '옵션을 추가했어요' : '옵션을 수정했어요', color: AppColors.successGreen);
                          }
                        },
                        style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0),
                        child: submitting
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                          : Text(existing == null ? '추가하기' : '수정하기', style: const TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          );
        },
      ),
    ).whenComplete(() {
      // 기존 옵션 사진은 폼에서 바로 저장되므로, 닫을 때 카드도 최신으로
      if (existing != null && mounted) _load();
    });
  }
}

/// 갤러리에서 고른 사진 — 미리보기용 바이트를 함께 들고 있는다
class _PickedPhoto {
  final XFile file;
  final Uint8List bytes;
  _PickedPhoto(this.file, this.bytes);
}
