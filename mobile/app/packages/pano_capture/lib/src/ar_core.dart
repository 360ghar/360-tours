import 'package:flutter/services.dart';

/// ARCore probe and optional native recording use a single native session.
class PanoArCore {
  const PanoArCore();
  static const _channel = MethodChannel('tours360/arcore');

  Future<String?> device() => _channel.invokeMethod<String>('device');

  Future<Map<String, dynamic>?> measure(String model) =>
      _channel.invokeMapMethod<String, dynamic>('measure', model);

  Future<void> cancel() => _channel.invokeMethod<void>('cancel');
  Future<void> finish() => _channel.invokeMethod<void>('finish');

  Future<Map<String, dynamic>?> record(
    String model, {
    required void Function(Uint8List bytes, bool ready) onPreview,
  }) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'recording') return;
      final data = call.arguments;
      if (data case {
        'bytes': final Uint8List bytes,
        'ready': final bool ready,
      }) {
        onPreview(bytes, ready);
      }
    });
    try {
      return await _channel.invokeMapMethod<String, dynamic>('record', model);
    } finally {
      _channel.setMethodCallHandler(null);
    }
  }
}
