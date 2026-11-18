import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'audio_capture_service.dart';
import 'audio_models.dart';
import 'audio_playback_service.dart';
import 'recording_history.dart';

class RecitationAudioController extends ChangeNotifier
    with WidgetsBindingObserver {
  RecitationAudioController({
    required AudioCaptureService captureService,
    required AudioPlaybackService playbackService,
    required this.recordingSession,
    required this.isSupported,
    RecordingHistoryRepository? recordingHistory,
  }) : _captureService = captureService,
       _playbackService = playbackService,
       _recordingHistory =
           recordingHistory ?? createRecordingHistoryRepository() {
    _captureSubscription = _captureService.events.listen(_onCaptureEvent);
    _playbackSubscription = _playbackService.events.listen(_onPlaybackEvent);
    WidgetsBinding.instance.addObserver(this);
  }

  Future<void> _persistInterruptedRecording() async {
    final pendingSave = _saveTemporaryRecording(
      outcome: RecordingOutcome.interrupted,
    );
    _pendingSave = pendingSave;
    try {
      await pendingSave;
    } finally {
      if (identical(_pendingSave, pendingSave)) _pendingSave = null;
    }
  }

  factory RecitationAudioController.createPlatformDefault({
    required RecordingSessionReference recordingSession,
  }) {
    final platform = defaultTargetPlatform;
    final supported = !kIsWeb && platform == TargetPlatform.android;
    return RecitationAudioController(
      captureService: PlatformAudioCaptureService.createDefault(),
      playbackService: JustAudioPlaybackService(),
      recordingSession: recordingSession,
      isSupported: supported,
    );
  }

  final AudioCaptureService _captureService;
  final AudioPlaybackService _playbackService;
  final RecordingHistoryRepository _recordingHistory;
  final RecordingSessionReference recordingSession;
  final bool isSupported;

  StreamSubscription<AudioCaptureEvent>? _captureSubscription;
  StreamSubscription<AudioPlaybackSnapshot>? _playbackSubscription;
  Timer? _durationTimer;
  AudioCaptureStatus _captureStatus = AudioCaptureStatus.idle;
  AudioPlaybackSnapshot _playback = const AudioPlaybackSnapshot();
  RecordedAudio? _clip;
  SessionRecording? _selectedRecording;
  List<SessionRecording> _recordings = const [];
  Duration _recordingDuration = Duration.zero;
  String? _errorMessage;
  String? _historyErrorMessage;
  bool _isBusy = false;
  bool _isHistoryLoading = false;
  bool _clipIsTemporary = false;
  bool _closed = false;
  bool _lifecycleStopRequested = false;
  bool _lifecyclePausePlaybackRequested = false;
  Future<void>? _closeFuture;
  Future<void>? _historyLoadFuture;
  Future<void>? _pendingSave;
  Completer<void>? _busyCompleter;

  AudioCaptureStatus get captureStatus => _captureStatus;
  AudioPlaybackSnapshot get playback => _playback;
  RecordedAudio? get clip => _clip;
  SessionRecording? get selectedRecording => _selectedRecording;
  List<SessionRecording> get recordings => List.unmodifiable(_recordings);
  Duration get recordingDuration => _recordingDuration;
  String? get errorMessage => _errorMessage;
  String? get historyErrorMessage => _historyErrorMessage;
  bool get isBusy => _isBusy;
  bool get isHistoryLoading => _isHistoryLoading;
  bool get hasUnsavedRecording => _clipIsTemporary;
  bool get isClosed => _closed;

  bool get isRecordingActive =>
      _captureService.isActive ||
      _captureStatus == AudioCaptureStatus.starting ||
      _captureStatus == AudioCaptureStatus.recording ||
      _captureStatus == AudioCaptureStatus.paused ||
      _captureStatus == AudioCaptureStatus.stopping;

  bool get canStartRecording =>
      isSupported &&
      !_isBusy &&
      !_isHistoryLoading &&
      !isRecordingActive &&
      !_clipIsTemporary;

  bool get canPlay =>
      isSupported &&
      !_isBusy &&
      _clip != null &&
      !isRecordingActive &&
      _playback.status != AudioPlaybackStatus.playing;

  Future<void> loadHistory() => _historyLoadFuture ??= _loadHistory();

  Future<void> reloadHistory() async {
    if (_isBusy || _isHistoryLoading) return;
    _historyLoadFuture = null;
    await loadHistory();
  }

  Future<void> _loadHistory() async {
    _isHistoryLoading = true;
    _historyErrorMessage = null;
    _notify();
    try {
      final records = await _recordingHistory.listForPassage(recordingSession);
      if (!_closed) _recordings = List.unmodifiable(records);
    } catch (error) {
      if (!_closed) {
        _historyErrorMessage = 'Unable to load recording history: $error';
      }
    } finally {
      _isHistoryLoading = false;
      _historyLoadFuture = null;
      _notify();
    }
  }

  Future<void> startRecording() async {
    if (!isSupported) {
      _setError('Audio recording is available in the Android app only.');
      return;
    }
    if (!canStartRecording) return;

    _setBusy(true);
    _captureStatus = AudioCaptureStatus.starting;
    _errorMessage = null;
    _notify();
    try {
      if (_playback.status != AudioPlaybackStatus.idle) {
        await _playbackService.stop();
        _playback = const AudioPlaybackSnapshot();
      }

      final result = await _captureService.start();
      if (_closed) {
        if (result == MicrophonePermissionDecision.granted) {
          await _captureService.cancel();
        }
        return;
      }
      if (result == MicrophonePermissionDecision.granted) {
        _clip = null;
        _selectedRecording = null;
        _clipIsTemporary = false;
        _playback = const AudioPlaybackSnapshot();
      }
      switch (result) {
        case MicrophonePermissionDecision.granted:
          _captureStatus = AudioCaptureStatus.recording;
          _recordingDuration = Duration.zero;
          _startDurationTimer();
        case MicrophonePermissionDecision.denied:
          _captureStatus = AudioCaptureStatus.permissionDenied;
          _errorMessage =
              'Microphone permission was not granted. No recording started.';
        case MicrophonePermissionDecision.permanentlyDenied:
          _captureStatus = AudioCaptureStatus.permanentlyDenied;
          _errorMessage =
              'Microphone access is blocked. Open app settings to allow it.';
        case MicrophonePermissionDecision.restricted:
          _captureStatus = AudioCaptureStatus.restricted;
          _errorMessage =
              'Microphone access is restricted by this device or its policies.';
      }
    } catch (error) {
      _captureStatus = AudioCaptureStatus.error;
      _errorMessage = 'Unable to start recording: $error';
    } finally {
      _setBusy(false);
    }
  }

  Future<void> pauseRecording() async {
    if (_isBusy || _captureStatus != AudioCaptureStatus.recording) return;
    await _runCaptureAction(
      action: _captureService.pause,
      successStatus: AudioCaptureStatus.paused,
      failureMessage: 'Unable to pause recording',
    );
  }

  Future<void> resumeRecording() async {
    if (_isBusy || _captureStatus != AudioCaptureStatus.paused) return;
    await _runCaptureAction(
      action: _captureService.resume,
      successStatus: AudioCaptureStatus.recording,
      failureMessage: 'Unable to resume recording',
    );
  }

  Future<void> stopRecording({
    RecordingOutcome outcome = RecordingOutcome.completed,
  }) async {
    if (_isBusy ||
        (!isRecordingActive &&
            _captureStatus != AudioCaptureStatus.recording &&
            _captureStatus != AudioCaptureStatus.paused)) {
      return;
    }

    _setBusy(true);
    _captureStatus = AudioCaptureStatus.stopping;
    _notify();
    try {
      final clip = await _captureService.stop();
      _recordingDuration = clip?.duration ?? _captureService.elapsed;
      if (clip == null) {
        _captureStatus = _clip == null
            ? AudioCaptureStatus.idle
            : AudioCaptureStatus.recorded;
        _errorMessage =
            'No audio was captured. Record for a little longer and try again.';
      } else {
        _clip = clip;
        _clipIsTemporary = true;
        _captureStatus = AudioCaptureStatus.recorded;
        _errorMessage = null;
        await _saveTemporaryRecording(outcome: outcome);
      }
    } catch (error) {
      _captureStatus = AudioCaptureStatus.error;
      _errorMessage = 'Unable to stop recording: $error';
    } finally {
      _stopDurationTimer();
      _setBusy(false);
    }
  }

  Future<void> cancelRecording() async {
    if (_isBusy || !isRecordingActive) return;
    _setBusy(true);
    try {
      await _captureService.cancel();
      _captureStatus = _clip == null
          ? AudioCaptureStatus.idle
          : AudioCaptureStatus.recorded;
      _recordingDuration = Duration.zero;
      _errorMessage = null;
    } catch (error) {
      _captureStatus = AudioCaptureStatus.error;
      _errorMessage = 'Unable to discard recording: $error';
    } finally {
      _stopDurationTimer();
      _setBusy(false);
    }
  }

  Future<void> discardRecording() async {
    if (_isBusy || isRecordingActive) return;
    _setBusy(true);
    try {
      await _playbackService.stop();
      final clip = _clip;
      final selectedRecording = _selectedRecording;
      if (selectedRecording != null) {
        await _recordingHistory.delete(selectedRecording);
        _recordings = _recordings
            .where(
              (recording) =>
                  recording.recordingId != selectedRecording.recordingId,
            )
            .toList(growable: false);
      } else if (clip != null && _clipIsTemporary) {
        await _captureService.delete(clip);
      }
      _clip = null;
      _selectedRecording = null;
      _clipIsTemporary = false;
      _playback = const AudioPlaybackSnapshot();
      _captureStatus = AudioCaptureStatus.idle;
      _recordingDuration = Duration.zero;
      _errorMessage = null;
      _historyErrorMessage = null;
    } catch (error) {
      _errorMessage = 'Unable to discard audio: $error';
    } finally {
      _stopDurationTimer();
      _setBusy(false);
    }
  }

  Future<void> saveCurrentRecording() async {
    if (_isBusy || !_clipIsTemporary || _clip == null) return;
    _setBusy(true);
    try {
      await _saveTemporaryRecording();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> selectRecording(String recordingId) async {
    if (_isBusy || _isHistoryLoading || isRecordingActive) return;
    final recording = _findRecording(recordingId);
    if (recording == null) {
      _setError('That recording is no longer in this passage history.');
      return;
    }
    _setBusy(true);
    try {
      if (_playback.status != AudioPlaybackStatus.idle) {
        await _playbackService.stop();
      }
      if (!await _recordingHistory.fileExists(recording)) {
        final missing = recording.withStatus(SavedRecordingStatus.missing);
        _replaceRecording(missing);
        _selectedRecording = missing;
        _clip = null;
        _clipIsTemporary = false;
        _captureStatus = AudioCaptureStatus.idle;
        _recordingDuration = Duration.zero;
        _playback = const AudioPlaybackSnapshot();
        _setError('This recording file is missing from local storage.');
        return;
      }
      _selectedRecording = recording.withStatus(SavedRecordingStatus.available);
      _clip = RecordedAudio(
        path: recording.filePath,
        duration: recording.duration,
        sizeInBytes: recording.sizeInBytes,
      );
      _clipIsTemporary = false;
      _captureStatus = AudioCaptureStatus.recorded;
      _recordingDuration = recording.duration;
      _playback = const AudioPlaybackSnapshot();
      _errorMessage = null;
    } catch (error) {
      _setError('Unable to open recording: $error');
    } finally {
      _setBusy(false);
    }
  }

  Future<void> deleteRecording(String recordingId) async {
    if (_isBusy || _isHistoryLoading || isRecordingActive) return;
    final recording = _findRecording(recordingId);
    if (recording == null) {
      _setError('That recording is no longer in this passage history.');
      return;
    }
    _setBusy(true);
    try {
      if (_selectedRecording?.recordingId == recordingId) {
        await _playbackService.stop();
        _clip = null;
        _selectedRecording = null;
        _playback = const AudioPlaybackSnapshot();
        _captureStatus = AudioCaptureStatus.idle;
        _recordingDuration = Duration.zero;
      }
      await _recordingHistory.delete(recording);
      _recordings = _recordings
          .where((item) => item.recordingId != recordingId)
          .toList(growable: false);
      _errorMessage = null;
      _historyErrorMessage = null;
    } catch (error) {
      _setError('Unable to delete recording: $error');
    } finally {
      _setBusy(false);
    }
  }

  Future<bool> openMicrophoneSettings() async {
    if (!isSupported) return false;
    try {
      final opened = await _captureService.openSettings();
      if (!opened) _setError('Unable to open app settings.');
      return opened;
    } catch (error) {
      _setError('Unable to open app settings: $error');
      return false;
    }
  }

  Future<void> playRecording() async {
    if (!isSupported ||
        _isBusy ||
        isRecordingActive ||
        _clip == null ||
        _playback.status == AudioPlaybackStatus.playing) {
      return;
    }
    _setBusy(true);
    _errorMessage = null;
    _playback = AudioPlaybackSnapshot(
      status: AudioPlaybackStatus.playing,
      duration: _clip!.duration,
    );
    _notify();
    try {
      final selectedRecording = _selectedRecording;
      if (selectedRecording != null &&
          !await _recordingHistory.fileExists(selectedRecording)) {
        _replaceRecording(
          selectedRecording.withStatus(SavedRecordingStatus.missing),
        );
        throw StateError('The saved recording file is missing.');
      }
      await _playbackService.play(_clip!);
    } catch (error) {
      _playback = AudioPlaybackSnapshot(
        status: AudioPlaybackStatus.error,
        error: error,
      );
      _errorMessage = 'Unable to play recording: $error';
    } finally {
      _setBusy(false);
    }
  }

  Future<void> pausePlayback() async {
    if (_isBusy || _playback.status != AudioPlaybackStatus.playing) return;
    await _runPlaybackAction(
      action: _playbackService.pause,
      failureMessage: 'Unable to pause playback',
    );
  }

  Future<void> resumePlayback() async {
    if (_isBusy || _playback.status != AudioPlaybackStatus.paused) return;
    await _runPlaybackAction(
      action: _playbackService.resume,
      failureMessage: 'Unable to resume playback',
    );
  }

  Future<void> stopPlayback() async {
    if (_isBusy || _playback.status == AudioPlaybackStatus.idle) return;
    await _runPlaybackAction(
      action: _playbackService.stop,
      failureMessage: 'Unable to stop playback',
    );
    if (_playback.status != AudioPlaybackStatus.error) {
      _playback = const AudioPlaybackSnapshot();
      _notify();
    }
  }

  Future<void> seekPlayback(Duration position) async {
    if (_clip == null || _isBusy || isRecordingActive) return;
    final bounded = position < Duration.zero
        ? Duration.zero
        : position > _clip!.duration
        ? _clip!.duration
        : position;
    try {
      await _playbackService.seek(bounded);
    } catch (error) {
      _setError('Unable to seek playback: $error');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed ||
        state == AppLifecycleState.inactive ||
        _closed) {
      return;
    }
    if (_captureService.isActive ||
        _captureStatus == AudioCaptureStatus.starting ||
        _captureStatus == AudioCaptureStatus.recording ||
        _captureStatus == AudioCaptureStatus.paused) {
      unawaited(_stopForLifecycleChange());
    }
    if (_playback.status == AudioPlaybackStatus.playing ||
        (_isBusy && _playback.status == AudioPlaybackStatus.paused)) {
      if (_isBusy) {
        _lifecyclePausePlaybackRequested = true;
      } else {
        unawaited(pausePlayback());
      }
    }
  }

  Future<void> close() => _closeFuture ??= _closeResources();

  Future<void> _closeResources() async {
    _closed = true;
    final activeOperation = _busyCompleter?.future;
    if (activeOperation != null) await activeOperation;
    final pendingSave = _pendingSave;
    if (pendingSave != null) await pendingSave;
    WidgetsBinding.instance.removeObserver(this);
    _stopDurationTimer();

    Object? firstError;
    StackTrace? firstStackTrace;
    Future<void> attempt(Future<void> Function() operation) async {
      try {
        await operation();
      } catch (error, stackTrace) {
        firstError ??= error;
        firstStackTrace ??= stackTrace;
      }
    }

    await _captureSubscription?.cancel();
    await _playbackSubscription?.cancel();
    if (isRecordingActive) await attempt(_captureService.cancel);
    await attempt(_playbackService.stop);
    final clip = _clip;
    if (clip != null && _clipIsTemporary) {
      await attempt(() => _captureService.delete(clip));
    }
    await attempt(_captureService.dispose);
    await attempt(_playbackService.dispose);
    _clip = null;
    super.dispose();

    if (firstError != null) {
      Error.throwWithStackTrace(firstError!, firstStackTrace!);
    }
  }

  Future<void> _runCaptureAction({
    required Future<void> Function() action,
    required AudioCaptureStatus successStatus,
    required String failureMessage,
  }) async {
    _setBusy(true);
    try {
      await action();
      _captureStatus = successStatus;
      _errorMessage = null;
    } catch (error) {
      _errorMessage = '$failureMessage: $error';
    } finally {
      _setBusy(false);
    }
  }

  Future<void> _runPlaybackAction({
    required Future<void> Function() action,
    required String failureMessage,
  }) async {
    _setBusy(true);
    try {
      await action();
      _errorMessage = null;
    } catch (error) {
      _playback = AudioPlaybackSnapshot(
        status: AudioPlaybackStatus.error,
        position: _playback.position,
        duration: _playback.duration,
        error: error,
      );
      _errorMessage = '$failureMessage: $error';
    } finally {
      _setBusy(false);
    }
  }

  void _onCaptureEvent(AudioCaptureEvent event) {
    if (_closed) return;
    switch (event.type) {
      case AudioCaptureEventType.recording:
        _captureStatus = AudioCaptureStatus.recording;
      case AudioCaptureEventType.paused:
        _captureStatus = AudioCaptureStatus.paused;
      case AudioCaptureEventType.stopped:
        if (event.clip == null) {
          _captureStatus = _clip == null
              ? AudioCaptureStatus.error
              : AudioCaptureStatus.recorded;
          _errorMessage =
              'Recording stopped unexpectedly without a saved take.';
        } else {
          _clip = event.clip;
          _clipIsTemporary = true;
          _captureStatus = AudioCaptureStatus.recorded;
          _recordingDuration = event.clip!.duration;
          _errorMessage = 'Recording stopped unexpectedly.';
          unawaited(_persistInterruptedRecording());
        }
        _stopDurationTimer();
      case AudioCaptureEventType.failed:
        if (event.clip != null) {
          _clip = event.clip;
          _clipIsTemporary = true;
          _captureStatus = AudioCaptureStatus.recorded;
          _recordingDuration = event.clip!.duration;
          _errorMessage = 'Recording was interrupted: ${event.error}';
          unawaited(_persistInterruptedRecording());
        } else {
          _captureStatus = _clip == null
              ? AudioCaptureStatus.error
              : AudioCaptureStatus.recorded;
          _errorMessage = 'Recording was interrupted: ${event.error}';
        }
        _stopDurationTimer();
    }
    _notify();
  }

  void _onPlaybackEvent(AudioPlaybackSnapshot event) {
    if (_closed) return;
    _playback = event;
    if (event.status == AudioPlaybackStatus.error) {
      _errorMessage = 'Playback failed: ${event.error}';
    } else if (event.status == AudioPlaybackStatus.completed) {
      _errorMessage = null;
    }
    _notify();
  }

  Future<void> _stopForLifecycleChange() async {
    if (_isBusy) {
      _lifecycleStopRequested = true;
      return;
    }
    await stopRecording(outcome: RecordingOutcome.interrupted);
    if (_closed) return;
    if (_captureStatus == AudioCaptureStatus.recorded) {
      _errorMessage = 'Recording stopped because the app left the foreground.';
      _notify();
    }
  }

  void _startDurationTimer() {
    _stopDurationTimer();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_closed) return;
      _recordingDuration = _captureService.elapsed;
      _notify();
    });
  }

  void _stopDurationTimer() {
    _durationTimer?.cancel();
    _durationTimer = null;
  }

  void _setBusy(bool value) {
    _isBusy = value;
    if (value) {
      _busyCompleter ??= Completer<void>();
    } else {
      final completer = _busyCompleter;
      _busyCompleter = null;
      if (completer != null && !completer.isCompleted) completer.complete();
    }
    _notify();
    if (!value) scheduleMicrotask(_flushLifecycleRequests);
  }

  Future<void> _saveTemporaryRecording({
    RecordingOutcome outcome = RecordingOutcome.completed,
  }) async {
    final clip = _clip;
    if (clip == null || !_clipIsTemporary) return;

    late final SessionRecording saved;
    try {
      saved = await _recordingHistory.save(
        session: recordingSession,
        clip: clip,
        outcome: outcome,
      );
    } catch (error) {
      _captureStatus = AudioCaptureStatus.recorded;
      _errorMessage =
          '${outcome == RecordingOutcome.interrupted ? 'Interrupted recording' : 'Recording'} '
          'was captured but could not be saved: $error';
      _notify();
      return;
    }

    _recordings = List.unmodifiable([
      saved,
      ..._recordings.where(
        (recording) => recording.recordingId != saved.recordingId,
      ),
    ]);
    _selectedRecording = saved;
    _clip = RecordedAudio(
      path: saved.filePath,
      duration: saved.duration,
      sizeInBytes: saved.sizeInBytes,
    );
    _clipIsTemporary = false;
    _recordingDuration = saved.duration;
    _captureStatus = AudioCaptureStatus.recorded;
    _errorMessage = outcome == RecordingOutcome.interrupted
        ? 'Recording was interrupted and saved for review.'
        : null;
    _historyErrorMessage = null;
    _notify();

    try {
      await _captureService.delete(clip);
    } catch (error) {
      _errorMessage =
          'Recording was saved, but its temporary copy could not be removed: $error';
      _notify();
    }
  }

  SessionRecording? _findRecording(String recordingId) {
    for (final recording in _recordings) {
      if (recording.recordingId == recordingId) return recording;
    }
    return null;
  }

  void _replaceRecording(SessionRecording recording) {
    _recordings = List.unmodifiable(
      _recordings.map(
        (item) => item.recordingId == recording.recordingId ? recording : item,
      ),
    );
    if (_selectedRecording?.recordingId == recording.recordingId) {
      _selectedRecording = recording;
    }
    _notify();
  }

  void _flushLifecycleRequests() {
    if (_isBusy || _closed) return;
    if (_lifecycleStopRequested) {
      _lifecycleStopRequested = false;
      if (isRecordingActive) {
        unawaited(_stopForLifecycleChange());
        return;
      }
    }
    if (_lifecyclePausePlaybackRequested) {
      _lifecyclePausePlaybackRequested = false;
      if (_playback.status == AudioPlaybackStatus.playing) {
        unawaited(pausePlayback());
      }
    }
  }

  void _setError(String message) {
    _errorMessage = message;
    _notify();
  }

  void _notify() {
    if (!_closed) notifyListeners();
  }
}
