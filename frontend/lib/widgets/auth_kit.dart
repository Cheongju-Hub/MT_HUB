import 'package:flutter/material.dart';
import '../core/theme.dart';

// ════════════════════════════════════════════════
// 로그인 · 회원가입 공용 부품
// ════════════════════════════════════════════════

/// 형광펜 칠한 듯한 강조 글자 — 제목 안에서 WidgetSpan으로 쓴다
class MarkerText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final Color color;
  const MarkerText(this.text, {super.key, required this.style, this.color = const Color(0xFFFFE08A)});

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -2,
          right: -2,
          bottom: (style.fontSize ?? 16) * 0.08,
          height: (style.fontSize ?? 16) * 0.42,
          child: DecoratedBox(
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
          ),
        ),
        Text(text, style: style),
      ],
    );
  }
}

enum FieldStatus { idle, ok, error }

/// 포커스·검증 상태에 따라 테두리가 바뀌는 입력칸
class AuthField extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final String? label;
  final IconData? icon;
  final FocusNode? focusNode;
  final bool autofocus;
  final bool obscure;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Widget? suffix;
  final FieldStatus status;
  final String? helper;
  final int? maxLength;
  const AuthField({
    super.key,
    required this.controller,
    required this.hint,
    this.label,
    this.icon,
    this.focusNode,
    this.autofocus = false,
    this.obscure = false,
    this.keyboardType,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
    this.suffix,
    this.status = FieldStatus.idle,
    this.helper,
    this.maxLength,
  });

  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  late final FocusNode _focus = widget.focusNode ?? FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _focus.removeListener(_refresh);
    if (widget.focusNode == null) _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final focused = _focus.hasFocus;
    final error = widget.status == FieldStatus.error;
    final ok = widget.status == FieldStatus.ok;
    final borderColor = error ? AppColors.orange : (focused ? AppColors.primary : Colors.transparent);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.label != null)
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 8),
            child: Text(widget.label!,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: focused ? AppColors.primary : AppColors.mid)),
          ),
        AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          decoration: BoxDecoration(
            color: focused || error ? AppColors.surface : AppColors.bg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 2),
            boxShadow: focused && !error
                ? [BoxShadow(color: AppColors.primary.withAlpha(28), blurRadius: 14, offset: const Offset(0, 4))]
                : null,
          ),
          child: TextField(
            controller: widget.controller,
            focusNode: _focus,
            autofocus: widget.autofocus,
            obscureText: widget.obscure,
            keyboardType: widget.keyboardType,
            textInputAction: widget.textInputAction,
            onChanged: widget.onChanged,
            onSubmitted: widget.onSubmitted,
            maxLength: widget.maxLength,
            cursorColor: AppColors.primary,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.dark),
            decoration: InputDecoration(
              hintText: widget.hint,
              hintStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w400, color: AppColors.light),
              counterText: '',
              prefixIcon: widget.icon == null
                  ? null
                  : Icon(widget.icon, size: 20, color: focused ? AppColors.primary : AppColors.light),
              suffixIcon: widget.suffix ??
                  (ok ? const Icon(Icons.check_circle_rounded, size: 20, color: AppColors.green) : null),
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(horizontal: widget.icon == null ? 18 : 4, vertical: 17),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 160),
          child: widget.helper == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(left: 4, top: 8),
                  child: Text(widget.helper!,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: error ? AppColors.orange : AppColors.mid)),
                ),
        ),
      ],
    );
  }
}

/// 꽉 찬 메인 버튼 — 비활성일 때는 회색, 누르면 살짝 줄어든다
class AuthButton extends StatefulWidget {
  final String label;
  final VoidCallback? onTap;
  final bool loading;
  final Color color;
  final IconData? trailing;
  const AuthButton({
    super.key,
    required this.label,
    this.onTap,
    this.loading = false,
    this.color = AppColors.primary,
    this.trailing,
  });

  @override
  State<AuthButton> createState() => _AuthButtonState();
}

class _AuthButtonState extends State<AuthButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null && !widget.loading;
    return GestureDetector(
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: enabled
          ? (_) {
              setState(() => _pressed = false);
              widget.onTap!();
            }
          : null,
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1,
        duration: const Duration(milliseconds: 100),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          height: 56,
          decoration: BoxDecoration(
            color: enabled || widget.loading ? widget.color : const Color(0xFFDDE2EA),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Center(
            child: widget.loading
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5))
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.label,
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: enabled ? Colors.white : AppColors.light)),
                      if (widget.trailing != null) ...[
                        const SizedBox(width: 6),
                        Icon(widget.trailing, size: 18, color: enabled ? Colors.white : AppColors.light),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// 원형 뒤로가기
class AuthBackButton extends StatelessWidget {
  final VoidCallback onTap;
  const AuthBackButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: const BoxDecoration(color: AppColors.bg, shape: BoxShape.circle),
        child: const Icon(Icons.arrow_back_rounded, size: 20, color: AppColors.dark),
      ),
    );
  }
}
