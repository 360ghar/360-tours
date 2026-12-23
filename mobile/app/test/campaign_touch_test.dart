import 'package:flutter_test/flutter_test.dart';
import 'package:tours360/core/campaign_touch.dart';

void main() {
  tearDown(() {
    CampaignTouch.onCapture = null;
    CampaignTouch.clear();
  });
  test('restored sessions report once and warm links report immediately', () {
    expect(CampaignTouch.session('A'), isEmpty);
    expect(CampaignTouch.session('A'), isNull);
    Map<String, String>? received;
    CampaignTouch.onCapture = () => received = CampaignTouch.session('A');
    CampaignTouch.capture(
      Uri.parse(
        'https://example.org/view/42?utm_source=listing&ref=98765-43210',
      ),
    );
    expect(received, {'source': 'listing', 'landing': 'Tour viewer'});
    expect(CampaignTouch.session('A'), isNull);
  });
  test('only the current failed event can be retried', () {
    final startup = CampaignTouch.session('A')!;
    CampaignTouch.failed(startup);
    expect(CampaignTouch.session('A'), isEmpty);
    CampaignTouch.capture(
      Uri.parse('https://example.org/view/42?utm_source=ad'),
    );
    final event = CampaignTouch.session('A')!;
    CampaignTouch.failed(event);
    expect(CampaignTouch.session('A'), event);
    CampaignTouch.session(null);
    CampaignTouch.failed(event);
    expect(CampaignTouch.session('B'), isEmpty);
  });
  test('campaign dates must exist in the calendar', () {
    CampaignTouch.capture(
      Uri.parse('https://example.org/view/42?utm_campaign=launch_2026-02-31'),
    );
    expect(CampaignTouch.take(), {
      'landing': 'Tour viewer',
      'source': 'Deep link',
    });
    CampaignTouch.capture(
      Uri.parse('https://example.org/view/42?utm_campaign=launch_2028-02-29'),
    );
    expect(CampaignTouch.take()['campaign'], 'launch_2028-02-29');
  });
  test('logout and account switches clear unconsumed touches', () {
    CampaignTouch.session('A');
    CampaignTouch.capture(Uri.parse('https://example.org/?utm_source=private'));
    expect(CampaignTouch.session('B'), isEmpty);
    CampaignTouch.capture(Uri.parse('https://example.org/?utm_source=private'));
    CampaignTouch.session(null);
    expect(CampaignTouch.session('A'), isEmpty);
  });
}
