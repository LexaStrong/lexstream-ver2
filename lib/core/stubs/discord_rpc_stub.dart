class DiscordNotRunningException implements Exception {}

class DiscordUser {
  final String username = '';
}

class DiscordReadyEvent {
  final DiscordUser user = DiscordUser();
}

class DiscordErrorEvent {
  final String message = '';
}

enum DiscordActivityType { watching, playing, listening, competing }

enum DiscordStatusDisplayType { name, state, details }

class DiscordAsset {
  DiscordAsset.fromUrl(String url);
  DiscordAsset.fromKey(String key);
}

class DiscordTimestamps {
  DiscordTimestamps({int? start, int? end});
}

class DiscordPresence {
  DiscordPresence({
    DiscordActivityType? type,
    String? details,
    DiscordStatusDisplayType? statusDisplayType,
    String? state,
    DiscordAsset? largeAsset,
    DiscordAsset? smallAsset,
    DiscordTimestamps? timestamps,
  });
}

class DiscordRPC {
  Future<void> initialize(String applicationId) async {}
  Stream<DiscordErrorEvent> get onError => const Stream.empty();
  Stream<DiscordReadyEvent> get onReady => const Stream.empty();
  Future<void> setPresence(DiscordPresence presence) async {}
  Future<void> clearPresence() async {}
  Future<void> dispose() async {}
}
