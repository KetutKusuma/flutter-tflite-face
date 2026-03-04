// To parse this JSON data, do
//
//     final findFaceResponse = findFaceResponseFromJson(jsonString);

import 'dart:convert';

FindFaceResponse findFaceResponseFromJson(String str) =>
    FindFaceResponse.fromJson(json.decode(str));

String findFaceResponseToJson(FindFaceResponse data) =>
    json.encode(data.toJson());

class FindFaceResponse {
  String? message;
  Result? result;
  int? statusCode;

  FindFaceResponse({
    this.message,
    this.result,
    this.statusCode,
  });

  FindFaceResponse copyWith({
    String? message,
    Result? result,
    int? statusCode,
  }) =>
      FindFaceResponse(
        message: message ?? this.message,
        result: result ?? this.result,
        statusCode: statusCode ?? this.statusCode,
      );

  factory FindFaceResponse.fromJson(Map<String, dynamic> json) =>
      FindFaceResponse(
        message: json["message"],
        result: json["result"] == null ? null : Result.fromJson(json["result"]),
        statusCode: json["status_code"],
      );

  Map<String, dynamic> toJson() => {
        "message": message,
        "result": result?.toJson(),
        "status_code": statusCode,
      };
}

class Result {
  String? id;
  int? annoyIndexing;
  String? userName;
  bool? verified;
  double? distance;
  double? threshold;
  String? shouldBe;

  Result({
    this.id,
    this.annoyIndexing,
    this.userName,
    this.verified,
    this.distance,
    this.threshold,
    this.shouldBe,
  });

  Result copyWith({
    String? id,
    int? annoyIndexing,
    String? userName,
    bool? verified,
    double? distance,
    double? threshold,
    String? shouldBe,
  }) =>
      Result(
        id: id ?? this.id,
        annoyIndexing: annoyIndexing ?? this.annoyIndexing,
        userName: userName ?? this.userName,
        verified: verified ?? this.verified,
        distance: distance ?? this.distance,
        threshold: threshold ?? this.threshold,
        shouldBe: shouldBe ?? this.shouldBe,
      );

  factory Result.fromJson(Map<String, dynamic> json) => Result(
        id: json["_id"],
        annoyIndexing: json["annoy_indexing"],
        userName: json["user_name"],
        verified: json["verified"],
        distance: json["distance"],
        threshold: json["threshold"],
        shouldBe: json["user_name"],
      );

  Map<String, dynamic> toJson() => {
        "_id": id,
        "annoy_indexing": annoyIndexing,
        "user_name": userName,
        "verified": verified,
        "distance": distance,
        "threshold": threshold,
        "should_be": shouldBe,
      };
}
