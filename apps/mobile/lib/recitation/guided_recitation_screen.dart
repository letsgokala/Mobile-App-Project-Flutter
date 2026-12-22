import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../audio/audio_models.dart';
import '../audio/recitation_audio_controller.dart';
import '../audio/recording_history.dart';
import '../evaluation/evaluation_history.dart';
import '../evaluation/evaluation_history_contract.dart';
import '../evaluation/recitation_evaluation_screen.dart';
import '../quran/quran_models.dart';
import '../recognition/arabic_transcript_comparison.dart';
import '../recognition/recitation_analysis_controller.dart';
import '../recognition/quran_asr_small_provider.dart';
import '../recognition/speech_recognition_provider.dart';
import 'guided_recitation_controller.dart';
import 'recitation_session.dart';

typedef RecitationAudioControllerFactory =
    RecitationAudioController Function(RecordingSessionReference session);

class GuidedRecitationScreen extends StatefulWidget {
  const GuidedRecitationScreen({
    required this.passage,
    super.key,
    this.controllerFactory,
    this.audioControllerFactory,
    this.speechRecognitionProvider,
    this.evaluationProviders,
    this.evaluationHistoryRepository,
  });

  final QuranPassage passage;
  final GuidedRecitationController Function(QuranPassage passage)?
  controllerFactory;
  final RecitationAudioControllerFactory? audioControllerFactory;
  final SpeechRecognitionProvider? speechRecognitionProvider;
  final List<SpeechRecognitionProvider>? evaluationProviders;
  final EvaluationHistoryRepository? evaluationHistoryRepository;

  @override
  State<GuidedRecitationScreen> createState() => _GuidedRecitationScreenState();
}

class _GuidedRecitationScreenState extends State<GuidedRecitationScreen> {
  late GuidedRecitationController _controller;
  late RecitationAudioController _audioController;
  late RecitationAnalysisController _analysisController;
  late SpeechRecognitionProvider _speechRecognitionProvider;
  late RecordingSessionReference _recordingSession;
  late Map<int, GlobalKey> _ayahKeys;
  var _mode = _GuidedRecitationMode.recording;
  double? _pendingSeekPosition;
  final ScrollController _passageScrollController = ScrollController();
  var _modelDownloadConfirmed = false;

  @override
  void initState() {
    super.initState();
    _controller = _createController(widget);
    _recordingSession = _createRecordingSession(widget.passage);
    _speechRecognitionProvider = _createSpeechRecognitionProvider(widget);
    _audioController = _createAudioController(widget, _recordingSession)
      ..addListener(_onAudioControllerChanged);
    _analysisController = _createAnalysisController(widget)
      ..addListener(_onAnalysisControllerChanged);
    _ayahKeys = _createAyahKeys(widget.passage);
  }

  @override
  void didUpdateWidget(covariant GuidedRecitationScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.passage != widget.passage) {
      _controller = _createController(widget);
      final previousAudioController = _audioController;
      previousAudioController.removeListener(_onAudioControllerChanged);
      _recordingSession = _createRecordingSession(widget.passage);
      _speechRecognitionProvider = _createSpeechRecognitionProvider(widget);
      _audioController = _createAudioController(widget, _recordingSession)
        ..addListener(_onAudioControllerChanged);
      final previousAnalysisController = _analysisController;
      previousAnalysisController.removeListener(_onAnalysisControllerChanged);
      _analysisController = _createAnalysisController(widget)
        ..addListener(_onAnalysisControllerChanged);
      previousAnalysisController.dispose();
      _modelDownloadConfirmed = false;
      _mode = _GuidedRecitationMode.recording;
      _pendingSeekPosition = null;
      unawaited(_closeAudioController(previousAudioController));
      _ayahKeys = _createAyahKeys(widget.passage);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _passageScrollController.hasClients) {
          _passageScrollController.jumpTo(0);
        }
      });
    }
  }

  GuidedRecitationController _createController(GuidedRecitationScreen screen) {
    return screen.controllerFactory?.call(screen.passage) ??
        GuidedRecitationController(passage: screen.passage);
  }

  RecitationAudioController _createAudioController(
    GuidedRecitationScreen screen,
    RecordingSessionReference recordingSession,
  ) {
    return screen.audioControllerFactory?.call(recordingSession) ??
        RecitationAudioController.createPlatformDefault(
          recordingSession: recordingSession,
        );
  }

  RecitationAnalysisController _createAnalysisController(
    GuidedRecitationScreen screen,
  ) {
    return RecitationAnalysisController(
      passage: screen.passage,
      provider: _speechRecognitionProvider,
    );
  }

  SpeechRecognitionProvider _createSpeechRecognitionProvider(
    GuidedRecitationScreen screen,
  ) {
    return screen.speechRecognitionProvider ??
        QuranAsrSmallSpeechRecognitionProvider();
  }

  static var _nextSessionSequence = 0;

  RecordingSessionReference _createRecordingSession(QuranPassage passage) {
    final firstAyah = passage.ayahs.first.number;
    final lastAyah = passage.ayahs.last.number;
    final timestamp = DateTime.now().toUtc().microsecondsSinceEpoch;
    final sessionId = 'session-$timestamp-${_nextSessionSequence++}';
    return RecordingSessionReference(
      sessionId: sessionId,
      surahNumber: passage.surah.number,
      surahNameArabic: passage.surah.nameArabic,
      startAyah: firstAyah,
      endAyah: lastAyah,
    );
  }

  Map<int, GlobalKey> _createAyahKeys(QuranPassage passage) {
    return {
      for (final ayah in passage.ayahs)
        ayah.number: GlobalKey(debugLabel: 'ayah-${ayah.number}'),
    };
  }

  @override
  void dispose() {
    _audioController.removeListener(_onAudioControllerChanged);
    _analysisController.removeListener(_onAnalysisControllerChanged);
    _analysisController.dispose();
    unawaited(_closeAudioController(_audioController));
    _passageScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = _controller.session;
    final state = session.state;
    final complete = state == RecitationSessionState.repetitionComplete;
    final stopped = state == RecitationSessionState.stopped;
    final paused = state == RecitationSessionState.paused;
    final blocked = _controller.isProcessing;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Guided recitation'),
        actions: [_buildModeSelector()],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxHeight < 620;
          final shortScreen =
              constraints.maxHeight < 500 ||
              (_mode == _GuidedRecitationMode.recording &&
                  constraints.maxHeight < 620);
          final sectionGap = compact ? 8.0 : 12.0;
          final content = <Widget>[
            _buildHeader(context),
            SizedBox(height: sectionGap),
            _buildProgress(context, compact: compact),
            SizedBox(height: sectionGap),
            _buildStatus(context, compact: compact),
            SizedBox(height: sectionGap),
          ];
          if (shortScreen) {
            content.addAll([
              _buildPassage(context),
              SizedBox(height: sectionGap),
              if (_mode == _GuidedRecitationMode.simulated) ...[
                _buildSessionControls(
                  state: state,
                  paused: paused,
                  complete: complete,
                  stopped: stopped,
                  blocked: blocked,
                ),
                SizedBox(height: sectionGap),
              ],
              _buildSelectedModeControls(state: state, blocked: blocked),
            ]);
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: SingleChildScrollView(
                  key: const ValueKey('guided-content-scroll'),
                  controller: _passageScrollController,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: constraints.maxWidth < 480 ? 16 : 28,
                      vertical: 8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: content,
                    ),
                  ),
                ),
              ),
            );
          }

          content.addAll([
            Expanded(
              child: SingleChildScrollView(
                key: const ValueKey('guided-content-scroll'),
                controller: _passageScrollController,
                child: _buildPassage(context),
              ),
            ),
          ]);
          if (_mode == _GuidedRecitationMode.simulated) {
            content.addAll([
              SizedBox(height: sectionGap),
              _buildSessionControls(
                state: state,
                paused: paused,
                complete: complete,
                stopped: stopped,
                blocked: blocked,
              ),
            ]);
          }
          content.addAll([
            SizedBox(height: sectionGap),
            _buildSelectedModeControls(state: state, blocked: blocked),
          ]);
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 820,
                minHeight: constraints.maxHeight,
                maxHeight: constraints.maxHeight,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: constraints.maxWidth < 480 ? 16 : 28,
                  vertical: compact ? 8 : 16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: content,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final firstAyah = widget.passage.ayahs.first.number;
    final lastAyah = widget.passage.ayahs.last.number;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'سورة ${widget.passage.surah.nameArabic}',
          key: const ValueKey('guided-surah'),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 4),
        Text(
          'Ayahs $firstAyah–$lastAyah · ${widget.passage.recitation}',
          key: const ValueKey('guided-range'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      ],
    );
  }

  Widget _buildProgress(BuildContext context, {required bool compact}) {
    final position = _controller.session.position;
    final total = _controller.words.length;
    return Column(
      children: [
        LinearProgressIndicator(
          key: const ValueKey('guided-progress'),
          value: position / total,
          minHeight: 8,
          borderRadius: BorderRadius.circular(8),
        ),
        SizedBox(height: compact ? 6 : 8),
        Text(
          _mode == _GuidedRecitationMode.recording
              ? 'Full passage · recognition runs after recording'
              : 'Words revealed: $position / $total',
          key: const ValueKey('guided-progress-label'),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildStatus(BuildContext context, {required bool compact}) {
    final state = _controller.session.state;
    if (_mode == _GuidedRecitationMode.recording) {
      return Semantics(
        liveRegion: true,
        child: Container(
          key: const ValueKey('guided-status'),
          padding: EdgeInsets.all(compact ? 8 : 12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Text(
            'Record your recitation, then analyze the saved audio. '
            'This model returns a passage transcript, not reliable live '
            'word-level feedback.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final text = switch (state) {
      RecitationSessionState.ready => 'Ready when you are.',
      RecitationSessionState.recording =>
        'Recording simulation · choose a test event below.',
      RecitationSessionState.paused => 'Paused · your position is saved.',
      RecitationSessionState.evaluating => 'Evaluating simulated event…',
      RecitationSessionState.revealed =>
        'Word accepted. Continue with the next word.',
      RecitationSessionState.correctionRequired =>
        'Incorrect simulation · retry the highlighted word.',
      RecitationSessionState.uncertain =>
        'Recognition uncertain · no mistake was recorded. Retry.',
      RecitationSessionState.repetitionComplete =>
        'Passage complete · reset to practice it again.',
      RecitationSessionState.stopped =>
        'Session stopped · reset to start again.',
    };
    final background = switch (state) {
      RecitationSessionState.correctionRequired => Colors.red.shade50,
      RecitationSessionState.uncertain => Colors.amber.shade50,
      RecitationSessionState.repetitionComplete => Colors.green.shade50,
      _ => Theme.of(context).colorScheme.surfaceContainerHighest,
    };

    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('guided-status'),
        padding: EdgeInsets.all(compact ? 8 : 12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(text, textAlign: TextAlign.center),
      ),
    );
  }

  Widget _buildPassage(BuildContext context) {
    final words = _controller.words;
    final position = _controller.session.position;
    final state = _controller.session.state;
    return Container(
      key: const ValueKey('guided-passage'),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFCF4),
        border: Border.all(color: const Color(0xFFD8CCB2)),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var index = 0; index < widget.passage.ayahs.length; index++) ...[
            if (index > 0) const SizedBox(height: 14),
            _buildAyahText(
              context,
              widget.passage.ayahs[index],
              words,
              position,
              state,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAyahText(
    BuildContext context,
    Ayah ayah,
    List<QuranWord> words,
    int position,
    RecitationSessionState state,
  ) {
    final spans = <InlineSpan>[];
    final matches = RegExp(r'\S+').allMatches(ayah.text).toList();
    var previousEnd = 0;
    for (final match in matches) {
      if (match.start > previousEnd) {
        spans.add(
          TextSpan(text: ayah.text.substring(previousEnd, match.start)),
        );
      }
      final word = words.firstWhere(
        (item) =>
            item.ayahNumber == ayah.number &&
            item.startOffset == match.start &&
            item.endOffset == match.end,
      );
      final isRevealed =
          _mode == _GuidedRecitationMode.recording || word.index < position;
      final isCurrent =
          _mode == _GuidedRecitationMode.simulated && word.index == position;
      final isCorrection =
          isCurrent && state == RecitationSessionState.correctionRequired;
      final color = isRevealed
          ? Theme.of(context).colorScheme.onSurface
          : isCorrection
          ? Colors.red.shade800
          : Colors.transparent;
      final background = !isCurrent
          ? null
          : isCorrection
          ? Colors.red.shade100
          : state == RecitationSessionState.uncertain
          ? Colors.amber.shade100
          : Theme.of(context).colorScheme.primary.withValues(alpha: 0.12);
      spans.add(
        TextSpan(
          text: match.group(0),
          semanticsLabel: isRevealed || isCorrection ? word.text : '',
          style: TextStyle(
            color: color,
            backgroundColor: background,
            fontWeight: isCorrection ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      );
      previousEnd = match.end;
    }
    if (previousEnd < ayah.text.length) {
      spans.add(TextSpan(text: ayah.text.substring(previousEnd)));
    }
    spans
      ..add(const TextSpan(text: ' '))
      ..add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: _AyahMarker(number: ayah.number),
        ),
      );

    return Padding(
      key: _ayahKeys[ayah.number],
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text.rich(
        TextSpan(
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontSize: 26,
            height: 2.15,
          ),
          children: spans,
        ),
        key: ValueKey('guided-passage-ayah-${ayah.number}'),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.justify,
      ),
    );
  }

  Widget _buildSessionControls({
    required RecitationSessionState state,
    required bool paused,
    required bool complete,
    required bool stopped,
    required bool blocked,
  }) {
    final ready = state == RecitationSessionState.ready;
    final recording =
        state == RecitationSessionState.recording ||
        state == RecitationSessionState.revealed;
    final retryable =
        state == RecitationSessionState.correctionRequired ||
        state == RecitationSessionState.uncertain;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        _controlButton(
          key: 'guided-start',
          label: 'Start',
          icon: Icons.play_arrow,
          enabled: ready && !blocked,
          onPressed: () => _mutate(_controller.start),
        ),
        _controlButton(
          key: 'guided-pause',
          label: 'Pause',
          icon: Icons.pause,
          enabled: recording && !blocked,
          onPressed: () => _mutate(_controller.pause),
        ),
        _controlButton(
          key: 'guided-resume',
          label: 'Resume',
          icon: Icons.play_arrow,
          enabled: paused && !blocked,
          onPressed: () => _mutate(_controller.resume),
        ),
        _controlButton(
          key: 'guided-retry',
          label: 'Retry',
          icon: Icons.replay,
          enabled: retryable && !blocked,
          onPressed: () => _mutate(_controller.retry),
        ),
        _controlButton(
          key: 'guided-stop',
          label: 'Stop',
          icon: Icons.stop,
          enabled:
              !ready &&
              !complete &&
              !stopped &&
              state != RecitationSessionState.evaluating &&
              !blocked,
          onPressed: () => _mutate(_controller.stop),
        ),
        _controlButton(
          key: 'guided-reset',
          label: 'Reset',
          icon: Icons.restart_alt,
          enabled: !blocked,
          onPressed: () => _mutate(_controller.reset),
        ),
      ],
    );
  }

  Widget _buildSimulationControls({
    required RecitationSessionState state,
    required bool blocked,
  }) {
    final enabled =
        (state == RecitationSessionState.recording ||
            state == RecitationSessionState.revealed) &&
        !blocked &&
        _controller.session.position < _controller.words.length;
    return Column(
      children: [
        Text(
          'DEMO / SIMULATION · no microphone is used',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            _simulationButton(
              key: 'simulate-correct',
              label: 'Simulate correct',
              enabled: enabled,
              result: SimulatedRecognitionResult.correct,
            ),
            _simulationButton(
              key: 'simulate-incorrect',
              label: 'Simulate incorrect',
              enabled: enabled,
              result: SimulatedRecognitionResult.incorrect,
            ),
            _simulationButton(
              key: 'simulate-uncertain',
              label: 'Simulate uncertain',
              enabled: enabled,
              result: SimulatedRecognitionResult.uncertain,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildModeSelector() {
    final audioActive = _audioController.isRecordingActive;
    final modeLabel = _mode == _GuidedRecitationMode.simulated
        ? 'Developer simulation'
        : 'Recording';
    return PopupMenuButton<_GuidedRecitationMode>(
      key: const ValueKey('guided-mode-selector'),
      tooltip: 'Choose practice mode · $modeLabel',
      onSelected: (mode) {
        if (mode == _GuidedRecitationMode.simulated && !kDebugMode) return;
        if (audioActive && mode != _GuidedRecitationMode.recording) return;
        setState(() => _mode = mode);
        if (mode == _GuidedRecitationMode.recording) {
          unawaited(_audioController.loadHistory());
        }
      },
      itemBuilder: (context) => [
        if (kDebugMode)
          PopupMenuItem(
            value: _GuidedRecitationMode.simulated,
            enabled: !audioActive || _mode == _GuidedRecitationMode.simulated,
            child: const Text('Developer simulation'),
          ),
        PopupMenuItem(
          value: _GuidedRecitationMode.recording,
          enabled: !audioActive || _mode == _GuidedRecitationMode.recording,
          child: const Text('Record audio'),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _mode == _GuidedRecitationMode.simulated
                  ? Icons.science_outlined
                  : Icons.mic_none,
            ),
            const SizedBox(width: 4),
            Text(modeLabel),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedModeControls({
    required RecitationSessionState state,
    required bool blocked,
  }) {
    return switch (_mode) {
      _GuidedRecitationMode.simulated => _buildSimulationControls(
        state: state,
        blocked: blocked,
      ),
      _GuidedRecitationMode.recording => _buildRecordingControls(),
    };
  }

  Widget _buildRecordingControls() {
    final audio = _audioController;
    final analysisBusy = _analysisController.isBusy;
    final status = audio.captureStatus;
    final active = audio.isRecordingActive;
    final recording = status == AudioCaptureStatus.recording;
    final paused = status == AudioCaptureStatus.paused;
    final recovery = active && status == AudioCaptureStatus.error;
    final playback = audio.playback.status;
    final clip = audio.clip;
    final playbackDuration = audio.playback.duration > Duration.zero
        ? audio.playback.duration
        : clip?.duration ?? Duration.zero;
    final playbackPosition = audio.playback.position.inMilliseconds.clamp(
      0,
      playbackDuration.inMilliseconds,
    );

    return Card(
      key: const ValueKey('recording-panel'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Microphone access is requested only after you choose Start '
              'recording. Saved audio stays on this device until deleted. '
              'Recognition runs after recording; transcript comparison does '
              'not advance or mark individual words as correct.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            if (!audio.isSupported)
              const Text(
                'Recording is available in supported native mobile builds. '
                'Recording and analysis are unavailable on this platform.',
                key: ValueKey('audio-unsupported'),
              ),
            if (recording || recovery)
              Semantics(
                liveRegion: true,
                label:
                    'Recording in progress, ${_formatDuration(audio.recordingDuration)}',
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      recovery
                          ? 'Recording state unclear · '
                                '${_formatDuration(audio.recordingDuration)}'
                          : 'Recording · '
                                '${_formatDuration(audio.recordingDuration)}',
                      key: const ValueKey('audio-recording-duration'),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              )
            else
              Text(
                _captureStatusText(status, hasClip: clip != null),
                key: const ValueKey('audio-capture-status'),
                textAlign: TextAlign.center,
              ),
            if (playback == AudioPlaybackStatus.playing ||
                playback == AudioPlaybackStatus.paused ||
                playback == AudioPlaybackStatus.completed)
              Text(
                switch (playback) {
                  AudioPlaybackStatus.playing => 'Playing recording',
                  AudioPlaybackStatus.paused => 'Playback paused',
                  AudioPlaybackStatus.completed => 'Playback completed',
                  _ => '',
                },
                key: const ValueKey('audio-playback-status'),
                textAlign: TextAlign.center,
              ),
            if (paused)
              Text(
                'Recording paused · ${_formatDuration(audio.recordingDuration)}',
                key: const ValueKey('audio-recording-duration'),
                textAlign: TextAlign.center,
              ),
            if (audio.errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  audio.errorMessage!,
                  key: const ValueKey('audio-error'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (status == AudioCaptureStatus.permanentlyDenied)
              TextButton.icon(
                key: const ValueKey('audio-open-settings'),
                onPressed: audio.isBusy
                    ? null
                    : () => _runAudioAction(() async {
                        await audio.openMicrophoneSettings();
                      }),
                icon: const Icon(Icons.settings),
                label: const Text('Open app settings'),
              ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!active)
                  FilledButton.icon(
                    key: const ValueKey('audio-start-recording'),
                    onPressed: audio.canStartRecording && !analysisBusy
                        ? () => _runAudioAction(audio.startRecording)
                        : null,
                    icon: const Icon(Icons.mic),
                    label: const Text('Start recording'),
                  ),
                if (recording)
                  OutlinedButton.icon(
                    key: const ValueKey('audio-pause-recording'),
                    onPressed: audio.isBusy
                        ? null
                        : () => _runAudioAction(audio.pauseRecording),
                    icon: const Icon(Icons.pause),
                    label: const Text('Pause recording'),
                  ),
                if (paused)
                  OutlinedButton.icon(
                    key: const ValueKey('audio-resume-recording'),
                    onPressed: audio.isBusy
                        ? null
                        : () => _runAudioAction(audio.resumeRecording),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Resume recording'),
                  ),
                if (recording || paused || recovery)
                  OutlinedButton.icon(
                    key: const ValueKey('audio-stop-recording'),
                    onPressed: audio.isBusy
                        ? null
                        : () => _runAudioAction(audio.stopRecording),
                    icon: const Icon(Icons.stop),
                    label: const Text('Stop recording'),
                  ),
                if (recording || paused || recovery)
                  TextButton(
                    key: const ValueKey('audio-cancel-recording'),
                    onPressed: audio.isBusy
                        ? null
                        : () => _runAudioAction(audio.cancelRecording),
                    child: const Text('Cancel take'),
                  ),
                if (clip != null && !active)
                  OutlinedButton.icon(
                    key: const ValueKey('audio-play-recording'),
                    onPressed: !audio.canPlay
                        ? null
                        : () => _runAudioAction(
                            playback == AudioPlaybackStatus.paused
                                ? audio.resumePlayback
                                : audio.playRecording,
                          ),
                    icon: Icon(
                      playback == AudioPlaybackStatus.paused
                          ? Icons.play_arrow
                          : Icons.replay,
                    ),
                    label: Text(
                      playback == AudioPlaybackStatus.paused
                          ? 'Resume playback'
                          : 'Play recording',
                    ),
                  ),
                if (playback == AudioPlaybackStatus.playing)
                  OutlinedButton.icon(
                    key: const ValueKey('audio-pause-playback'),
                    onPressed: audio.isBusy
                        ? null
                        : () => _runAudioAction(audio.pausePlayback),
                    icon: const Icon(Icons.pause),
                    label: const Text('Pause playback'),
                  ),
                if (playback != AudioPlaybackStatus.idle &&
                    playback != AudioPlaybackStatus.error)
                  TextButton.icon(
                    key: const ValueKey('audio-stop-playback'),
                    onPressed: audio.isBusy
                        ? null
                        : () => _runAudioAction(audio.stopPlayback),
                    icon: const Icon(Icons.stop),
                    label: const Text('Stop playback'),
                  ),
                if (clip != null)
                  TextButton.icon(
                    key: const ValueKey('audio-discard-recording'),
                    onPressed: audio.isBusy
                        ? null
                        : () => _confirmDeleteCurrentRecording(audio),
                    icon: const Icon(Icons.delete_outline),
                    label: Text(
                      audio.hasUnsavedRecording
                          ? 'Discard unsaved take'
                          : 'Delete selected recording',
                    ),
                  ),
                if (audio.hasUnsavedRecording)
                  FilledButton.icon(
                    key: const ValueKey('audio-save-recording'),
                    onPressed: audio.isBusy
                        ? null
                        : () => _runAudioAction(audio.saveCurrentRecording),
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Save recording'),
                  ),
              ],
            ),
            if (clip != null && playbackDuration > Duration.zero) ...[
              Slider(
                key: const ValueKey('audio-playback-progress'),
                value: math.min(
                  _pendingSeekPosition ?? playbackPosition.toDouble(),
                  playbackDuration.inMilliseconds.toDouble(),
                ),
                max: playbackDuration.inMilliseconds.toDouble(),
                onChanged: audio.isBusy || active || analysisBusy
                    ? null
                    : (value) {
                        setState(() => _pendingSeekPosition = value);
                      },
                onChangeEnd: audio.isBusy || active || analysisBusy
                    ? null
                    : (value) {
                        setState(() => _pendingSeekPosition = null);
                        unawaited(
                          _runAudioAction(
                            () => audio.seekPlayback(
                              Duration(milliseconds: value.round()),
                            ),
                          ),
                        );
                      },
              ),
              Text(
                '${_formatDuration(audio.playback.position)} / '
                '${_formatDuration(playbackDuration)}',
                key: const ValueKey('audio-playback-time'),
                textAlign: TextAlign.center,
              ),
            ],
            const Divider(height: 24),
            _buildRecordingHistory(audio),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('open-recognition-evaluation'),
              onPressed: audio.isBusy || audio.isHistoryLoading
                  ? null
                  : () => _openEvaluationScreen(audio),
              icon: const Icon(Icons.analytics_outlined),
              label: const Text('Open recognition evaluation'),
            ),
            if (audio.selectedRecording != null) ...[
              const Divider(height: 24),
              _buildAnalysisPanel(audio.selectedRecording!),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAnalysisPanel(SessionRecording recording) {
    final controller = _analysisController;
    final engine = _speechRecognitionProvider.descriptor;
    final available = recording.status == SavedRecordingStatus.available;
    final supportsPassage = widget.passage.surah.number == 1;
    final isCurrentResult = controller.recordingId == recording.recordingId;
    final status = isCurrentResult
        ? controller.status
        : RecitationAnalysisStatus.idle;
    final comparison = isCurrentResult ? controller.comparison : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Speech recognition · ${engine.name} · ${engine.version}',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        const Text(
          'Recognition results may be wrong. Differences describe only the '
          'model transcript, not pronunciation or Tajweed.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        if (!supportsPassage)
          const Text(
            'Recognition is currently limited to Al-Fatiha.',
            textAlign: TextAlign.center,
          )
        else
          FilledButton.icon(
            key: const ValueKey('analyze-recitation'),
            onPressed: !available || controller.isBusy
                ? null
                : () => _analyzeRecording(recording),
            icon: const Icon(Icons.graphic_eq),
            label: const Text('Analyze Recitation'),
          ),
        if (status == RecitationAnalysisStatus.preparingModel)
          const LinearProgressIndicator(),
        if (status == RecitationAnalysisStatus.downloadingModel ||
            status == RecitationAnalysisStatus.loadingModel ||
            status == RecitationAnalysisStatus.transcribing) ...[
          const SizedBox(height: 8),
          Text(
            switch (status) {
              RecitationAnalysisStatus.downloadingModel =>
                'Downloading speech model · ${controller.progress ?? 0}%',
              RecitationAnalysisStatus.loadingModel =>
                'Loading speech model · ${controller.progress ?? 0}%',
              RecitationAnalysisStatus.transcribing => 'Analyzing recording…',
              _ => '',
            },
            key: const ValueKey('recognition-progress'),
            textAlign: TextAlign.center,
          ),
          if (controller.progress != null)
            LinearProgressIndicator(value: controller.progress! / 100),
          if (controller.progress == null) const LinearProgressIndicator(),
        ],
        if (status == RecitationAnalysisStatus.noSpeech)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'No speech transcript was produced. This is not a judgment '
              'about the recitation.',
              key: ValueKey('recognition-no-speech'),
              textAlign: TextAlign.center,
            ),
          ),
        if (status == RecitationAnalysisStatus.failed &&
            controller.errorMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              controller.errorMessage!,
              key: const ValueKey('recognition-error'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (status == RecitationAnalysisStatus.completed &&
            comparison != null) ...[
          const SizedBox(height: 12),
          const Text(
            'Recognized transcript · raw model output',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          Directionality(
            textDirection: TextDirection.rtl,
            child: SelectableText(
              comparison.rawTranscript,
              key: const ValueKey('recognition-transcript'),
              textAlign: TextAlign.right,
            ),
          ),
          Text(
            'Detected language: ${controller.detectedLanguage ?? 'not reported'}'
            ' · Word confidence: unavailable',
            key: const ValueKey('recognition-confidence-unavailable'),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          const Text(
            'Word comparison · ASR output only',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          for (var index = 0; index < comparison.words.length; index++)
            _buildTranscriptWord(comparison.words[index], index),
        ],
      ],
    );
  }

  Widget _buildTranscriptWord(TranscriptWordComparison word, int index) {
    final status = switch (word.status) {
      TranscriptWordStatus.matched => 'Matched (recognition output)',
      TranscriptWordStatus.orthographicMatch =>
        'Matched after orthographic normalization',
      TranscriptWordStatus.different => 'Different recognized word',
      TranscriptWordStatus.missing => 'Missing from transcript',
      TranscriptWordStatus.extra => 'Extra in transcript',
    };
    final color = switch (word.status) {
      TranscriptWordStatus.matched => Theme.of(context).colorScheme.primary,
      TranscriptWordStatus.orthographicMatch => Theme.of(
        context,
      ).colorScheme.secondary,
      TranscriptWordStatus.different ||
      TranscriptWordStatus.missing ||
      TranscriptWordStatus.extra => Theme.of(context).colorScheme.error,
    };
    return ListTile(
      key: ValueKey('recognition-word-$index'),
      dense: true,
      title: Text(
        '${word.canonicalWord ?? '—'}  →  ${word.recognizedWord ?? '—'}',
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      ),
      subtitle: Text(
        status,
        textAlign: TextAlign.center,
        style: TextStyle(color: color),
      ),
    );
  }

  Future<void> _analyzeRecording(SessionRecording recording) async {
    if (!_modelDownloadConfirmed) {
      final engine = _speechRecognitionProvider.descriptor;
      final sizeInBytes = engine.modelDownloadSizeInBytes;
      final sizeText = sizeInBytes == null
          ? 'Model download size is not reported by this provider.'
          : 'About ${(sizeInBytes / (1024 * 1024)).toStringAsFixed(1)} MiB '
                'of model files will be downloaded on first use.';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Prepare ${engine.name}?'),
          content: Text(
            '$sizeText The model is cached on this device. Your recording is '
            'processed locally and is never uploaded.',
          ),
          actions: [
            TextButton(
              key: const ValueKey('cancel-model-download'),
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Not now'),
            ),
            FilledButton(
              key: const ValueKey('confirm-model-download'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      _modelDownloadConfirmed = true;
    }
    await _analysisController.analyze(recording);
  }

  Future<void> _openEvaluationScreen(RecitationAudioController audio) async {
    final providers =
        widget.evaluationProviders ??
        [
          _speechRecognitionProvider,
          if (_speechRecognitionProvider.descriptor.id != 'whisper-base-q5_1')
            OfflineWhisperSpeechRecognitionProvider(),
        ];
    if (providers.isEmpty) {
      throw StateError('At least one recognition engine must be available.');
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => RecitationEvaluationScreen(
          passage: widget.passage,
          recordings: audio.recordings,
          provider: providers.first,
          additionalProviders: providers.skip(1).toList(growable: false),
          historyRepository: widget.evaluationHistoryRepository,
        ),
      ),
    );
  }

  Widget _buildRecordingHistory(RecitationAudioController audio) {
    final session = audio.recordingSession;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Saved recordings · ${session.surahNameArabic} · '
          'Ayahs ${session.startAyah}–${session.endAyah}',
          key: const ValueKey('recording-history-heading'),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        Text(
          'Each stopped take is saved as a separate local attempt. '
          'Starting another recording does not overwrite previous attempts.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (audio.isHistoryLoading)
          const Padding(
            padding: EdgeInsets.all(12),
            child: LinearProgressIndicator(),
          )
        else if (audio.historyErrorMessage != null)
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  audio.historyErrorMessage!,
                  key: const ValueKey('recording-history-error'),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
              TextButton.icon(
                onPressed: audio.isBusy
                    ? null
                    : () => _runAudioAction(audio.reloadHistory),
                icon: const Icon(Icons.refresh),
                label: const Text('Retry history'),
              ),
            ],
          )
        else if (audio.recordings.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No saved attempts for this passage yet.',
              textAlign: TextAlign.center,
              key: ValueKey('recording-history-empty'),
            ),
          )
        else
          for (var index = 0; index < audio.recordings.length; index++)
            _buildRecordingHistoryItem(
              audio,
              audio.recordings[index],
              attemptNumber: audio.recordings.length - index,
            ),
      ],
    );
  }

  Widget _buildRecordingHistoryItem(
    RecitationAudioController audio,
    SessionRecording recording, {
    required int attemptNumber,
  }) {
    final recognitionBusy = _analysisController.isBusy;
    final available = recording.status == SavedRecordingStatus.available;
    final selected =
        audio.selectedRecording?.recordingId == recording.recordingId;
    return Card(
      key: ValueKey('recording-item-${recording.recordingId}'),
      child: ListTile(
        selected: selected,
        leading: Icon(
          available ? Icons.audiotrack : Icons.audio_file_outlined,
          color: available ? Theme.of(context).colorScheme.primary : null,
        ),
        title: Text(
          'Attempt $attemptNumber · ${_formatRecordingDate(recording.createdAt)}',
        ),
        subtitle: Text(
          '${_formatDuration(recording.duration)} · '
          '${recording.outcome == RecordingOutcome.interrupted ? 'Interrupted · ' : ''}'
          '${recording.status == SavedRecordingStatus.available ? 'Saved on this device' : 'File missing'}',
        ),
        onTap:
            !available ||
                audio.isBusy ||
                audio.isRecordingActive ||
                recognitionBusy
            ? null
            : () => _runAudioAction(
                () => audio.selectRecording(recording.recordingId),
              ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: ValueKey('recording-play-${recording.recordingId}'),
              tooltip: 'Play attempt $attemptNumber',
              onPressed:
                  !available ||
                      audio.isBusy ||
                      audio.isRecordingActive ||
                      recognitionBusy ||
                      audio.playback.status == AudioPlaybackStatus.playing
                  ? null
                  : () => _runAudioAction(
                      () => _playSavedRecording(audio, recording.recordingId),
                    ),
              icon: const Icon(Icons.play_arrow),
            ),
            IconButton(
              key: ValueKey('recording-delete-${recording.recordingId}'),
              tooltip: 'Delete attempt $attemptNumber',
              onPressed:
                  audio.isBusy || audio.isRecordingActive || recognitionBusy
                  ? null
                  : () => _confirmDeleteRecording(audio, recording.recordingId),
              icon: const Icon(Icons.delete_outline),
            ),
          ],
        ),
      ),
    );
  }

  String _formatRecordingDate(DateTime createdAt) {
    final local = createdAt.toLocal();
    return '${local.year}-${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _playSavedRecording(
    RecitationAudioController audio,
    String recordingId,
  ) async {
    await audio.selectRecording(recordingId);
    if (audio.selectedRecording?.recordingId == recordingId) {
      await audio.playRecording();
    }
  }

  Future<void> _confirmDeleteCurrentRecording(
    RecitationAudioController audio,
  ) async {
    if (audio.hasUnsavedRecording) {
      await audio.discardRecording();
      return;
    }
    final recordingId = audio.selectedRecording?.recordingId;
    if (recordingId == null) {
      await audio.discardRecording();
      return;
    }
    await _confirmDeleteRecording(audio, recordingId);
  }

  Future<void> _confirmDeleteRecording(
    RecitationAudioController audio,
    String recordingId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this recording?'),
        content: const Text(
          'The local audio file and its history entry will be permanently deleted.',
        ),
        actions: [
          TextButton(
            key: const ValueKey('cancel-delete-recording'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep recording'),
          ),
          FilledButton(
            key: const ValueKey('confirm-delete-recording'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await audio.deleteRecording(recordingId);
    }
  }

  String _captureStatusText(
    AudioCaptureStatus status, {
    required bool hasClip,
  }) {
    return switch (status) {
      AudioCaptureStatus.idle =>
        hasClip
            ? 'Recording ready · ${_formatDuration(_audioController.clip!.duration)}'
            : 'No recording yet.',
      AudioCaptureStatus.starting => 'Preparing microphone…',
      AudioCaptureStatus.recording => 'Recording.',
      AudioCaptureStatus.paused => 'Recording paused.',
      AudioCaptureStatus.stopping => 'Finishing recording…',
      AudioCaptureStatus.recorded =>
        'Recording stopped · ${_formatDuration(_audioController.clip!.duration)}',
      AudioCaptureStatus.permissionDenied =>
        'Microphone permission was denied. You can try again when ready.',
      AudioCaptureStatus.permanentlyDenied =>
        'Microphone permission is blocked. Open app settings to allow it.',
      AudioCaptureStatus.restricted =>
        'Microphone access is restricted on this device.',
      AudioCaptureStatus.error => 'Recording could not be completed.',
    };
  }

  String _formatDuration(Duration duration) {
    final minutes = duration.inMinutes.toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _runAudioAction(Future<void> Function() action) async {
    if (_analysisController.isBusy) return;
    await action();
  }

  Future<void> _closeAudioController(
    RecitationAudioController controller,
  ) async {
    try {
      await controller.close();
    } catch (error, stackTrace) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          context: ErrorDescription('while cleaning up recitation audio'),
        ),
      );
    }
  }

  void _onAudioControllerChanged() {
    final selectedId = _audioController.selectedRecording?.recordingId;
    if (_analysisController.recordingId != null &&
        _analysisController.recordingId != selectedId) {
      _analysisController.clear();
    }
    if (mounted) setState(() {});
  }

  void _onAnalysisControllerChanged() {
    if (mounted) setState(() {});
  }

  Widget _controlButton({
    required String key,
    required String label,
    required IconData icon,
    required bool enabled,
    required VoidCallback onPressed,
  }) {
    return OutlinedButton.icon(
      key: ValueKey(key),
      onPressed: enabled ? onPressed : null,
      icon: Icon(icon),
      label: Text(label),
    );
  }

  Widget _simulationButton({
    required String key,
    required String label,
    required bool enabled,
    required SimulatedRecognitionResult result,
  }) {
    return FilledButton.tonal(
      key: ValueKey(key),
      onPressed: enabled ? () => _simulate(result) : null,
      child: Text(label),
    );
  }

  void _mutate(void Function() operation) {
    if (_controller.isProcessing) return;
    try {
      setState(operation);
      _ensureExpectedAyahVisible();
    } on StateError {
      _showMessage('That action is no longer available.');
    }
  }

  Future<void> _simulate(SimulatedRecognitionResult result) async {
    if (_controller.isProcessing) return;
    setState(() {});
    try {
      await _controller.simulate(result);
    } on StateError catch (error) {
      if (mounted) _showMessage('Simulation unavailable: $error');
    } on Exception catch (error) {
      if (mounted) _showMessage('Simulation failed: $error');
    } finally {
      if (mounted) {
        setState(() {});
        _ensureExpectedAyahVisible();
      }
    }
  }

  void _ensureExpectedAyahVisible() {
    final position = _controller.session.position;
    if (position >= _controller.words.length) return;
    final ayahNumber = _controller.words[position].ayahNumber;
    final key = _ayahKeys[ayahNumber];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final targetContext = key?.currentContext;
      if (mounted && targetContext != null) {
        Scrollable.ensureVisible(
          targetContext,
          alignment: 0.4,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeInOut,
        );
      }
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

enum _GuidedRecitationMode { simulated, recording }

class _AyahMarker extends StatelessWidget {
  const _AyahMarker({required this.number});

  final int number;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFF9B875F)),
      ),
      child: Text(
        '$number',
        textDirection: TextDirection.ltr,
        style: Theme.of(context).textTheme.labelSmall,
      ),
    );
  }
}
