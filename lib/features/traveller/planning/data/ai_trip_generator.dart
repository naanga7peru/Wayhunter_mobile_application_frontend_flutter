import 'dart:convert';

import 'package:wayhunter_mobile/core/auth/session_controller.dart';
import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/session_api.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/ai_trip_itinerary.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';

abstract interface class AiTripGenerationSource {
  bool get isPreview;

  Future<Object?> generate(AiTripRequest request);
}

class AiTripGenerator {
  const AiTripGenerator(this.source);

  final AiTripGenerationSource source;
  static const _maxRequestBytes = 16 * 1024;

  Future<AiTripItinerary> generate(AiTripRequest request) async {
    final start = tripDate(request.startDate);
    final end = tripDate(request.endDate);
    if (request.startLocation.trim().isEmpty ||
        request.destination.trim().isEmpty ||
        start == '0001-01-01' ||
        parseTripDate(start) == null ||
        parseTripDate(end) == null ||
        end.compareTo(start) < 0 ||
        !request.budgetLkr.isFinite ||
        request.budgetLkr < 0 ||
        request.vehicleType.trim().isEmpty ||
        request.headcount < 1 ||
        request.headcount > 2147483647) {
      throw const ApiException(ApiError.rejected, statusCode: 400);
    }
    if (utf8.encode(jsonEncode(request.toJson())).length > _maxRequestBytes) {
      throw const ApiException(ApiError.rejected, statusCode: 413);
    }
    return AiTripItinerary.fromJson(await source.generate(request), request);
  }
}

class PreviewAiTripGenerationSource implements AiTripGenerationSource {
  const PreviewAiTripGenerationSource();

  @override
  bool get isPreview => true;

  @override
  Future<Object?> generate(AiTripRequest request) async => {
    'days': [
      {
        'date': tripDate(request.startDate),
        'stops': [
          for (final name in {request.startLocation, request.destination})
            {'placeName': name, 'estimatedCostLkr': 0},
        ],
      },
    ],
    'estimatedTotalCostLkr': 0,
    'requiresUserReview': true,
  };
}

class HttpAiTripGenerationSource implements AiTripGenerationSource {
  const HttpAiTripGenerationSource(this._client, this._session);

  final ApiClient _client;
  final SessionController _session;

  @override
  bool get isPreview => false;

  @override
  Future<Object?> generate(AiTripRequest request) =>
      SessionApi(_client, _session).request(
        ApiMethod.post,
        const ['api', 'mobile', 'trip-plans', 'ai', 'generate'],
        body: request.toJson(),
        expectedSuccessStatus: 200,
        // Allow the backend's maximum 120-second provider timeout to finish.
        timeout: const Duration(seconds: 125),
      );
}
