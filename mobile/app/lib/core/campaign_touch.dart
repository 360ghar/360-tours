import 'deep_links.dart';

/// Carries only campaign labels from a recognized content link into the
/// next authenticated event. Never persist links or authentication parameters.
abstract final class CampaignTouch {
  static Map<String, String>? _pending;
  static DateTime? _expires;

  static String? _account;
  static Map<String, String>? _attempt;
  static bool _retry = false;

  static void failed(Map<String, String> attempt) {
    if (!identical(attempt, _attempt)) return;
    _attempt = null;
    _retry = true;
    if (attempt.isNotEmpty && _expires?.isAfter(DateTime.now()) == true) {
      _pending = attempt;
    }
  }

  static void Function()? onCapture;

  static void clear() {
    _pending = null;
    _expires = null;
    _account = null;
    _attempt = null;
    _retry = false;
  }

  static Map<String, String>? session(String? account) {
    if (account == null) {
      if (_account != null) clear();
      return null;
    }
    if (_account != null && account != _account) clear();
    final tags = take();
    if (account == _account && tags.isEmpty && !_retry) return null;
    _account = account;
    _retry = false;
    _attempt = tags;
    return tags;
  }

  static void capture(Uri link) {
    try {
      _capture(link);
    } on FormatException {
      // A malformed query must never block navigation.
    } on ArgumentError {
      // Invalid percent escapes are not campaign labels.
    }
  }

  static bool _datedCampaign(String value) {
    final date = RegExp(
      r'^[A-Za-z_-]+(20\d{2}-\d{2}-\d{2})$',
    ).firstMatch(value)?.group(1);
    return date != null &&
        DateTime.tryParse(
              '${date}T00:00:00Z',
            )?.toIso8601String().substring(0, 10) ==
            date;
  }

  static void _capture(Uri link) {
    final labels = <String, String>{
      'landing': switch (parseDeepLink(link)) {
        CreateTourIntent() => 'Create tour',
        OpenAssetIntent(:final toViewer) =>
          toViewer ? 'Tour viewer' : 'Shared tour',
        null => 'Other',
      },
    };
    for (final key in ['source', 'medium', 'campaign', 'content', 'referral']) {
      final value = link.queryParameters[key == 'referral' ? 'ref' : 'utm_$key']
          ?.trim();
      if (value != null &&
          RegExp(r'^[A-Za-z][A-Za-z0-9_-]{0,63}$').hasMatch(value) &&
          (value.replaceAll(RegExp(r'\D'), '').length < 7 ||
              (key == 'campaign' && _datedCampaign(value)))) {
        labels[key] = value;
      }
    }
    labels.putIfAbsent(
      'source',
      () => labels.containsKey('referral') ? 'Referral' : 'Deep link',
    );
    _attempt = null;
    _pending = labels;
    _expires = DateTime.now().add(const Duration(minutes: 30));
    onCapture?.call();
  }

  static Map<String, String> take() {
    final result = _pending;
    _pending = null;
    if (result == null || _expires?.isAfter(DateTime.now()) != true) return {};
    return result;
  }
}
