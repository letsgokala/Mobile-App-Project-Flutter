import 'package:flutter/material.dart';

import '../recitation/guided_recitation_screen.dart';
import 'quran_models.dart';
import 'quran_repository.dart';

class QuranSelectionScreen extends StatefulWidget {
  const QuranSelectionScreen({required this.repository, super.key});

  final QuranRepository repository;

  @override
  State<QuranSelectionScreen> createState() => _QuranSelectionScreenState();
}

class _QuranSelectionScreenState extends State<QuranSelectionScreen> {
  late Future<QuranPassage> _passageFuture;
  int _startAyah = 1;
  int _endAyah = 7;

  @override
  void initState() {
    super.initState();
    _passageFuture = widget.repository.loadAlFatiha();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Quran passage')),
      body: FutureBuilder<QuranPassage>(
        future: _passageFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text('Unable to load Quran data: ${snapshot.error}'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final passage = snapshot.data!;
          return _buildContent(context, passage);
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context, QuranPassage passage) {
    final selected = passage.selectRange(_startAyah, _endAyah);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Surah ${passage.surah.nameArabic}',
          textDirection: TextDirection.rtl,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 8),
        Text('Recitation: ${passage.recitation}'),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _AyahDropdown(
                label: 'Start ayah',
                value: _startAyah,
                max: passage.surah.ayahCount,
                onChanged: (value) => setState(() {
                  _startAyah = value;
                  if (_endAyah < value) _endAyah = value;
                }),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _AyahDropdown(
                label: 'End ayah',
                value: _endAyah,
                min: _startAyah,
                max: passage.surah.ayahCount,
                onChanged: (value) => setState(() => _endAyah = value),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text('Selected passage', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        ...selected.ayahs.map(
          (ayah) => Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '${ayah.text}  ۝${ayah.number}',
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.right,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const ValueKey('begin-guided-recitation'),
          onPressed: selected.ayahs.isEmpty
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => GuidedRecitationScreen(passage: selected),
                  ),
                ),
          icon: const Icon(Icons.menu_book),
          label: const Text('Start Guided Recitation'),
        ),
      ],
    );
  }
}

class _AyahDropdown extends StatelessWidget {
  const _AyahDropdown({
    required this.label,
    required this.value,
    required this.max,
    required this.onChanged,
    this.min = 1,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<int>(
      key: ValueKey('$label-$value'),
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      initialValue: value,
      items: [
        for (var ayah = min; ayah <= max; ayah++)
          DropdownMenuItem(value: ayah, child: Text('$ayah')),
      ],
      onChanged: (value) {
        if (value != null) onChanged(value);
      },
    );
  }
}
