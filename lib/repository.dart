import 'dart:developer';
import 'dart:io';

import 'package:coba_tf/responses/find_face_response.dart';
import 'package:http/http.dart' as http;

class Repository {
  static final Repository _repository = Repository._internal();

  factory Repository() {
    return _repository;
  }

  Repository._internal();

  String baseUrl = 'http://10.10.0.247:8000';

  Future<FindFaceResponse?> findFace(List<double> embeddedImage) async {
    try {
      // final response = await http.post(
      //   Uri.parse('$baseUrl/find_face_voyager'),
      //   body: {
      //     'embedding_image': embeddedImage.toString(),
      //   },
      // );

      // if (response.statusCode == 200) {
      //   return findFaceResponseFromJson(response.body);
      // } else {
      //   return null;
      // }

      log('embeddedImage $embeddedImage');
      return null;
    } catch (e) {
      return null;
    }
  }

  Future<FindFaceResponse?> findFaceImage(File embeddedImage) async {
    try {
      var request =
          http.MultipartRequest('POST', Uri.parse('$baseUrl/face_recognition'));
      request.files
          .add(await http.MultipartFile.fromPath('image', embeddedImage.path));
      var response = await request.send();
      final respStr = await response.stream.bytesToString();
      if (response.statusCode == 200) {
        return findFaceResponseFromJson(respStr);
      } else {
        return null;
      }
    } catch (e) {
      return null;
    }
  }
}
