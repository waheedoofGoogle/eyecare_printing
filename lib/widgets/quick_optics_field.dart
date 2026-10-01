import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// حقل بصري احترافي:
///  • ملصق واضح + قيمة كبيرة بخط واضح (tabular)
///  • زرّا − / + بلمس مريح (44px) مع تغذية لمسية
///  • إبراز عند التركيز / عند وجود قيمة
///  • انتقال تلقائي للخانة التالية + إشعار الأب للتقدّم
class QuickOpticsField extends StatefulWidget {
  final String label;
  final String? hint;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final FocusNode? nextFocus;
  final double step;
  final bool signed;
  final bool showStepper;
  final int autoAdvanceLength;
  final ValueChanged<String>? onChangedExternal;
  final Color accent;

  const QuickOpticsField({
    super.key,
    required this.label,
    this.hint,
    required this.controller,
    this.focusNode,
    this.nextFocus,
    this.step = 0.25,
    this.signed = true,
    this.showStepper = true,
    this.autoAdvanceLength = 5,
    this.onChangedExternal,
    this.accent = const Color(0xFF0B5CAD),
  });

  @override
  State<QuickOpticsField> createState() => _QuickOpticsFieldState();
}

class _QuickOpticsFieldState extends State<QuickOpticsField> {
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    widget.focusNode?.addListener(_focusListener);
    widget.controller.addListener(_valueListener);
  }

  void _focusListener() {
    if (mounted) setState(() => _focused = widget.focusNode?.hasFocus ?? false);
  }

  void _valueListener() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.focusNode?.removeListener(_focusListener);
    widget.controller.removeListener(_valueListener);
    super.dispose();
  }

  void _adjust(double delta) {
    HapticFeedback.selectionClick();
    final current = double.tryParse(widget.controller.text.trim()) ?? 0.0;
    var next = ((current + delta) * 100).round() / 100.0;
    // حد Axis بين 0 و 180
    if (widget.label == 'Axis') {
      if (next < 0) next = 0;
      if (next > 180) next = 180;
    }
    widget.controller.text = _format(next);
    widget.controller.selection = TextSelection.fromPosition(
      TextPosition(offset: widget.controller.text.length),
    );
    widget.onChangedExternal?.call(widget.controller.text);
  }

  String _format(double v) {
    if (widget.label == 'Axis') return v.toStringAsFixed(0);
    if (widget.label == 'KAVG' || widget.label == 'CVA') {
      return v == 0 ? '' : v.toStringAsFixed(2);
    }
    if (v == 0) return '0.00';
    final s = v.toStringAsFixed(2);
    if (widget.signed && v > 0) return '+$s';
    return s;
  }

  void _onChanged(String value) {
    widget.onChangedExternal?.call(value);
    final t = value.trim();
    if (t.length >= widget.autoAdvanceLength &&
        double.tryParse(t) != null) {
      widget.nextFocus?.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasValue = widget.controller.text.trim().isNotEmpty;
    final borderColor = _focused
        ? widget.accent
        : hasValue
            ? widget.accent.withValues(alpha: 0.55)
            : Colors.grey.shade300;
    final bg = _focused
        ? widget.accent.withValues(alpha: 0.07)
        : hasValue
            ? widget.accent.withValues(alpha: 0.05)
            : const Color(0xFFF7F9FC);

    final input = Container(
      width: widget.showStepper ? 78 : 72,
      height: 48,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: borderColor, width: _focused ? 1.8 : 1.2),
      ),
      alignment: Alignment.center,
      child: TextField(
        controller: widget.controller,
        focusNode: widget.focusNode,
        keyboardType: const TextInputType.numberWithOptions(
            decimal: true, signed: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-.]')),
        ],
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
        decoration: InputDecoration(
          isDense: true,
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
          hintText: widget.hint ?? '0.00',
          hintStyle: TextStyle(
              color: Colors.grey.shade400,
              fontSize: 13,
              fontWeight: FontWeight.w400),
        ),
        textInputAction: widget.nextFocus != null
            ? TextInputAction.next
            : TextInputAction.done,
        onChanged: _onChanged,
        onSubmitted: (_) => widget.nextFocus?.requestFocus(),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: hasValue
                ? widget.accent
                : Colors.grey.shade200,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            widget.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: hasValue ? Colors.white : Colors.grey.shade700,
              letterSpacing: 0.3,
            ),
          ),
        ),
        const SizedBox(height: 6),
        if (!widget.showStepper)
          input
        else
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _stepBtn(Icons.remove_rounded, () => _adjust(-widget.step)),
              const SizedBox(width: 4),
              input,
              const SizedBox(width: 4),
              _stepBtn(Icons.add_rounded, () => _adjust(widget.step)),
            ],
          ),
      ],
    );
  }

  Widget _stepBtn(IconData icon, VoidCallback onTap) {
    return Material(
      color: widget.accent.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        // ضغطة مطوّلة للتكرار السريع
        onLongPress: onTap,
        child: SizedBox(
          width: 40,
          height: 48,
          child: Icon(icon, size: 20, color: widget.accent),
        ),
      ),
    );
  }
}
