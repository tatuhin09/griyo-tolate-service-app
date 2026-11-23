import 'property_record.dart';

abstract interface class PropertyRepository {
  Stream<List<PropertyRecord>> watchAll({int? limit, bool newestFirst = false});

  Stream<List<PropertyRecord>> watchByOwner(String firebaseOwnerUid);

  Future<List<PropertyRecord>> fetchAll({int? limit});

  Future<PropertyRecord?> fetchById(String documentId);

  Future<String> create(Map<String, dynamic> data, {String? draftId});

  Future<void> updateListing(
    PropertyRecord original,
    Map<String, dynamic> changes,
  );

  Future<void> updateStatus({
    required String documentId,
    required String status,
  });

  Future<String> relist(String documentId);
}

class ListingEditConflict implements Exception {
  const ListingEditConflict();
}
