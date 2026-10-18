import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

import 'download_stub.dart' if (dart.library.js_interop) 'download_web.dart' as dl;

/// Saves a file the user can open elsewhere: a download on the web, the share
/// sheet on phones (where "Save to Files" or a calendar app can take it).
Future<void> saveFile({required String name, required String mime, required String content}) async {
  final bytes = Uint8List.fromList(utf8.encode(content));
  if (dl.canDownload) {
    dl.download(name, mime, bytes);
    return;
  }
  await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, mimeType: mime, name: name)],
    fileNameOverrides: [name],
  ));
}

/// Lets the user pick a JSON file and returns its text.
Future<String?> pickJsonFile() async {
  final r = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: ['json'], withData: true);
  final bytes = r?.files.single.bytes;
  return bytes == null ? null : utf8.decode(bytes);
}
