import 'package:cloud_firestore/cloud_firestore.dart';

class ToLetPost {
  final String id;
  final String title;
  final String location;
  final String price;
  final String category;
  final bool isAvailable;
  final String? description;
  final String? contactNumber;
  final List<String> imageUrls;
  final double? latitude;
  final double? longitude;

  ToLetPost({
    required this.id,
    required this.title,
    required this.location,
    required this.price,
    required this.category,
    this.isAvailable = true,
    this.description,
    this.contactNumber,
    this.imageUrls = const [],
    this.latitude,
    this.longitude,
  });

  Map<String, dynamic> toMap() {
    return {
      'title': title,
      'location': location,
      'price': price,
      'category': category,
      'isAvailable': isAvailable,
      'description': description,
      'contactNumber': contactNumber,
      'imageUrls': imageUrls,
      if (latitude != null && longitude != null)
      'geoLocation': GeoPoint(latitude!, longitude!),
      'createdAt': FieldValue.serverTimestamp(),
    };
  }

  factory ToLetPost.fromMap(String id, Map<String, dynamic> map) {
    List<String> urls = [];
    if (map['imageUrls'] != null) {
      urls = List<String>.from(map['imageUrls']);
    } else if (map['imageUrl'] != null) {
      // পুরনো (একক ছবির) পোস্টগুলোর সাথে সামঞ্জস্য রাখার জন্য
      urls = [map['imageUrl']];
    }
    final geo = map['geoLocation'] as GeoPoint?;

    return ToLetPost(
      id: id,
      title: map['title'] ?? '',
      location: map['location'] ?? '',
      price: map['price'] ?? '',
      category: map['category'] ?? '',
      isAvailable: map['isAvailable'] ?? true,
      description: map['description'],
      contactNumber: map['contactNumber'],
      imageUrls: urls,
      latitude: geo?.latitude,
      longitude: geo?.longitude,
    );
  }
}