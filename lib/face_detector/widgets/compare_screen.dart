import 'dart:io';
import 'package:coba_tf/face_detector/models/save_face_model.dart';
import 'package:coba_tf/face_detector/service/face_detector_service.dart';
import 'package:coba_tf/face_detector/service/face_storage_service.dart';
import 'package:coba_tf/face_detector/widgets/image_source_picker.dart';
import 'package:coba_tf/face_detector/widgets/save_face_dialog.dart';
import 'package:coba_tf/test/check_similarty.dart';
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:tflite_flutter/tflite_flutter.dart' as tfl;
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:image_gallery_saver/image_gallery_saver.dart';

// ─── Daftar model yang tersedia ───────────────────────────────────────────────

class TfliteModel {
  final String label; // nama tampilan
  final String assetPath; // path di assets
  final int inputSize; // ukuran resize gambar (width & height)
  final int outputSize; // panjang vektor embedding output

  const TfliteModel({
    required this.label,
    required this.assetPath,
    required this.inputSize,
    required this.outputSize,
  });
}

const List<TfliteModel> kAvailableModels = [
  TfliteModel(
    label: 'Converted Model',
    assetPath: 'assets/tf_models/converted_model.tflite',
    inputSize: 160,
    outputSize: 512,
  ),
  // TfliteModel(
  //   label: 'FaceNet Model',
  //   assetPath: 'assets/tf_models/facenet_model.tflite',
  //   inputSize: 160,
  //   outputSize: 512,
  // ),
  // TfliteModel(
  //   label: 'Output Model',
  //   assetPath: 'assets/tf_models/output_model.tflite',
  //   inputSize: 112,
  //   outputSize: 128,
  // ),
  // TfliteModel(
  //   label: 'Mobile FaceNet',
  //   assetPath: 'assets/tf_models/mobile_face_net.tflite',
  //   inputSize: 112,
  //   outputSize: 192,
  // ),
  // TfliteModel(
  //   label: 'MobileNet V3 Large',
  //   assetPath: 'assets/tf_models/MobileNet-v3-Large.tflite',
  //   inputSize: 224,
  //   outputSize: 1000,
  // ),
  // TfliteModel(
  //   label: 'Face net Test',
  //   assetPath: 'assets/tf_models/facenet_model_test.tflite',
  //   inputSize: 160,
  //   outputSize: 512,
  // ),
];

// ─── Compare Screen ───────────────────────────────────────────────────────────

class CompareScreen extends StatefulWidget {
  const CompareScreen({super.key});

  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen>
    with TickerProviderStateMixin {
  tfl.Interpreter? _interpreter;
  final FaceDetectorService _faceDetectorService = FaceDetectorService();
  final FaceStorageService _storageService = FaceStorageService();

  // Model yang sedang aktif
  TfliteModel _selectedModel = kAvailableModels.first;
  bool _isLoadingModel = false;

  // Slot 1
  File? _image1;
  File? _croppedFace1;
  List<double> _embedding1 = [];

  // Slot 2
  File? _image2;
  File? _croppedFace2;
  List<double> _embedding2 = [];

  bool _isProcessing = false;
  double _resultSum = 0;
  bool _similarity = false;

  late AnimationController _pulseController;
  late AnimationController _resultController;
  late Animation<double> _resultAnimation;

  @override
  void initState() {
    super.initState();
    _initInterpreter(_selectedModel.assetPath);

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
    _interpreter?.close();
    super.dispose();
  }

  // ── Load interpreter dari asset path ───────────────────────────────────────

  Future<void> _initInterpreter(String assetPath) async {
    setState(() => _isLoadingModel = true);
    try {
      _interpreter?.close();
      _interpreter = await tfl.Interpreter.fromAsset(assetPath);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal memuat model: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoadingModel = false);
    }
  }

  // ── Ganti model ─────────────────────────────────────────────────────────────

  Future<void> _switchModel(TfliteModel model) async {
    if (model.assetPath == _selectedModel.assetPath) return;

    setState(() {
      _selectedModel = model;
      // Reset semua embedding karena model berbeda
      _embedding1 = [];
      _embedding2 = [];
      _resultSum = 0;
      _similarity = false;
      _resultController.reset();
    });

    await _initInterpreter(model.assetPath);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Model "${model.label}" berhasil dimuat'),
          backgroundColor: const Color(0xFF6C63FF),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  // ── Show model picker bottom sheet ──────────────────────────────────────────

  Future<void> _showModelPicker() async {
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _ModelPickerSheet(
        models: kAvailableModels,
        selectedModel: _selectedModel,
        onSelect: (model) {
          Navigator.pop(ctx);
          _switchModel(model);
        },
      ),
    );
  }

  // ── Pick image dari kamera atau galeri ──────────────────────────────────────

  Future<void> _pickImage({required bool isFirst}) async {
    final pickedFile = await showImageSourcePicker(context);
    if (pickedFile == null) return;

    setState(() => _isProcessing = true);

    try {
      final Directory temp = await getTemporaryDirectory();
      final String fileName =
          '${temp.path}/${DateTime.now().millisecondsSinceEpoch}_tmp.jpg';

      final compressed = await FlutterImageCompress.compressAndGetFile(
        pickedFile.path,
        fileName,
        quality: 30,
      );

      if (compressed == null) {
        setState(() => _isProcessing = false);
        return;
      }

      final compressedFile = File(compressed.path);
      final cropResult = await _faceDetectorService.cropFacesFromImageFile(
        file: compressedFile,
        useBakeOrientation: true,
      );

      File? croppedFace;
      if (cropResult.$1.isNotEmpty) {
        croppedFace = cropResult.$1.first;
      }

      setState(() {
        if (isFirst) {
          _image1 = File(pickedFile.path);
          _croppedFace1 = croppedFace;
          _embedding1 = [];
        } else {
          _image2 = File(pickedFile.path);
          _croppedFace2 = croppedFace;
          _embedding2 = [];
        }
        _resultSum = 0;
        _similarity = false;
        _resultController.reset();
        _isProcessing = false;
      });

      if (croppedFace != null) {
        await _predictImage(isFirst: isFirst);
      }
    } catch (e) {
      setState(() => _isProcessing = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  // ── Use saved face as slot ──────────────────────────────────────────────────

  void _useSavedFace({required bool isFirst, required SavedFace face}) {
    setState(() {
      if (isFirst) {
        _image1 = File(face.imagePath);
        _croppedFace1 = File(face.imagePath);
        _embedding1 = face.embedding;
      } else {
        _image2 = File(face.imagePath);
        _croppedFace2 = File(face.imagePath);
        _embedding2 = face.embedding;
      }
      _resultSum = 0;
      _similarity = false;
      _resultController.reset();
    });

    if (_embedding1.isNotEmpty && _embedding2.isNotEmpty) {
      setState(() {
        _resultSum = cosineDistance512(_embedding1, _embedding2);
        _similarity = _resultSum < 0.32;
        _resultController.forward(from: 0);
      });
    }
  }

  // ── Predict / Extract embedding ─────────────────────────────────────────────

  Future<void> _predictImage({required bool isFirst}) async {
    final croppedFace = isFirst ? _croppedFace1 : _croppedFace2;
    if (croppedFace == null || _interpreter == null) return;

    setState(() => _isProcessing = true);

    try {
      _interpreter!.allocateTensors();

      final imageData = croppedFace.readAsBytesSync();
      final decoded = img.decodeImage(imageData)!;
      final size = _selectedModel.inputSize;
      final resized = img.copyResize(decoded, width: size, height: size);

      final matrix = List.generate(
        resized.height,
        (y) => List.generate(
          resized.width,
          (x) {
            final p = resized.getPixel(x, y);
            return [p.r / 255.0, p.g / 255.0, p.b / 255.0];
          },
        ),
      );

      final input = [matrix];
      final output =
          List.filled(1, List.filled(_selectedModel.outputSize, 0.0));
      _interpreter!.run(input, output);

      final embedding = output[0];

      setState(() {
        if (isFirst) {
          _embedding1 = embedding;
        } else {
          _embedding2 = embedding;
        }

        if (_embedding1.isNotEmpty && _embedding2.isNotEmpty) {
          _resultSum = cosineDistance512(_embedding1, _embedding2);
          _similarity = _resultSum < 0.3;
          _resultController.forward(from: 0);
        }

        _isProcessing = false;
      });
    } catch (e) {
      setState(() => _isProcessing = false);
    }
  }

  // ── Save face ke lokal ──────────────────────────────────────────────────────

  Future<void> _saveFace({required bool isFirst}) async {
    final croppedFace = isFirst ? _croppedFace1 : _croppedFace2;
    final embedding = isFirst ? _embedding1 : _embedding2;

    if (croppedFace == null || embedding.isEmpty) return;

    final name = await showSaveFaceDialog(context, croppedFace: croppedFace);
    if (name == null || name.isEmpty) return;

    try {
      await _storageService.saveFace(
        name: name,
        embedding: embedding,
        croppedFaceFile: croppedFace,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Wajah "$name" berhasil disimpan!'),
            backgroundColor: const Color(0xFF00E676),
            behavior: SnackBarBehavior.floating,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  // ── Show saved faces picker ─────────────────────────────────────────────────

  Future<void> _showSavedFacesPicker({required bool isFirst}) async {
    final faces = await _storageService.getAllFaces();
    if (!context.mounted) return;
    if (faces.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Belum ada wajah tersimpan. Simpan wajah terlebih dahulu.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _SavedFacePickerSheet(
        faces: faces,
        onSelect: (face) {
          Navigator.pop(ctx);
          _useSavedFace(isFirst: isFirst, face: face);
        },
      ),
    );
  }

  void _clearAll() {
    setState(() {
      _image1 = null;
      _image2 = null;
      _croppedFace1 = null;
      _croppedFace2 = null;
      _embedding1 = [];
      _embedding2 = [];
      _resultSum = 0;
      _similarity = false;
      _resultController.reset();
    });
  }

  double get _similarityPercent =>
      _resultSum > 0 ? ((1 - _resultSum) * 100).clamp(0, 100) : 0;

  bool get _hasResult =>
      _embedding1.isNotEmpty && _embedding2.isNotEmpty && _resultSum > 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D14),
      body: SafeArea(
        child: Stack(
          children: [
            // Background orb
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

            CustomScrollView(
              slivers: [
                // ── Header ────────────────────────────────────────────────────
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
                              ),
                            ),
                          ],
                        ),
                        if (_image1 != null || _image2 != null)
                          GestureDetector(
                            onTap: _clearAll,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 8),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                    color: Colors.white.withOpacity(0.1)),
                                color: Colors.white.withOpacity(0.05),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.refresh_rounded,
                                      size: 16,
                                      color: Colors.white.withOpacity(0.6)),
                                  const SizedBox(width: 6),
                                  Text('Reset',
                                      style: TextStyle(
                                          color: Colors.white.withOpacity(0.6),
                                          fontSize: 13)),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                const SliverToBoxAdapter(child: SizedBox(height: 16)),

                // ── Model Selector ─────────────────────────────────────────────
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: GestureDetector(
                      onTap: _showModelPicker,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: const Color(0xFF6C63FF).withOpacity(0.08),
                          border: Border.all(
                            color: const Color(0xFF6C63FF).withOpacity(0.25),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color:
                                    const Color(0xFF6C63FF).withOpacity(0.15),
                              ),
                              child: _isLoadingModel
                                  ? const Padding(
                                      padding: EdgeInsets.all(7),
                                      child: CircularProgressIndicator(
                                        color: Color(0xFF6C63FF),
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.model_training_rounded,
                                      color: Color(0xFF6C63FF), size: 16),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Model Aktif',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.4),
                                      fontSize: 10,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _selectedModel.label,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      _ModelChip(
                                        label:
                                            '${_selectedModel.inputSize}x${_selectedModel.inputSize}',
                                        icon: Icons
                                            .photo_size_select_small_rounded,
                                        color: const Color(0xFF00D4FF),
                                      ),
                                      const SizedBox(width: 6),
                                      _ModelChip(
                                        label: '${_selectedModel.outputSize}d',
                                        icon: Icons.data_array_rounded,
                                        color: const Color(0xFF9C8FFF),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: Colors.white.withOpacity(0.4),
                              size: 20,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                const SliverToBoxAdapter(child: SizedBox(height: 16)),

                // ── Face Cards ─────────────────────────────────────────────────
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(
                      children: [
                        Expanded(
                          child: _FaceSlot(
                            image: _image1,
                            label: 'Face 1',
                            hasCrop: _croppedFace1 != null,
                            hasEmbedding: _embedding1.isNotEmpty,
                            pulseController: _pulseController,
                            onPickImage: () => _pickImage(isFirst: true),
                            onUseSaved: () =>
                                _showSavedFacesPicker(isFirst: true),
                            onSave: _embedding1.isNotEmpty
                                ? () => _saveFace(isFirst: true)
                                : null,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _FaceSlot(
                            image: _image2,
                            label: 'Face 2',
                            hasCrop: _croppedFace2 != null,
                            hasEmbedding: _embedding2.isNotEmpty,
                            pulseController: _pulseController,
                            onPickImage: () => _pickImage(isFirst: false),
                            onUseSaved: () =>
                                _showSavedFacesPicker(isFirst: false),
                            onSave: _embedding2.isNotEmpty
                                ? () => _saveFace(isFirst: false)
                                : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Cropped Preview ────────────────────────────────────────────
                if (_croppedFace1 != null || _croppedFace2 != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: _croppedFace1 != null
                                ? _CroppedPreview(
                                    file: _croppedFace1!,
                                    label: 'Crop 1',
                                    hasEmbedding: _embedding1.isNotEmpty,
                                  )
                                : const SizedBox.shrink(),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _croppedFace2 != null
                                ? _CroppedPreview(
                                    file: _croppedFace2!,
                                    label: 'Crop 2',
                                    hasEmbedding: _embedding2.isNotEmpty,
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  ),

                const SliverToBoxAdapter(child: SizedBox(height: 24)),

                // ── Result Card ────────────────────────────────────────────────
                if (_hasResult)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: ScaleTransition(
                        scale: _resultAnimation,
                        child: _ResultCard(
                          similarity: _similarity,
                          similarityPercent: _similarityPercent,
                          resultSum: _resultSum,
                          modelLabel: _selectedModel.label,
                        ),
                      ),
                    ),
                  ),

                // ── How To Use ─────────────────────────────────────────────────
                if (_image1 == null && _image2 == null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 0, 24, 0),
                      child: _HowToUse(),
                    ),
                  ),

                const SliverToBoxAdapter(child: SizedBox(height: 100)),
              ],
            ),

            // ── Loading Overlay ────────────────────────────────────────────────
            if (_isProcessing)
              Container(
                color: Colors.black.withOpacity(0.7),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1A2E),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: const Color(0xFF6C63FF).withOpacity(0.3),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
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
                          'Menganalisis wajah...',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.8),
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ─── Model Picker Bottom Sheet ────────────────────────────────────────────────

class _ModelPickerSheet extends StatelessWidget {
  final List<TfliteModel> models;
  final TfliteModel selectedModel;
  final void Function(TfliteModel) onSelect;

  const _ModelPickerSheet({
    required this.models,
    required this.selectedModel,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Container(
        margin: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A2E),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Handle
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Title
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF6C63FF).withOpacity(0.15),
                    ),
                    child: const Icon(Icons.model_training_rounded,
                        color: Color(0xFF6C63FF), size: 18),
                  ),
                  const SizedBox(width: 12),
                  const Text(
                    'Pilih Model TFLite',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(color: Colors.white10, height: 1),
            // Model list
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: models.length,
              separatorBuilder: (_, __) => const Divider(
                  color: Colors.white10, height: 1, indent: 20, endIndent: 20),
              itemBuilder: (_, i) {
                final model = models[i];
                final isSelected = model.assetPath == selectedModel.assetPath;
                return GestureDetector(
                  onTap: () => onSelect(model),
                  child: Container(
                    color: isSelected
                        ? const Color(0xFF6C63FF).withOpacity(0.08)
                        : Colors.transparent,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 14),
                    child: Row(
                      children: [
                        // Model icon
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            color: isSelected
                                ? const Color(0xFF6C63FF).withOpacity(0.2)
                                : Colors.white.withOpacity(0.05),
                          ),
                          child: Icon(
                            Icons.memory_rounded,
                            color: isSelected
                                ? const Color(0xFF6C63FF)
                                : Colors.white.withOpacity(0.3),
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 14),
                        // Label + path
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                model.label,
                                style: TextStyle(
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.white.withOpacity(0.8),
                                  fontSize: 14,
                                  fontWeight: isSelected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  Text(
                                    model.assetPath.split('/').last,
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.3),
                                      fontSize: 10,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  _ModelChip(
                                    label:
                                        '${model.inputSize}x${model.inputSize}',
                                    icon: Icons.photo_size_select_small_rounded,
                                    color: const Color(0xFF00D4FF),
                                  ),
                                  const SizedBox(width: 6),
                                  _ModelChip(
                                    label: '${model.outputSize}d',
                                    icon: Icons.data_array_rounded,
                                    color: const Color(0xFF9C8FFF),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        // Checkmark
                        if (isSelected)
                          Container(
                            width: 24,
                            height: 24,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0xFF6C63FF),
                            ),
                            child: const Icon(Icons.check_rounded,
                                color: Colors.white, size: 14),
                          )
                        else
                          Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                  color: Colors.white.withOpacity(0.15)),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
            // Info note
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded,
                      size: 13, color: Colors.white.withOpacity(0.25)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Mengganti model akan mereset embedding yang sudah ada',
                      style: TextStyle(
                          color: Colors.white.withOpacity(0.25), fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Model Chip (badge kecil untuk inputSize / outputSize) ───────────────────

class _ModelChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;

  const _ModelChip(
      {required this.label, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 10, color: color),
          const SizedBox(width: 3),
          Text(label,
              style: TextStyle(
                  color: color,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'monospace')),
        ],
      ),
    );
  }
}

// ─── Face Slot Widget ─────────────────────────────────────────────────────────

class _FaceSlot extends StatelessWidget {
  final File? image;
  final String label;
  final bool hasCrop;
  final bool hasEmbedding;
  final AnimationController pulseController;
  final VoidCallback onPickImage;
  final VoidCallback onUseSaved;
  final VoidCallback? onSave;

  const _FaceSlot({
    required this.image,
    required this.label,
    required this.hasCrop,
    required this.hasEmbedding,
    required this.pulseController,
    required this.onPickImage,
    required this.onUseSaved,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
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
              Image.file(image!, fit: BoxFit.cover)
            else
              Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  GestureDetector(
                    onTap: onPickImage,
                    child: AnimatedBuilder(
                      animation: pulseController,
                      builder: (_, __) => Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFF6C63FF).withOpacity(
                            0.1 + pulseController.value * 0.1,
                          ),
                        ),
                        child: const Icon(Icons.add_a_photo_rounded,
                            color: Color(0xFF6C63FF), size: 24),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(label,
                      style: TextStyle(
                          color: Colors.white.withOpacity(0.5),
                          fontSize: 13,
                          fontWeight: FontWeight.w500)),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: onUseSaved,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        color: const Color(0xFF00D4FF).withOpacity(0.1),
                        border: Border.all(
                            color: const Color(0xFF00D4FF).withOpacity(0.3)),
                      ),
                      child: const Text('🗂 Tersimpan',
                          style: TextStyle(
                              color: Color(0xFF00D4FF),
                              fontSize: 11,
                              fontWeight: FontWeight.w500)),
                    ),
                  ),
                ],
              ),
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
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(label,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600)),
                          _StatusBadge(
                              hasCrop: hasCrop, hasEmbedding: hasEmbedding),
                        ],
                      ),
                      if (hasEmbedding && onSave != null) ...[
                        const SizedBox(height: 6),
                        GestureDetector(
                          onTap: onSave,
                          child: Container(
                            height: 28,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: const Color(0xFF00E676).withOpacity(0.2),
                              border: Border.all(
                                  color:
                                      const Color(0xFF00E676).withOpacity(0.4)),
                            ),
                            child: const Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.save_rounded,
                                      size: 12, color: Color(0xFF00E676)),
                                  SizedBox(width: 4),
                                  Text('Simpan Wajah',
                                      style: TextStyle(
                                          color: Color(0xFF00E676),
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            if (image != null)
              Positioned(
                top: 8,
                right: 8,
                child: Column(
                  children: [
                    GestureDetector(
                      onTap: onPickImage,
                      child: const _IconButton(icon: Icons.camera_alt_rounded),
                    ),
                    const SizedBox(height: 6),
                    GestureDetector(
                      onTap: onUseSaved,
                      child: const _IconButton(
                          icon: Icons.folder_rounded, color: Color(0xFF00D4FF)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _IconButton extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _IconButton({required this.icon, this.color = Colors.white});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.5),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withOpacity(0.15)),
      ),
      child: Icon(icon, size: 13, color: color),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final bool hasCrop;
  final bool hasEmbedding;

  const _StatusBadge({required this.hasCrop, required this.hasEmbedding});

  @override
  Widget build(BuildContext context) {
    if (hasEmbedding) {
      return const _Badge(
          label: '✓ Ready', color: Color(0xFF00E676), textColor: Colors.black);
    } else if (hasCrop) {
      return _Badge(
          label: '● Terdeteksi',
          color: Colors.orange.withOpacity(0.8),
          textColor: Colors.white);
    } else {
      return _Badge(
          label: '✕ No face',
          color: Colors.red.withOpacity(0.7),
          textColor: Colors.white);
    }
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  final Color textColor;

  const _Badge(
      {required this.label, required this.color, required this.textColor});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration:
          BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
      child: Text(label,
          style: TextStyle(
              color: textColor, fontSize: 9, fontWeight: FontWeight.w700)),
    );
  }
}

// ─── Cropped Preview ──────────────────────────────────────────────────────────

class _CroppedPreview extends StatefulWidget {
  final File file;
  final String label;
  final bool hasEmbedding;

  const _CroppedPreview(
      {required this.file, required this.label, required this.hasEmbedding});

  @override
  State<_CroppedPreview> createState() => _CroppedPreviewState();
}

class _CroppedPreviewState extends State<_CroppedPreview> {
  bool _isSaving = false;
  bool _saved = false;

  Future<void> _saveToGallery() async {
    setState(() => _isSaving = true);
    try {
      final bytes = await widget.file.readAsBytes();
      final result = await ImageGallerySaver.saveImage(
        bytes,
        quality: 100,
        name: 'face_crop_${DateTime.now().millisecondsSinceEpoch}',
      );

      final success = result['isSuccess'] == true || result['filePath'] != null;

      if (mounted) {
        setState(() {
          _isSaving = false;
          _saved = success;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              success
                  ? 'Berhasil disimpan ke galeri!'
                  : 'Gagal menyimpan ke galeri',
            ),
            backgroundColor: success ? const Color(0xFF00E676) : Colors.red,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );

        if (success) {
          await Future.delayed(const Duration(seconds: 3));
          if (mounted) setState(() => _saved = false);
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Label
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(widget.label,
              style: TextStyle(
                  color: Colors.white.withOpacity(0.4),
                  fontSize: 11,
                  fontWeight: FontWeight.w500)),
        ),

        // Crop image
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Stack(
            children: [
              Image.file(widget.file,
                  fit: BoxFit.cover, width: double.infinity, height: 90),
              if (widget.hasEmbedding)
                Positioned(
                  bottom: 5,
                  right: 5,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00E676),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text('✓',
                        style: TextStyle(
                            color: Colors.black,
                            fontSize: 10,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
            ],
          ),
        ),

        const SizedBox(height: 6),

        // Tombol simpan ke galeri
        GestureDetector(
          onTap: _isSaving ? null : _saveToGallery,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 30,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              color: _saved
                  ? const Color(0xFF00E676).withOpacity(0.15)
                  : Colors.white.withOpacity(0.05),
              border: Border.all(
                color: _saved
                    ? const Color(0xFF00E676).withOpacity(0.4)
                    : Colors.white.withOpacity(0.1),
              ),
            ),
            child: Center(
              child: _isSaving
                  ? const SizedBox(
                      width: 12,
                      height: 12,
                      child: CircularProgressIndicator(
                        color: Color(0xFF6C63FF),
                        strokeWidth: 1.5,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _saved
                              ? Icons.check_circle_rounded
                              : Icons.download_rounded,
                          size: 12,
                          color: _saved
                              ? const Color(0xFF00E676)
                              : Colors.white.withOpacity(0.5),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _saved ? 'Tersimpan' : 'Simpan ke Galeri',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            color: _saved
                                ? const Color(0xFF00E676)
                                : Colors.white.withOpacity(0.5),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Result Card ──────────────────────────────────────────────────────────────

class _ResultCard extends StatelessWidget {
  final bool similarity;
  final double similarityPercent;
  final double resultSum;
  final String modelLabel;

  const _ResultCard({
    required this.similarity,
    required this.similarityPercent,
    required this.resultSum,
    required this.modelLabel,
  });

  @override
  Widget build(BuildContext context) {
    final color =
        similarity ? const Color(0xFF00E676) : const Color(0xFFFF5252);

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: color.withOpacity(0.08),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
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
                      similarity ? 'Orang yang Sama' : 'Orang Berbeda',
                      style: TextStyle(
                          color: color,
                          fontSize: 20,
                          fontWeight: FontWeight.w700),
                    ),
                    Text(
                      similarity
                          ? 'Kecocokan tinggi terdeteksi'
                          : 'Tidak ditemukan kecocokan signifikan',
                      style: TextStyle(
                          color: Colors.white.withOpacity(0.5), fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Similarity Score',
                  style: TextStyle(
                      color: Colors.white.withOpacity(0.6), fontSize: 12)),
              Text('${similarityPercent.toStringAsFixed(1)}%',
                  style: TextStyle(
                      color: color, fontSize: 14, fontWeight: FontWeight.w700)),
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
          const SizedBox(height: 12),
          // Info baris bawah: cosine distance + model yang dipakai
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text('Cosine Distance: ',
                      style: TextStyle(
                          color: Colors.white.withOpacity(0.35), fontSize: 11)),
                  Text(resultSum.toStringAsFixed(4),
                      style: TextStyle(
                          color: Colors.white.withOpacity(0.5),
                          fontSize: 11,
                          fontFamily: 'monospace')),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF6C63FF).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  modelLabel,
                  style: const TextStyle(
                    color: Color(0xFF6C63FF),
                    fontSize: 9,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── How To Use ───────────────────────────────────────────────────────────────

class _HowToUse extends StatelessWidget {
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
          Text('Cara Penggunaan',
              style: TextStyle(
                  color: Colors.white.withOpacity(0.7),
                  fontSize: 13,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 14),
          for (final step in [
            ('1', 'Tap selector model untuk memilih model TFLite'),
            ('2', 'Tap kartu Face 1 → pilih Kamera atau Galeri'),
            ('3', 'Tap kartu Face 2 → pilih sumber foto'),
            ('4', 'Hasil perbandingan otomatis muncul'),
            ('5', 'Tap "Simpan Wajah" untuk menyimpan vektor ke lokal'),
            ('6', 'Gunakan ikon 🗂 untuk memilih wajah tersimpan'),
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
                      child: Text(step.$1,
                          style: const TextStyle(
                              color: Color(0xFF6C63FF),
                              fontSize: 11,
                              fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(step.$2,
                        style: TextStyle(
                            color: Colors.white.withOpacity(0.45),
                            fontSize: 12)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ─── Saved Face Picker Sheet ──────────────────────────────────────────────────

class _SavedFacePickerSheet extends StatelessWidget {
  final List<SavedFace> faces;
  final void Function(SavedFace) onSelect;

  const _SavedFacePickerSheet({required this.faces, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.55,
      maxChildSize: 0.85,
      minChildSize: 0.35,
      builder: (ctx, scrollController) => Container(
        decoration: const BoxDecoration(
          color: Color(0xFF1A1A2E),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  const Icon(Icons.face_rounded,
                      color: Color(0xFF6C63FF), size: 20),
                  const SizedBox(width: 10),
                  const Text('Pilih Wajah Tersimpan',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600)),
                  const Spacer(),
                  Text('${faces.length} wajah',
                      style: TextStyle(
                          color: Colors.white.withOpacity(0.4), fontSize: 12)),
                ],
              ),
            ),
            Expanded(
              child: GridView.builder(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.75,
                ),
                itemCount: faces.length,
                itemBuilder: (_, i) {
                  final face = faces[i];
                  return GestureDetector(
                    onTap: () => onSelect(face),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border:
                            Border.all(color: Colors.white.withOpacity(0.08)),
                        color: Colors.white.withOpacity(0.04),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: Column(
                          children: [
                            Expanded(
                              child: File(face.imagePath).existsSync()
                                  ? Image.file(File(face.imagePath),
                                      fit: BoxFit.cover, width: double.infinity)
                                  : Container(
                                      color: Colors.white.withOpacity(0.05),
                                      child: Icon(Icons.person_rounded,
                                          color: Colors.white.withOpacity(0.3),
                                          size: 32),
                                    ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(face.name,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600),
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
