import 'dart:async';
import 'package:lexstream/core/anime/providers/models.dart';

/// Web stub for [ProviderPlugin]; external Eira JS plugins require native FFI.
class ProviderPlugin implements AnimeProvider {
  @override
  String get providerName => throw UnsupportedError('External plugins are not supported on Web');

  static Future<ProviderPlugin> load(String source) async {
    throw UnsupportedError('External plugins are not supported on Web');
  }

  void dispose() {}

  @override
  Future<List<Map<String, String?>>> search(String query) =>
      throw UnsupportedError('External plugins are not supported on Web');

  @override
  Future<List<Map<String, dynamic>>> getAnimeEpisodeLink(String aliasId, {bool dub = false}) =>
      throw UnsupportedError('External plugins are not supported on Web');

  @override
  Future<void> getStreams(
    String episodeId,
    void Function(List<VideoStream>, bool) update, {
    bool dub = false,
    String? metadata,
  }) =>
      throw UnsupportedError('External plugins are not supported on Web');

  @override
  Future<void> getDownloadSources(
    String episodeId,
    void Function(List<VideoStream>, bool) update, {
    bool dub = false,
    String? metadata,
  }) =>
      throw UnsupportedError('External plugins are not supported on Web');
}
