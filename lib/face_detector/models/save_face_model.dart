import 'dart:convert';

class SavedFace {
  final String id;
  String name;
  final List<double> embedding;
  final String imagePath;
  final DateTime createdAt;

  SavedFace({
    required this.id,
    required this.name,
    required this.embedding,
    required this.imagePath,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'embedding': embedding,
        'imagePath': imagePath,
        'createdAt': createdAt.toIso8601String(),
      };

  factory SavedFace.fromJson(Map<String, dynamic> json) => SavedFace(
        id: json['id'] as String,
        name: json['name'] as String,
        embedding: (json['embedding'] as List).cast<double>(),
        imagePath: json['imagePath'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );

  /// Encode ke String untuk disimpan di Hive
  String toJsonString() => jsonEncode(toJson());

  /// Decode dari String yang tersimpan di Hive
  static SavedFace fromJsonString(String jsonString) =>
      SavedFace.fromJson(jsonDecode(jsonString) as Map<String, dynamic>);
}
