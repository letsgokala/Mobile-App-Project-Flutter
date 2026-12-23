import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../recitation/guided_recitation_screen.dart';
import 'quran_models.dart';
import 'quran_repository.dart';

class QuranReaderScreen extends StatefulWidget {
  const QuranReaderScreen({required this.repository, super.key});

  final MushafRepository repository;

  @override
  State<QuranReaderScreen> createState() => _QuranReaderScreenState();
}

class _QuranReaderScreenState extends State<QuranReaderScreen> {
  late final Future<MushafCatalog> _catalogFuture;
  final PageController _pageController = PageController();
  int _currentPage = 1;

  @override
  void initState() {
    super.initState();
    _catalogFuture = widget.repository.loadMushaf();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('القرآن الكريم'),
        actions: [
          PopupMenuButton<_ReaderAction>(
            tooltip: 'Navigation and sources',
            onSelected: _handleAction,
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: _ReaderAction.page,
                child: Text('Go to page'),
              ),
              PopupMenuItem(
                value: _ReaderAction.surah,
                child: Text('Go to surah'),
              ),
              PopupMenuItem(value: _ReaderAction.juz, child: Text('Go to juz')),
              PopupMenuDivider(),
              PopupMenuItem(
                value: _ReaderAction.sources,
                child: Text('Text and font sources'),
              ),
              PopupMenuItem(
                value: _ReaderAction.reciterAudio,
                child: Text('Dr. Ayman Suwayd audio status'),
              ),
            ],
          ),
        ],
      ),
      body: FutureBuilder<MushafCatalog>(
        future: _catalogFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Unable to load Quran data: ${snapshot.error}'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return _buildReader(context, snapshot.data!);
        },
      ),
    );
  }

  Widget _buildReader(BuildContext context, MushafCatalog catalog) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Page $_currentPage / ${catalog.pages.length}',
                key: const ValueKey('mushaf-page-indicator'),
                style: theme.textTheme.titleMedium,
              ),
              Text('Juz ${catalog.page(_currentPage).ayahs.first.juzNumber}'),
            ],
          ),
        ),
        Expanded(
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: PageView.builder(
              key: const ValueKey('mushaf-page-view'),
              controller: _pageController,
              itemCount: catalog.pages.length,
              onPageChanged: (index) =>
                  setState(() => _currentPage = index + 1),
              itemBuilder: (context, index) => _MushafPageView(
                catalog: catalog,
                page: catalog.pages[index],
                onRecordAyah: (ayah) => _recordAyah(catalog, ayah),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    key: const ValueKey('previous-mushaf-page'),
                    tooltip: 'Previous page',
                    onPressed: _currentPage == 1
                        ? null
                        : () => _goToPage(_currentPage - 1, catalog),
                    icon: const Icon(Icons.chevron_right),
                  ),
                  Text(
                    catalog
                        .surah(
                          catalog.page(_currentPage).ayahs.first.surahNumber,
                        )
                        .nameTransliteration,
                  ),
                  IconButton(
                    key: const ValueKey('next-mushaf-page'),
                    tooltip: 'Next page',
                    onPressed: _currentPage == catalog.pages.length
                        ? null
                        : () => _goToPage(_currentPage + 1, catalog),
                    icon: const Icon(Icons.chevron_left),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _handleAction(_ReaderAction action) async {
    final catalog = await _catalogFuture;
    if (!mounted) return;
    switch (action) {
      case _ReaderAction.page:
        final page = await _askForNumber(
          title: 'Go to page',
          label: 'Page number',
          maximum: catalog.pages.length,
          initial: _currentPage,
        );
        if (page != null && mounted) _goToPage(page, catalog);
      case _ReaderAction.surah:
        final surahNumber = await _askForNumber(
          title: 'Go to surah',
          label: 'Surah number (1–114)',
          maximum: catalog.surahs.length,
          initial: catalog.page(_currentPage).ayahs.first.surahNumber,
        );
        if (surahNumber != null && mounted) {
          _goToPage(catalog.surah(surahNumber).startPage!, catalog);
        }
      case _ReaderAction.juz:
        final juzNumber = await _askForNumber(
          title: 'Go to juz',
          label: 'Juz number (1–30)',
          maximum: catalog.juzs.length,
          initial: catalog.page(_currentPage).ayahs.first.juzNumber,
        );
        if (juzNumber != null && mounted) {
          _goToPage(catalog.pageForJuz(juzNumber), catalog);
        }
      case _ReaderAction.sources:
        await _showSources();
      case _ReaderAction.reciterAudio:
        await _showReciterAudioStatus();
    }
  }

  Future<int?> _askForNumber({
    required String title,
    required String label,
    required int maximum,
    required int initial,
  }) {
    return showDialog<int>(
      context: context,
      builder: (context) => _NumberDialog(
        title: title,
        label: label,
        maximum: maximum,
        initial: initial,
      ),
    );
  }

  void _goToPage(int page, MushafCatalog catalog) {
    if (page < 1 || page > catalog.pages.length) {
      throw ArgumentError.value(page, 'page', 'Unknown Mushaf page.');
    }
    setState(() => _currentPage = page);
    _pageController.jumpToPage(page - 1);
  }

  Future<void> _recordAyah(MushafCatalog catalog, MushafAyah ayah) {
    final passage = catalog.passageForAyah(ayah);
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GuidedRecitationScreen(passage: passage),
      ),
    );
  }

  Future<void> _showSources() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Text and font sources'),
        content: const SingleChildScrollView(
          child: Text(
            'Quran text: Tanzil Uthmani 1.1, reproduced verbatim under '
            'Creative Commons Attribution 3.0. Tanzil metadata supplies the '
            'surah, juz, and 604 Madinah page boundaries. The bundled Amiri '
            'Quran font is licensed under the SIL Open Font License 1.1. '
            'This reader follows the verified page boundaries but does not '
            'claim the printed Mushaf line-by-line layout.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => _openExternal(
              Uri.parse('https://tanzil.net/docs/Text_License'),
            ),
            child: const Text('Tanzil text license'),
          ),
          TextButton(
            onPressed: () => _openExternal(
              Uri.parse(
                'https://github.com/google/fonts/tree/main/ofl/amiriquran',
              ),
            ),
            child: const Text('Font source and license'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _showReciterAudioStatus() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Dr. Ayman Suwayd recitation'),
        content: const Text(
          'The public MP3Quran API exposes recitation streams, but the audio '
          'usage grant for embedding them in this app is not documented. The '
          'inspected track also identifies Islamway copyright metadata. No '
          'reciter audio is bundled, cached, or streamed by this build. '
          'Personal ayah recording remains available from each verse.',
        ),
        actions: [
          TextButton(
            onPressed: () => _openExternal(
              Uri.parse('https://docs.mp3quran.net/index.html'),
            ),
            child: const Text('MP3Quran API documentation'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _openExternal(Uri uri) async {
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open the source link.')),
      );
    }
  }
}

class _MushafPageView extends StatelessWidget {
  const _MushafPageView({
    required this.catalog,
    required this.page,
    required this.onRecordAyah,
  });

  static const _paperColor = Color(0xFFFFFCF4);
  static const _bismillah = 'بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ';

  final MushafCatalog catalog;
  final MushafPage page;
  final ValueChanged<MushafAyah> onRecordAyah;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Card(
        color: _paperColor,
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
          child: Column(
            children: [
              ..._pageContents(),
              const SizedBox(height: 18),
              Text(
                '${page.number}',
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _pageContents() {
    final children = <Widget>[];
    var previousSurah = 0;
    for (final ayah in page.ayahs) {
      if (ayah.surahNumber != previousSurah && ayah.ayahNumber == 1) {
        final surah = catalog.surah(ayah.surahNumber);
        children.add(
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            child: Column(
              children: [
                Text(
                  surah.nameArabic,
                  textDirection: TextDirection.rtl,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${surah.nameTransliteration} · ${surah.nameEnglish}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        );
        if (ayah.surahNumber != 1 && ayah.surahNumber != 9) {
          children.add(
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                _bismillah,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'AmiriQuran', fontSize: 27),
              ),
            ),
          );
        }
      }
      previousSurah = ayah.surahNumber;
      children.addAll([
        Directionality(
          textDirection: TextDirection.rtl,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: ayah.text),
                      TextSpan(
                        text: ' ۝${ayah.ayahNumber}',
                        style: const TextStyle(
                          color: Color(0xFF846C38),
                          fontSize: 18,
                        ),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontFamily: 'AmiriQuran',
                    fontSize: 27,
                    height: 1.8,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Record ${ayah.surahNumber}:${ayah.ayahNumber}',
                onPressed: () => onRecordAyah(ayah),
                icon: const Icon(Icons.mic_none, size: 20),
              ),
            ],
          ),
        ),
        const Divider(height: 1, color: Color(0x1F806C46)),
      ]);
    }
    return children;
  }
}

class _NumberDialog extends StatefulWidget {
  const _NumberDialog({
    required this.title,
    required this.label,
    required this.maximum,
    required this.initial,
  });

  final String title;
  final String label;
  final int maximum;
  final int initial;

  @override
  State<_NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<_NumberDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: '${widget.initial}');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(
            labelText: widget.label,
            border: const OutlineInputBorder(),
          ),
          validator: (value) {
            final number = int.tryParse(value ?? '');
            if (number == null || number < 1 || number > widget.maximum) {
              return 'Enter a number from 1 to ${widget.maximum}.';
            }
            return null;
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (_formKey.currentState!.validate()) {
              Navigator.pop(context, int.parse(_controller.text));
            }
          },
          child: const Text('Go'),
        ),
      ],
    );
  }
}

enum _ReaderAction { page, surah, juz, sources, reciterAudio }
