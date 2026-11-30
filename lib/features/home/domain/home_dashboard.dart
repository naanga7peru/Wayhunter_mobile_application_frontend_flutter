import 'package:wayhunter_mobile/features/advertisements/data/home_advertisements_api.dart';
import 'package:wayhunter_mobile/features/wallet/domain/repositories/wallet_reader.dart';

typedef HomeProfileSummary = ({String userId, String displayName, String? bio});

typedef HomeTripSummary = ({
  String? id,
  String name,
  DateTime startDate,
  DateTime endDate,
  int stopCount,
});

typedef HomeGameSummary = ({
  String? id,
  String? title,
  String? description,
  int? durationMinutes,
  DateTime? expiresAt,
});

typedef HomePlaceSummary = ({
  String id,
  String name,
  String district,
  num latitude,
  num longitude,
});

class HomeDashboard {
  const HomeDashboard({
    required this.profile,
    required this.wallet,
    required this.trips,
    required this.games,
    required this.approvedPlaces,
    required this.homeBanners,
    required this.sponsoredPlaces,
  });

  final HomeProfileSummary profile;
  final LiveWalletBalance? wallet;
  final List<HomeTripSummary> trips;
  final List<HomeGameSummary> games;
  final List<HomePlaceSummary> approvedPlaces;
  final List<HomeAdvertisement> homeBanners;
  final List<HomeAdvertisement> sponsoredPlaces;
}
