import 'dart:developer';
import 'dart:io';

import 'package:coba_tf/face_detector_service.dart';
// import 'package:coba_tf/repository.dart';
import 'package:coba_tf/responses/find_face_response.dart';
import 'package:coba_tf/test/check_similarty.dart';
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_gallery_saver/image_gallery_saver.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tflite_flutter/tflite_flutter.dart' as tfl;
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Face Match',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF6C63FF),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
        fontFamily: 'SF Pro Display',
      ),
      home: const MyHomePage(),
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key});

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> with TickerProviderStateMixin {
  tfl.Interpreter? _interpreterFaceNet512;

  final ImagePicker _imagePicker = ImagePicker();

  // Slot 1
  File? _image;
  File? _croppedFace; // hasil crop wajah dari slot 1, dipakai untuk predict
  List<double> embeddedImage = [];

  // Slot 2
  File? _image2;
  File? _croppedFace2; // hasil crop wajah dari slot 2, dipakai untuk predict
  List<double> embeddedImage2 = [];

  final FaceDetectorService _faceDetectorService = FaceDetectorService();
  // final Repository _repository = Repository();

  bool _isProcessing = false;
  FindFaceResponse? faceData;

  bool similarity = false;
  double resultSum = 0;

  late AnimationController _pulseController;
  late AnimationController _resultController;
  late Animation<double> _resultAnimation;

  @override
  void initState() {
    super.initState();
    initializeInterpreter();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);

    _resultController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );

    _resultAnimation = CurvedAnimation(
      parent: _resultController,
      curve: Curves.elasticOut,
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _resultController.dispose();
    super.dispose();
  }

  Future<void> initializeInterpreter() async {
    _interpreterFaceNet512 = await tfl.Interpreter.fromAsset(
      // 'assets/tf_models/converted_model.tflite'
      // 'assets/tf_models/mobile_face_net.tflite'
      // 'assets/tf_models/MobileNet-v3-Large.tflite',
      'assets/tf_models/output_model.tflite',
    );
  }

  // Predict untuk slot tertentu (isFirst = true → slot 1, false → slot 2)
  Future<void> predictImage({required bool isFirst}) async {
    final croppedFace = isFirst ? _croppedFace : _croppedFace2;

    if (croppedFace == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
              'Wajah belum terdeteksi pada ${isFirst ? "Face 1" : "Face 2"}'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isProcessing = true);

    if (_interpreterFaceNet512 == null) {
      setState(() => _isProcessing = false);
      return;
    }
    _interpreterFaceNet512!.allocateTensors();

    // Baca file cropped face sesuai slot
    final imageData = croppedFace.readAsBytesSync();
    final imgDecoded = img.decodeImage(imageData);
    final imgResized = img.copyResize(imgDecoded!, width: 112, height: 112);

    final imageMatrix = List.generate(
      imgResized.height,
      (y) => List.generate(
        imgResized.width,
        (x) {
          final pixel = imgResized.getPixel(x, y);
          return [pixel.r, pixel.g, pixel.b];
        },
      ),
    );

    final normalizedImage = _normalizeImage(imageMatrix);
    final outputTensor = _runInference(normalizedImage);
    final outputTensorNormalized = _normalize(outputTensor[0] as List<double>);

    setState(() {
      _isProcessing = false;

      // Simpan embedding ke slot yang benar
      if (isFirst) {
        embeddedImage = outputTensorNormalized;
      } else {
        embeddedImage2 = outputTensorNormalized;
      }

      // Hitung similarity hanya jika kedua embedding sudah ada
      if (embeddedImage.isNotEmpty && embeddedImage2.isNotEmpty) {
        resultSum = cosineDistance512(embeddedImage, embeddedImage2);
        similarity = resultSum < 0.3;
        _resultController.forward(from: 0);
      }
    });
  }

  List<List<List<num>>> _normalizeImage(List<List<List<num>>> image) {
    List<List<List<num>>> normalizedImage = [];
    for (int i = 0; i < image.length; i++) {
      List<List<num>> row = [];
      for (int j = 0; j < image[i].length; j++) {
        List<num> pixel = [];
        for (int k = 0; k < image[i][j].length; k++) {
          pixel.add(image[i][j][k] / 255);
        }
        row.add(pixel);
      }
      normalizedImage.add(row);
    }
    return normalizedImage;
  }

  List<double> _normalize(List<double> tensor) {
    return tensor;
  }

  List<List<Object>> _runInference(List<List<List<num>>> imageMatrix) {
    final input = [imageMatrix];
    final output = List.filled(1, List.filled(128, 0.0));
    _interpreterFaceNet512!.run(input, output);
    return output;
  }

  Future<File?> saveCroppedFace(File? croppedFace) async {
    if (croppedFace == null) return null;

    final dir = await getApplicationDocumentsDirectory();
    final path =
        '${dir.path}/cropped_face_${DateTime.now().millisecondsSinceEpoch}.png';

    final savedFile = await croppedFace.copy(path);

    print("PATH :::" + path);

    return savedFile;
  }

  Future<void> saveToGallery(File? croppedFace) async {
    if (croppedFace == null) return;

    final bytes = await croppedFace.readAsBytes();

    final result = await ImageGallerySaver.saveImage(
      bytes,
      quality: 100,
      name: "face_${DateTime.now().millisecondsSinceEpoch}",
    );

    print("PATH :::" + result.toString());
    log("PATH :: ${result.toString()}");
  }

  // Hanya ambil gambar + crop wajah. Predict dipanggil terpisah via tombol.
  Future<void> pickImage({required bool isFirst}) async {
    setState(() => _isProcessing = true);

    final image = await _imagePicker.pickImage(source: ImageSource.camera);
    if (image == null) {
      setState(() => _isProcessing = false);
      return;
    }

    final Directory temp = await getTemporaryDirectory();
    final String fileName =
        '${temp.path}/${DateTime.now().millisecondsSinceEpoch}_tmp.jpg';

    final compressedImage = await FlutterImageCompress.compressAndGetFile(
      image.path,
      fileName,
      quality: 30,
    );

    final File compressedImageFile = File(compressedImage!.path);

    final cropFaces = await _faceDetectorService.cropFacesFromImageFile(
      file: compressedImageFile,
      useBakeOrientation: true,
    );

    File? croppedFace;
    if (cropFaces.$1.isNotEmpty) {
      croppedFace = cropFaces.$1.first;
    }

    await saveCroppedFace(croppedFace);

    await saveToGallery(croppedFace);

    setState(() {
      if (isFirst) {
        _image = File(image.path);
        _croppedFace = croppedFace;
        // Reset embedding slot 1 agar tidak tercampur dengan foto lama
        embeddedImage = [];
      } else {
        _image2 = File(image.path);
        _croppedFace2 = croppedFace;
        // Reset embedding slot 2
        embeddedImage2 = [];
      }

      // Reset hasil compare karena salah satu foto berubah
      resultSum = 0;
      similarity = false;
      _resultController.reset();

      _isProcessing = false;
    });
  }

  void _clearImage() {
    setState(() {
      _image = null;
      _image2 = null;
      _croppedFace = null;
      _croppedFace2 = null;
      embeddedImage = [];
      embeddedImage2 = [];
      similarity = false;
      resultSum = 0;
      faceData = null;
      _resultController.reset();
    });
  }

  double get _similarityPercent =>
      resultSum > 0 ? ((1 - resultSum) * 100).clamp(0, 100) : 0;

  @override
  Widget build(BuildContext context) {
    final bool bothEmbedded =
        embeddedImage.isNotEmpty && embeddedImage2.isNotEmpty;
    final bool hasResult = bothEmbedded && resultSum > 0;

    return Scaffold(
      backgroundColor: const Color(0xFF0D0D14),
      body: SafeArea(
        child: Stack(
          children: [
            // Background gradient orbs
            Positioned(
              top: -80,
              left: -60,
              child: Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF6C63FF).withOpacity(0.15),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 100,
              right: -80,
              child: Container(
                width: 300,
                height: 300,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF00D4FF).withOpacity(0.08),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // Main content
            CustomScrollView(
              slivers: [
                // App Bar
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'FaceMatch',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.5,
                              ),
                            ),
                            Text(
                              'AI Face Similarity',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.4),
                                fontSize: 13,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                        if (_image != null || _image2 != null)
                          GestureDetector(
                            onTap: _clearImage,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.1),
                                ),
                                color: Colors.white.withOpacity(0.05),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.refresh_rounded,
                                      size: 16,
                                      color: Colors.white.withOpacity(0.6)),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Reset',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.6),
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                const SliverToBoxAdapter(child: SizedBox(height: 32)),

                // Face Cards - Side by Side
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(
                      children: [
                        Expanded(
                          child: _FaceCard(
                            image: _image,
                            label: 'Face 1',
                            isFirst: true,
                            hasCrop: _croppedFace != null,
                            hasEmbedding: embeddedImage.isNotEmpty,
                            onTap: () => pickImage(isFirst: true),
                            onPredict: _croppedFace != null
                                ? () => predictImage(isFirst: true)
                                : null,
                            pulseController: _pulseController,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _FaceCard(
                            image: _image2,
                            label: 'Face 2',
                            isFirst: false,
                            hasCrop: _croppedFace2 != null,
                            hasEmbedding: embeddedImage2.isNotEmpty,
                            onTap: () => pickImage(isFirst: false),
                            onPredict: _croppedFace2 != null
                                ? () => predictImage(isFirst: false)
                                : null,
                            pulseController: _pulseController,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Cropped face preview di bawah card
                if (_croppedFace != null || _croppedFace2 != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: _croppedFace != null
                                ? _CroppedFacePreview(
                                    file: _croppedFace!,
                                    label: 'Crop Wajah 1',
                                    hasEmbedding: embeddedImage.isNotEmpty,
                                  )
                                : const SizedBox.shrink(),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _croppedFace2 != null
                                ? _CroppedFacePreview(
                                    file: _croppedFace2!,
                                    label: 'Crop Wajah 2',
                                    hasEmbedding: embeddedImage2.isNotEmpty,
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  ),

                const SliverToBoxAdapter(child: SizedBox(height: 24)),

                // Compare Button — tampil hanya jika kedua embedding sudah ada tapi belum compare
                if (bothEmbedded && !hasResult)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: _CompareButton(
                        onTap: () {
                          // Hasil compare sudah otomatis dihitung di predictImage
                          // Tombol ini hanya trigger ulang jika user ingin re-compare
                          setState(() {
                            resultSum = cosineDistance512(
                                embeddedImage, embeddedImage2);
                            similarity = resultSum < 0.3;
                            _resultController.forward(from: 0);
                          });
                        },
                        isProcessing: _isProcessing,
                      ),
                    ),
                  ),

                // Result Card
                if (hasResult)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                      child: ScaleTransition(
                        scale: _resultAnimation,
                        child: _ResultCard(
                          similarity: similarity,
                          similarityPercent: _similarityPercent,
                          resultSum: resultSum,
                        ),
                      ),
                    ),
                  ),

                // Instructions
                if (_image == null && _image2 == null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 16),
                      child: _InstructionCard(),
                    ),
                  ),

                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            ),

            // Loading overlay
            if (_isProcessing)
              Container(
                color: Colors.black.withOpacity(0.7),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A1A2E),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(0xFF6C63FF).withOpacity(0.3),
                          ),
                        ),
                        child: Column(
                          children: [
                            const SizedBox(
                              width: 48,
                              height: 48,
                              child: CircularProgressIndicator(
                                color: Color(0xFF6C63FF),
                                strokeWidth: 3,
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Analyzing face...',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.8),
                                fontSize: 15,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─── Face Card Widget ────────────────────────────────────────────────────────

class _FaceCard extends StatelessWidget {
  final File? image;
  final String label;
  final bool isFirst;
  final bool hasCrop;
  final bool hasEmbedding;
  final VoidCallback onTap;
  final VoidCallback? onPredict;
  final AnimationController pulseController;

  const _FaceCard({
    required this.image,
    required this.label,
    required this.isFirst,
    required this.hasCrop,
    required this.hasEmbedding,
    required this.onTap,
    required this.onPredict,
    required this.pulseController,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: image == null ? onTap : null,
      child: Container(
        height: 220,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: hasEmbedding
                ? const Color(0xFF6C63FF).withOpacity(0.6)
                : Colors.white.withOpacity(0.08),
            width: hasEmbedding ? 1.5 : 1,
          ),
          color: const Color(0xFF1A1A2E),
          boxShadow: hasEmbedding
              ? [
                  BoxShadow(
                    color: const Color(0xFF6C63FF).withOpacity(0.2),
                    blurRadius: 20,
                    spreadRadius: 0,
                  )
                ]
              : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(19),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (image != null)
                Image.file(
                  image!,
                  fit: BoxFit.cover,
                )
              else
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedBuilder(
                      animation: pulseController,
                      builder: (context, child) {
                        return Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF6C63FF).withOpacity(
                              0.1 + pulseController.value * 0.1,
                            ),
                          ),
                          child: const Icon(
                            Icons.add_a_photo_rounded,
                            color: Color(0xFF6C63FF),
                            size: 24,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    Text(
                      label,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.5),
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tap to capture',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.25),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),

              // Gradient overlay + status bar di bawah gambar
              if (image != null)
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withOpacity(0.85),
                          Colors.transparent,
                        ],
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(10, 20, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Label + status badge
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              label,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (hasEmbedding)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF00E676),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Text(
                                  '✓ Ready',
                                  style: TextStyle(
                                    color: Colors.black,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              )
                            else if (hasCrop)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.orange.withOpacity(0.8),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Text(
                                  '● Wajah terdeteksi',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              )
                            else
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: Colors.red.withOpacity(0.7),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Text(
                                  '✕ Tidak ada wajah',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),

                        // Tombol Predict — tampil jika ada crop tapi belum di-embed
                        if (hasCrop && !hasEmbedding) ...[
                          const SizedBox(height: 8),
                          GestureDetector(
                            onTap: onPredict,
                            child: Container(
                              height: 32,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFF6C63FF),
                                    Color(0xFF9C8FFF)
                                  ],
                                ),
                              ),
                              child: const Center(
                                child: Text(
                                  'Analisis Wajah',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

              // Retake button
              if (image != null)
                Positioned(
                  top: 10,
                  right: 10,
                  child: GestureDetector(
                    onTap: onTap,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.5),
                        shape: BoxShape.circle,
                        border:
                            Border.all(color: Colors.white.withOpacity(0.2)),
                      ),
                      child: const Icon(
                        Icons.camera_alt_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Compare Button ──────────────────────────────────────────────────────────

class _CompareButton extends StatelessWidget {
  final VoidCallback onTap;
  final bool isProcessing;

  const _CompareButton({required this.onTap, required this.isProcessing});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isProcessing ? null : onTap,
      child: Container(
        height: 56,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            colors: [Color(0xFF6C63FF), Color(0xFF9C8FFF)],
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF6C63FF).withOpacity(0.4),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.compare_arrows_rounded,
                color: Colors.white, size: 22),
            const SizedBox(width: 10),
            const Text(
              'Compare Faces',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Cropped Face Preview ─────────────────────────────────────────────────────

class _CroppedFacePreview extends StatelessWidget {
  final File file;
  final String label;
  final bool hasEmbedding;

  const _CroppedFacePreview({
    required this.file,
    required this.label,
    required this.hasEmbedding,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Icon(
                Icons.face_retouching_natural,
                size: 13,
                color: Colors.white.withOpacity(0.4),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.4),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            children: [
              Image.file(
                file,
                fit: BoxFit.cover,
                width: double.infinity,
                height: 100,
              ),
              if (hasEmbedding)
                Positioned(
                  bottom: 6,
                  right: 6,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00E676),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      '✓',
                      style: TextStyle(
                        color: Colors.black,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── Result Card ─────────────────────────────────────────────────────────────

class _ResultCard extends StatelessWidget {
  final bool similarity;
  final double similarityPercent;
  final double resultSum;

  const _ResultCard({
    required this.similarity,
    required this.similarityPercent,
    required this.resultSum,
  });

  @override
  Widget build(BuildContext context) {
    final color =
        similarity ? const Color(0xFF00E676) : const Color(0xFFFF5252);
    final bgColor = similarity
        ? const Color(0xFF00E676).withOpacity(0.08)
        : const Color(0xFFFF5252).withOpacity(0.08);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: bgColor,
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          // Icon + Status
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withOpacity(0.15),
                  border: Border.all(color: color.withOpacity(0.4)),
                ),
                child: Icon(
                  similarity ? Icons.verified_rounded : Icons.cancel_rounded,
                  color: color,
                  size: 28,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      similarity ? 'Same Person' : 'Different Person',
                      style: TextStyle(
                        color: color,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      similarity
                          ? 'High confidence match detected'
                          : 'No significant match found',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.5),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 20),

          // Progress bar
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Similarity Score',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.6),
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    '${similarityPercent.toStringAsFixed(1)}%',
                    style: TextStyle(
                      color: color,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: similarityPercent / 100,
                  backgroundColor: Colors.white.withOpacity(0.08),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                  minHeight: 6,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Distance score
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Cosine Distance: ',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.35),
                  fontSize: 11,
                ),
              ),
              Text(
                resultSum.toStringAsFixed(4),
                style: TextStyle(
                  color: Colors.white.withOpacity(0.5),
                  fontSize: 11,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Instruction Card ─────────────────────────────────────────────────────────

class _InstructionCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: Colors.white.withOpacity(0.04),
        border: Border.all(color: Colors.white.withOpacity(0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'How to use',
            style: TextStyle(
              color: Colors.white.withOpacity(0.7),
              fontSize: 13,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 14),
          for (final step in [
            ('1', 'Tap Face 1 card to capture the first photo'),
            ('2', 'Tap Face 2 card to capture the second photo'),
            ('3', 'Press Compare Faces to analyze similarity'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF6C63FF).withOpacity(0.2),
                    ),
                    child: Center(
                      child: Text(
                        step.$1,
                        style: const TextStyle(
                          color: Color(0xFF6C63FF),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      step.$2,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.45),
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
