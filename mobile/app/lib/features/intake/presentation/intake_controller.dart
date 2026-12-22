import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/models.dart';
import '../../../core/providers.dart';
import '../../../core/storage/intake_drafts.dart';
import '../data/intake_files.dart';
import '../data/intake_picker.dart';

/// Each route owns its selection and its consent, including when two routes
/// are mounted during navigation.
final intakeControllerProvider = NotifierProvider.autoDispose
    .family<IntakeController, IntakeState, Object>(IntakeController.new);

class IntakeState {
  const IntakeState({
    this.consent = false,
    this.closed = false,
    this.busy = false,
    this.failed = false,
    this.uploadFailed = false,
    this.items = const [],
  });
  final bool consent, closed, busy, failed, uploadFailed;
  final List<IntakeItem> items;
  int get accepted => items.where((i) => i.file != null).length;
}

class IntakeController extends Notifier<IntakeState> {
  IntakeController(Object route);
  String? _ownerId;
  IntakeFiles? _files;

  @override
  IntakeState build() {
    final auth = ref.watch(authRepositoryProvider);
    _ownerId = auth.currentUser?.id;
    final sub = auth.authStateChanges().listen(
      (user) {
        if (ref.mounted && user?.id != _ownerId) _close();
      },
      onError: (Object _) {
        if (ref.mounted && auth.currentUser?.id != _ownerId) _close();
      },
    );
    ref.onDispose(() {
      unawaited(sub.cancel());
      _files?.close();
      _files = null;
    });
    return IntakeState(closed: _ownerId == null || _ownerId!.isEmpty);
  }

  void _close() {
    _files?.close();
    _files = null;
    state = const IntakeState(closed: true);
  }

  bool get _current {
    if (!ref.mounted || state.closed) return false;
    if (ref.read(authRepositoryProvider).currentUser?.id != _ownerId) {
      _close();
      return false;
    }
    return true;
  }

  void agree() {
    if (!_current || state.consent) return;
    final docs = ref.read(documentsDirProvider);
    try {
      IntakeDraft.sweep(docs, _ownerId!);
    } on FileSystemException {
      // Never loosen the path guards if an older draft cannot be read.
    }
    _files = IntakeFiles(docs, ownerId: _ownerId!);
    state = const IntakeState(consent: true);
  }

  Future<void> pick({required bool photos}) async {
    if (!_current || !state.consent || state.busy) return;
    final files = _files!;
    final picker = ref.read(intakePickerProvider);
    final items = [...state.items];
    bool active() => _current && identical(_files, files);
    state = IntakeState(consent: true, busy: true, items: state.items);
    var failed = false;
    try {
      final picks = await (photos ? picker.pickPhotos() : picker.pickFiles());
      for (final pick in picks) {
        if (!active()) return;
        try {
          final added = await files.add(pick);
          if (!active()) return;
          items.add(added);
        } on Object {
          // A revoked grant must not lose the other selected originals.
          failed = true;
        }
      }
    } on Object {
      failed = true;
    } finally {
      if (active()) {
        state = IntakeState(
          consent: true,
          failed: failed,
          items: List.unmodifiable(items),
        );
      }
    }
  }

  Future<bool> upload(String title) async {
    if (!_current || !state.consent || state.busy || state.accepted == 0) {
      return false;
    }
    final files = _files!;
    final selected = state.items;
    final queue = ref.read(uploadQueueProvider);
    final asset = ScanAsset(
      id: files.assetId,
      ownerId: _ownerId!,
      name: title,
      createdAt: DateTime.now().toUtc(),
      status: AssetStatus.uploading,
      galleryUpload: true,
    );
    state = IntakeState(consent: true, busy: true, items: selected);
    try {
      await queue.enqueueIntake(
        asset,
        selected.where((i) => i.accepted).toList(),
      );
      if (!_current || !identical(files, _files)) return false;
      files.close();
      _files = null;
      return true;
    } on Object {
      if (_current && identical(files, _files)) {
        state = IntakeState(consent: true, items: selected, uploadFailed: true);
      }
      return false;
    }
  }

  void remove(IntakeItem item) {
    if (!_current || !state.consent || state.busy) return;
    try {
      _files!.remove(item);
      state = IntakeState(
        consent: true,
        items: List.unmodifiable([...state.items]..remove(item)),
      );
    } on Object {
      state = IntakeState(consent: true, items: state.items, failed: true);
    }
  }
}
