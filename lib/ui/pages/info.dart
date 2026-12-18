import 'package:lexstream/core/commons/platform_info.dart';
import 'dart:io';

import 'package:lexstream/ui/models/providers/infoProvider.dart';
import 'package:lexstream/ui/pages/info/infoDesktop.dart';
import 'package:lexstream/ui/pages/info/infoMobile.dart';
import 'package:flutter/material.dart';

import 'package:provider/provider.dart';

class Info extends StatelessWidget {
  final int id;
  final InfoView initialSection;
  const Info({required this.id, this.initialSection = InfoView.info});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => InfoProvider(id, initialSection: initialSection)..init(),
      builder: (context, child) {
        if (PlatformInfo.isWindows ||
            PlatformInfo.isLinux ||
            (PlatformInfo.isWeb && !PlatformInfo.isMobileLayout(context)))
          return InfoDesktop();
        else
          return InfoMobile();
      },
    );
  }
}
