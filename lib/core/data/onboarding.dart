import 'package:hive/hive.dart';
import 'package:lexstream/core/commons/enums/hiveEnums.dart';

class OnboardingAnime {
  final int id;
  final Map<String, String?> title;
  final String cover;
  final double? rating;

  const OnboardingAnime({
    required this.id,
    required this.title,
    required this.cover,
    this.rating,
  });

  String get displayTitle => title['english'] ?? title['romaji'] ?? title['native'] ?? 'Unknown';

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'cover': cover,
        'rating': rating,
      };

  factory OnboardingAnime.fromMap(Map<dynamic, dynamic> map) {
    final rawTitle = map['title'];
    final parsedTitle = <String, String?>{};
    if (rawTitle is Map) {
      rawTitle.forEach((k, v) {
        parsedTitle[k.toString()] = v?.toString();
      });
    }
    return OnboardingAnime(
      id: (map['id'] as num).toInt(),
      title: parsedTitle,
      cover: map['cover']?.toString() ?? '',
      rating: (map['rating'] as num?)?.toDouble(),
    );
  }
}

class OnboardingProfile {
  final bool completed;
  final String username;
  final List<String> favoriteGenres;
  final List<OnboardingAnime> topAnimes;

  const OnboardingProfile({
    required this.completed,
    required this.username,
    required this.favoriteGenres,
    required this.topAnimes,
  });

  Map<String, dynamic> toMap() => {
        'completed': completed,
        'username': username,
        'favoriteGenres': favoriteGenres,
        'topAnimes': topAnimes.map((e) => e.toMap()).toList(),
      };

  factory OnboardingProfile.fromMap(Map<dynamic, dynamic> map) {
    final rawGenres = map['favoriteGenres'];
    final rawAnimes = map['topAnimes'];
    return OnboardingProfile(
      completed: map['completed'] == true,
      username: map['username']?.toString() ?? '',
      favoriteGenres: rawGenres is List ? rawGenres.map((e) => e.toString()).toList() : const [],
      topAnimes: rawAnimes is List
          ? rawAnimes.whereType<Map>().map((e) => OnboardingAnime.fromMap(e)).toList()
          : const [],
    );
  }
}

OnboardingProfile? currentOnboardingProfile;

class OnboardingStore {
  static const String _key = 'onboarding_profile';
  static final String _boxName = HiveBox.lexstream.boxName;

  static Future<OnboardingProfile?> getProfile() async {
    final box = await Hive.openBox(_boxName);
    final raw = box.get(_key);
    await box.close();
    if (raw is Map) {
      final profile = OnboardingProfile.fromMap(raw);
      currentOnboardingProfile = profile;
      return profile;
    }
    return null;
  }

  static Future<void> saveProfile(OnboardingProfile profile) async {
    final box = await Hive.openBox(_boxName);
    await box.put(_key, profile.toMap());
    await box.close();
    currentOnboardingProfile = profile;
  }
}
