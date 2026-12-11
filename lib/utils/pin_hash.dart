/// 应用锁 PIN 的本地摘要（仅用于界面级遮挡，不做加密存储）。
/// 使用 FNV-1a 双轮 + 固定盐，避免明文落库；不引入额外依赖。
library;

String hashPin(String pin) {
  const salt = 'yongli.lock.v1';
  int round(String seed) {
    var h = 2166136261;
    for (final c in seed.codeUnits) {
      h ^= c;
      h = (h * 16777619) & 0xFFFFFFFF;
    }
    return h;
  }

  final a = round('$salt|$pin');
  final b = round('$pin|$salt|$a');
  return a.toRadixString(16).padLeft(8, '0') +
      b.toRadixString(16).padLeft(8, '0');
}

bool isValidPin(String pin) => RegExp(r'^\d{4,6}$').hasMatch(pin);
