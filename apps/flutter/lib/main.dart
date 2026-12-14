import 'package:flutter/material.dart';
import 'app/inkmd_app.dart';

export 'app/inkmd_app.dart';

void main(List<String> args) {
  String? initialFilePath;
  for (final arg in args) {
    final trimmed = arg.trim();
    if (trimmed.isNotEmpty && !trimmed.startsWith('-')) {
      initialFilePath = trimmed;
      break;
    }
  }
  runApp(InkMdApp(initialFilePath: initialFilePath));
}
