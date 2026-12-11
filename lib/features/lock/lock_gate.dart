import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/providers.dart';
import '../../theme/app_colors.dart';
import '../../utils/pin_hash.dart';

/// 应用锁：设置了 PIN 时，冷启动与退到后台超过 30 秒回前台都需要解锁。
class LockGate extends ConsumerStatefulWidget {
  final Widget child;
  const LockGate({super.key, required this.child});

  static const String kPinKey = 'lock_pin';

  @override
  ConsumerState<LockGate> createState() => _LockGateState();
}

class _LockGateState extends ConsumerState<LockGate>
    with WidgetsBindingObserver {
  bool _loading = true;
  bool _locked = false;
  String? _pinHash;
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load() async {
    final hash =
        await ref.read(settingsRepoProvider).getString(LockGate.kPinKey);
    if (!mounted) return;
    setState(() {
      _pinHash = (hash == null || hash.isEmpty) ? null : hash;
      _locked = _pinHash != null;
      _loading = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _pausedAt = DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final at = _pausedAt;
      _pausedAt = null;
      if (_pinHash != null &&
          at != null &&
          DateTime.now().difference(at).inSeconds >= 30) {
        setState(() => _locked = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (!_locked) return widget.child;
    return _UnlockScreen(
      pinHash: _pinHash!,
      onUnlocked: () => setState(() => _locked = false),
    );
  }
}

class _UnlockScreen extends StatefulWidget {
  final String pinHash;
  final VoidCallback onUnlocked;
  const _UnlockScreen({required this.pinHash, required this.onUnlocked});

  @override
  State<_UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<_UnlockScreen> {
  final TextEditingController _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final pin = _ctrl.text.trim();
    if (hashPin(pin) == widget.pinHash) {
      widget.onUnlocked();
    } else {
      setState(() {
        _error = '密码不对，请重试';
        _ctrl.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 64,
                height: 64,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.ink,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text('永',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 30,
                        fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 20),
              const Text('永利记账',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink)),
              const SizedBox(height: 6),
              const Text('请输入应用锁密码',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 20),
              TextField(
                controller: _ctrl,
                autofocus: true,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                onSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  hintText: '4–6 位数字',
                  counterText: '',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!,
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.accent)),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.ink),
                  onPressed: _submit,
                  child: const Text('解锁'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
