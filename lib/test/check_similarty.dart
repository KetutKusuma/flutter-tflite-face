import 'dart:math';

double euclideanDistance(List<double> v1, List<double> v2) {
  if (v1.length != v2.length) {
    throw Exception("Vector length must be the same");
  }

  double sum = 0;

  for (int i = 0; i < v1.length; i++) {
    sum += pow(v1[i] - v2[i], 2);
  }

  return sqrt(sum);
}

bool isSimilar({
  required List<double> vector1,
  required List<double> vector2,
  required double threshold,
}) {
  final distance = euclideanDistance(vector1, vector2);
  return distance <= threshold;
}

double cosineSimilarity(List<double> v1, List<double> v2) {
  if (v1.length != v2.length) {
    throw Exception("Vector length must be the same");
  }

  double dotProduct = 0;
  double normA = 0;
  double normB = 0;

  for (int i = 0; i < v1.length; i++) {
    dotProduct += v1[i] * v2[i];
    normA += pow(v1[i], 2);
    normB += pow(v2[i], 2);
  }

  normA = sqrt(normA);
  normB = sqrt(normB);

  return dotProduct / (normA * normB);
}

double cosineDistance512(List<double> a, List<double> b) {
  // if (a.length != 512 || b.length != 512) {
  //   throw ArgumentError("FaceNet512 embeddings must be length 512");
  // }

  double dot = 0.0;
  double normA = 0.0;
  double normB = 0.0;

  for (int i = 0; i < a.length; i++) {
    final ai = a[i];
    final bi = b[i];

    dot += ai * bi;
    normA += ai * ai;
    normB += bi * bi;
  }

  return 1 - (dot / (sqrt(normA) * sqrt(normB)));
}
