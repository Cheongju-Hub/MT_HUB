import 'package:flutter/material.dart';
import '../core/theme.dart';
import '../models/models.dart';
import 'common.dart';

// ════════════════════════════════════════════════
// 사진 여러 장 공용 위젯
//  · PhotoCarousel: 상세 화면의 넘겨보기 (누르면 전체 화면)
//  · PhotoViewerPage: 전체 화면 보기 (두 손가락 확대)
//  · PhotoStrip: 호스트의 사진 관리 (추가·삭제·길게 눌러 순서 변경)
// ════════════════════════════════════════════════

class PhotoCarousel extends StatefulWidget {
  final List<String> urls;
  const PhotoCarousel({super.key, required this.urls});

  @override
  State<PhotoCarousel> createState() => _PhotoCarouselState();
}

class _PhotoCarouselState extends State<PhotoCarousel> {
  int _index = 0;

  void _openViewer() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PhotoViewerPage(urls: widget.urls, initialIndex: _index),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: PageView.builder(
            itemCount: widget.urls.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => GestureDetector(
              onTap: _openViewer,
              child: AppImage(widget.urls[i]),
            ),
          ),
        ),
        if (widget.urls.length > 1)
          Positioned(
            right: 12,
            bottom: 12,
            child: IgnorePointer(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: Colors.black.withAlpha(140), borderRadius: BorderRadius.circular(12)),
                child: Text('${_index + 1} / ${widget.urls.length}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
            ),
          ),
      ],
    );
  }
}

class PhotoViewerPage extends StatefulWidget {
  final List<String> urls;
  final int initialIndex;
  const PhotoViewerPage({super.key, required this.urls, this.initialIndex = 0});

  @override
  State<PhotoViewerPage> createState() => _PhotoViewerPageState();
}

class _PhotoViewerPageState extends State<PhotoViewerPage> {
  late final PageController _controller = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _controller,
            itemCount: widget.urls.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (_, i) => InteractiveViewer(
              maxScale: 4,
              child: Center(child: AppImage(widget.urls[i], fit: BoxFit.contain)),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  IconButton(
  tooltip: '닫기',
                    icon: const Icon(Icons.close_rounded, color: Colors.white, size: 26),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  if (widget.urls.length > 1)
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Text('${_index + 1} / ${widget.urls.length}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 호스트의 사진 관리 줄. 바뀐 결과는 부모가 서버에 반영하고 다시 넘겨준다.
class PhotoStrip extends StatelessWidget {
  final List<ImageItem> images;
  final int maxCount;
  final bool busy; // 업로드·삭제 중이면 조작을 막는다
  final VoidCallback onAdd;
  final ValueChanged<ImageItem> onDelete;
  final ValueChanged<List<ImageItem>> onReorder;

  const PhotoStrip({
    super.key,
    required this.images,
    required this.maxCount,
    required this.onAdd,
    required this.onDelete,
    required this.onReorder,
    this.busy = false,
  });

  static const double _thumb = 72;

  @override
  Widget build(BuildContext context) {
    final canAdd = images.length < maxCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('사진 ${images.length}/$maxCount', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.dark)),
            const SizedBox(width: 6),
            if (images.length > 1)
              const Expanded(
                child: Text('길게 눌러 순서 변경 · 첫 사진이 대표', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: AppColors.light, fontWeight: FontWeight.w600)),
              ),
            if (busy) ...[
              if (images.length <= 1) const Spacer(),
              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ],
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: _thumb,
          child: Row(
            children: [
              if (canAdd) ...[
                GestureDetector(
                  onTap: busy ? null : onAdd,
                  child: Container(
                    width: _thumb,
                    height: _thumb,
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
                const SizedBox(width: 8),
              ],
              Expanded(
                child: ReorderableListView.builder(
                  scrollDirection: Axis.horizontal,
                  buildDefaultDragHandles: false,
                  itemCount: images.length,
                  onReorderItem: (from, to) {
                    if (busy) return;
                    final next = [...images];
                    final moved = next.removeAt(from);
                    next.insert(to, moved);
                    onReorder(next);
                  },
                  itemBuilder: (_, i) {
                    final image = images[i];
                    return ReorderableDelayedDragStartListener(
                      key: ValueKey(image.id),
                      index: i,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _Thumb(image: image, isCover: i == 0, onDelete: busy ? null : () => onDelete(image)),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  final ImageItem image;
  final bool isCover;
  final VoidCallback? onDelete;
  const _Thumb({required this.image, required this.isCover, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: PhotoStrip._thumb,
      height: PhotoStrip._thumb,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(borderRadius: BorderRadius.circular(12), child: AppImage(image.url)),
          ),
          if (isCover)
            Positioned(
              left: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(6)),
                child: const Text('대표', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white)),
              ),
            ),
          Positioned(
            right: 2,
            top: 2,
            child: GestureDetector(
              onTap: onDelete,
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                child: const Icon(Icons.close_rounded, size: 12, color: Colors.white),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
