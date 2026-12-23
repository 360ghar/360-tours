import 'api_dtos.dart';
import 'wire_enums.dart';
import 'wire_object.dart';

class UploadPartDto {
  const UploadPartDto(this.number, this.url);
  final int number;
  final String url;
  factory UploadPartDto.fromJson(WireObject j) =>
      UploadPartDto(j.field('part_number'), j.identifier('url'));
}

/// Short-lived credentials. Do not serialize a ticket or include it in a log.
class UploadTicketDto {
  const UploadTicketDto({
    required this.key,
    required this.kind,
    required this.multipart,
    required this.expiresAt,
    this.url,
    this.headers = const {},
    this.multipartUploadId,
    this.partSize,
    this.parts = const [],
  });
  final String key;
  final TourUploadKind? kind;
  final bool multipart;
  final DateTime expiresAt;
  final String? url, multipartUploadId;
  final Map<String, String> headers;
  final int? partSize;
  final List<UploadPartDto> parts;

  factory UploadTicketDto.fromJson(WireObject j) {
    final headers = j.containsKey('headers')
        ? j.field<WireObject>('headers')
        : const <String, dynamic>{};
    final result = UploadTicketDto(
      key: j.identifier('key'),
      kind: TourUploadKind.fromJson(j.identifier('kind')),
      multipart: j.field('multipart'),
      expiresAt: DateTime.parse(j.identifier('expires_at')),
      url: j.optional('url'),
      multipartUploadId: j.optional('multipart_upload_id'),
      headers: {for (final k in headers.keys) k: headers.field<String>(k)},
      partSize: j.optional('part_size'),
      parts: j.containsKey('parts')
          ? j.objects('parts', UploadPartDto.fromJson)
          : const [],
    );
    if (j['method'] != 'PUT' ||
        (result.multipart
            ? (result.partSize ?? 0) <= 0 ||
                  (result.multipartUploadId ?? '').isEmpty ||
                  result.parts.isEmpty
            : (result.url ?? '').isEmpty)) {
      throw const FormatException('Invalid upload ticket');
    }
    return result;
  }
}

class UploadRefreshBody {
  const UploadRefreshBody({
    required this.key,
    required this.multipartUploadId,
    required this.contentType,
    required this.sizeBytes,
  });
  final String key, multipartUploadId, contentType;
  final int sizeBytes;

  WireObject toJson() => {
    'key': key,
    'multipart_upload_id': multipartUploadId,
    'content_type': contentType,
    'size_bytes': sizeBytes,
  };
}

class UploadPartEtag {
  const UploadPartEtag(this.number, this.etag);
  final int number;
  final String etag;
  WireObject toJson() => {'part_number': number, 'etag': etag};
}

class UploadResultDto {
  const UploadResultDto({
    required this.key,
    required this.kind,
    required this.sizeBytes,
    this.contentType,
  });
  final String key;
  final TourUploadKind? kind;
  final int sizeBytes;
  final String? contentType;
  factory UploadResultDto.fromJson(WireObject j) => UploadResultDto(
    key: j.identifier('key'),
    kind: TourUploadKind.fromJson(j.identifier('kind')),
    sizeBytes: j.field('size_bytes'),
    contentType: j.optional('content_type'),
  );
}

class FromUploadItemBody {
  const FromUploadItemBody(this.key, {this.filename, this.title});
  final String key;
  final String? filename, title;
  WireObject toJson() => {
    'original_key': key,
    'filename': ?filename,
    'title': ?title,
  };
}

class FromUploadsItemDto {
  const FromUploadsItemDto({
    required this.index,
    required this.originalKey,
    this.scene,
    this.job,
    this.errorCode,
  });
  final int index;
  final String originalKey;
  final SceneDto? scene;
  final AiJobDto? job;
  final String? errorCode;
  factory FromUploadsItemDto.fromJson(WireObject j) {
    final scene = j.nested('scene', SceneDto.fromJson);
    final job = j.nested('job', AiJobDto.fromJson);
    final code = j.optional<WireObject>('error')?.identifier('code');
    if ((code == null && (scene == null || job == null)) ||
        (code != null && (scene != null || job != null))) {
      throw const FormatException('Invalid upload result');
    }
    return FromUploadsItemDto(
      index: j.field('index'),
      originalKey: j.identifier('original_key'),
      scene: scene,
      job: job,
      errorCode: code,
    );
  }
}

class AssembleBody {
  const AssembleBody();
  WireObject toJson() => {};
}
