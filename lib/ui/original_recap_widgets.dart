import 'package:flutter/material.dart';

/// Colours and small building blocks of the Original Recap Studio (dark, spacious).
class OrColors {
  static const bg = Color(0xFF0D0F14);
  static const card = Color(0xFF171A23);
  static const field = Color(0xFF10131A);
  static const border = Color(0xFF262B38);
  static const accent = Color(0xFFFF3B5C);
  static const purple = Color(0xFF7B61FF);
  static const text = Colors.white;
  static const dim = Colors.white60;
  static const faint = Colors.white38;
}

/// A card with a title; the children get their own Material so switches and list tiles paint inside the coloured box.
class OrCard extends StatelessWidget {
  const OrCard({super.key, required this.title, this.icon, this.trailing, required this.children});
  final String title;
  final IconData? icon;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: OrColors.card, borderRadius: BorderRadius.circular(16), border: Border.all(color: OrColors.border)),
        child: Material(
          type: MaterialType.transparency,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (icon != null) ...[Icon(icon, size: 18, color: OrColors.accent), const SizedBox(width: 8)],
              Expanded(child: Text(title, style: const TextStyle(color: OrColors.text, fontWeight: FontWeight.bold, fontSize: 15))),
              if (trailing != null) trailing!,
            ]),
            const SizedBox(height: 12),
            ...children,
          ]),
        ),
      );
}

class OrHint extends StatelessWidget {
  const OrHint(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(text, style: const TextStyle(color: OrColors.dim, fontSize: 12, height: 1.45)),
      );
}

/// A text box driven by a value: it shows [value], reports typing through [onChanged], and follows [value] when that
/// changes from outside (a picked file, another saved series).
class OrText extends StatefulWidget {
  const OrText({
    super.key,
    required this.value,
    required this.onChanged,
    this.hint,
    this.label,
    this.minLines = 1,
    this.maxLines = 1,
    this.keyboard,
    this.suffix,
    this.enabled = true,
    this.fontSize = 14,
    this.follow = true,
    this.resetToken = 0,
  });
  final String value;
  final ValueChanged<String> onChanged;
  final String? hint;
  final String? label;
  final int minLines;
  final int maxLines;
  final TextInputType? keyboard;
  final Widget? suffix;
  final bool enabled;
  final double fontSize;

  /// false: the box is the person's own typing and [value] is only a re-formatted copy of it (a parsed list), so the box is
  /// never rewritten while typing — only when [resetToken] changes (a different series was picked).
  final bool follow;
  final int resetToken;

  @override
  State<OrText> createState() => _OrTextState();
}

class _OrTextState extends State<OrText> {
  late final TextEditingController _c = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(OrText old) {
    super.didUpdateWidget(old);
    if (widget.resetToken != old.resetToken) {
      _c.text = widget.value;
    } else if (widget.follow && widget.value != old.value && widget.value != _c.text) {
      _c.text = widget.value;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _c,
        enabled: widget.enabled,
        minLines: widget.minLines,
        maxLines: widget.maxLines,
        keyboardType: widget.keyboard ?? (widget.maxLines > 1 ? TextInputType.multiline : TextInputType.text),
        style: TextStyle(color: OrColors.text, fontSize: widget.fontSize),
        onChanged: widget.onChanged,
        decoration: InputDecoration(
          hintText: widget.hint,
          labelText: widget.label,
          labelStyle: const TextStyle(fontSize: 12, color: OrColors.dim),
          hintStyle: const TextStyle(color: OrColors.faint, fontSize: 13),
          suffixIcon: widget.suffix,
          filled: true,
          fillColor: OrColors.field,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: OrColors.border)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: OrColors.border)),
        ),
      );
}

/// A switch row with a short line under it.
class OrSwitch extends StatelessWidget {
  const OrSwitch({super.key, required this.title, this.sub, required this.value, required this.onChanged});
  final String title;
  final String? sub;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        title: Text(title, style: const TextStyle(color: OrColors.text, fontSize: 14)),
        subtitle: sub == null ? null : Text(sub!, style: const TextStyle(color: OrColors.faint, fontSize: 11)),
        value: value,
        onChanged: onChanged,
      );
}
