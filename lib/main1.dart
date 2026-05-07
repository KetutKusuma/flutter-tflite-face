import 'dart:io';

import 'package:coba_tf/face_detector/service/face_detector_service.dart';
import 'package:coba_tf/repository.dart';
import 'package:coba_tf/responses/find_face_response.dart';
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:tflite_flutter/tflite_flutter.dart' as tfl;
import 'package:image/image.dart' as img;
import 'package:permission_handler/permission_handler.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Demo',
      theme: ThemeData(
        // This is the theme of your application.
        //
        // TRY THIS: Try running your application with "flutter run". You'll see
        // the application has a blue toolbar. Then, without quitting the app,
        // try changing the seedColor in the colorScheme below to Colors.green
        // and then invoke "hot reload" (save your changes or press the "hot
        // reload" button in a Flutter-supported IDE, or press "r" if you used
        // the command line to start the app).
        //
        // Notice that the counter didn't reset back to zero; the application
        // state is not lost during the reload. To reset the state, use hot
        // restart instead.
        //
        // This works for code too, not just values: Most code changes can be
        // tested with just a hot reload.
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const MyHomePage(title: 'Flutter Demo Home Page'),
    );
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key, required this.title});

  // This widget is the home page of your application. It is stateful, meaning
  // that it has a State object (defined below) that contains fields that affect
  // how it looks.

  // This class is the configuration for the state. It holds the values (in this
  // case the title) provided by the parent (in this case the App widget) and
  // used by the build method of the State. Fields in a Widget subclass are
  // always marked "final".

  final String title;

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  tfl.Interpreter? _interpreterFaceNet512;

  final ImagePicker _imagePicker = ImagePicker();
  File? _image;
  File? _afterProcessImage;

  final FaceDetectorService _faceDetectorService = FaceDetectorService();
  final Repository _repository = Repository();

  bool _isProcessing = false;
  FindFaceResponse? faceData;

  @override
  void initState() {
    super.initState();
    initializeInterpreter();
  }

  Future<void> initializeInterpreter() async {
    _interpreterFaceNet512 = await tfl.Interpreter.fromAsset(
        'assets/tf_models/converted_model.tflite');
  }

  Future<void> predictImage(File image) async {
    setState(() {
      _isProcessing = true;
    });
    if (_interpreterFaceNet512 == null) return;
    _interpreterFaceNet512!.allocateTensors();

    // var inputDetails = _interpreterFaceNet512!.getInputTensors();
    // var outputDetails = _interpreterFaceNet512!.getOutputTensors();
    // the model expects [Tensor{_tensor: Pointer: address=0x10f33c000, name: serving_default_input_1:0, type: float32, shape: [1, 160, 160, 3], data: 307200}]
    // and the output is [Tensor{_tensor: Pointer: address=0x10f348400, name: StatefulPartitionedCall:0, type: float32, shape: [1, 512], data: 2048}]

    // var input = inputDetails[0];

// information about tflite model
// flutter: inputShape: [1, 160, 160, 3]
// flutter: outputShape: [1, 512]
// flutter: inputType: float32
// flutter: outputType: float32
// flutter: inputName: serving_default_input_1:0
// flutter: outputName: StatefulPartitionedCall:0

    // adjust image input size so it fits the model
    final imageData = _afterProcessImage!.readAsBytesSync();

    final imgDecoded = img.decodeImage(imageData);

    // resize image to 160x160
    final imgResized = img.copyResize(imgDecoded!, width: 160, height: 160);

    // // Creating matrix representation, [1, 160, 160, 3]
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

    // // Normalize the value of image with /255
    final normalizedImage = _normalizeImage(imageMatrix);

    // assign after process image to _afterProcessImage
    // ask permission to write file
    if (await Permission.storage.request().isGranted) {
    } else {}

    final appDir = await getApplicationDocumentsDirectory();
    final appDirPath = appDir.path;
    final imageFile = File('$appDirPath/${DateTime.timestamp()}.jpg');
    final imageEncoded = img.encodeJpg(imgResized);
    await imageFile.writeAsBytes(imageEncoded);

    _afterProcessImage = imageFile;

    // // Running inference
    final outputTensor = _runInference(normalizedImage);

    // // Normalize the value of output tensor
    final outputTensorNormalized = _normalize(outputTensor[0] as List<double>);

    FindFaceResponse? findFaceResponse =
        await _repository.findFace(outputTensorNormalized);

    if (findFaceResponse != null) {
      faceData = findFaceResponse;
    }

    setState(() {
      _isProcessing = false;
    });
  }

  // normalize the value of image with /255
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

  // normalize the value of output tensor
  List<double> _normalize(List<double> tensor) {
    // normalize the value of output tensor
    // final sum = tensor.reduce((value, element) => value + element);
    // final normalized = tensor.map((e) => e / sum).toList();
    return tensor;
  }

  List<List<Object>> _runInference(
    List<List<List<num>>> imageMatrix,
  ) {
    // Set input tensor [1, 160, 160, 3]
    final input = [imageMatrix];

    // Set output tensor [1, 512]
    final output = List.filled(1, List.filled(512, 0.0));

    // Run inference
    _interpreterFaceNet512!.run(input, output);

    return output;
  }

  // create function of image picker
  Future<void> pickImage() async {
    setState(() {
      _isProcessing = true;
    });
    final image = await _imagePicker.pickImage(source: ImageSource.camera);
    if (image == null) {
      setState(() {
        _isProcessing = false;
      });
      return;
    }

    final Directory temp = await getTemporaryDirectory();
    String fileName =
        '${temp.path}/${DateTime.now().toIso8601String()}_tmp.jpg';

    // compress image
    final compressedImage = await FlutterImageCompress.compressAndGetFile(
      image.path,
      fileName,
      quality: 30,
    );

    // turn to File
    File compressedImageFile = File(compressedImage!.path);

    var cropFaces = await _faceDetectorService.cropFacesFromImageFile(
      file: compressedImageFile,
      useBakeOrientation: true,
    );

    if (cropFaces.$2.isNotEmpty && cropFaces.$1.isNotEmpty) {
      _afterProcessImage = cropFaces.$1.first;
    }

    setState(() {
      _image = File(image.path);
      _afterProcessImage = _afterProcessImage;
      _isProcessing = false;
    });
  }

  void _pickNewImage() {
    pickImage();
  }

  @override
  Widget build(BuildContext context) {
    // This method is rerun every time setState is called, for instance as done
    // by the _incrementCounter method above.
    //
    // The Flutter framework has been optimized to make rerunning build methods
    // fast, so that you can just rebuild anything that needs updating rather
    // than having to individually change instances of widgets.
    return Scaffold(
      appBar: AppBar(
        // TRY THIS: Try changing the color here to a specific color (to
        // Colors.amber, perhaps?) and trigger a hot reload to see the AppBar
        // change color while the other colors stay the same.
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        // Here we take the value from the MyHomePage object that was created by
        // the App.build method, and use it to set our appbar title.
        title: Text(widget.title),
      ),
      body: Stack(
        children: [
          Center(
            // Center is a layout widget. It takes a single child and positions it
            // in the middle of the parent.
            child: SingleChildScrollView(
              child: Column(
                // Column is also a layout widget. It takes a list of children and
                // arranges them vertically. By default, it sizes itself to fit its
                // children horizontally, and tries to be as tall as its parent.
                //
                // Column has various properties to control how it sizes itself and
                // how it positions its children. Here we use mainAxisAlignment to
                // center the children vertically; the main axis here is the vertical
                // axis because Columns are vertical (the cross axis would be
                // horizontal).
                //
                // TRY THIS: Invoke "debug painting" (choose the "Toggle Debug Paint"
                // action in the IDE, or press "p" in the console), to see the
                // wireframe for each widget.
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (_image != null) Image.file(_image!),
                  if (_image == null)
                    const Text(
                      'No image selected.',
                      style: TextStyle(fontSize: 20),
                    ),
                  if (_image != null)
                    ElevatedButton(
                      onPressed: () {
                        predictImage(_image!);
                      },
                      child: const Text('Predict'),
                    ),
                  if (_afterProcessImage != null)
                    Image.file(_afterProcessImage!),
                  if (faceData != null)
                    if (faceData!.result?.verified ?? false)
                      Text(
                        'Verified as ${faceData!.result?.userName}',
                        style: const TextStyle(
                          fontSize: 20,
                          color: Colors.green,
                        ),
                      ),
                  if (faceData != null)
                    if (!(faceData!.result?.verified ?? false))
                      Text(
                        'Not verified, it should be ${faceData!.result?.shouldBe}',
                        style: const TextStyle(
                          fontSize: 20,
                          color: Colors.red,
                        ),
                      ),
                ],
              ),
            ),
          ),
          if (_isProcessing)
            Container(
              color: Colors.black.withOpacity(0.5),
              child: const Center(
                child: CircularProgressIndicator(),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _pickNewImage,
        tooltip: 'Increment',
        child: const Icon(Icons.add),
      ), // This trailing comma makes auto-formatting nicer for build methods.
    );
  }
}
