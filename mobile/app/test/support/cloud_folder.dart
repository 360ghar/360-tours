import 'dart:convert';
import 'dart:io';

import 'package:tours360/features/capture/domain/map_anchor.dart';

class CloudFolder {
  CloudFolder(this.root, {this.name = '12345'});
  final String name;
  final Directory root;
  late final dir = Directory('${root.path}/$name');
  late final log = Map<String, dynamic>.from(
    jsonDecode(
      File('test/fixtures/capture_log_v1_example.json').readAsStringSync(),
    ) as Map,
  );
  String get id => log['session_id'];
  String get preview => '${dir.path}/stitch/panorama.jpg';
  final meta = <String, dynamic>{
    'schema': 'tours360.capture-cloud/1',
    'app_mode': 'precise',
    'log_mode': 'arkit_main',
    'lens': 'wide',
    'pose_source': 'arkit',
    'yaw_origin_raw_deg': 90,
    'target_count': 2,
  };
  File file(String name) => File('${dir.path}/$name');
  void write(String name, Object body) =>
      file('$name.json').writeAsStringSync(jsonEncode(body));
  void prepare({String? parent}) {
    dir.createSync(recursive: true);
    log['frames'][0]['pose']['position_m']['x'] = 1.0;
    log['frames'][1]['target'] = {'index': 1, 'yaw_deg': 90, 'pitch_deg': 0};
    write('session', log);
    write('cloud_meta', meta);
    write('cloud_owner', {
      'schema': 'tours360.capture-owner/1',
      'owner_id': 'owner',
      'session_id': id,
      'parent_id': parent,
      'share_by_link': parent == null,
    });
    write(
      'map_anchor',
      MapAnchor(
        readAt: DateTime.utc(2026),
        latitude: 28.4,
        longitude: 77.1,
        headingDeg: 42,
        headingFrame: HeadingFrame.trueNorthNwu,
        headingAccuracyDeg: 10,
      ).toJson(),
    );
    for (final path in [
      'frames/0000.jpg',
      'frames/0001.jpg',
      'stitch/panorama.jpg',
    ]) {
      file(path)
        ..createSync(recursive: true)
        ..writeAsBytesSync([1, 2, 3, 4]);
    }
  }
}
