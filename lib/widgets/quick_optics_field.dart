import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// حقل بصري احترافي:
///  • ملصق واضح + قيمة كبيرة بخط واضح (tabular)
///  • إطار وزوايا موحّدة (12) مطابقة للثيم مع توهج عند التركيز
///  • أزرار تحكم صغيرة أسفل الخانة (− / + / مسح) للتعديل السريع
///  • التنقل بين الخانات يدوي فقط (زر التالي بلوحة المفاتيح) + إشعار الأب للتقدّم
class QuickOpticsField extends StatefulWidget {
  final String label;
  final String? hint;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final FocusNode? nextFocus;
  final double step;
  final bool signed;
  final bool showStepper;
  final ValueChanged<String>? onChangedExternal;
  final Color accent;

  /// ملء عرض الأصل (Row/Expanded) بدل العرض الثابت — للتخطيط المضغوط.
  final bool fillWidth;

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
    this.onChangedExternal,
    this.accent = const Color(0xFF0B5CAD),
    this.fillWidth = false,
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
    // قيم – / × مقصودة: لا نستبدلها برقم بالغلط عبر أزرار +/−.
    if (_isPlaceholder(widget.controller.text)) return;
    final current = double.tryParse(widget.controller.text.trim()) ?? 0.0;
    var next = ((current + delta) * 100).round() / 100.0;
    // حد محاور الاتجاه بين 0 و 180
    if (widget.label == 'Axis' ||
        widget.label == 'Ax' ||
        widget.label == 'R1Ax' ||
        widget.label == 'R2Ax' ||
        widget.label == 'CYLAx') {
      if (next < 0) next = 0;
      if (next > 180) next = 180;
    }
    widget.controller.text = _format(next);
    widget.controller.selection = TextSelection.fromPosition(
      TextPosition(offset: widget.controller.text.length),
    );
    widget.onChangedExternal?.call(widget.controller.text);
  }

  void _clear() {
    HapticFeedback.selectionClick();
    widget.controller.clear();
    widget.onChangedExternal?.call('');
  }

  /// هل النص الحالي رمز مقصود (– / ×) وليس رقماً؟
  static bool _isPlaceholder(String raw) {
    final t = raw.trim();
    return t == '-' ||
        t == '–' ||
        t == '—' ||
        t == '−' ||
        t == '×' ||
        t == 'x' ||
        t == 'X' ||
        t == '✕';
  }

  /// تعبئة الخانة برمز موحّد بضغطة واحدة (– أو ×).
  void _setPlaceholder(String value) {
    HapticFeedback.selectionClick();
    widget.controller.text = value;
    widget.controller.selection = TextSelection.fromPosition(
      TextPosition(offset: widget.controller.text.length),
    );
    widget.onChangedExternal?.call(value);
  }

  String _format(double v) {
    if (widget.label == 'Axis' ||
        widget.label == 'Ax' ||
        widget.label == 'R1Ax' ||
        widget.label == 'R2Ax' ||
        widget.label == 'CYLAx') {
      return v.toStringAsFixed(0);
    }
    if (widget.label == 'KAVG' ||
        widget.label == 'CVA' ||
        widget.label == 'VA' ||
        widget.label == 'BcVA') {
      return v == 0 ? '' : v.toStringAsFixed(2);
    }
    if (widget.label == 'R1' || widget.label == 'R2') {
      return v == 0 ? '' : v.toStringAsFixed(2);
    }
    if (widget.label == 'ADD') {
      if (v == 0) return '0.00';
      final s = v.toStringAsFixed(2);
      if (v > 0) return '+$s';
      return s;
    }
    if (v == 0) return '0.00';
    final s = v.toStringAsFixed(2);
    if (widget.signed && v > 0) return '+$s';
    return s;
  }

  void _onChanged(String value) {
    // لا يوجد انتقال تلقائي: البقاء في نفس الخانة حتى يضغط المستخدم
    // زر "التالي" بلوحة المفاتيح (onSubmitted) أو يلمس الخانة التالية يدوياً.
    widget.onChangedExternal?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    // وضع مضغوط على الشاشات الضيقة: خط أصغر وأزرار أنحف.
    final compact = MediaQuery.sizeOf(context).width < 600;
    final inputH = compact ? 40.0 : 46.0;
    // زوايا موحّدة (12) مطابقة لثيم التطبيق لبقية الخانات.
    final radius = BorderRadius.circular(12);
    final isBcva = widget.label == 'BcVA' || widget.label == 'VA';

    final hasValue = widget.controller.text.trim().isNotEmpty;
    final borderColor = _focused
        ? widget.accent
        : hasValue
        ? widget.accent.withValues(alpha: 0.6)
        : Colors.grey.shade300;
    final bg = _focused
        ? widget.accent.withValues(alpha: 0.07)
        : hasValue
        ? widget.accent.withValues(alpha: 0.05)
        : const Color(0xFFF7F9FC);

    final input = Container(
      width: widget.fillWidth ? double.infinity : null,
      height: inputH,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: radius,
        border: Border.all(color: borderColor, width: _focused ? 1.8 : 1.2),
        boxShadow: _focused
            ? [
                BoxShadow(
                  color: widget.accent.withValues(alpha: 0.18),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      alignment: Alignment.center,
      child: TextField(
        controller: widget.controller,
        focusNode: widget.focusNode,
        keyboardType: isBcva
            ? TextInputType.text
            : const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
        inputFormatters: [
          if (isBcva)
            // رؤية: أرقام + / . + شخطة + × (لا يتصحح) بكل صيغها.
            FilteringTextInputFormatter.allow(RegExp(r'[0-9/.\-–—−xX×✕]'))
          else
            // باقي الخانات: أرقام + شخطة بكل صيغها.
            FilteringTextInputFormatter.allow(RegExp(r'[0-9+\-.–—−]')),
        ],
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: compact ? 13.5 : 16,
          fontWeight: FontWeight.w800,
          fontFeatures: const [FontFeature.tabularFigures()],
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
            fontSize: compact ? 11.5 : 13,
            fontWeight: FontWeight.w400,
          ),
        ),
        textInputAction: widget.nextFocus != null
            ? TextInputAction.next
            : TextInputAction.done,
        onChanged: _onChanged,
        onSubmitted: (_) => widget.nextFocus?.requestFocus(),
      ),
    );

    final labelChip = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 8,
        vertical: compact ? 1 : 2,
      ),
      decoration: BoxDecoration(
        color: hasValue ? widget.accent : Colors.grey.shade200,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        widget.label,
        style: TextStyle(
          fontSize: compact ? 9.5 : 11,
          fontWeight: FontWeight.w800,
          color: hasValue ? Colors.white : Colors.grey.shade700,
          letterSpacing: 0.3,
        ),
      ),
    );

    // أزرار تحكم صغيرة أسفل الخانة للتعديل السريع:
    // − / + للأرقام + زر (–) شخطة لكل الخانات + زر (×) للرؤية فقط + مسح.
    final controls = Row(
      children: [
        if (widget.showStepper) ...[
          _miniBtn(
            icon: Icons.remove_rounded,
            onTap: () => _adjust(-widget.step),
            compact: compact,
            expanded: true,
          ),
          const SizedBox(width: 4),
          _miniBtn(
            icon: Icons.add_rounded,
            onTap: () => _adjust(widget.step),
            compact: compact,
            expanded: true,
          ),
          const SizedBox(width: 4),
        ],
        _miniTextBtn(
          text: '–',
          tooltip: 'شخطة (–)',
          onTap: () => _setPlaceholder('-'),
          compact: compact,
        ),
        if (isBcva) ...[
          const SizedBox(width: 4),
          _miniTextBtn(
            text: '×',
            tooltip: 'لا يتصحح (×)',
            onTap: () => _setPlaceholder('×'),
            compact: compact,
          ),
        ],
        const SizedBox(width: 4),
        _miniBtn(
          icon: Icons.clear_rounded,
          onTap: _clear,
          compact: compact,
          color: Colors.grey.shade500,
        ),
      ],
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: labelChip),
        const SizedBox(height: 4),
        input,
        const SizedBox(height: 4),
        controls,
      ],
    );
  }

  Widget _miniBtn({
    required IconData icon,
    required VoidCallback onTap,
    required bool compact,
    bool expanded = false,
    Color? color,
  }) {
    final c = color ?? widget.accent;
    final btn = Material(
      color: c.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        // ضغطة مطوّلة للتكرار السريع
        onLongPress: onTap,
        child: SizedBox(
          height: compact ? 24 : 26,
          child: Icon(icon, size: compact ? 14 : 15, color: c),
        ),
      ),
    );
    if (expanded) return Expanded(child: btn);
    return SizedBox(width: compact ? 24 : 26, child: btn);
  }

  /// زر نصي صغير (– / ×) بنفس حجم زر المسح.
  Widget _miniTextBtn({
    required String text,
    required String tooltip,
    required VoidCallback onTap,
    required bool compact,
  }) {
    final btn = Material(
      color: widget.accent.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: SizedBox(
          height: compact ? 24 : 26,
          child: Center(
            child: Text(
              text,
              style: TextStyle(
                fontSize: compact ? 14 : 15,
                fontWeight: FontWeight.w800,
                color: widget.accent,
                height: 1.0,
              ),
            ),
          ),
        ),
      ),
    );
    return Tooltip(
      message: tooltip,
      child: SizedBox(width: compact ? 28 : 30, child: btn),
    );
  }
}
