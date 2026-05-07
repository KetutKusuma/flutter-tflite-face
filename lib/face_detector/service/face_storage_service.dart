import 'dart:convert';
import 'dart:io';
import 'package:coba_tf/face_detector/models/save_face_model.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

class FaceStorageService {
  static const String _keysListKey = 'saved_face_keys';
  static const String _facePrefix = 'saved_face_';
  final _uuid = const Uuid();

  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  /// Simpan wajah baru ke SharedPreferences beserta copy permanen gambarnya
  Future<SavedFace> saveFace({
    required String name,
    required List<double> embedding,
    required File croppedFaceFile,
  }) async {
    final appDir = await getApplicationDocumentsDirectory();
    final facesDir = Directory('${appDir.path}/saved_faces');
    if (!facesDir.existsSync()) {
      facesDir.createSync(recursive: true);
    }

    final id = _uuid.v4();
    final permanentPath = '${facesDir.path}/$id.png';
    await croppedFaceFile.copy(permanentPath);

    final face = SavedFace(
      id: id,
      name: name,
      embedding: embedding,
      imagePath: permanentPath,
      createdAt: DateTime.now(),
    );

    final prefs = await _prefs;

    // Simpan data wajah sebagai JSON string
    await prefs.setString('$_facePrefix$id', face.toJsonString());

    // Tambahkan id ke daftar keys
    final keys = await _getKeys();
    keys.add(id);
    await prefs.setString(_keysListKey, jsonEncode(keys));

    return face;
  }

  /// Ambil semua wajah tersimpan
  Future<List<SavedFace>> getAllFaces() async {
    final prefs = await _prefs;
    final keys = await _getKeys();

    final faces = <SavedFace>[];
    for (final id in keys) {
      final jsonStr = prefs.getString('$_facePrefix$id');
      if (jsonStr != null) {
        faces.add(SavedFace.fromJsonString(jsonStr));
      }
    }

    faces.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return faces;
  }

  /// Hapus wajah berdasarkan ID
  Future<void> deleteFace(String id) async {
    final prefs = await _prefs;

    final jsonStr = prefs.getString('$_facePrefix$id');
    if (jsonStr != null) {
      final face = SavedFace.fromJsonString(jsonStr);
      final file = File(face.imagePath);
      if (file.existsSync()) await file.delete();
    }

    await prefs.remove('$_facePrefix$id');

    // Hapus id dari daftar keys
    final keys = await _getKeys();
    keys.remove(id);
    await prefs.setString(_keysListKey, jsonEncode(keys));
  }

  /// Update nama wajah
  Future<void> renameFace(String id, String newName) async {
    final prefs = await _prefs;
    final jsonStr = prefs.getString('$_facePrefix$id');
    if (jsonStr != null) {
      final face = SavedFace.fromJsonString(jsonStr);
      face.name = newName;
      await prefs.setString('$_facePrefix$id', face.toJsonString());
    }
  }

  Future<int> get count async => (await _getKeys()).length;
  Future<bool> get isEmpty async => (await _getKeys()).isEmpty;

  Future<List<String>> _getKeys() async {
    final prefs = await _prefs;
    final raw = prefs.getString(_keysListKey);
    if (raw == null) return [];
    return (jsonDecode(raw) as List).cast<String>();
  }
}