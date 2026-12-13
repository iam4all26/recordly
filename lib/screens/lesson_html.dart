import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'widgets.dart' show accentAt;

/// Shows lesson note HTML (as written in the website editor) with its formatting:
/// bold, italic, underline, colours, headings, bullet and numbered lists, tables, links, pictures and alignment.
class LessonHtml extends StatefulWidget {
  final String html;
  const LessonHtml(this.html, {super.key});

  @override
  State<LessonHtml> createState() => _LessonHtmlState();
}

class _N {
  final String tag;
  final Map<String, String> a;
  final List<_N> k = [];
  final String? text;
  _N(this.tag, [this.a = const {}, this.text]);
}

const _voidTags = {'br', 'img', 'hr', 'input', 'meta', 'link', 'col'};
const _skipTags = {'script', 'style', 'iframe', 'object', 'embed', 'head'};
const _blockTags = {
  'p', 'div', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'ul', 'ol', 'li', 'table', 'thead', 'tbody', 'tfoot',
  'tr', 'td', 'th', 'blockquote', 'hr', 'pre', 'section', 'article', 'center', 'figure',
};

final _tagRe = RegExp(r'''<!--.*?-->|<(/?)([a-zA-Z][a-zA-Z0-9]*)((?:"[^"]*"|'[^']*'|[^>"'])*)>''', dotAll: true);
final _attrRe = RegExp(r'''([a-zA-Z_:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))''');

Map<String, String> _attrs(String s) {
  final m = <String, String>{};
  for (final x in _attrRe.allMatches(s)) {
    m[x.group(1)!.toLowerCase()] = x.group(2) ?? x.group(3) ?? x.group(4) ?? '';
  }
  return m;
}

_N _parse(String html) {
  final root = _N('#root');
  final stack = <_N>[root];
  var pos = 0;
  String? skipping;
  void addText(String t) {
    if (t.isEmpty) return;
    stack.last.k.add(_N('#text', const {}, t));
  }

  for (final m in _tagRe.allMatches(html)) {
    if (skipping == null) addText(html.substring(pos, m.start));
    pos = m.end;
    final full = m.group(0)!;
    if (full.startsWith('<!--')) continue;
    final closing = m.group(1) == '/';
    final tag = m.group(2)!.toLowerCase();
    if (skipping != null) {
      if (closing && tag == skipping) skipping = null;
      continue;
    }
    if (closing) {
      final i = stack.lastIndexWhere((n) => n.tag == tag);
      if (i > 0) stack.removeRange(i, stack.length);
      continue;
    }
    if (_skipTags.contains(tag)) {
      skipping = tag;
      continue;
    }
    if (tag == 'li') {
      final i = stack.lastIndexWhere((n) => n.tag == 'li' || n.tag == 'ul' || n.tag == 'ol');
      if (i > 0 && stack[i].tag == 'li') stack.removeRange(i, stack.length);
    }
    if (tag == 'p' && stack.last.tag == 'p') stack.removeLast();
    if (tag == 'td' || tag == 'th') {
      if (stack.last.tag == 'td' || stack.last.tag == 'th') stack.removeLast();
    }
    if (tag == 'tr') {
      while (stack.last.tag == 'td' || stack.last.tag == 'th' || stack.last.tag == 'tr') {
        stack.removeLast();
      }
    }
    final raw = m.group(3) ?? '';
    final node = _N(tag, _attrs(raw));
    stack.last.k.add(node);
    if (!_voidTags.contains(tag) && !raw.trimRight().endsWith('/')) stack.add(node);
  }
  if (skipping == null) addText(html.substring(pos));
  return root;
}

String _decode(String s) {
  return s.replaceAllMapped(RegExp(r'&(#x[0-9a-fA-F]+|#\d+|[a-zA-Z]+);'), (m) {
    final e = m.group(1)!;
    if (e.startsWith('#x')) {
      final v = int.tryParse(e.substring(2), radix: 16);
      return v == null ? m.group(0)! : String.fromCharCode(v);
    }
    if (e.startsWith('#')) {
      final v = int.tryParse(e.substring(1));
      return v == null ? m.group(0)! : String.fromCharCode(v);
    }
    const map = {
      'nbsp': '\u00A0', 'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'ndash': '\u2013',
      'mdash': '\u2014', 'hellip': '\u2026', 'rsquo': '\u2019', 'lsquo': '\u2018', 'ldquo': '\u201C',
      'rdquo': '\u201D', 'times': '\u00D7', 'divide': '\u00F7', 'deg': '\u00B0', 'copy': '\u00A9',
    };
    return map[e] ?? m.group(0)!;
  });
}

Map<String, String> _style(_N n) {
  final out = <String, String>{};
  final s = n.a['style'];
  if (s != null) {
    for (final part in s.split(';')) {
      final i = part.indexOf(':');
      if (i > 0) out[part.substring(0, i).trim().toLowerCase()] = part.substring(i + 1).trim().toLowerCase();
    }
  }
  if (n.tag == 'font' && n.a['color'] != null) out['color'] = n.a['color']!.toLowerCase();
  return out;
}

Color? _color(String? v) {
  if (v == null || v.isEmpty) return null;
  final h = RegExp(r'^#([0-9a-f]{3}|[0-9a-f]{6})$').firstMatch(v);
  if (h != null) {
    var x = h.group(1)!;
    if (x.length == 3) x = x.split('').map((c) => '$c$c').join();
    return Color(0xFF000000 | int.parse(x, radix: 16));
  }
  final r = RegExp(r'^rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)').firstMatch(v);
  if (r != null) {
    int c(int i) => int.parse(r.group(i)!).clamp(0, 255);
    return Color.fromARGB(255, c(1), c(2), c(3));
  }
  const names = {
    'red': Color(0xFFDC2626), 'blue': Color(0xFF2563EB), 'green': Color(0xFF16A34A), 'orange': Color(0xFFEA580C),
    'purple': Color(0xFF7C3AED), 'black': Color(0xFF000000), 'gray': Color(0xFF6B7280), 'grey': Color(0xFF6B7280),
    'yellow': Color(0xFFCA8A04), 'pink': Color(0xFFDB2777), 'brown': Color(0xFF92400E), 'white': Color(0xFFFFFFFF),
  };
  return names[v];
}

TextAlign? _align(_N n) {
  final v = _style(n)['text-align'] ?? n.a['align']?.toLowerCase();
  switch (v) {
    case 'center':
      return TextAlign.center;
    case 'right':
      return TextAlign.right;
    case 'justify':
      return TextAlign.justify;
    case 'left':
      return TextAlign.left;
  }
  return null;
}

bool _hasBlock(_N n) {
  for (final c in n.k) {
    if (_blockTags.contains(c.tag) || _hasBlock(c)) return true;
  }
  return false;
}

class _LessonHtmlState extends State<LessonHtml> {
  final List<TapGestureRecognizer> _rec = [];
  int _sec = 0;

  @override
  void dispose() {
    for (final r in _rec) {
      r.dispose();
    }
    super.dispose();
  }

  Future<void> _open(String href) async {
    try {
      await launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  // ---------- inline ----------
  List<InlineSpan> _inline(List<_N> nodes, TextStyle st) {
    final out = <InlineSpan>[];
    for (final n in nodes) {
      if (n.tag == '#text') {
        final t = _decode(n.text!.replaceAll(RegExp(r'[ \t\r\n\f]+'), ' '));
        if (t.isNotEmpty) out.add(TextSpan(text: t, style: st));
        continue;
      }
      switch (n.tag) {
        case 'br':
          out.add(const TextSpan(text: '\n'));
          continue;
        case 'img':
          final src = n.a['src'] ?? '';
          if (src.startsWith('http')) {
            out.add(WidgetSpan(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.network(src, fit: BoxFit.contain, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                ),
              ),
            ));
          }
          continue;
      }
      var s = st;
      switch (n.tag) {
        case 'b':
        case 'strong':
          s = s.copyWith(fontWeight: FontWeight.w800);
          break;
        case 'i':
        case 'em':
        case 'cite':
          s = s.copyWith(fontStyle: FontStyle.italic);
          break;
        case 'u':
        case 'ins':
          s = s.copyWith(decoration: TextDecoration.combine([if (s.decoration != null) s.decoration!, TextDecoration.underline]));
          break;
        case 's':
        case 'strike':
        case 'del':
          s = s.copyWith(decoration: TextDecoration.combine([if (s.decoration != null) s.decoration!, TextDecoration.lineThrough]));
          break;
        case 'sup':
        case 'sub':
        case 'small':
          s = s.copyWith(fontSize: (s.fontSize ?? 16) * 0.8);
          break;
        case 'code':
        case 'kbd':
          s = s.copyWith(fontFamily: 'monospace');
          break;
        case 'mark':
          s = s.copyWith(backgroundColor: const Color(0x66FACC15));
          break;
      }
      final css = _style(n);
      if (css.isNotEmpty) {
        final c = _color(css['color']);
        if (c != null) s = s.copyWith(color: c);
        final bg = _color(css['background-color'] ?? css['background']);
        if (bg != null && bg != const Color(0xFFFFFFFF)) s = s.copyWith(backgroundColor: bg.withValues(alpha: 0.35));
        final fw = css['font-weight'];
        if (fw == 'bold' || fw == 'bolder' || (int.tryParse(fw ?? '') ?? 0) >= 600) s = s.copyWith(fontWeight: FontWeight.w800);
        if (css['font-style'] == 'italic') s = s.copyWith(fontStyle: FontStyle.italic);
        final td = css['text-decoration'] ?? css['text-decoration-line'] ?? '';
        if (td.contains('underline')) s = s.copyWith(decoration: TextDecoration.underline);
        if (td.contains('line-through')) s = s.copyWith(decoration: TextDecoration.lineThrough);
      }
      if (n.tag == 'a' && (n.a['href'] ?? '').isNotEmpty) {
        final href = n.a['href']!;
        final r = TapGestureRecognizer()..onTap = () => _open(href);
        _rec.add(r);
        final cs = Theme.of(context).colorScheme;
        final ls = s.copyWith(color: cs.primary, decoration: TextDecoration.underline);
        final inner = _inline(n.k, ls);
        out.add(TextSpan(recognizer: r, style: ls, children: inner));
        continue;
      }
      out.addAll(_inline(n.k, s));
    }
    return out;
  }

  Widget? _para(List<_N> kids, TextStyle st, {TextAlign? align, double bottom = 8}) {
    final spans = _inline(kids, st);
    if (spans.isEmpty) return null;
    // trim the edges
    if (spans.first is TextSpan) {
      final f = spans.first as TextSpan;
      if (f.text != null) spans[0] = TextSpan(text: f.text!.trimLeft(), style: f.style);
    }
    if (spans.last is TextSpan) {
      final l = spans.last as TextSpan;
      if (l.text != null) spans[spans.length - 1] = TextSpan(text: l.text!.trimRight(), style: l.style);
    }
    final empty = spans.every((s) => s is TextSpan && s.children == null && (s.text ?? '').trim().isEmpty);
    if (empty) return null;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SizedBox(
        width: double.infinity,
        child: Text.rich(TextSpan(children: spans, style: st), textAlign: align),
      ),
    );
  }

  // ---------- blocks ----------
  List<Widget> _blocks(List<_N> nodes, TextStyle st) {
    final out = <Widget>[];
    var pend = <_N>[];
    void flush() {
      if (pend.isEmpty) return;
      final w = _para(pend, st);
      pend = [];
      if (w != null) out.add(w);
    }

    final cs = Theme.of(context).colorScheme;
    for (final n in nodes) {
      final tag = n.tag;
      if (tag == '#text' || !_blockTags.contains(tag)) {
        pend.add(n);
        continue;
      }
      flush();
      switch (tag) {
        case 'p':
        case 'div':
        case 'section':
        case 'article':
        case 'center':
        case 'figure':
        case 'li':
        case 'td':
        case 'th':
          final align = tag == 'center' ? TextAlign.center : _align(n);
          if (!_hasBlock(n)) {
            final w = _para(n.k, st, align: align);
            if (w != null) out.add(w);
          } else {
            out.addAll(_blocks(n.k, st));
          }
          break;
        case 'h1':
        case 'h2':
        case 'h3':
          final accent = accentAt(_sec++);
          final spans = _inline(n.k, st.copyWith(fontWeight: FontWeight.w800, fontSize: 15, color: accent));
          if (spans.isNotEmpty) {
            out.add(Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 10, bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                Container(width: 4, height: 18, decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(2))),
                const SizedBox(width: 10),
                Expanded(child: Text.rich(TextSpan(children: spans))),
              ]),
            ));
          }
          break;
        case 'h4':
        case 'h5':
        case 'h6':
          final w = _para(n.k, st.copyWith(fontWeight: FontWeight.w800), align: _align(n));
          if (w != null) out.add(w);
          break;
        case 'ul':
        case 'ol':
          out.add(_list(n, st, 0));
          break;
        case 'table':
          out.add(_table(n, st));
          break;
        case 'blockquote':
          out.add(Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: cs.primary, width: 3))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: _blocks(n.k, st.copyWith(fontStyle: FontStyle.italic))),
          ));
          break;
        case 'pre':
          final pw = _para(n.k, st.copyWith(fontFamily: 'monospace'));
          if (pw != null) out.add(pw);
          break;
        case 'hr':
          out.add(const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider(height: 1)));
          break;
        default:
          out.addAll(_blocks(n.k, st));
      }
    }
    flush();
    return out;
  }

  Widget _list(_N list, TextStyle st, int depth) {
    final cs = Theme.of(context).colorScheme;
    final ordered = list.tag == 'ol';
    final items = list.k.where((c) => c.tag == 'li').toList();
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      final li = items[i];
      Widget marker;
      if (ordered) {
        marker = depth == 0
            ? Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle),
                child: Text('${i + 1}', style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w800, fontSize: 12)),
              )
            : SizedBox(width: 26, child: Text('${i + 1}.', style: st.copyWith(fontWeight: FontWeight.w700)));
      } else {
        marker = SizedBox(
          width: 26,
          height: 26,
          child: Center(
            child: Container(
              width: 7,
              height: 7,
              decoration: depth == 0
                  ? BoxDecoration(color: cs.primary, shape: BoxShape.circle)
                  : BoxDecoration(shape: BoxShape.circle, border: Border.all(color: cs.primary, width: 1.5)),
            ),
          ),
        );
      }
      // nested lists inside the item go below its text
      final content = <_N>[];
      final nested = <_N>[];
      for (final c in li.k) {
        if (c.tag == 'ul' || c.tag == 'ol') {
          nested.add(c);
        } else {
          content.add(c);
        }
      }
      final inner = <Widget>[
        ..._blocks(content, st),
        for (final nl in nested) _list(nl, st, depth + 1),
      ];
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          marker,
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: inner)),
        ]),
      ));
    }
    return Padding(
      padding: EdgeInsets.only(bottom: 8, left: depth == 0 ? 0 : 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: rows),
    );
  }

  Widget _table(_N table, TextStyle st) {
    final cs = Theme.of(context).colorScheme;
    final trs = <_N>[];
    void collect(_N n) {
      for (final c in n.k) {
        if (c.tag == 'tr') {
          trs.add(c);
        } else if (c.tag == 'thead' || c.tag == 'tbody' || c.tag == 'tfoot') {
          collect(c);
        }
      }
    }

    collect(table);
    if (trs.isEmpty) return const SizedBox.shrink();
    var cols = 0;
    for (final r in trs) {
      final n = r.k.where((c) => c.tag == 'td' || c.tag == 'th').length;
      if (n > cols) cols = n;
    }
    if (cols == 0) return const SizedBox.shrink();
    final rows = <TableRow>[];
    for (final r in trs) {
      final cells = r.k.where((c) => c.tag == 'td' || c.tag == 'th').toList();
      final isHead = cells.isNotEmpty && cells.every((c) => c.tag == 'th');
      final children = <Widget>[];
      for (var i = 0; i < cols; i++) {
        if (i >= cells.length) {
          children.add(const SizedBox.shrink());
          continue;
        }
        final c = cells[i];
        final cellStyle = c.tag == 'th' ? st.copyWith(fontWeight: FontWeight.w800, fontSize: (st.fontSize ?? 16) - 1) : st.copyWith(fontSize: (st.fontSize ?? 16) - 1);
        final inner = _hasBlock(c)
            ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: _blocks(c.k, cellStyle))
            : (_para(c.k, cellStyle, align: _align(c), bottom: 0) ?? const SizedBox.shrink());
        children.add(Padding(padding: const EdgeInsets.all(8), child: inner));
      }
      rows.add(TableRow(
        decoration: isHead ? BoxDecoration(color: cs.primary.withValues(alpha: 0.10)) : null,
        children: children,
      ));
    }
    final t = Table(
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: TableBorder.all(color: cs.outlineVariant, width: 1),
      children: rows,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: cols > 4
          ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: SizedBox(width: cols * 130.0, child: t))
          : t,
    );
  }

  @override
  Widget build(BuildContext context) {
    for (final r in _rec) {
      r.dispose();
    }
    _rec.clear();
    _sec = 0;
    final base = Theme.of(context).textTheme.bodyLarge!.copyWith(height: 1.5);
    final root = _parse(widget.html);
    return SelectionArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: _blocks(root.k, base)),
    );
  }
}
