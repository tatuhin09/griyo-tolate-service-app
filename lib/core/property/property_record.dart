import '../../models/tolet_post.dart';

class PropertyRecord {
  const PropertyRecord({required this.id, required this.data});

  final String id;
  final Map<String, dynamic> data;

  ToLetPost toPost() => ToLetPost.fromMap(id, data);
}
