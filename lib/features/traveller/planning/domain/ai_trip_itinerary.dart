import 'package:wayhunter_mobile/core/network/api_client.dart';
import 'package:wayhunter_mobile/features/traveller/planning/domain/trip_plan.dart';

class AiTripRequest {
  const AiTripRequest({
    required this.startLocation,
    required this.destination,
    required this.startDate,
    required this.endDate,
    required this.budgetLkr,
    required this.vehicleType,
    required this.headcount,
    this.preferences,
  });

  final String startLocation;
  final String destination;
  final DateTime startDate;
  final DateTime endDate;
  final num budgetLkr;
  final String vehicleType;
  final int headcount;
  final String? preferences;

  Map<String, Object> toJson() => {
    'startLocation': startLocation,
    'destination': destination,
    'startDate': tripDate(startDate),
    'endDate': tripDate(endDate),
    'budgetLkr': budgetLkr,
    'vehicleType': vehicleType,
    'headcount': headcount,
    'preferences': ?preferences,
  };
}

class AiTripItinerary {
  AiTripItinerary._(List<AiTripDay> days, this.estimatedTotalCostLkr)
    : days = List.unmodifiable(days);

  final List<AiTripDay> days;
  final num estimatedTotalCostLkr;

  factory AiTripItinerary.fromJson(Object? json, AiTripRequest request) {
    if (json case {
      'days': final List<Object?> days,
      'estimatedTotalCostLkr': final num total,
      'requiresUserReview': true,
    } when days.isNotEmpty && _validCost(total)) {
      final itinerary = <AiTripDay>[];
      final start = tripDate(request.startDate);
      final end = tripDate(request.endDate);
      for (final item in days) {
        final day = AiTripDay._fromJson(item);
        final date = tripDate(day.date);
        if (date.compareTo(start) < 0 ||
            date.compareTo(end) > 0 ||
            (itinerary.isNotEmpty && !day.date.isAfter(itinerary.last.date))) {
          throw _invalidItinerary;
        }
        itinerary.add(day);
      }
      return AiTripItinerary._(itinerary, total);
    }
    throw _invalidItinerary;
  }

  TripDraft toDraft(AiTripRequest request) => TripDraft(
    information: TripInformation(
      name: request.destination.length <= 200 ? request.destination : '',
      start: request.startDate,
      end: request.endDate,
      budget: request.budgetLkr,
      vehicle: request.vehicleType,
      headcount: request.headcount,
    ),
    stops: [
      for (final day in days)
        for (final stop in day.stops) TripStopDraft(stop.placeName),
    ],
  );
}

class AiTripDay {
  AiTripDay._(this.date, Iterable<AiTripStop> stops)
    : stops = List.unmodifiable(stops);

  final DateTime date;
  final List<AiTripStop> stops;

  factory AiTripDay._fromJson(Object? json) {
    if (json case {
      'date': final String date,
      'stops': final List<Object?> stops,
    } when stops.isNotEmpty) {
      if (parseTripDate(date) case final parsed?) {
        return AiTripDay._(parsed, stops.map(AiTripStop._fromJson));
      }
    }
    throw _invalidItinerary;
  }
}

class AiTripStop {
  const AiTripStop._(this.placeName, this.arrivalTime, this.estimatedCostLkr);

  final String placeName;
  final String? arrivalTime;
  final num estimatedCostLkr;

  factory AiTripStop._fromJson(Object? json) {
    if (json is! Map<String, Object?>) throw _invalidItinerary;
    if (json case {
      'placeName': final String name,
      'estimatedCostLkr': final num cost,
    }) {
      final placeId = json['providerPlaceId'];
      final time = json['arrivalTime'];
      if (name.trim().isNotEmpty &&
          _validCost(cost) &&
          (placeId == null || placeId is String) &&
          (time == null || time is String && _arrivalTime.hasMatch(time))) {
        // The provider ID has not been verified against Places by this contract.
        return AiTripStop._(name.trim(), time as String?, cost);
      }
    }
    throw _invalidItinerary;
  }

  static final _arrivalTime = RegExp(
    r'^(?:[01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9](?:\.[0-9]{1,7})?$',
  );
}

const _invalidItinerary = ApiException(ApiError.invalidResponse);

bool _validCost(num cost) => cost.isFinite && cost >= 0;
