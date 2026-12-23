/// Only exact manufacturer:model pairs qualify. An empty list enables no device.
class ArCoreGate {
  ArCoreGate(String configured)
    : devices = configured
          .split(',')
          .map((item) => item.trim().toLowerCase())
          .where((item) => RegExp(r'^[^:*]+:[^:*]+$').hasMatch(item))
          .toSet();

  final Set<String> devices;
  bool eligible(String model) => devices.contains(model.toLowerCase());

  bool accepts(String model, Map<String, dynamic> sample) {
    if (!eligible(model)) return false;
    bool within(String name, num min, num max) {
      final value = sample[name];
      return value is num && value.isFinite && value >= min && value <= max;
    }

    return sample['samples'] is int &&
        within('samples', 30, 2000) &&
        within('seconds', 2, 12) &&
        within('angle', 45, 180) &&
        within('drift', 0, .10);
  }
}
