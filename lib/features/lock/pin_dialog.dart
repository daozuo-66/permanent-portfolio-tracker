import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../utils/pin_hash.dart';

/// PIN 输入对话框：confirm = true 时需要输入两次（设置密码）。
/// 返回用户输入的 PIN；取消返回 null。
class PinDialog extends StatefulWidget {
  final String title;
  final String? subtitle;
  final bool confirm;
  const PinDialog({
    super.key,
    required this.title,
    this.subtitle,
    this.confirm = false,
  });

  @override
  State<PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<PinDialog> {
  late final TextEditingController _pinCtrl;
  late final TextEditingController _confirmCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pinCtrl = TextEditingController();
    _confirmCtrl = TextEditingController();
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final pin = _pinCtrl.text.trim();
    if (!isValidPin(pin)) {
      setState(() => _error = '请输入 4–6 位数字');
      return;
    }
    if (widget.confirm && _confirmCtrl.text.trim() != pin) {
      setState(() => _error = '两次输入不一致');
      return;
    }
    Navigator.pop(context, pin);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.subtitle != null) ...[
            Text(widget.subtitle!,
                style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 10),
          ],
          TextField(
            controller: _pinCtrl,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: const InputDecoration(
                labelText: '数字密码', isDense: true, counterText: ''),
          ),
          if (widget.confirm) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _confirmCtrl,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(
                  labelText: '再次输入', isDense: true, counterText: ''),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!,
                style: const TextStyle(fontSize: 12, color: AppColors.accent)),
          ],
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('取消')),
        TextButton(onPressed: _submit, child: const Text('确认')),
      ],
    );
  }
}
