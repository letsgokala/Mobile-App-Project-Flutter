import 'package:flutter/material.dart';

import 'quran/quran_repository.dart';
import 'quran/quran_selection_screen.dart';

void main() {
  runApp(const QuranRecitationApp());
}

class QuranRecitationApp extends StatelessWidget {
  const QuranRecitationApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Quran Recitation',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
        useMaterial3: true,
      ),
      home: QuranSelectionScreen(repository: AssetQuranRepository()),
    );
  }
}
