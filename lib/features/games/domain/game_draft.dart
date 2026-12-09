class GameDraftInput {
  GameDraftInput({
    required this.title,
    this.description,
    required this.district,
    required this.durationMinutes,
    required Iterable<GameDraftStage> stages,
    this.latitude,
    this.longitude,
  }) : stages = List.unmodifiable(stages);

  static const titleLimit = 150;
  static const descriptionLimit = 2000;
  static const maxInt32 = 2147483647;

  final String title;
  final String? description;
  final String district;
  final int durationMinutes;
  final List<GameDraftStage> stages;
  final double? latitude;
  final double? longitude;

  static int? parseDuration(String value) {
    final text = value.trim();
    if (!RegExp(r'^[0-9]+$').hasMatch(text)) return null;
    final duration = int.tryParse(text);
    return duration != null && duration > 0 && duration <= maxInt32
        ? duration
        : null;
  }

  bool get isValid =>
      title.trim().isNotEmpty &&
      title.trim().length <= titleLimit &&
      (description?.trim().length ?? 0) <= descriptionLimit &&
      district.trim().isNotEmpty &&
      district.trim().length <= 100 &&
      durationMinutes > 0 &&
      durationMinutes <= maxInt32 &&
      stages.isNotEmpty &&
      ((latitude == null && longitude == null) ||
          (latitude != null &&
              longitude != null &&
              latitude!.isFinite &&
              longitude!.isFinite &&
              latitude!.abs() <= 90 &&
              longitude!.abs() <= 180)) &&
      stages.every((stage) => stage.isValid) &&
      stages.map((stage) => stage.stepNumber).toSet().length == stages.length;

  Map<String, Object> toJson() => {
    'title': title.trim(),
    'description': ?description?.trim(),
    'district': district.trim(),
    'durationMinutes': durationMinutes,
    'stages': [for (final stage in stages) stage.toJson()],
    'latitude': ?latitude,
    'longitude': ?longitude,
  };
}

class GameDraftStage {
  const GameDraftStage(this.stepNumber, {this.textHint, this.photoMediaId});

  static const textLimit = 2000;
  static const mediaIdLimit = 256;

  final int stepNumber;
  final String? textHint;
  final String? photoMediaId;

  bool get isValid {
    final textLength = textHint?.trim().length ?? 0;
    final mediaLength = photoMediaId?.trim().length ?? 0;
    return stepNumber > 0 &&
        stepNumber <= GameDraftInput.maxInt32 &&
        textLength <= textLimit &&
        mediaLength <= mediaIdLimit &&
        (textLength > 0 || mediaLength > 0);
  }

  Map<String, Object> toJson() => {
    'stepNumber': stepNumber,
    'textHint': ?textHint?.trim(),
    'photoMediaId': ?photoMediaId?.trim(),
  };
}

typedef ServerGameDraft = ({
  String id,
  String? title,
  String? description,
  String? district,
  double? latitude,
  double? longitude,
  int? durationMinutes,
  List<GameDraftStage> stages,
  String? revision,
});

typedef GameReviewReceipt = ({
  String gameId,
  String creatorUserId,
  String creatorNameSnapshot,
  String gameTitle,
  DateTime submittedAt,
});
