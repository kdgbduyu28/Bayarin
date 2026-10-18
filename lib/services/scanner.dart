import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../logic/bill_parser.dart';
import '../state/store.dart';

class BillScan {
  const BillScan({required this.photoPath, required this.text, required this.result});
  final String photoPath;
  final String text;
  final ScanResult result;
}

/// Photographs a bill and reads it with ML Kit, on the device. Android and
/// iOS only; nothing is uploaded.
class Scanner {
  Scanner._();

  static bool get supported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static Future<BillScan?> scan(ImageSource source) async {
    final photo = await ImagePicker().pickImage(source: source, maxWidth: 2400, imageQuality: 88);
    if (photo == null) return null;
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final read = await recognizer.processImage(InputImage.fromFilePath(photo.path));
      final boxes = <TextBox>[
        for (final block in read.blocks)
          for (final line in block.lines)
            (
              left: line.boundingBox.left,
              top: line.boundingBox.top,
              width: line.boundingBox.width,
              height: line.boundingBox.height,
              text: line.text,
              slope: _slope(line.cornerPoints),
            ),
      ];
      final rows = textFromBoxes(boxes);
      final result = mergeScans(parseBillText(rows), parseBillText(read.text));
      return BillScan(photoPath: await _keep(photo), text: rows, result: result);
    } finally {
      await recognizer.close();
    }
  }

  /// Tilt of a line's top edge; corner points run clockwise from top-left.
  static double _slope(List<Point<int>> corners) {
    if (corners.length < 2 || corners[1].x == corners[0].x) return 0;
    return (corners[1].y - corners[0].y) / (corners[1].x - corners[0].x);
  }

  /// Copies the photo out of the picker's temp folder so it survives.
  static Future<String> _keep(XFile photo) async {
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/bill-${newId()}.jpg';
    await photo.saveTo(path);
    return path;
  }
}
