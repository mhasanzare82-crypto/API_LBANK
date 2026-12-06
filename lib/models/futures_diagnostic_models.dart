enum DiagnosticStatus { pass, fail, blocked, skipped, warning }

class DiagnosticCheck {
  const DiagnosticCheck({
    required this.id,
    required this.name,
    required this.status,
    this.details = '',
  });

  final String id;
  final String name;
  final DiagnosticStatus status;
  final String details;
}

class DiagnosticStageResult {
  const DiagnosticStageResult({
    required this.stageId,
    required this.title,
    required this.status,
    required this.startedAt,
    required this.duration,
    this.summary = '',
    this.checks = const [],
    this.httpStatus,
    this.contentType,
    this.server,
    this.cfRay,
    this.requestUrl,
    this.responsePreview,
    this.errorCode,
  });

  final String stageId;
  final String title;
  final DiagnosticStatus status;
  final DateTime startedAt;
  final Duration duration;
  final String summary;
  final List<DiagnosticCheck> checks;
  final int? httpStatus;
  final String? contentType;
  final String? server;
  final String? cfRay;
  final String? requestUrl;
  final String? responsePreview;
  final String? errorCode;

  int get passed => checks.where((c) => c.status == DiagnosticStatus.pass).length;
  int get failed => checks.where((c) => c.status == DiagnosticStatus.fail).length;
}

class DiagnosticReport {
  const DiagnosticReport({required this.startedAt, required this.results});

  final DateTime startedAt;
  final List<DiagnosticStageResult> results;

  DiagnosticStageResult? get firstFailure {
    for (final result in results) {
      if (result.status == DiagnosticStatus.fail) return result;
    }
    return null;
  }

  bool get hasFailure => firstFailure != null;
}
