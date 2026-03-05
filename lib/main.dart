import 'dart:math';
import 'package:flutter/material.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Calc(),
    );
  }
}

class Calc extends StatefulWidget {
  const Calc({super.key});

  @override
  State<Calc> createState() => _CalcState();
}

class _CalcState extends State<Calc> {
  String _expr = "0";
  bool _justEvaluated = false;

  // ✅ para % estilo calculadora
  double? _lastA; // primer operando (a)
  String? _lastOp; // operador pendiente (+ − × ÷)

  bool _isOp(String c) => c == "+" || c == "−" || c == "×" || c == "÷";
  String _lastChar() => _expr.isEmpty ? "" : _expr[_expr.length - 1];

  String _currentNumberToken() {
    int i = _expr.length - 1;
    while (i >= 0) {
      final ch = _expr[i];
      if (_isOp(ch)) break;
      i--;
    }
    return _expr.substring(i + 1);
  }

  int _startIndexOfCurrentToken() => _expr.length - _currentNumberToken().length;

  double _toDouble(String s) {
    final normalized = s.replaceAll("−", "-").replaceAll(",", ".");
    return double.tryParse(normalized) ?? 0.0;
  }

  String _format(double n, {required bool useComma}) {
    if (n.isNaN || n.isInfinite) return "Error";
    String out;
    if (n % 1 == 0) {
      out = n.toInt().toString();
    } else {
      out = n.toStringAsFixed(10).replaceFirst(RegExp(r'\.?0+$'), '');
    }
    if (useComma) out = out.replaceAll(".", ",");
    return out;
  }

  void _replaceCurrentTokenWith(String newToken) {
    final start = _startIndexOfCurrentToken();
    final before = _expr.substring(0, start);
    _expr = before + newToken;
  }

  // ---------- Input ----------
  void _pressDigit(String d) {
    setState(() {
      if (_justEvaluated) {
        _expr = d;
        _justEvaluated = false;
        _lastA = null;
        _lastOp = null;
        return;
      }
      if (_expr == "0") {
        _expr = d;
      } else {
        _expr += d;
      }
    });
  }

  void _pressComma() {
    setState(() {
      if (_justEvaluated) {
        _expr = "0,";
        _justEvaluated = false;
        _lastA = null;
        _lastOp = null;
        return;
      }
      final token = _currentNumberToken();
      if (token.contains(",")) return;

      if (_expr == "0") {
        _expr = "0,";
      } else if (_isOp(_lastChar())) {
        _expr += "0,";
      } else {
        _expr += ",";
      }
    });
  }

  void _pressOp(String op) {
    setState(() {
      _justEvaluated = false;

      if (_expr == "0" && op == "−") {
        _expr = "−";
        _lastA = null;
        _lastOp = null;
        return;
      }
      if (_expr.isEmpty) return;

      // si ya hay una operación, tomamos el valor antes del operador como "a"
      // (para % estilo calculadora)
      final trimmed = _expr;
      // si termina en operador, solo reemplaza
      if (_isOp(_lastChar())) {
        _expr = _expr.substring(0, _expr.length - 1) + op;
      } else {
        _expr += op;
      }

      // Guardamos último operador y "a" (valor antes del operador actual)
      // Ej: "100−" => lastA=100, lastOp="−"
      final noTrailing = trimmed;
      // obtener a: todo antes del último operador que acabamos de poner
      final idx = _expr.length - 1; // posición del op al final
      final left = _expr.substring(0, idx);
      // evaluamos "left" por si era algo como "20+30"
      final aVal = _evaluateExpression(left);
      _lastA = aVal;
      _lastOp = op;
    });
  }

  void _clear() {
    setState(() {
      _expr = "0";
      _justEvaluated = false;
      _lastA = null;
      _lastOp = null;
    });
  }

  void _backspace() {
    setState(() {
      if (_expr.isEmpty) return;
      _expr = _expr.substring(0, _expr.length - 1);
      if (_expr.isEmpty || _expr == "−") _expr = "0";
      _justEvaluated = false;

      // Si borraste el operador final, resetea lastA/lastOp (simple)
      if (_expr.isNotEmpty && !_isOp(_lastChar())) {
        // no hacemos nada
      } else if (_expr.isEmpty || _expr == "0") {
        _lastA = null;
        _lastOp = null;
      }
    });
  }

  void _toggleSign() {
    setState(() {
      final token = _currentNumberToken();
      if (token.isEmpty) return;

      String t = token;
      if (t.startsWith("−")) {
        t = t.substring(1);
      } else {
        t = "−$t";
      }
      _replaceCurrentTokenWith(t);
      _justEvaluated = false;
    });
  }

  // ✅ % estilo iPhone/Android
  void _percent() {
    setState(() {
      final token = _currentNumberToken();
      if (token.isEmpty) return;

      final b = _toDouble(token);

      double newB;
      if (_lastA != null && _lastOp != null && (_lastOp == "+" || _lastOp == "−")) {
        // 100 - 10%  => 100 - (100 * 0.10) => 90
        newB = _lastA! * (b / 100.0);
      } else {
        // para × ÷ o si no hay contexto: 10% => 0.1
        newB = b / 100.0;
      }

      _replaceCurrentTokenWith(_format(newB, useComma: true));
      _justEvaluated = false;
    });
  }

  void _equals() {
    setState(() {
      if (_expr.isEmpty) return;

      while (_expr.isNotEmpty && _isOp(_lastChar())) {
        _expr = _expr.substring(0, _expr.length - 1);
      }
      if (_expr.isEmpty) {
        _expr = "0";
        return;
      }

      final result = _evaluateExpression(_expr);
      if (result == null || result.isNaN || result.isInfinite) {
        _expr = "Error";
      } else {
        _expr = _format(result, useComma: true);
      }
      _justEvaluated = true;
      _lastA = null;
      _lastOp = null;
    });
  }

  // Shunting-yard simple: + − × ÷ y negativos
  double? _evaluateExpression(String expr) {
    final tokens = <String>[];
    String buf = "";

    void flush() {
      if (buf.isNotEmpty) {
        tokens.add(buf);
        buf = "";
      }
    }

    for (int i = 0; i < expr.length; i++) {
      final ch = expr[i];
      if (ch == "+" || ch == "−" || ch == "×" || ch == "÷") {
        final isUnaryMinus = (ch == "−") &&
            (tokens.isEmpty && buf.isEmpty ||
                (_isOp(tokens.isNotEmpty ? tokens.last : "") && buf.isEmpty));
        if (isUnaryMinus) {
          buf += "−";
        } else {
          flush();
          tokens.add(ch);
        }
      } else {
        buf += ch;
      }
    }
    flush();

    int prec(String op) => (op == "×" || op == "÷") ? 2 : 1;
    final output = <String>[];
    final ops = <String>[];

    for (final t in tokens) {
      if (!_isOp(t)) {
        output.add(t);
      } else {
        while (ops.isNotEmpty && prec(ops.last) >= prec(t)) {
          output.add(ops.removeLast());
        }
        ops.add(t);
      }
    }
    while (ops.isNotEmpty) {
      output.add(ops.removeLast());
    }

    final stack = <double>[];
    for (final t in output) {
      if (!_isOp(t)) {
        stack.add(_toDouble(t));
      } else {
        if (stack.length < 2) return null;
        final b = stack.removeLast();
        final a = stack.removeLast();
        switch (t) {
          case "+":
            stack.add(a + b);
            break;
          case "−":
            stack.add(a - b);
            break;
          case "×":
            stack.add(a * b);
            break;
          case "÷":
            stack.add(b == 0 ? double.nan : a / b);
            break;
        }
      }
    }
    return stack.isEmpty ? null : stack.single;
  }

  // ---------- UI ----------
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = max(16.0, size.width * 0.05);
    final gap = max(10.0, size.width * 0.025);

    // 🎨 COLORES
    const bg = Color(0xFF0F172A);
    const opColor = Color(0xFF8B5CF6);
    const topColor = Color(0xFF64748B);
    const numColor = Color(0xFF1E293B);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(pad),
          child: Column(
            children: [
              Expanded(
                flex: 3,
                child: Align(
                  alignment: Alignment.bottomRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.bottomRight,
                    child: Text(
                      _expr,
                      maxLines: 1,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: min(92, size.width * 0.18),
                        fontWeight: FontWeight.w300,
                        letterSpacing: -1,
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(height: gap),
              Expanded(
                flex: 7,
                child: LayoutBuilder(
                  builder: (context, c) {
                    final w = c.maxWidth;
                    final h = c.maxHeight;
                    final buttonSize = min((w - 3 * gap) / 4, (h - 4 * gap) / 5);
                    final radius = buttonSize * 0.60;

                    Widget t(String s, {FontWeight fw = FontWeight.w600}) => Text(
                          s,
                          style: TextStyle(
                            fontSize: buttonSize * 0.42,
                            fontWeight: fw,
                          ),
                        );

                    Widget btn({
                      required Widget child,
                      required VoidCallback onTap,
                      required Color fill,
                      Color fg = Colors.white,
                    }) {
                      return AnimatedCalcButton(
                        width: buttonSize,
                        height: buttonSize,
                        radius: radius,
                        fill: fill,
                        fg: fg,
                        onTap: onTap,
                        child: child,
                      );
                    }

                    return Column(
                      children: [
                        Row(
                          children: [
                            btn(
                              child: Icon(Icons.backspace_outlined, size: buttonSize * 0.42),
                              onTap: _backspace,
                              fill: topColor,
                            ),
                            SizedBox(width: gap),
                            btn(child: t("C"), onTap: _clear, fill: topColor),
                            SizedBox(width: gap),
                            btn(child: t("%"), onTap: _percent, fill: topColor),
                            SizedBox(width: gap),
                            btn(child: t("÷", fw: FontWeight.w800), onTap: () => _pressOp("÷"), fill: opColor),
                          ],
                        ),
                        SizedBox(height: gap),
                        Row(
                          children: [
                            btn(child: t("7"), onTap: () => _pressDigit("7"), fill: numColor),
                            SizedBox(width: gap),
                            btn(child: t("8"), onTap: () => _pressDigit("8"), fill: numColor),
                            SizedBox(width: gap),
                            btn(child: t("9"), onTap: () => _pressDigit("9"), fill: numColor),
                            SizedBox(width: gap),
                            btn(child: t("×", fw: FontWeight.w800), onTap: () => _pressOp("×"), fill: opColor),
                          ],
                        ),
                        SizedBox(height: gap),
                        Row(
                          children: [
                            btn(child: t("4"), onTap: () => _pressDigit("4"), fill: numColor),
                            SizedBox(width: gap),
                            btn(child: t("5"), onTap: () => _pressDigit("5"), fill: numColor),
                            SizedBox(width: gap),
                            btn(child: t("6"), onTap: () => _pressDigit("6"), fill: numColor),
                            SizedBox(width: gap),
                            btn(child: t("−", fw: FontWeight.w800), onTap: () => _pressOp("−"), fill: opColor),
                          ],
                        ),
                        SizedBox(height: gap),
                        Row(
                          children: [
                            btn(child: t("1"), onTap: () => _pressDigit("1"), fill: numColor),
                            SizedBox(width: gap),
                            btn(child: t("2"), onTap: () => _pressDigit("2"), fill: numColor),
                            SizedBox(width: gap),
                            btn(child: t("3"), onTap: () => _pressDigit("3"), fill: numColor),
                            SizedBox(width: gap),
                            btn(child: t("+", fw: FontWeight.w800), onTap: () => _pressOp("+"), fill: opColor),
                          ],
                        ),
                        SizedBox(height: gap),
                        Row(
                          children: [
                            btn(child: t("+/-"), onTap: _toggleSign, fill: numColor),
                            SizedBox(width: gap),
                            btn(child: t("0"), onTap: () => _pressDigit("0"), fill: numColor),
                            SizedBox(width: gap),
                            btn(child: t(","), onTap: _pressComma, fill: numColor),
                            SizedBox(width: gap),
                            btn(child: t("=", fw: FontWeight.w900), onTap: _equals, fill: opColor),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Botón con animación (scale + bounce)
class AnimatedCalcButton extends StatefulWidget {
  final double width;
  final double height;
  final double radius;
  final Color fill;
  final Color fg;
  final VoidCallback onTap;
  final Widget child;

  const AnimatedCalcButton({
    super.key,
    required this.width,
    required this.height,
    required this.radius,
    required this.fill,
    required this.fg,
    required this.onTap,
    required this.child,
  });

  @override
  State<AnimatedCalcButton> createState() => _AnimatedCalcButtonState();
}

class _AnimatedCalcButtonState extends State<AnimatedCalcButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 120),
      reverseDuration: const Duration(milliseconds: 160),
    );
    _scale = Tween<double>(begin: 1.0, end: 0.92).animate(
      CurvedAnimation(
        parent: _c,
        curve: Curves.easeOut,
        reverseCurve: Curves.elasticOut,
      ),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _tap() async {
    await _c.forward();
    await _c.reverse();
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _tap,
      child: AnimatedBuilder(
        animation: _scale,
        builder: (_, __) => Transform.scale(
          scale: _scale.value,
          child: SizedBox(
            width: widget.width,
            height: widget.height,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: widget.fill,
                borderRadius: BorderRadius.circular(widget.radius),
                boxShadow: const [
                  BoxShadow(
                    blurRadius: 14,
                    offset: Offset(0, 8),
                    color: Color(0x33000000),
                  ),
                ],
              ),
              child: Center(
                child: IconTheme(
                  data: IconThemeData(color: widget.fg),
                  child: DefaultTextStyle(
                    style: TextStyle(color: widget.fg),
                    child: widget.child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}