enum MicrophonePermissionDecision {
  granted,
  denied,
  permanentlyDenied,
  restricted,
}

enum AudioCaptureStatus {
  idle,
  starting,
  recording,
  paused,
  stopping,
  recorded,
  permissionDenied,
  permanentlyDenied,
  restricted,
  error,
}

enum AudioCaptureEventType { recording, paused, stopped, failed }

enum AudioPlaybackStatus { idle, playing, paused, completed, error }

class RecordedAudio {
  const RecordedAudio({
    required this.path,
    required this.duration,
    required this.sizeInBytes,
  });

  final String path;
  final Duration duration;
  final int sizeInBytes;
}

class AudioCaptureEvent {
  const AudioCaptureEvent({required this.type, this.clip, this.error});

  final AudioCaptureEventType type;
  final RecordedAudio? clip;
  final Object? error;
}

class AudioPlaybackSnapshot {
  const AudioPlaybackSnapshot({
    this.status = AudioPlaybackStatus.idle,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.error,
  });

  final AudioPlaybackStatus status;
  final Duration position;
  final Duration duration;
  final Object? error;
}
