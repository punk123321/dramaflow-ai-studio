import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The look of Dhamma Studio Hub Pro v14 (tools/dhamma_hub/index.html `:root` and its CSS classes), as Flutter widgets.
/// Colours and sizes are copied from the page, so the native screen looks like it. DramaFlow's own theme is not used here.
class V14c {
  static const bg = Color(0xFF0C0906);
  static const bgTop = Color(0xFF1B130B);
  static const surface = Color(0xFF16100A);
  static const surface2 = Color(0xFF1F170F);
  static const surface3 = Color(0xFF2A1F14);
  static const border = Color(0xFF3A2B1C);
  static const gold = Color(0xFFCF8A27);
  static const goldHi = Color(0xFFF0B350);
  static const rust = Color(0xFFA63D1A);
  static const text = Color(0xFFF7F1E8);
  static const text2 = Color(0xFFCFC1AC);
  static const muted = Color(0xFF92816B);
  static const field = Color(0xFF130E08);
  static const accBg = Color(0xFF140F09);
  static const green = Color(0xFF86EFAC);
}

const _serif = 'serif';

TextStyle v14Text(double size, {FontWeight w = FontWeight.w400, Color c = V14c.text, double? h}) => TextStyle(fontSize: size, fontWeight: w, color: c, height: h);

TextStyle v14Muted([double size = 12.5]) => TextStyle(fontSize: size, color: V14c.muted, height: 1.55);

TextStyle v14Serif(double size) => TextStyle(fontFamily: _serif, fontSize: size, fontWeight: FontWeight.w800, color: const Color(0xFFFAF3E8), letterSpacing: 0.2);

/// `.btn`: [gold], dark (default) and [export] (rust) buttons.
enum V14Kind { dark, gold, export }

class V14Btn extends StatelessWidget {
  const V14Btn({super.key, required this.child, required this.onTap, this.kind = V14Kind.dark, this.small = false, this.fill = false, this.borderColor, this.textColor, this.pad});

  final Widget child;
  final VoidCallback? onTap;
  final V14Kind kind;
  final bool small;
  final bool fill;
  final Color? borderColor;
  final Color? textColor;
  final EdgeInsets? pad;

  @override
  Widget build(BuildContext context) {
    final exp = kind == V14Kind.export;
    final gold = kind == V14Kind.gold;
    final radius = exp ? 14.0 : (small ? 10.0 : 12.0);
    final fg = textColor ?? (exp ? Colors.white : (gold ? const Color(0xFFFFFAF2) : const Color(0xFFF3EADC)));
    final size = exp ? 15.5 : (small ? 12.0 : 13.5);
    final padding = pad ?? (exp ? const EdgeInsets.symmetric(horizontal: 18, vertical: 15) : (small ? const EdgeInsets.symmetric(horizontal: 12, vertical: 7) : const EdgeInsets.symmetric(horizontal: 14, vertical: 11)));
    final deco = BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      gradient: exp
          ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFBD4820), Color(0xFF943312)])
          : (gold ? const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFE4A138), Color(0xFFC17C1A)]) : null),
      color: (exp || gold) ? null : const Color(0xFF140F09),
      border: Border.all(color: borderColor ?? (exp ? const Color(0xFFDF693E) : (gold ? const Color(0xFFF0B95D) : const Color(0xFF3F301F)))),
      boxShadow: exp ? const [BoxShadow(color: Color.fromRGBO(166, 61, 26, 0.38), blurRadius: 24, offset: Offset(0, 8))] : null,
    );
    final content = DefaultTextStyle.merge(
      style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: fg, shadows: gold ? const [Shadow(color: Color.fromRGBO(0, 0, 0, 0.28), blurRadius: 2, offset: Offset(0, 1))] : null),
      textAlign: TextAlign.center,
      child: Center(widthFactor: fill ? null : 1, heightFactor: 1, child: child),
    );
    final w = Opacity(
      opacity: onTap == null ? 0.36 : 1,
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: deco,
          child: InkWell(borderRadius: BorderRadius.circular(radius), onTap: onTap, child: Padding(padding: padding, child: content)),
        ),
      ),
    );
    return fill ? SizedBox(width: double.infinity, child: w) : w;
  }
}

/// `.card`
class V14Card extends StatelessWidget {
  const V14Card({super.key, required this.child, this.fill, this.margin = const EdgeInsets.only(bottom: 12)});
  final Widget child;
  final Color? fill;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) => Container(
        margin: margin,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: fill ?? V14c.surface,
          border: Border.all(color: V14c.border),
          borderRadius: BorderRadius.circular(18),
          boxShadow: const [BoxShadow(color: Color.fromRGBO(0, 0, 0, 0.34), blurRadius: 24, offset: Offset(0, 8))],
        ),
        child: child,
      );
}

/// `.card-title` with the gold `.step-badge`.
class V14CardTitle extends StatelessWidget {
  const V14CardTitle(this.title, {super.key, this.badge});
  final String title;
  final String? badge;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        if (badge != null) ...[
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFE5A239), Color(0xFFBC7617)])),
            child: Text(badge!, style: v14Text(13, w: FontWeight.w800, c: Colors.white)),
          ),
          const SizedBox(width: 9),
        ],
        Flexible(child: Text(title, style: v14Text(15, w: FontWeight.w700))),
      ]);
}

/// `.status-strip`
class V14Strip extends StatelessWidget {
  const V14Strip({super.key, required this.child, this.top = 10, this.pad = const EdgeInsets.symmetric(horizontal: 12, vertical: 11)});
  final Widget child;
  final double top;
  final EdgeInsets pad;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: EdgeInsets.only(top: top),
        padding: pad,
        decoration: BoxDecoration(color: V14c.field, border: Border.all(color: V14c.border), borderRadius: BorderRadius.circular(13)),
        child: child,
      );
}

/// `.notice-box`
class V14Notice extends StatelessWidget {
  const V14Notice(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: const Color.fromRGBO(207, 138, 39, 0.08), border: Border.all(color: const Color.fromRGBO(207, 138, 39, 0.28)), borderRadius: BorderRadius.circular(12)),
        child: Text(text, style: TextStyle(fontSize: 12, color: color ?? V14c.text2, height: 1.55)),
      );
}

/// `.pill-tag`
class V14Pill extends StatelessWidget {
  const V14Pill(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: V14c.surface3, border: Border.all(color: V14c.border), borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: v14Text(11.5, c: V14c.text2)),
      );
}

/// `.text-input`
class V14Input extends StatelessWidget {
  const V14Input({super.key, required this.controller, this.hint, this.onChanged, this.enabled = true, this.lines = 1, this.compact = false, this.obscure = false, this.center = false, this.keyboard});
  final TextEditingController controller;
  final String? hint;
  final ValueChanged<String>? onChanged;
  final bool enabled;
  final int lines;
  final bool compact;
  final bool obscure;
  final bool center;
  final TextInputType? keyboard;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder b(Color c) => OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: c));
    return TextField(
      controller: controller,
      enabled: enabled,
      onChanged: onChanged,
      minLines: 1,
      maxLines: obscure ? 1 : lines,
      obscureText: obscure,
      keyboardType: keyboard,
      textAlign: center ? TextAlign.center : TextAlign.start,
      cursorColor: V14c.goldHi,
      style: TextStyle(color: Colors.white, fontSize: compact ? 13 : 15),
      decoration: InputDecoration(
        isDense: true,
        filled: true,
        fillColor: V14c.field,
        hintText: hint,
        hintStyle: TextStyle(color: V14c.muted.withAlpha(170), fontSize: compact ? 12.5 : 14),
        contentPadding: compact ? const EdgeInsets.symmetric(horizontal: 10, vertical: 9) : const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: b(V14c.border),
        enabledBorder: b(V14c.border),
        disabledBorder: b(V14c.border),
        focusedBorder: b(V14c.goldHi),
      ),
    );
  }
}

/// A `.text-input` look-alike drop-down (v14's `<select>`).
class V14Select<T> extends StatelessWidget {
  const V14Select({super.key, required this.value, required this.items, required this.onChanged, this.compact = true});
  final T value;
  final List<(T, String)> items;
  final ValueChanged<T>? onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) => Container(
        padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 12),
        decoration: BoxDecoration(color: V14c.field, border: Border.all(color: V14c.border), borderRadius: BorderRadius.circular(12)),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            isExpanded: true,
            isDense: true,
            dropdownColor: V14c.surface2,
            iconEnabledColor: V14c.goldHi,
            style: TextStyle(color: Colors.white, fontSize: compact ? 12.5 : 13),
            items: [for (final i in items) DropdownMenuItem<T>(value: i.$1, child: Padding(padding: const EdgeInsets.symmetric(vertical: 9), child: Text(i.$2, overflow: TextOverflow.ellipsis)))],
            onChanged: onChanged == null
                ? null
                : (v) {
                    if (v != null) onChanged!(v);
                  },
          ),
        ),
      );
}

/// `.ios-switch`
class V14Switch extends StatelessWidget {
  const V14Switch({super.key, required this.value, required this.onChanged, this.label});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 44,
            height: 24,
            decoration: BoxDecoration(color: value ? V14c.gold : const Color(0xFF3D3124), borderRadius: BorderRadius.circular(999)),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 200),
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(margin: const EdgeInsets.all(3), width: 18, height: 18, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
            ),
          ),
          if (label != null) ...[
            const SizedBox(width: 6),
            Text(label!, style: v14Text(12, w: FontWeight.w600, c: V14c.text2)),
          ],
        ]),
      );
}

/// A plain check box line (`<label><input type=checkbox> text</label>`) in v14's gold.
class V14Check extends StatelessWidget {
  const V14Check({super.key, required this.value, required this.onChanged, required this.label, this.color, this.size = 12});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          SizedBox(
            width: 22,
            height: 22,
            child: Checkbox(
              value: value,
              onChanged: onChanged == null ? null : (v) => onChanged!(v ?? false),
              activeColor: V14c.gold,
              checkColor: const Color(0xFF1A1106),
              side: const BorderSide(color: V14c.muted, width: 1.5),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(label, style: TextStyle(fontSize: size, color: color ?? V14c.text)))),
        ]),
      );
}

/// `input[type=range]`: a 5 px dark track and a gold-hi thumb.
class V14Slider extends StatelessWidget {
  const V14Slider({super.key, required this.value, required this.min, required this.max, required this.onChanged});
  final double value;
  final double min;
  final double max;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) => SliderTheme(
        data: SliderThemeData(
          trackHeight: 5,
          activeTrackColor: const Color(0xFF302418),
          inactiveTrackColor: const Color(0xFF302418),
          thumbColor: V14c.goldHi,
          disabledThumbColor: V14c.goldHi,
          disabledActiveTrackColor: const Color(0xFF302418),
          disabledInactiveTrackColor: const Color(0xFF302418),
          overlayShape: SliderComponentShape.noOverlay,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8, elevation: 2),
          trackShape: const RoundedRectSliderTrackShape(),
        ),
        child: SizedBox(height: 22, child: Slider(value: math.min(math.max(value, min), max), min: min, max: max, onChanged: onChanged)),
      );
}

/// `.adj-item`: a small label over a control.
class V14Adj extends StatelessWidget {
  const V14Adj({super.key, required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: v14Text(11.5, c: V14c.muted)),
        const SizedBox(height: 5),
        child,
      ]);
}

/// `.two-col` / `.adj-grid`: two equal columns.
class V14Two extends StatelessWidget {
  const V14Two(this.children, {super.key, this.gap = 9});
  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += 2) {
      rows.add(Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: children[i]),
        SizedBox(width: gap),
        Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox()),
      ]));
      if (i + 2 < children.length) rows.add(SizedBox(height: gap));
    }
    return Column(children: rows);
  }
}

/// `.acc-card`: a card with a title, a state pill, a chevron and a switch; the body opens with the chevron.
class V14Acc extends StatefulWidget {
  const V14Acc({super.key, required this.title, required this.sub, required this.on, required this.onSwitch, required this.pillOn, required this.pillOff, required this.body, this.enabled = true});
  final String title;
  final String sub;
  final bool on;
  final ValueChanged<bool>? onSwitch;
  final String pillOn;
  final String pillOff;
  final Widget body;
  final bool enabled;

  @override
  State<V14Acc> createState() => _V14AccState();
}

class _V14AccState extends State<V14Acc> {
  bool _open = false;

  @override
  void didUpdateWidget(V14Acc old) {
    super.didUpdateWidget(old);
    // Like v14: switching it on opens the card.
    if (widget.on && !old.on) _open = true;
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.on;
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(color: V14c.accBg, border: Border.all(color: on ? const Color.fromRGBO(240, 179, 80, 0.48) : V14c.border), borderRadius: BorderRadius.circular(14)),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        InkWell(
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.title, style: v14Text(13.5, w: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(widget.sub, style: v14Text(11.5, c: V14c.muted)),
                ]),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: on ? const Color.fromRGBO(207, 138, 39, 0.14) : V14c.surface2,
                  border: Border.all(color: on ? const Color.fromRGBO(240, 179, 80, 0.5) : V14c.border),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(on ? widget.pillOn : widget.pillOff, style: TextStyle(fontSize: 11, color: on ? V14c.goldHi : V14c.muted)),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => setState(() => _open = !_open),
                child: Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(color: V14c.gold, shape: BoxShape.circle),
                  child: Transform.rotate(angle: _open ? math.pi : 0, child: const Text('▼', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF1A1106)))),
                ),
              ),
              const SizedBox(width: 8),
              V14Switch(value: on, onChanged: widget.enabled ? widget.onSwitch : null, label: on ? 'ဖွင့်' : 'ပိတ်'),
            ]),
          ),
        ),
        if (_open) Container(width: double.infinity, padding: const EdgeInsets.all(12), decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color.fromRGBO(255, 255, 255, 0.06)))), child: widget.body),
      ]),
    );
  }
}

/// `.carousel-head`: a label with the two round arrows that move the list under it.
class V14CarouselHead extends StatelessWidget {
  const V14CarouselHead({super.key, required this.title, required this.controller, this.step = 220});
  final String title;
  final ScrollController controller;
  final double step;

  void _move(double d) {
    if (!controller.hasClients) return;
    final t = math.min(math.max(controller.offset + d, 0.0), controller.position.maxScrollExtent);
    controller.animateTo(t, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    Widget arrow(String s, double d) => GestureDetector(
          onTap: () => _move(d),
          child: Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: V14c.surface2, shape: BoxShape.circle, border: Border.all(color: V14c.border)),
            child: Text(s, style: v14Text(13, c: V14c.text2)),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 8),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Flexible(child: Text(title, style: v14Text(13.5, w: FontWeight.w700, c: const Color(0xFFF0E6D8)))),
        Row(children: [arrow('‹', -step), const SizedBox(width: 6), arrow('›', step)]),
      ]),
    );
  }
}

/// `.h-scroll`
class V14HScroll extends StatelessWidget {
  const V14HScroll({super.key, required this.controller, required this.height, required this.children, this.gap = 10});
  final ScrollController controller;
  final double height;
  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height + 8,
        child: ListView.separated(
          controller: controller,
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.only(bottom: 8),
          itemCount: children.length,
          separatorBuilder: (_, __) => SizedBox(width: gap),
          itemBuilder: (_, i) => children[i],
        ),
      );
}

/// The frame of a carousel card: 2 px border, gold-hi when [active].
class V14CardFrame extends StatelessWidget {
  const V14CardFrame({super.key, required this.width, required this.active, required this.onTap, required this.child, this.pad = EdgeInsets.zero, this.tint = false});
  final double width;
  final bool active;
  final VoidCallback? onTap;
  final Widget child;
  final EdgeInsets pad;
  final bool tint;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          width: width,
          padding: pad,
          decoration: BoxDecoration(
            color: (tint && active) ? const Color.fromRGBO(207, 138, 39, 0.13) : V14c.surface2,
            border: Border.all(color: active ? V14c.goldHi : V14c.border, width: 2),
            borderRadius: BorderRadius.circular(13),
            boxShadow: (!tint && active) ? const [BoxShadow(color: Color.fromRGBO(240, 179, 80, 0.22), spreadRadius: 2, blurRadius: 0)] : null,
          ),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      );
}

/// `.dropzone`: a dashed box.
class V14Dropzone extends StatelessWidget {
  const V14Dropzone({super.key, required this.onTap, required this.child});
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: CustomPaint(
          painter: _DashedBox(),
          child: Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 26), color: const Color.fromRGBO(255, 255, 255, 0.015), child: child),
        ),
      );
}

class _DashedBox extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(15));
    final path = Path()..addRRect(rr.deflate(0.75));
    final p = Paint()
      ..color = const Color(0xFF634B30)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + 6, m.length)), p);
        d += 10;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBox old) => false;
}

/// `.prog-bar`
class V14Bar extends StatelessWidget {
  const V14Bar(this.fraction, {super.key});
  final double? fraction;

  @override
  Widget build(BuildContext context) => Container(
        height: 9,
        margin: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(color: const Color(0xFF2B2014), borderRadius: BorderRadius.circular(999)),
        clipBehavior: Clip.antiAlias,
        child: fraction == null
            ? const LinearProgressIndicator(backgroundColor: Colors.transparent, color: V14c.goldHi, minHeight: 9)
            : Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: math.min(math.max(fraction!, 0.0), 1.0),
                  child: Container(decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFFCF8A27), Color(0xFFF5C368)]))),
                ),
              ),
      );
}

/// A dark modal like `.modal-box` (used for the Drive picker, profiles, colour choice).
Future<T?> showV14Modal<T>(BuildContext context, {required String title, required Widget Function(BuildContext) body, double maxWidth = 480}) => showDialog<T>(
      context: context,
      barrierColor: const Color.fromRGBO(0, 0, 0, 0.78),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: MediaQuery.of(ctx).size.height * 0.82),
          child: Container(
            decoration: BoxDecoration(color: V14c.surface, border: Border.all(color: V14c.gold), borderRadius: BorderRadius.circular(18)),
            clipBehavior: Clip.antiAlias,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: V14c.border))),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Flexible(child: Text(title, style: v14Text(14.5, w: FontWeight.w700))),
                  V14Btn(small: true, onTap: () => Navigator.of(ctx).pop(), child: const Text('✕ ပိတ်')),
                ]),
              ),
              Flexible(child: body(ctx)),
            ]),
          ),
        ),
      ),
    );

/// A short message at the bottom, like v14's `showToast` (`ok` green, `err` red, otherwise gold).
void v14Toast(BuildContext context, String msg, {String type = 'info'}) {
  final border = type == 'err' ? const Color(0xFFEF4444) : (type == 'ok' ? const Color(0xFF22C55E) : V14c.gold);
  final fg = type == 'err' ? const Color(0xFFFECACA) : (type == 'ok' ? const Color(0xFFDCFCE7) : V14c.text);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      backgroundColor: const Color.fromRGBO(24, 17, 10, 0.96),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: border)),
      content: Text(msg, style: TextStyle(color: fg, fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.45)),
    ));
}
