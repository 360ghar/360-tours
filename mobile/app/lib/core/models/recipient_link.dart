import '../env.dart';
import 'wire_object.dart';

class RecipientLink {
  const RecipientLink._(
    this.id,
    this.url,
    this.createdAt,
    this.opens,
    this.revokedAt,
  );
  final String id;
  final String url;
  final DateTime createdAt;
  final int opens;
  final DateTime? revokedAt;

  factory RecipientLink.fromJson(WireObject j) {
    final id = j.identifier('id');
    final code = j.identifier('code');
    final url = j.identifier('url');
    final opens = j.field<int>('opens');
    final revoked = j.optional<String>('revoked_at');
    if (!RegExp(r'^[a-zA-Z0-9_-]+$').hasMatch(id) ||
        !RegExp(r'^[a-zA-Z0-9_-]{7,}$').hasMatch(code) ||
        url != '${Env.apiRoot}/v/$code' ||
        Uri.parse(url).scheme != 'https' ||
        opens < 0 ||
        !j.containsKey('revoked_at')) {
      throw const FormatException('Invalid recipient link');
    }
    return RecipientLink._(
      id,
      url,
      DateTime.parse(j.identifier('created_at')),
      opens,
      revoked == null ? null : DateTime.parse(revoked),
    );
  }
}
