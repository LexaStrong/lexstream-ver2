import 'package:lexstream/ui/theme/types.dart';
import 'package:flutter/material.dart';

/// Deep midnight slate and vibrant cobalt blue default theme.
class CobaltBlue implements ThemeItem {
  @override
  int get id => 01;

  @override
  String get name => "Cobalt Blue";

  @override
  bool get dev => false;

  @override
  LexStreamTheme get lightVariant => LexStreamTheme(
        accentColor: Color(0xff2563EB),
        backgroundColor: Color(0xffF8FAFC),
        backgroundSubColor: Color(0xffE2E8F0),
        textMainColor: Color(0xff0F172A),
        textSubColor: Color(0xff475569),
        modalSheetBackgroundColor: Color(0xffFFFFFF),
        onAccent: Color(0xffFFFFFF),
      );

  @override
  LexStreamTheme get theme => LexStreamTheme(
        accentColor: Color(0xff4DA3FF),
        backgroundColor: Color(0xff0B1120),
        backgroundSubColor: Color(0xff151E32),
        textMainColor: Color(0xffF1F5F9),
        textSubColor: Color(0xff94A3B8),
        modalSheetBackgroundColor: Color(0xff101829),
        onAccent: Color(0xff071324),
      );
}
