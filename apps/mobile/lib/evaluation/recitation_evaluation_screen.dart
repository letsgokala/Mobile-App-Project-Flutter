import 'dart:async';

import 'package:flutter/material.dart';

import '../audio/recording_history_contract.dart';
import '../quran/quran_models.dart';
import '../recognition/arabic_transcript_comparison.dart';
import '../recognition/speech_recognition_provider.dart';
import 'evaluation_history.dart';
import 'recitation_evaluation_record.dart';
import 'recitation_evaluation_service.dart';

class RecitationEvaluationScreen extends StatefulWidget {
  const RecitationEvaluationScreen({
    required this.passage,
    required this.recordings,
    required this.provider,
    super.key,
    this.additionalProviders = const [],
    this.historyRepository,
  });

  final QuranPassage passage;
  final List<SessionRecording> recordings;
  final SpeechRecognitionProvider provider;
  final List<SpeechRecognitionProvider> additionalProviders;
  final EvaluationHistoryRepository? historyRepository;

  @override
  State<RecitationEvaluationScreen> createState() =>
      _RecitationEvaluationScreenState();
}

class _RecitationEvaluationScreenState extends State<RecitationEvaluationScreen>
    with WidgetsBindingObserver {
  late final EvaluationHistoryRepository _historyRepository;
  late RecitationEvaluationService _service;
  late final List<SpeechRecognitionProvider> _providers;
  late SpeechRecognitionProvider _selectedProvider;
  late final List<SessionRecording> _passageRecordings;
  List<RecitationEvaluationRecord> _history = const [];
  String? _selectedRecordingId;
  String? _selectedSampleId;
  EvaluationRecordingConditions _conditions =
      const EvaluationRecordingConditions.unknown();
  SpeechRecognitionStage? _stage;
  int? _progress;
  String? _errorMessage;
  bool _isLoadingHistory = true;
  bool _isEvaluating = false;
  final Set<String> _modelDownloadConfirmed = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _historyRepository =
        widget.historyRepository ?? createEvaluationHistoryRepository();
    _providers = [widget.provider, ...widget.additionalProviders];
    if (_providers.map((provider) => provider.descriptor.id).toSet().length !=
        _providers.length) {
      throw ArgumentError('Recognition engine IDs must be unique.');
    }
    _selectedProvider = widget.provider;
    _service = _createService(_selectedProvider);
    _passageRecordings = List.unmodifiable(
      widget.recordings.where(
        (recording) =>
            recording.surahNumber == widget.passage.surah.number &&
            recording.startAyah == widget.passage.ayahs.first.number &&
            recording.endAyah == widget.passage.ayahs.last.number,
      ),
    );
    final firstAvailable = _passageRecordings
        .where(
          (recording) => recording.status == SavedRecordingStatus.available,
        )
        .firstOrNull;
    _selectedRecordingId = firstAvailable?.recordingId;
    unawaited(_loadHistory());
  }

  RecitationEvaluationService _createService(
    SpeechRecognitionProvider provider,
  ) {
    return RecitationEvaluationService(
      passage: widget.passage,
      provider: provider,
      historyRepository: _historyRepository,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if ((state == AppLifecycleState.inactive ||
            state == AppLifecycleState.paused) &&
        _isEvaluating) {
      unawaited(_service.cancel());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_isEvaluating) unawaited(_service.cancel());
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final records = await _historyRepository.listForPassage(
        surahNumber: widget.passage.surah.number,
        ayahNumbers: widget.passage.ayahs
            .map((ayah) => ayah.number)
            .toList(growable: false),
      );
      if (!mounted) return;
      setState(() {
        _history = records;
        _isLoadingHistory = false;
        _selectedSampleId = records.firstOrNull?.sampleId;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Unable to load evaluation history: $error';
        _isLoadingHistory = false;
      });
    }
  }

  Future<void> _startEvaluation() async {
    if (_isEvaluating || _isLoadingHistory) return;
    final recording = _selectedRecording;
    if (recording == null ||
        recording.status != SavedRecordingStatus.available) {
      setState(() {
        _errorMessage = 'Select an available local recording first.';
      });
      return;
    }
    final descriptor = _selectedProvider.descriptor;
    if (!_modelDownloadConfirmed.contains(descriptor.id)) {
      final downloadSize = descriptor.modelDownloadSizeInBytes == null
          ? 'The required model'
          : 'About ${(descriptor.modelDownloadSizeInBytes! / (1024 * 1024)).toStringAsFixed(1)} MiB of model files';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Prepare ${descriptor.name}?'),
          content: Text(
            '$downloadSize will be downloaded on first use and cached on '
            'this device. Checksums are verified. Recognition runs locally; '
            'your recording is never uploaded.',
          ),
          actions: [
            TextButton(
              key: const ValueKey('evaluation-cancel-model-download'),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Not now'),
            ),
            FilledButton(
              key: const ValueKey('evaluation-confirm-model-download'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      _modelDownloadConfirmed.add(descriptor.id);
    }

    setState(() {
      _isEvaluating = true;
      _errorMessage = null;
      _stage = null;
      _progress = null;
    });
    try {
      final record = await _service.evaluate(
        recording: recording,
        conditions: _conditions,
        onProgress: (stage, progress) {
          if (!mounted) return;
          setState(() {
            _stage = stage;
            _progress = progress;
          });
        },
      );
      if (!mounted) return;
      setState(() {
        _history = [record, ..._history];
        _selectedSampleId = record.sampleId;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _errorMessage = 'Unable to save evaluation: $error');
    } finally {
      if (mounted) {
        setState(() {
          _isEvaluating = false;
          _stage = null;
          _progress = null;
        });
      }
    }
  }

  SessionRecording? get _selectedRecording {
    for (final recording in _passageRecordings) {
      if (recording.recordingId == _selectedRecordingId) return recording;
    }
    return null;
  }

  RecitationEvaluationRecord? get _selectedEvaluation {
    for (final record in _history) {
      if (record.sampleId == _selectedSampleId) return record;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final selectedEvaluation = _selectedEvaluation;
    final aggregate = RecitationEvaluationSummary.fromRecords(
      _history.where(
        (record) => record.engineId == _selectedProvider.descriptor.id,
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Recognition evaluation')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Al-Fatiha · ${widget.passage.surah.nameArabic}',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          const Text(
            'Evaluation compares model output with canonical text. '
            'It does not judge pronunciation or Tajweed.',
            key: ValueKey('evaluation-disclaimer'),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          _buildCanonicalText(),
          const SizedBox(height: 16),
          _buildEngineSelector(),
          const SizedBox(height: 16),
          Text(
            'Recording conditions',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          const Text(
            'Condition labels are self-reported for comparison; they are not '
            'measured by the app.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 8),
          _buildConditionDropdown(
            key: const ValueKey('evaluation-environment'),
            label: 'Environment',
            value: _conditions.environment,
            options: const {
              'unknown': 'Not recorded',
              'quiet': 'Quiet',
              'moderateNoise': 'Moderate background noise',
            },
            onChanged: (value) => _updateConditions(environment: value),
          ),
          _buildConditionDropdown(
            key: const ValueKey('evaluation-speed'),
            label: 'Speaking speed',
            value: _conditions.speed,
            options: const {
              'unknown': 'Not recorded',
              'slow': 'Slow',
              'natural': 'Natural',
              'fast': 'Fast',
            },
            onChanged: (value) => _updateConditions(speed: value),
          ),
          _buildConditionDropdown(
            key: const ValueKey('evaluation-distance'),
            label: 'Recording distance',
            value: _conditions.distance,
            options: const {
              'unknown': 'Not recorded',
              'close': 'Close',
              'normal': 'Normal',
              'distant': 'Distant',
            },
            onChanged: (value) => _updateConditions(distance: value),
          ),
          _buildConditionDropdown(
            key: const ValueKey('evaluation-recitation-style'),
            label: 'Recitation style',
            value: _conditions.recitationStyle,
            options: const {
              'unknown': 'Not recorded',
              'murattal': 'Murattal',
              'mujawwad': 'Mujawwad',
              'other': 'Other',
            },
            onChanged: (value) => _updateConditions(recitationStyle: value),
          ),
          const SizedBox(height: 12),
          _buildRecordingSelector(),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const ValueKey('run-recognition-evaluation'),
            onPressed:
                _isEvaluating || _isLoadingHistory || _selectedRecording == null
                ? null
                : _startEvaluation,
            icon: const Icon(Icons.analytics_outlined),
            label: const Text('Evaluate selected recording'),
          ),
          if (_isEvaluating) ...[
            const SizedBox(height: 8),
            Text(
              _stage == null
                  ? 'Preparing recognition model…'
                  : _statusForStage(_stage!, _progress),
              key: const ValueKey('evaluation-progress'),
              textAlign: TextAlign.center,
            ),
            if (_progress != null)
              LinearProgressIndicator(value: _progress! / 100)
            else
              const LinearProgressIndicator(),
          ],
          if (_errorMessage != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                _errorMessage!,
                key: const ValueKey('evaluation-error'),
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const Divider(height: 28),
          Text(
            'Evaluation summary · ${aggregate.totalSamples} runs',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          _buildAggregateSummary(aggregate),
          const Divider(height: 28),
          Text(
            'Evaluation history',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (_isLoadingHistory)
            const LinearProgressIndicator()
          else if (_history.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No evaluation runs yet. Results from real recordings will '
                'appear here; test fixtures are not included.',
                key: ValueKey('evaluation-history-empty'),
                textAlign: TextAlign.center,
              ),
            )
          else
            for (final record in _history) _buildHistoryItem(record),
          if (selectedEvaluation != null) ...[
            const Divider(height: 28),
            _buildEvaluationResult(selectedEvaluation),
          ],
        ],
      ),
    );
  }

  Widget _buildCanonicalText() {
    final canonicalText = widget.passage.ayahs
        .map((ayah) => ayah.text)
        .join(' ۝ ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Canonical reference · read-only',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Directionality(
              textDirection: TextDirection.rtl,
              child: SelectableText(
                canonicalText,
                key: const ValueKey('evaluation-canonical-text'),
                textAlign: TextAlign.right,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildConditionDropdown({
    required Key key,
    required String label,
    required String value,
    required Map<String, String> options,
    required ValueChanged<String> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DropdownButtonFormField<String>(
        key: key,
        initialValue: value,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        items: [
          for (final option in options.entries)
            DropdownMenuItem(value: option.key, child: Text(option.value)),
        ],
        onChanged: _isEvaluating
            ? null
            : (selected) {
                if (selected != null) onChanged(selected);
              },
      ),
    );
  }

  Widget _buildEngineSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_providers.length > 1)
          DropdownButtonFormField<String>(
            key: const ValueKey('evaluation-engine-selector'),
            initialValue: _selectedProvider.descriptor.id,
            decoration: const InputDecoration(
              labelText: 'Recognition engine',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final provider in _providers)
                DropdownMenuItem(
                  value: provider.descriptor.id,
                  child: Text(
                    '${provider.descriptor.name} · '
                    '${provider.descriptor.version}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: _isEvaluating
                ? null
                : (id) {
                    if (id == null) return;
                    final selected = _providers.singleWhere(
                      (provider) => provider.descriptor.id == id,
                    );
                    setState(() {
                      _selectedProvider = selected;
                      _service = _createService(selected);
                      _errorMessage = null;
                    });
                  },
          ),
        Text(
          'Engine: ${_selectedProvider.descriptor.name} '
          '(${_selectedProvider.descriptor.version}) · local inference',
          key: const ValueKey('evaluation-engine-info'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const Text(
          'Automatic recognition can be wrong and does not replace review by a qualified Quran teacher.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12),
        ),
      ],
    );
  }

  void _updateConditions({
    String? environment,
    String? speed,
    String? distance,
    String? recitationStyle,
  }) {
    setState(() {
      _conditions = EvaluationRecordingConditions(
        environment: environment ?? _conditions.environment,
        speed: speed ?? _conditions.speed,
        distance: distance ?? _conditions.distance,
        recitationStyle: recitationStyle ?? _conditions.recitationStyle,
      );
    });
  }

  Widget _buildRecordingSelector() {
    final recordings = _passageRecordings
        .where(
          (recording) => recording.status == SavedRecordingStatus.available,
        )
        .toList(growable: false);
    if (recordings.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'No available saved recordings for this passage.',
          key: ValueKey('evaluation-no-recordings'),
          textAlign: TextAlign.center,
        ),
      );
    }
    if (recordings.length == 1) {
      final recording = recordings.single;
      return ListTile(
        key: const ValueKey('evaluation-selected-recording'),
        leading: const Icon(Icons.audio_file),
        title: Text('Selected recording · ${recording.recordingId}'),
        subtitle: Text(
          '${recording.duration.inSeconds}s · ${recording.createdAt.toLocal()}',
        ),
      );
    }
    return DropdownButtonFormField<String>(
      key: const ValueKey('evaluation-recording-selector'),
      initialValue:
          recordings.any(
            (recording) => recording.recordingId == _selectedRecordingId,
          )
          ? _selectedRecordingId
          : recordings.first.recordingId,
      decoration: const InputDecoration(
        labelText: 'Saved recording',
        border: OutlineInputBorder(),
      ),
      items: [
        for (final recording in recordings)
          DropdownMenuItem(
            value: recording.recordingId,
            child: Text(
              '${recording.recordingId} · ${recording.duration.inSeconds}s',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: _isEvaluating
          ? null
          : (recordingId) {
              if (recordingId != null) {
                setState(() => _selectedRecordingId = recordingId);
              }
            },
    );
  }

  Widget _buildAggregateSummary(RecitationEvaluationSummary summary) {
    final wer = summary.wordErrorRate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Evaluated: ${summary.evaluatedSamples} · Failed: ${summary.failedSamples}',
          key: const ValueKey('evaluation-aggregate-counts'),
        ),
        Text(
          'Combined WER: ${wer == null ? 'not available' : '${(wer * 100).toStringAsFixed(1)}%'}'
          ' · ${summary.errors} errors / ${summary.referenceWordCount} reference words',
          key: const ValueKey('evaluation-aggregate-wer'),
        ),
        Text(
          'Combined CER: ${summary.characterErrorRate == null ? 'not available' : '${(summary.characterErrorRate! * 100).toStringAsFixed(1)}%'}'
          ' · ${summary.characterErrors} errors / ${summary.referenceCharacterCount} normalized characters',
          key: const ValueKey('evaluation-aggregate-cer'),
        ),
      ],
    );
  }

  Widget _buildHistoryItem(RecitationEvaluationRecord record) {
    final selected = record.sampleId == _selectedSampleId;
    final wer = record.wordErrorRate;
    return Card(
      child: ListTile(
        key: ValueKey('evaluation-history-${record.sampleId}'),
        selected: selected,
        title: Text(
          '${record.status.name} · '
          '${wer == null ? 'WER unavailable' : '${(wer * 100).toStringAsFixed(1)}% WER'}',
        ),
        subtitle: Text(
          '${record.engineName} · ${record.evaluatedAt.toLocal()} · '
          '${record.processingDuration.inMilliseconds} ms'
          ' · ${record.recordingConditions.environment}',
        ),
        onTap: () => setState(() => _selectedSampleId = record.sampleId),
      ),
    );
  }

  Widget _buildEvaluationResult(RecitationEvaluationRecord record) {
    if (!record.hasResult) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Evaluation failed · ${record.recordingId}'),
          Text(
            record.errorMessage ?? 'The recognition result is unavailable.',
            key: const ValueKey('evaluation-failure-result'),
          ),
          Text(
            'Processing time: ${record.processingDuration.inMilliseconds} ms',
          ),
        ],
      );
    }
    final comparison = ArabicTranscriptComparison.compare(
      passage: widget.passage,
      rawTranscript: record.rawTranscript ?? '',
    );
    final wer = record.wordErrorRate;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Selected recording · ${record.recordingId}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        Text(
          'Recorded ${record.recordingCreatedAt.toLocal()} · '
          '${record.recordingDuration.inSeconds}s · '
          '${record.recordingSizeInBytes} bytes',
        ),
        Text(
          'Status: ${record.status.name}',
          key: const ValueKey('evaluation-status'),
        ),
        Text(
          'Recognition engine: ${record.engineName} · ${record.engineVersion}',
          key: const ValueKey('evaluation-result-engine'),
        ),
        Text(
          'WER: ${wer == null ? 'not defined (empty reference)' : '${(wer * 100).toStringAsFixed(1)}%'}'
          ' · ${record.errors} errors / ${record.referenceWordCount} reference words',
          key: const ValueKey('evaluation-wer'),
        ),
        Text(
          'Exact matches: ${record.exactMatches} · '
          'Orthographic matches: ${record.orthographicMatches} · '
          'Substitutions: ${record.substitutions} · '
          'Deletions: ${record.deletions} · Insertions: ${record.insertions}',
          key: const ValueKey('evaluation-error-counts'),
        ),
        Text(
          'Words recognized: ${record.recognizedWordCount} · '
          'Processing: ${record.processingDuration.inMilliseconds} ms · '
          'Model preparation: ${record.modelPreparationDuration.inMilliseconds} ms',
          key: const ValueKey('evaluation-processing-duration'),
        ),
        Text(
          'Real-time factor: ${record.realTimeFactor?.toStringAsFixed(3) ?? 'not available'}'
          ' · under 1.0 means model processing took less time than the recording duration',
          key: const ValueKey('evaluation-real-time-factor'),
          style: const TextStyle(fontSize: 12),
        ),
        if (record.characterMetrics case final characterMetrics?)
          Text(
            'CER: ${characterMetrics.characterErrorRate == null ? 'not defined (empty reference)' : '${(characterMetrics.characterErrorRate! * 100).toStringAsFixed(2)}%'}'
            ' · ${characterMetrics.errors} errors / ${characterMetrics.referenceCharacterCount} normalized characters',
            key: const ValueKey('evaluation-cer'),
          ),
        const SizedBox(height: 12),
        const Text(
          'Recognized transcript · raw model output',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        Directionality(
          textDirection: TextDirection.rtl,
          child: SelectableText(
            record.rawTranscript ?? '',
            key: const ValueKey('evaluation-transcript'),
            textAlign: TextAlign.right,
          ),
        ),
        if (record.rawModelOutput != null &&
            record.rawModelOutput != record.rawTranscript)
          ExpansionTile(
            key: const ValueKey('evaluation-raw-model-output'),
            title: const Text('Raw model output and CTC tokens'),
            children: [
              SelectableText(
                record.rawModelOutput!,
                textDirection: TextDirection.rtl,
              ),
              if (record.rawTokens.isNotEmpty)
                SelectableText(
                  record.rawTokens.join(' · '),
                  key: const ValueKey('evaluation-model-tokens'),
                ),
              if (record.tokenTimestamps.isNotEmpty)
                Text(
                  'Token timestamps (seconds): '
                  '${record.tokenTimestamps.map((time) => time.toStringAsFixed(2)).join(', ')}',
                ),
            ],
          ),
        const SizedBox(height: 8),
        const Text(
          'Word alignment · recognition output only',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        for (var index = 0; index < comparison.words.length; index++)
          _buildAlignedWord(comparison.words[index], index),
        const SizedBox(height: 8),
        const Text(
          'WER uses substitutions + deletions + insertions divided by '
          'reference word count. CER uses normalized letters with whitespace '
          'excluded. WER/CER measure transcript matching, not pronunciation '
          'or Tajweed.',
          key: ValueKey('evaluation-interpretation'),
          style: TextStyle(fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildAlignedWord(TranscriptWordComparison word, int index) {
    final label = switch (word.status) {
      TranscriptWordStatus.matched => 'Exact match',
      TranscriptWordStatus.orthographicMatch =>
        'Orthographic match (after comparison normalization)',
      TranscriptWordStatus.different => 'Substitution',
      TranscriptWordStatus.missing => 'Deletion',
      TranscriptWordStatus.extra => 'Insertion',
    };
    return ListTile(
      key: ValueKey('evaluation-word-$index'),
      dense: true,
      title: Text(
        '${word.canonicalWord ?? '—'}  →  ${word.recognizedWord ?? '—'}',
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      ),
      subtitle: Text(label, textAlign: TextAlign.center),
    );
  }

  String _statusForStage(SpeechRecognitionStage stage, int? progress) {
    final percent = progress == null ? '' : ' · $progress%';
    return switch (stage) {
      SpeechRecognitionStage.downloadingModel => 'Downloading model$percent',
      SpeechRecognitionStage.loadingModel => 'Loading model$percent',
      SpeechRecognitionStage.transcribing => 'Transcribing locally…',
    };
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull {
    final iterator = this.iterator;
    return iterator.moveNext() ? iterator.current : null;
  }
}
