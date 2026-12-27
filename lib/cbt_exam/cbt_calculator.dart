import 'dart:math' as math;
import 'package:flutter/material.dart';

/// The exam calculator: + - x / with the usual order of working, brackets, percent, square root and sign change. Works offline.
Future<void> showCbtCalculator(BuildContext context) {
  return showDialog<void>(context: context, builder: (_) => const Dialog(child: _Calc()));
}

class _Calc extends StatefulWidget {
  const _Calc();

  @override
  State<_Calc> createState() => _CalcState();
}

class _CalcState extends State<_Calc> {
  String _expr = '';
  String _result = '';
  bool _justEvaluated = false;

  static const _ops = ['+', '-', '×', '÷'];

  void _press(String k) {
    setState(() {
      if (k == 'C') {
        _expr = '';
        _result = '';
        _justEvaluated = false;
      } else if (k == '⌫') {
        if (_expr.isNotEmpty) _expr = _expr.substring(0, _expr.length - 1);
        _justEvaluated = false;
      } else if (k == '=') {
        final v = _eval(_expr);
        if (v == null) {
          _result = 'Error';
        } else {
          _result = _fmt(v);
          _expr = _result;
          _justEvaluated = true;
        }
      } else if (k == '√') {
        final v = _eval(_expr);
        if (v == null || v < 0) {
          _result = 'Error';
        } else {
          _expr = _fmt(math.sqrt(v));
          _result = _expr;
          _justEvaluated = true;
        }
      } else if (k == '±') {
        if (_expr.startsWith('-')) {
          _expr = _expr.substring(1);
        } else if (_expr.isNotEmpty) {
          _expr = '-$_expr';
        }
      } else {
        final isOp = _ops.contains(k);
        if (_justEvaluated && !isOp && k != '%') _expr = '';
        _justEvaluated = false;
        if (isOp && _expr.isNotEmpty && _ops.contains(_expr[_expr.length - 1])) {
          _expr = _expr.substring(0, _expr.length - 1) + k; // replace the last sign
        } else if (isOp && _expr.isEmpty && k != '-') {
          // nothing to work on yet
        } else {
          _expr += k;
        }
        final v = _eval(_expr);
        _result = v == null ? '' : _fmt(v);
      }
    });
  }

  String _fmt(double v) {
    if (v.isNaN || v.isInfinite) return 'Error';
    final r = double.parse(v.toStringAsPrecision(12));
    if (r == r.roundToDouble() && r.abs() < 1e15) return r.toInt().toString();
    var s = r.toString();
    if (s.contains('e')) return s;
    if (s.contains('.')) s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    return s;
  }

  // parser state for _eval
  String _s = '';
  int _i = 0;
  bool _bad = false;

  /// Recursive-descent: expr = term (('+'|'-') term)*, term = factor (('×'|'÷') factor)*, factor = '-'? number '%'? | '(' expr ')'.
  double? _eval(String src) {
    if (src.isEmpty) return null;
    var s = src;
    // close brackets the student left open
    final open = '('.allMatches(s).length - ')'.allMatches(s).length;
    if (open > 0) s += ')' * open;
    _s = s;
    _i = 0;
    _bad = false;
    final v = _parseSum();
    if (_bad || _i != _s.length || v.isNaN || v.isInfinite) return null;
    return v;
  }

  double _parseSum() {
    var v = _term();
    while (_i < _s.length && (_s[_i] == '+' || _s[_i] == '-')) {
      final o = _s[_i++];
      final r = _term();
      v = o == '+' ? v + r : v - r;
    }
    return v;
  }

  double _term() {
    var v = _factor();
    while (_i < _s.length && (_s[_i] == '×' || _s[_i] == '÷')) {
      final o = _s[_i++];
      final r = _factor();
      if (o == '÷' && r == 0) {
        _bad = true;
        return 0;
      }
      v = o == '×' ? v * r : v / r;
    }
    return v;
  }

  double _factor() {
    if (_i >= _s.length) {
      _bad = true;
      return 0;
    }
    if (_s[_i] == '-') {
      _i++;
      return -_factor();
    }
    double v;
    if (_s[_i] == '(') {
      _i++;
      v = _parseSum();
      if (_i < _s.length && _s[_i] == ')') {
        _i++;
      } else {
        _bad = true;
      }
    } else {
      final st = _i;
      while (_i < _s.length && RegExp(r'[0-9.]').hasMatch(_s[_i])) {
        _i++;
      }
      v = double.tryParse(_s.substring(st, _i)) ?? double.nan;
      if (v.isNaN) _bad = true;
    }
    while (_i < _s.length && _s[_i] == '%') {
      _i++;
      v = v / 100;
    }
    return v;
  }

  Widget _key(String k, {Color? bg, Color? fg}) {
    final cs = Theme.of(context).colorScheme;
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 52),
            padding: EdgeInsets.zero,
            backgroundColor: bg ?? cs.surfaceContainerHighest,
            foregroundColor: fg ?? cs.onSurface,
          ),
          onPressed: () => _press(k),
          child: Text(k, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final op = cs.primaryContainer;
    final opf = cs.onPrimaryContainer;
    Widget row(List<Widget> c) => Row(children: c);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            const Icon(Icons.calculate_outlined),
            const SizedBox(width: 8),
            const Expanded(child: Text('Calculator', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
          ]),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              SingleChildScrollView(scrollDirection: Axis.horizontal, reverse: true, child: Text(_expr.isEmpty ? '0' : _expr, style: const TextStyle(fontSize: 22))),
              const SizedBox(height: 4),
              Text(_result, style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant)),
            ]),
          ),
          const SizedBox(height: 8),
          row([_key('C', bg: cs.errorContainer, fg: cs.onErrorContainer), _key('('), _key(')'), _key('⌫')]),
          row([_key('√'), _key('%'), _key('±'), _key('÷', bg: op, fg: opf)]),
          row([_key('7'), _key('8'), _key('9'), _key('×', bg: op, fg: opf)]),
          row([_key('4'), _key('5'), _key('6'), _key('-', bg: op, fg: opf)]),
          row([_key('1'), _key('2'), _key('3'), _key('+', bg: op, fg: opf)]),
          row([_key('0'), _key('.'), _key('=', bg: cs.primary, fg: cs.onPrimary)]),
        ]),
      ),
    );
  }
}
