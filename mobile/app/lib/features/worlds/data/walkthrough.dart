import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../../core/models/wire_object.dart';
import '../../../core/models/world_input.dart';

/// One native recording belongs to a single screen and account. A delayed
/// cancellation must not dismiss a subsequent owner's camera session.
class Walkthrough {
  static const _camera = MethodChannel('tours360/walkthrough');
  String? _token;
  ({String owner, File file, WorldInput input})? pending;

  static WorldInput input(WireObject data) {
    final poses = data
        .field<List>('poses')
        .map((p) => Map<String, dynamic>.from(p as Map))
        .toList();
    if (poses.isEmpty) throw const FormatException('Insufficient tracking');
    return WorldInput.video(
      'phone',
      data.field<num>('duration_s'),
      poses: poses,
    );
  }

  Future<Map<String, dynamic>?> recordIos() async {
    final token = const Uuid().v4();
    _token = token;
    try {
      return await _camera.invokeMapMethod<String, dynamic>('record', token);
    } finally {
      _token = null;
    }
  }

  Future<void> cancelIos() async {
    final token = _token;
    if (token != null) await _camera.invokeMethod<void>('cancel', token);
  }

  Completer<void>? _copy;

  /// Keep the native file alive until the queue has accepted or rejected
  /// it, even if sign-out or disposal requested immediate cleanup.
  Future<String> submit(Future<String> Function() accept) async {
    if (_copy != null) throw StateError('Recording submission already active');
    final copy = _copy = Completer<void>();
    try {
      final id = await accept();
      pending = null;
      return id;
    } finally {
      _copy = null;
      copy.complete();
    }
  }

  Future<void> discard() async {
    final previous = pending;
    pending = null;
    if (previous == null) return;
    final copy = _copy;
    if (copy != null) await copy.future;
    try {
      await previous.file.delete();
    } on FileSystemException {
      // Native recordings live in the app's temporary directory.
    }
  }
}
