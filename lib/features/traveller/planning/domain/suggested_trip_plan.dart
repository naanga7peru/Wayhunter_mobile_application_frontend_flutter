import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/core/network/api_dto.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';

class SuggestedTripPlan {
  const SuggestedTripPlan._({
    required this.id,
    required this.information,
    required this.stopCount,
    required this.completedAtUtc,
  });

  final String id;
  final TripInformation information;
  final int stopCount;
  final DateTime completedAtUtc;

  factory SuggestedTripPlan.fromJson(Object? json) {
    if (json
        case {
          'tripPlanId': final String id,
          'tripName': final String name,
          'startDate': final String startDate,
          'endDate': final String endDate,
          'budgetLkr': final num budget,
          'vehicleType': final String vehicle,
          'headcount': final int headcount,
          'stopCount': final int stopCount,
          'completedAtUtc': final String completedAt,
        }
        when isApiGuid(id) &&
            name.trim().isNotEmpty &&
            vehicle.trim().isNotEmpty &&
            budget.isFinite &&
            budget >= 0 &&
            headcount > 0 &&
            stopCount >= 0) {
      final start = parseTripDate(startDate);
      final end = parseTripDate(endDate);
      if (start != null && end != null && !end.isBefore(start)) {
        return SuggestedTripPlan._(
          id: id,
          information: TripInformation(
            name: name,
            start: start,
            end: end,
            budget: budget,
            vehicle: vehicle,
            headcount: headcount,
          ),
          stopCount: stopCount,
          completedAtUtc: decodeApiUtc(completedAt),
        );
      }
    }
    throw const ApiException(ApiError.invalidResponse);
  }
}
