part of 'upload_queue.dart';

/// A ticket lives only in this process. The durable record holds its key,
/// multipart identity and receipts. Completion is safe to replay by key.
extension _StorageTransfer on UploadQueue {
  Future<void> _transfer(
    WireObject job,
    WireObject item, {
    required File file,
    required TourUploadKind kind,
    required String filename,
    required String contentType,
    required int size,
  }) async {
    final tour = job.identifier('tourId');
    final scope = job.identifier('flowId');
    await _active(job);
    if (size <= 0 || await file.length() != size) {
      throw const _PipelineFailure('FILE_CHANGED');
    }
    final key = item.optional<String>('key');
    if (key == null) {
      await _active(job);
      final ticket = await _api.createUploadTicket(
        tour,
        kind: kind,
        filename: filename,
        contentType: contentType,
        sizeBytes: size,
      );
      await _active(job);
      if (ticket.kind != kind || _expired(ticket)) {
        throw const _PipelineFailure('INVALID_TICKET');
      }
      item
        ..['key'] = ticket.key
        ..['ticketExpiresAt'] = ticket.expiresAt.millisecondsSinceEpoch;
      if (ticket.multipart) {
        item
          ..['uploadId'] = ticket.multipartUploadId
          ..['partSize'] = ticket.partSize
          ..['etags'] = <String, String>{};
      }
      _tickets[(scope, ticket.key)] = ticket;
      return;
    }

    var ticket = _tickets[(scope, key)];
    final uploadId = item.optional<String>('uploadId');
    if (ticket != null && _expired(ticket)) {
      _tickets.remove((scope, key));
      ticket = null;
    }
    // A process can die after the PUT has committed. Ask the owner API
    // before replacing a single-use ticket or aborting an uncertain write.
    if (item['put'] == true || (uploadId == null && ticket == null)) {
      await _active(job);
      try {
        final stored = await _api.completeUpload(
          tour,
          key: key,
          multipartUploadId: uploadId,
          parts: _parts(item),
        );
        if (stored.key != key ||
            stored.kind != kind ||
            stored.sizeBytes != size ||
            (stored.contentType != null && stored.contentType != contentType)) {
          throw const _PipelineFailure('UPLOAD_MISMATCH');
        }
        _tickets.remove((scope, key));
        item
          ..['uploaded'] = true
          ..remove('put');
      } on ApiException catch (e) {
        if (e.code != 'UPLOAD_NOT_IN_STORAGE' ||
            uploadId != null ||
            item['put'] == true) {
          rethrow;
        }
        _tickets.remove((scope, key));
        item.remove('key');
      }
      return;
    }

    if (ticket == null) {
      await _active(job);
      ticket = await _api.refreshUpload(
        tour,
        UploadRefreshBody(
          key: key,
          multipartUploadId: uploadId!,
          contentType: contentType,
          sizeBytes: size,
        ),
      );
      if (_expired(ticket) ||
          ticket.key != key ||
          ticket.kind != kind ||
          ticket.multipartUploadId != uploadId ||
          !ticket.multipart ||
          ticket.partSize != item['partSize']) {
        throw const _PipelineFailure('INVALID_TICKET');
      }
      item['ticketExpiresAt'] = ticket.expiresAt.millisecondsSinceEpoch;
      _tickets[(scope, key)] = ticket;
    }
    try {
      await _active(job);
      if (ticket.multipart) {
        final partSize = item.field<int>('partSize');
        if (partSize <= 0) throw const _PipelineFailure('INVALID_TICKET');
        final total = (size + partSize - 1) ~/ partSize;
        final receipts = item.field<WireObject>('etags');
        if (total > 10000 || receipts.length >= total) {
          throw const _PipelineFailure('INVALID_TICKET');
        }
        final number = receipts.length + 1;
        final part = ticket.parts.where((p) => p.number == number).firstOrNull;
        if (part == null) throw const _PipelineFailure('INVALID_TICKET');
        final offset = (number - 1) * partSize;
        final tag = await _storage.putPart(
          part.url,
          file,
          offset,
          min(partSize, size - offset),
          headers: ticket.headers,
        );
        receipts['$number'] = tag;
        if (number == total) item['put'] = true;
      } else {
        await _storage.putSingle(ticket, file);
        item['put'] = true;
      }
      if (item['put'] == true) _tickets.remove((scope, key));
      item.remove('signatureFailures');
    } on ApiException catch (e) {
      if (e.fromStorage && (e.statusCode == 401 || e.statusCode == 403)) {
        _tickets.remove((scope, key));
        final denied = (item.optional<int>('signatureFailures') ?? 0) + 1;
        item['signatureFailures'] = denied;
        if (denied >= UploadQueue._maxAttempts) {
          throw const _PipelineFailure('STORAGE_DENIED');
        }
      }
      rethrow;
    }
  }

  bool _expired(UploadTicketDto ticket) =>
      ticket.expiresAt.isBefore(DateTime.now().add(const Duration(seconds: 5)));

  List<UploadPartEtag> _parts(WireObject item) {
    final tags = item.optional<WireObject>('etags');
    if (tags == null) return const [];
    return [
      for (var i = 1; i <= tags.length; i++)
        UploadPartEtag(i, tags.identifier('$i')),
    ];
  }
}
