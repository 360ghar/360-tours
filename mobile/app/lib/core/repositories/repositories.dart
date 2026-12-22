import '../models/models.dart';

abstract class AuthRepository {
  AppUser? get currentUser;
  Stream<AppUser?> authStateChanges();
  Future<AppUser> signInWithEmail(String email, String password);
  Future<AppUser> signUpWithEmail(String email, String password);
  Future<AppUser> signInWithApple();
  Future<AppUser> signInWithGoogle();
  Future<void> signOut();
}

abstract class AssetRepository {
  Stream<List<ScanAsset>> watchAssets(String ownerId);
  Future<ScanAsset?> getAsset(String id);
  Future<void> saveAsset(ScanAsset asset);

  /// Writes [asset], or `merge(stored)` when an asset with its id is stored,
  /// in one step: no other write (for example an upload step) lands between
  /// the read and the write. Returns the asset written.
  Future<ScanAsset> saveAssetMerged(
    ScanAsset asset,
    ScanAsset Function(ScanAsset stored) merge,
  );
  Future<void> deleteAsset(String id);

  Future<List<Room>> getRooms(String assetId);
  Stream<List<Room>> watchRooms(String assetId);
  Future<void> saveRoom(Room room);

  /// As [saveAssetMerged], for a room.
  Future<Room> saveRoomMerged(Room room, Room Function(Room stored) merge);
  Future<void> deleteRoom(String assetId, String roomId);

  /// Queue the asset's files for upload; retries when connectivity returns.
  Future<void> enqueueUpload(ScanAsset asset);
}

abstract class ShareRepository {
  /// Creates (or returns the existing) short link for an asset.
  Future<ShareLink> createLink(ScanAsset asset);
  Future<ViewAnalytics> getAnalytics(String tourId);
}
