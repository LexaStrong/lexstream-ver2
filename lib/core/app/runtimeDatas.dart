import 'package:lexstream/core/data/models.dart';
import 'package:lexstream/core/database/anilist/types.dart';
import 'package:lexstream/ui/theme/types.dart';
// import 'package:flutter_dotenv/flutter_dotenv.dart';

//saved anilist data
UserModel? storedUserData;

//saved settings
SettingsModel? currentUserSettings;

//user prefs
UserPreferencesModel? userPreferences;

//saved theme
late LexStreamTheme appTheme;

late String animeOnsenToken;