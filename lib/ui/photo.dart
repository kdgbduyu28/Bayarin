import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'photo_stub.dart' if (dart.library.io) 'photo_io.dart' as impl;

/// A saved bill photo, tappable to view full screen. Photos only exist in
/// the phone apps, so this renders nothing on the web.
class BillPhoto extends StatelessWidget {
  const BillPhoto({super.key, required this.path, this.height = 160});
  final String path;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return const SizedBox.shrink();
    return Card(
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
            body: InteractiveViewer(maxScale: 6, child: Center(child: impl.fileImage(path, fit: BoxFit.contain))),
          ),
        )),
        child: SizedBox(height: height, width: double.infinity, child: impl.fileImage(path, fit: BoxFit.cover)),
      ),
    );
  }
}
