import 'package:tours360/core/models/api_dtos.dart';
import 'package:tours360/core/models/wire_enums.dart';

Future<TourDetailDto> roomTour(
  String id, {
  String main = 'scene-main',
  String target = 'scene-k',
  String? source,
}) async => TourDetailDto(
  tour: TourDto(
    id: id,
    title: 'Home',
    status: TourStatus.draft,
    visibility: TourVisibility.unlisted,
    shortCode: null,
  ),
  mainSceneId: main,
  scenes: [
    SceneDto(id: main, tourId: id, title: 'Main', imageUrl: '', orderIndex: 0),
    if (main != target)
      SceneDto(
        id: target,
        tourId: id,
        title: 'Kitchen',
        imageUrl: '',
        orderIndex: 1,
        originalKey: source,
      ),
  ],
  floorPlans: const [],
);
