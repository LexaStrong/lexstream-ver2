import 'package:lexstream/ui/theme/amethyst.dart';
import 'package:lexstream/ui/theme/astral.dart';
import 'package:lexstream/ui/theme/cobaltBlue.dart';
import 'package:lexstream/ui/theme/coldPurple.dart';
import 'package:lexstream/ui/theme/hotPink.dart';
import 'package:lexstream/ui/theme/lime.dart';
import 'package:lexstream/ui/theme/neonRed.dart';
import 'package:lexstream/ui/theme/star.dart';
import 'package:lexstream/ui/theme/mocha.dart';
import 'package:lexstream/ui/theme/monochrome.dart';
import 'package:lexstream/ui/theme/neonGreen.dart';
import 'package:lexstream/ui/theme/sakura.dart';
import 'package:lexstream/ui/theme/types.dart';
import 'package:lexstream/ui/theme/cozyKoala.dart';
import 'package:material_ui/material_ui.dart';

/** List of available themes.
 *
The theme list in UI screen is generated from this list */
List<ThemeItem> availableThemes = [
  CobaltBlue(), // ids are in order 1 -> n (01 is default)
  Monochrome(),
  ColdPurple(),
  HotPink(),
  Amethyst(),
  Mocha(),
  Sakura(),
  NeonGreen(),
  Star(),
  NeonRed(),
  CozyKoala(),
  Astral(),
  LimeZest(),
];
// Represents a generic light theme (used only for its values)
LexStreamTheme lightModeValues = LexStreamTheme(
  textMainColor: Colors.black,
  textSubColor: Color.fromARGB(255, 61, 61, 61),
  backgroundColor: Colors.white,
  backgroundSubColor: Color.fromARGB(255, 179, 179, 179),
  modalSheetBackgroundColor: Colors.white,
  accentColor: Colors.black, // ignore this field
  onAccent: Colors.white,
);

// Represents a generic dark theme (used only for its values)
LexStreamTheme darkModeValues = LexStreamTheme(
  backgroundColor: Color.fromARGB(255, 24, 24, 24),
  backgroundSubColor: const Color.fromARGB(255, 36, 36, 36),
  textMainColor: Colors.white,
  textSubColor: Color.fromARGB(255, 180, 180, 180),
  modalSheetBackgroundColor: Color(0xff121212),
  accentColor: Colors.black, // ignore this field
  onAccent: Colors.white,
);
