import 'dart:io';
import 'dart:math';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:pose_detection_realtime/Model/ExerciseDataModel.dart';

import 'main.dart'; // provides `cameras`

class DetectionScreen extends StatefulWidget {
  const DetectionScreen({Key? key, required this.exerciseDataModel})
      : super(key: key);

  final ExerciseDataModel exerciseDataModel;

  @override
  State<DetectionScreen> createState() => _DetectionScreenState();
}

class _DetectionScreenState extends State<DetectionScreen> {
  late final CameraController controller;
  late final PoseDetector poseDetector;

  CameraImage? img;
  bool isBusy = false;

  dynamic _scanResults;

  // counters
  int pushUpCount = 0;
  int squatCount = 0;
  int plankToDownwardDogCount = 0;
  int jumpingJackCount = 0;

  // states for detectors
  bool isLowered = false;
  bool isSquatting = false;
  bool isInDownwardDog = false;
  bool isJumpingJackOpen = false;

  final _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  @override
  void initState() {
    super.initState();
    _initializeCamera();
  }

  @override
  void dispose() {
    controller.dispose();
    poseDetector.close();
    super.dispose();
  }

  Future<void> _initializeCamera() async {
    // Pose detector
    poseDetector = PoseDetector(
      options: PoseDetectorOptions(mode: PoseDetectionMode.stream),
    );

    // Camera controller
    controller = CameraController(
      cameras[0],
      ResolutionPreset.medium,
      imageFormatGroup:
      Platform.isAndroid ? ImageFormatGroup.nv21 : ImageFormatGroup.bgra8888,
    );

    await controller.initialize();
    if (!mounted) return;

    await controller.startImageStream((image) async {
      if (isBusy) return;
      isBusy = true;
      img = image;
      await _doPoseEstimationOnFrame();
      isBusy = false;
    });
  }

  Future<void> _doPoseEstimationOnFrame() async {
    final inputImage = _inputImageFromCameraImage();
    if (inputImage == null) return;

    final poses = await poseDetector.processImage(inputImage);
    _scanResults = poses;

    if (poses.isNotEmpty) {
      final pose = poses.first;

      // choose based on your model property: `id` or `type`
      final t = widget.exerciseDataModel.type; // change to `.type` if that’s what you use

      switch (t) {
        case 1: // Push Ups
          detectPushUp(pose.landmarks);
          break;
        case 2: // Squats
          detectSquat(pose.landmarks);
          break;
        case 3: // Plank -> Downward Dog
          detectPlankToDownwardDog(pose);
          break;
        case 4: // Jumping Jack
          detectJumpingJack(pose);
          break;
        default:
          break;
      }
    }

    // trigger repaint of overlay / counters
    if (mounted) setState(() {});
  }

  InputImage? _inputImageFromCameraImage() {
    if (img == null) return null;

    final camera = cameras[0];
    final sensorOrientation = camera.sensorOrientation;

    InputImageRotation? rotation;
    if (Platform.isIOS) {
      rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    } else if (Platform.isAndroid) {
      var rotationCompensation = _orientations[controller.value.deviceOrientation];
      if (rotationCompensation == null) return null;

      if (camera.lensDirection == CameraLensDirection.front) {
        rotationCompensation = (sensorOrientation + rotationCompensation) % 360;
      } else {
        rotationCompensation =
            (sensorOrientation - rotationCompensation + 360) % 360;
      }
      rotation = InputImageRotationValue.fromRawValue(rotationCompensation);
    }
    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(img!.format.raw);
    if (format == null ||
        (Platform.isAndroid && format != InputImageFormat.nv21) ||
        (Platform.isIOS && format != InputImageFormat.bgra8888)) {
      return null;
    }

    if (img!.planes.length != 1) return null;
    final plane = img!.planes.first;

    return InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(img!.width.toDouble(), img!.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: plane.bytesPerRow,
      ),
    );
  }

  // ---- Pose overlay ----
  Widget buildResult() {
    if (_scanResults == null ||
        !controller.value.isInitialized) {
      return const SizedBox.shrink();
    }
    final Size imageSize = Size(
      controller.value.previewSize!.height,
      controller.value.previewSize!.width,
    );
    return CustomPaint(
      painter: PosePainter(imageSize, _scanResults),
    );
  }

  // ---- UI ----
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;

    String counterText() {
      final t = widget.exerciseDataModel.type; // change to `.type` if needed
      switch (t) {
        case 1:
          return '$pushUpCount';
        case 2:
          return '$squatCount';
        case 3:
          return '$plankToDownwardDogCount';
        case 4:
          return '$jumpingJackCount';
        default:
          return '0';
      }
    }

    return Scaffold(
      appBar: AppBar(title: Text(widget.exerciseDataModel.title)),
      body: Stack(
        children: [
          if (controller.value.isInitialized)
            Positioned.fill(
              child: AspectRatio(
                aspectRatio: controller.value.aspectRatio,
                child: CameraPreview(controller),
              ),
            ),
          Positioned.fill(child: buildResult()),
          // Debug display for plank to downward dog
          if (widget.exerciseDataModel.type == 3) // Only show for plank exercise
            Positioned(
              top: 100,
              left: 20,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Debug Info:',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                    Text(
                      'Torso Angle: ${_getDebugTorsoAngle()}°',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    Text(
                      'Hip Height: ${_getDebugHipHeight()}',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                    Text(
                      'State: ${isInDownwardDog ? "Down Dog" : "Plank"}',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              margin: const EdgeInsets.only(bottom: 20),
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(50),
              ),
              child: Center(
                child: Text(
                  counterText(), // proper Dart interpolation
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      backgroundColor: Colors.black,
    );
  }

  // ---------- Detection helpers ----------
  void detectPushUp(Map<PoseLandmarkType, PoseLandmark> lm) {
    final leftShoulder = lm[PoseLandmarkType.leftShoulder];
    final rightShoulder = lm[PoseLandmarkType.rightShoulder];
    final leftElbow = lm[PoseLandmarkType.leftElbow];
    final rightElbow = lm[PoseLandmarkType.rightElbow];
    final leftWrist = lm[PoseLandmarkType.leftWrist];
    final rightWrist = lm[PoseLandmarkType.rightWrist];
    final leftHip = lm[PoseLandmarkType.leftHip];
    final rightHip = lm[PoseLandmarkType.rightHip];
    final leftKnee = lm[PoseLandmarkType.leftKnee];
    final rightKnee = lm[PoseLandmarkType.rightKnee];

    if ([leftShoulder, rightShoulder, leftElbow, rightElbow, leftWrist,
      rightWrist, leftHip, rightHip].any((e) => e == null)) return;

    final leftElbowAngle = calculateAngle(leftShoulder!, leftElbow!, leftWrist!);
    final rightElbowAngle = calculateAngle(rightShoulder!, rightElbow!, rightWrist!);
    final avgElbowAngle = (leftElbowAngle + rightElbowAngle) / 2;

    final torsoAngle = calculateAngle(leftShoulder, leftHip!, (leftKnee ?? rightKnee)!);
    final inPlank = torsoAngle > 160 && torsoAngle < 180;

    if (avgElbowAngle < 90 && inPlank) {
      isLowered = true;
    } else if (avgElbowAngle > 160 && isLowered && inPlank) {
      pushUpCount++;
      isLowered = false;
    }
  }

  void detectSquat(Map<PoseLandmarkType, PoseLandmark> lm) {
    final leftHip = lm[PoseLandmarkType.leftHip];
    final rightHip = lm[PoseLandmarkType.rightHip];
    final leftKnee = lm[PoseLandmarkType.leftKnee];
    final rightKnee = lm[PoseLandmarkType.rightKnee];
    final leftAnkle = lm[PoseLandmarkType.leftAnkle];
    final rightAnkle = lm[PoseLandmarkType.rightAnkle];
    final leftShoulder = lm[PoseLandmarkType.leftShoulder];
    final rightShoulder = lm[PoseLandmarkType.rightShoulder];

    if ([leftHip, rightHip, leftKnee, rightKnee, leftAnkle, rightAnkle,
      leftShoulder, rightShoulder].any((e) => e == null)) return;

    final leftKneeAngle = calculateAngle(leftHip!, leftKnee!, leftAnkle!);
    final rightKneeAngle = calculateAngle(rightHip!, rightKnee!, rightAnkle!);
    final avgKneeAngle = (leftKneeAngle + rightKneeAngle) / 2;

    final hipY = (leftHip.y + rightHip.y) / 2;
    final kneeY = (leftKnee.y + rightKnee.y) / 2;

    final deepSquat = avgKneeAngle < 90;

    if (deepSquat && hipY > kneeY) {
      if (!isSquatting) isSquatting = true;
    } else if (!deepSquat && isSquatting) {
      squatCount++;
      isSquatting = false;
    }
  }

  void detectPlankToDownwardDog(Pose pose) {
    final lm = pose.landmarks;
    final leftHip = lm[PoseLandmarkType.leftHip];
    final rightHip = lm[PoseLandmarkType.rightHip];
    final leftShoulder = lm[PoseLandmarkType.leftShoulder];
    final rightShoulder = lm[PoseLandmarkType.rightShoulder];
    final leftAnkle = lm[PoseLandmarkType.leftAnkle];
    final rightAnkle = lm[PoseLandmarkType.rightAnkle];
    final leftWrist = lm[PoseLandmarkType.leftWrist];
    final rightWrist = lm[PoseLandmarkType.rightWrist];

    if ([leftHip, rightHip, leftShoulder, rightShoulder,
      leftAnkle, rightAnkle, leftWrist, rightWrist].any((e) => e == null)) {
      return;
    }

    // After null check, we can safely use non-null assertion
    // Calculate torso angle (shoulder to hip to ankle)
    final leftTorsoAngle = calculateAngle(leftShoulder!, leftHip!, leftAnkle!);
    final rightTorsoAngle = calculateAngle(rightShoulder!, rightHip!, rightAnkle!);
    final avgTorsoAngle = (leftTorsoAngle + rightTorsoAngle) / 2;
    
    // Calculate arm angle (shoulder to wrist)
    final leftArmAngle = calculateAngle(leftShoulder, leftHip, leftWrist!);
    final rightArmAngle = calculateAngle(rightShoulder, rightHip, rightWrist!);
    final avgArmAngle = (leftArmAngle + rightArmAngle) / 2;
    
    // Calculate hip height relative to shoulders
    final leftHipHeight = leftHip!.y - leftShoulder.y;
    final rightHipHeight = rightHip!.y - rightShoulder.y;
    final avgHipHeight = (leftHipHeight + rightHipHeight) / 2;
    
    // Plank detection: torso should be relatively straight (angle close to 180°)
    // and arms should be extended forward
    final isPlank = avgTorsoAngle > 160 && avgTorsoAngle < 190 && 
                    avgArmAngle > 40 && avgArmAngle < 80 &&
                    (leftHip.y - leftAnkle!.y).abs() > 60 &&
                    (rightHip.y - rightAnkle!.y).abs() > 60;

    // Downward dog detection: hips should be higher than shoulders
    // and torso should be in an inverted V shape
    final isDownDog = avgHipHeight < -30 && // hips higher than shoulders (less strict)
                      avgTorsoAngle > 100 && avgTorsoAngle < 140 && // more acute angle
                      leftAnkle.y > leftHip.y && // feet on ground
                      rightAnkle.y > rightHip.y;

    if (isDownDog && !isInDownwardDog) {
      isInDownwardDog = true;
      print('Downward Dog detected! Torso angle: $avgTorsoAngle, Hip height: $avgHipHeight');
    } else if (isPlank && isInDownwardDog) {
      plankToDownwardDogCount++;
      isInDownwardDog = false;
      print('Plank detected! Count: $plankToDownwardDogCount, Torso angle: $avgTorsoAngle');
    }
    
    // Debug logging for troubleshooting
    if (widget.exerciseDataModel.type == 3) {
      print('Debug - Torso: ${avgTorsoAngle.toStringAsFixed(1)}°, Arm: ${avgArmAngle.toStringAsFixed(1)}°, Hip Height: ${avgHipHeight.toStringAsFixed(1)}');
      print('Debug - IsPlank: $isPlank, IsDownDog: $isDownDog, Current State: ${isInDownwardDog ? "Down Dog" : "Plank"}');
      
      // Additional debugging for plank detection
      if (avgTorsoAngle > 160 && avgTorsoAngle < 190) {
        print('Debug - Torso angle OK for plank (${avgTorsoAngle.toStringAsFixed(1)}°)');
        if (avgArmAngle > 40 && avgArmAngle < 80) {
          print('Debug - Arm angle OK for plank (${avgArmAngle.toStringAsFixed(1)}°)');
          final leftLegDist = (leftHip.y - leftAnkle!.y).abs();
          final rightLegDist = (rightHip.y - rightAnkle!.y).abs();
          print('Debug - Leg distances: Left=${leftLegDist.toStringAsFixed(1)}, Right=${rightLegDist.toStringAsFixed(1)}');
          if (leftLegDist > 60 && rightLegDist > 60) {
            print('Debug - All conditions met for plank!');
          } else {
            print('Debug - Leg distance too small for plank');
          }
        } else {
          print('Debug - Arm angle not OK for plank (${avgArmAngle.toStringAsFixed(1)}°)');
        }
      } else {
        print('Debug - Torso angle not OK for plank (${avgTorsoAngle.toStringAsFixed(1)}°)');
      }
    }
  }

  void detectJumpingJack(Pose pose) {
    final lm = pose.landmarks;
    final leftAnkle = lm[PoseLandmarkType.leftAnkle];
    final rightAnkle = lm[PoseLandmarkType.rightAnkle];
    final leftHip = lm[PoseLandmarkType.leftHip];
    final rightHip = lm[PoseLandmarkType.rightHip];
    final leftShoulder = lm[PoseLandmarkType.leftShoulder];
    final rightShoulder = lm[PoseLandmarkType.rightShoulder];
    final leftWrist = lm[PoseLandmarkType.leftWrist];
    final rightWrist = lm[PoseLandmarkType.rightWrist];

    if ([leftAnkle, rightAnkle, leftHip, rightHip,
      leftShoulder, rightShoulder, leftWrist, rightWrist].any((e) => e == null)) {
      return;
    }

    final legSpread = (rightAnkle!.x - leftAnkle!.x).abs();
    final armHeight = (leftWrist!.y + rightWrist!.y) / 2;
    final hipHeight = (leftHip!.y + rightHip!.y) / 2;
    final shoulderWidth = (rightShoulder!.x - leftShoulder!.x).abs();

    final legThreshold = shoulderWidth * 1.2;
    final armThreshold = hipHeight - shoulderWidth * 0.5;

    final armsUp = armHeight < armThreshold;
    final legsApart = legSpread > legThreshold;

    if (armsUp && legsApart && !isJumpingJackOpen) {
      isJumpingJackOpen = true;
    } else if (!armsUp && !legsApart && isJumpingJackOpen) {
      jumpingJackCount++;
      isJumpingJackOpen = false;
    }
  }

  // geometry helpers
  double calculateAngle(PoseLandmark a, PoseLandmark b, PoseLandmark c) {
    final ab = distance(a, b);
    final bc = distance(b, c);
    final ac = distance(a, c);
    final angle = acos((ab * ab + bc * bc - ac * ac) / (2 * ab * bc)) * (180 / pi);
    return angle;
  }

  double distance(PoseLandmark p1, PoseLandmark p2) {
    return sqrt(pow(p1.x - p2.x, 2) + pow(p1.y - p2.y, 2));
  }

  double _getDebugTorsoAngle() {
    if (_scanResults == null || _scanResults.isEmpty) return 0.0;
    
    final pose = _scanResults.first;
    final leftShoulder = pose.landmarks[PoseLandmarkType.leftShoulder];
    final rightShoulder = pose.landmarks[PoseLandmarkType.rightShoulder];
    final leftHip = pose.landmarks[PoseLandmarkType.leftHip];
    final rightHip = pose.landmarks[PoseLandmarkType.rightHip];
    final leftKnee = pose.landmarks[PoseLandmarkType.leftKnee];
    final rightKnee = pose.landmarks[PoseLandmarkType.rightKnee];

    if (leftShoulder == null || rightShoulder == null || leftHip == null || rightHip == null ||
        leftKnee == null || rightKnee == null) {
      return 0.0;
    }

    final leftTorsoAngle = calculateAngle(leftShoulder, leftHip, leftKnee);
    final rightTorsoAngle = calculateAngle(rightShoulder, rightHip, rightKnee);
    return (leftTorsoAngle + rightTorsoAngle) / 2;
  }

  String _getDebugHipHeight() {
    if (_scanResults == null || _scanResults.isEmpty) return 'N/A';
    
    final pose = _scanResults.first;
    final leftHip = pose.landmarks[PoseLandmarkType.leftHip];
    final rightHip = pose.landmarks[PoseLandmarkType.rightHip];
    final leftShoulder = pose.landmarks[PoseLandmarkType.leftShoulder];
    final rightShoulder = pose.landmarks[PoseLandmarkType.rightShoulder];

    if (leftHip == null || rightHip == null || leftShoulder == null || rightShoulder == null) {
      return 'N/A';
    }

    final leftHipHeight = leftHip.y - leftShoulder.y;
    final rightHipHeight = rightHip.y - rightShoulder.y;
    return '${(leftHipHeight + rightHipHeight) / 2}';
  }
}