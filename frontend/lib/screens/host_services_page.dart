import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../core/theme.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../widgets/common.dart';
import 'service_detail_page.dart';

const _kCategoryLabels = ['펜션', '식당', '전세버스', '워크숍', '파티룸'];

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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _loadError = false; });
    try {
      final services = await ApiService.fetchMyServices();
      if (!mounted) return;
      setState(() { _services = services; _loading = false; });
    } catch (_) {
      if (!mounted) return;
      setState(() { _loadError = true; _loading = false; });
    }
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

  Future<void> _pickAndUploadServiceImage(ServiceItem s) async {
    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (file == null) return;
    final ok = await ApiService.uploadServiceImage(s.id, file);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('이미지 업로드에 실패했어요'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: Duration(seconds: 2),
      ));
      return;
    }
    await _load();
  }

  Future<void> _pickAndUploadOptionImage(ServiceItem s, ServiceOptionData o) async {
    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (file == null) return;
    final ok = await ApiService.uploadServiceOptionImage(serviceId: s.id, optionId: o.id, file: file);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('이미지 업로드에 실패했어요'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.orange,
        duration: Duration(seconds: 2),
      ));
      return;
    }
    await _load();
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
        const Center(child: Text('새 서비스를 등록하고 예약을 받아보세요', style: TextStyle(fontSize: 12, color: AppColors.light, fontWeight: FontWeight.w600))),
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
                GestureDetector(
                  onTap: () => _pickAndUploadServiceImage(s),
                  child: Container(
                    width: 48, height: 48,
                    decoration: BoxDecoration(
                      color: s.cardColor,
                      borderRadius: BorderRadius.circular(12),
                      image: s.imageUrl != null ? DecorationImage(image: NetworkImage(s.imageUrl!), fit: BoxFit.cover) : null,
                    ),
                    child: s.imageUrl == null
                      ? Icon(s.icon, color: s.tagColor, size: 22)
                      : Align(
                          alignment: Alignment.bottomRight,
                          child: Container(
                            margin: const EdgeInsets.all(2),
                            padding: const EdgeInsets.all(2),
                            decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                            child: const Icon(Icons.edit, color: Colors.white, size: 10),
                          ),
                        ),
                  ),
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
                            Flexible(child: Text(s.title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.dark), overflow: TextOverflow.ellipsis)),
                            const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.light),
                          ],
                        ),
                        Text('${s.category} · ${s.location.isEmpty ? '지역 미지정' : s.location}', style: const TextStyle(fontSize: 11, color: AppColors.mid, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => _showServiceForm(existing: s),
                  icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.mid),
                  style: IconButton.styleFrom(padding: const EdgeInsets.all(6), backgroundColor: AppColors.bg, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                ),
                const SizedBox(width: 6),
                IconButton(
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
              const Text('등록된 옵션이 없어요', style: TextStyle(fontSize: 11, color: AppColors.light, fontWeight: FontWeight.w600))
            else
              ...s.options.map((o) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => _pickAndUploadOptionImage(s, o),
                      child: Container(
                        width: 28, height: 28,
                        decoration: BoxDecoration(
                          color: AppColors.bg,
                          borderRadius: BorderRadius.circular(8),
                          image: o.imageUrl != null ? DecorationImage(image: NetworkImage(o.imageUrl!), fit: BoxFit.cover) : null,
                        ),
                        child: o.imageUrl == null ? const Icon(Icons.add_photo_alternate_outlined, size: 14, color: AppColors.light) : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('${o.name} · ₩${formatWon(o.price)} · 최대 ${o.capacity}명', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.dark)),
                    ),
                    GestureDetector(
                      onTap: () => _confirmDeleteOption(s, o),
                      child: const Icon(Icons.close_rounded, size: 16, color: AppColors.light),
                    ),
                  ],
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
              final ok = await ApiService.deleteService(s.id);
              if (!mounted) return;
              if (!ok) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('삭제에 실패했어요. 예약이 있는 서비스는 삭제할 수 없어요'),
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: AppColors.orange,
                  duration: Duration(seconds: 2),
                ));
                return;
              }
              setState(() => _services.removeWhere((e) => e.id == s.id));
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

  void _confirmDeleteOption(ServiceItem s, ServiceOptionData o) {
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
              final ok = await ApiService.deleteServiceOption(serviceId: s.id, optionId: o.id);
              if (!mounted) return;
              if (!ok) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('옵션 삭제에 실패했어요'),
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: AppColors.orange,
                  duration: Duration(seconds: 2),
                ));
                return;
              }
              await _load();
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
    XFile? pickedImage;
    Uint8List? pickedBytes;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
            child: SingleChildScrollView(
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 20),
                Text(existing == null ? '새 서비스 등록' : '서비스 수정', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
                const SizedBox(height: 18),
                const Text('사진', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () async {
                    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
                    if (file == null) return;
                    final bytes = await file.readAsBytes();
                    setSheetState(() { pickedImage = file; pickedBytes = bytes; });
                  },
                  child: Container(
                    width: double.infinity,
                    height: 120,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.bg,
                      borderRadius: BorderRadius.circular(14),
                      image: pickedBytes != null
                        ? DecorationImage(image: MemoryImage(pickedBytes!), fit: BoxFit.cover)
                        : (existing?.imageUrl != null ? DecorationImage(image: NetworkImage(existing!.imageUrl!), fit: BoxFit.cover) : null),
                    ),
                    child: (pickedBytes == null && existing?.imageUrl == null)
                      ? const Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.add_photo_alternate_outlined, size: 28, color: AppColors.light),
                            SizedBox(height: 6),
                            Text('사진 추가', style: TextStyle(fontSize: 12, color: AppColors.light, fontWeight: FontWeight.w700)),
                          ],
                        )
                      : Align(
                          alignment: Alignment.bottomRight,
                          child: Container(
                            margin: const EdgeInsets.all(8),
                            padding: const EdgeInsets.all(6),
                            decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                            child: const Icon(Icons.edit, color: Colors.white, size: 14),
                          ),
                        ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('카테고리', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: _kCategoryLabels.map((c) => ChoiceChip(
                    label: Text(c, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: category == c ? Colors.white : AppColors.mid)),
                    selected: category == c,
                    selectedColor: AppColors.primary,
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
                  decoration: InputDecoration(
                    hintText: '예: 가평 프라이빗 펜션',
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
                  decoration: InputDecoration(
                    hintText: '예: 경기 가평군',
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
                    hintText: '시설, 편의사항, 특이사항 등을 적어주세요',
                    filled: true, fillColor: AppColors.bg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.all(14),
                  ),
                ),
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
                          String? serviceId;
                          if (existing == null) {
                            serviceId = await ApiService.createService(title: titleCtrl.text.trim(), description: descCtrl.text.trim(), region: regionCtrl.text.trim(), categoryLabel: category);
                          } else {
                            final ok = await ApiService.updateService(serviceId: existing.id, title: titleCtrl.text.trim(), description: descCtrl.text.trim(), region: regionCtrl.text.trim(), categoryLabel: category);
                            serviceId = ok ? existing.id : null;
                          }
                          if (serviceId == null) {
                            setSheetState(() { submitting = false; error = '저장에 실패했어요. 다시 시도해주세요'; });
                            return;
                          }
                          if (pickedImage != null) {
                            await ApiService.uploadServiceImage(serviceId, pickedImage!);
                          }
                          if (!sheetCtx.mounted) return;
                          Navigator.pop(sheetCtx);
                          await _load();
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text(existing == null ? '서비스를 등록했어요' : '서비스를 수정했어요'),
                            behavior: SnackBarBehavior.floating,
                            backgroundColor: AppColors.successGreen,
                            duration: const Duration(seconds: 2),
                          ));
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
      ),
    );
  }

  // ── 옵션 추가 폼 ─────────────────────────────────
  void _showOptionForm(ServiceItem s) {
    final nameCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    final capacityCtrl = TextEditingController();
    bool submitting = false;
    String? error;
    XFile? pickedImage;
    Uint8List? pickedBytes;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(sheetCtx).viewInsets.bottom),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            decoration: const BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
            child: SingleChildScrollView(
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 20),
                Text('${s.title} · 옵션 추가', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppColors.dark)),
                const SizedBox(height: 18),
                const Text('사진', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () async {
                    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
                    if (file == null) return;
                    final bytes = await file.readAsBytes();
                    setSheetState(() { pickedImage = file; pickedBytes = bytes; });
                  },
                  child: Container(
                    width: 88,
                    height: 88,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.bg,
                      borderRadius: BorderRadius.circular(14),
                      image: pickedBytes != null ? DecorationImage(image: MemoryImage(pickedBytes!), fit: BoxFit.cover) : null,
                    ),
                    child: pickedBytes == null
                      ? const Icon(Icons.add_photo_alternate_outlined, size: 24, color: AppColors.light)
                      : Align(
                          alignment: Alignment.bottomRight,
                          child: Container(
                            margin: const EdgeInsets.all(6),
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                            child: const Icon(Icons.edit, color: Colors.white, size: 12),
                          ),
                        ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('옵션명', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    hintText: '예: 기본 1박 (최대 20인)',
                    filled: true, fillColor: AppColors.bg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('가격', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                const SizedBox(height: 8),
                TextField(
                  controller: priceCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    hintText: '예: 300000',
                    suffixText: '원',
                    filled: true, fillColor: AppColors.bg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('최대 수용 인원', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
                const SizedBox(height: 8),
                TextField(
                  controller: capacityCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    hintText: '예: 20',
                    suffixText: '명',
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
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: '포함 내역 등을 적어주세요 (선택)',
                    filled: true, fillColor: AppColors.bg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.all(14),
                  ),
                ),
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
                          final price = int.tryParse(priceCtrl.text.replaceAll(RegExp(r'[^\d]'), ''));
                          final capacity = int.tryParse(capacityCtrl.text.replaceAll(RegExp(r'[^\d]'), ''));
                          if (nameCtrl.text.trim().isEmpty) {
                            setSheetState(() => error = '옵션명을 입력해주세요');
                            return;
                          }
                          if (price == null || price <= 0) {
                            setSheetState(() => error = '가격을 올바르게 입력해주세요');
                            return;
                          }
                          if (capacity == null || capacity <= 0) {
                            setSheetState(() => error = '최대 수용 인원을 올바르게 입력해주세요');
                            return;
                          }
                          setSheetState(() { submitting = true; error = null; });
                          final optionId = await ApiService.addServiceOption(serviceId: s.id, name: nameCtrl.text.trim(), description: descCtrl.text.trim(), price: price, capacity: capacity);
                          if (optionId == null) {
                            setSheetState(() { submitting = false; error = '옵션 추가에 실패했어요. 다시 시도해주세요'; });
                            return;
                          }
                          if (pickedImage != null) {
                            await ApiService.uploadServiceOptionImage(serviceId: s.id, optionId: optionId, file: pickedImage!);
                          }
                          if (!sheetCtx.mounted) return;
                          Navigator.pop(sheetCtx);
                          await _load();
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                            content: Text('옵션을 추가했어요'),
                            behavior: SnackBarBehavior.floating,
                            backgroundColor: AppColors.successGreen,
                            duration: Duration(seconds: 2),
                          ));
                        },
                        style: ElevatedButton.styleFrom(minimumSize: const Size.fromHeight(52), backgroundColor: AppColors.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)), elevation: 0),
                        child: submitting
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                          : const Text('추가하기', style: TextStyle(fontWeight: FontWeight.w900, color: Colors.white)),
                      ),
                    ),
                  ],
                ),
              ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
