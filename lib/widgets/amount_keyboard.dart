import 'package:flutter/material.dart';

import '../../utils/money_utils.dart';
import '../../theme/app_colors.dart';

/// 内置大数字金额键盘：避免系统键盘遮挡，小数点与退格一键可达。
class AmountKeyboard extends StatefulWidget {
  final ValueChanged<int> onAmountChanged; // 回调金额（分）
  final String? confirmLabel;
  final VoidCallback? onConfirm;
  final int initialFen; // 编辑已有流水时回填金额（分）

  const AmountKeyboard({
    super.key,
    required this.onAmountChanged,
    this.confirmLabel = '完成',
    this.onConfirm,
    this.initialFen = 0,
  });

  @override
  State<AmountKeyboard> createState() => _AmountKeyboardState();
}

class _AmountKeyboardState extends State<AmountKeyboard> {
  late String _text;

  @override
  void initState() {
    super.initState();
    _text = _initialText(widget.initialFen);
  }

  static String _initialText(int fen) {
    if (fen <= 0) return '0';
    return fen % 100 == 0
        ? '${fen ~/ 100}'
        : (fen / 100).toStringAsFixed(2);
  }

  void _clear() {
    setState(() => _text = '0');
    widget.onAmountChanged(0);
  }

  void _press(String k) {
    setState(() {
      if (k == 'back') {
        _text = _text.length > 1 ? _text.substring(0, _text.length - 1) : '0';
      } else if (k == '.') {
        if (!_text.contains('.')) {
          _text = '$_text.';
        }
      } else {
        // 数字键
        if (_text.contains('.')) {
          final dec = _text.split('.')[1];
          if (dec.length >= 2) return; // 最多两位小数
        } else if (_text.replaceAll('.', '').length >= 9) {
          return; // 整数位上限
        }
        if (_text == '0') {
          _text = k;
        } else {
          _text += k;
        }
      }
    });
    widget.onAmountChanged(MoneyUtil.yuanToFen(_text));
  }

  Widget _key(String label,
      {VoidCallback? onTap,
      Color? fg,
      bool accent = false,
      VoidCallback? onLongPress}) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: accent ? AppColors.accent : (fg ?? AppColors.ink),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // 大数字显示
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 20),
          alignment: Alignment.centerRight,
          child: Text(
            '¥$_text',
            style: const TextStyle(
              fontSize: 40,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
              letterSpacing: -0.5,
            ),
          ),
        ),
        const Divider(height: 1),
        Row(children: [
          _key('1', onTap: () => _press('1')),
          _key('2', onTap: () => _press('2')),
          _key('3', onTap: () => _press('3')),
        ]),
        Row(children: [
          _key('4', onTap: () => _press('4')),
          _key('5', onTap: () => _press('5')),
          _key('6', onTap: () => _press('6')),
        ]),
        Row(children: [
          _key('7', onTap: () => _press('7')),
          _key('8', onTap: () => _press('8')),
          _key('9', onTap: () => _press('9')),
        ]),
        Row(children: [
          _key('.', onTap: () => _press('.')),
          _key('0', onTap: () => _press('0')),
          _key('⌫', onTap: () => _press('back'), fg: AppColors.muted,
              onLongPress: _clear),
        ]),
        if (widget.onConfirm != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: widget.onConfirm,
                child: Text(widget.confirmLabel ?? '完成'),
              ),
            ),
          ),
      ],
    );
  }
}
