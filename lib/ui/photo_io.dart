import 'dart:io';

import 'package:flutter/material.dart';

Widget fileImage(String path, {BoxFit? fit}) => Image.file(
      File(path),
      fit: fit,
      errorBuilder: (_, _, _) => const Center(child: Icon(Icons.broken_image_outlined)),
    );
