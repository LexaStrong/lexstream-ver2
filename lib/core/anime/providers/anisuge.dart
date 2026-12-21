import 'dart:convert';

import 'package:html/parser.dart';
import 'package:lexstream/core/anime/providers/anikoto.dart';
import 'package:lexstream/core/anime/providers/models.dart';
import 'package:lexstream/core/app/logging.dart';
import 'package:lexstream/core/network/network.dart';

class AniSuge implements AnimeProvider {
  @override
  final String providerName = "AniSuge";

  static const String _baseUrl = "https://anisuge.tv";
  static const String _ajaxUrl = "$_baseUrl/ajax";

  static const Map<String, String> _headers = {
    "Referer": "$_baseUrl/",
    "X-Requested-With": "XMLHttpRequest",
  };

  @override
  Future<List<Map<String, String?>>> search(String query) async {
    final encoded = Uri.encodeQueryComponent(query.trim());
    final url = "$_ajaxUrl/anime/search?keyword=$encoded";
    final res = await get(
      Uri.parse(url),
      headers: _headers,
      cacheDuration: const Duration(minutes: 5),
    );

    final json = jsonDecode(res.body);
    final htmlString = json['result']?['html'];
    if (htmlString is! String || htmlString.isEmpty) {
      throw Exception("AniSuge: Failed to fetch search results.");
    }

    final doc = parse(htmlString);
    final items = doc.querySelectorAll("a.item");
    final results = <Map<String, String?>>[];

    for (final item in items) {
      final title = item.querySelector(".name")?.text.trim();
      final href = item.attributes['href']?.trim();
      final img = item.querySelector("img")?.attributes['src']?.trim();

      if (title != null && title.isNotEmpty && href != null && href.isNotEmpty) {
        results.add({
          'name': title,
          'alias': href,
          'imageUrl': img,
        });
      }
    }

    return results;
  }

  @override
  Future<List<Map<String, dynamic>>> getAnimeEpisodeLink(String aliasId, {bool dub = false}) async {
    final webRes = await get(
      Uri.parse(aliasId),
      headers: _headers,
      cacheDuration: const Duration(minutes: 5),
    );

    final doc = parse(webRes.body);
    final id = doc.querySelector("[data-id]")?.attributes['data-id']?.trim();
    if (id == null || id.isEmpty) {
      throw Exception("AniSuge: Could not find anime data-id.");
    }

    final episodeListRes = await get(
      Uri.parse("$_ajaxUrl/episode/list/$id?vrf="),
      headers: _headers,
      cacheDuration: const Duration(minutes: 5),
    );

    final episodeListJson = jsonDecode(episodeListRes.body);
    final episodeListHtml = episodeListJson['result'];
    if (episodeListHtml is! String || episodeListHtml.isEmpty) {
      throw Exception("AniSuge: Failed to fetch episode list.");
    }

    final episodeDoc = parse(episodeListHtml);
    final anchors = episodeDoc.querySelectorAll("div.range-wrap div.range a");
    final episodes = <Map<String, dynamic>>[];

    for (final a in anchors) {
      final episodeIds = a.attributes['data-ids']?.trim();
      final epNum = a.attributes['data-slug']?.trim() ??
          a.attributes['data-num']?.replaceAll(RegExp(r'[^0-9.]'), '').trim() ??
          a.text.trim();
      final title = a.attributes['title']?.trim();
      final dataMal = a.attributes['data-mal']?.trim();
      final dubAvailable = a.attributes['data-dub']?.trim() == '1';
      final isFiller = a.className.contains('filler');

      if (episodeIds != null && episodeIds.isNotEmpty && epNum.isNotEmpty) {
        episodes.add({
          'episodeLink': episodeIds,
          'episodeNumber': epNum,
          'episodeTitle': title,
          'thumbnail': null,
          'hasDub': dubAvailable,
          'isFiller': isFiller,
          'metadata': dataMal != null ? "$dataMal-$epNum" : null,
        });
      }
    }

    return episodes;
  }

  @override
  Future<void> getStreams(
    String episodeId,
    Function(List<VideoStream>, bool) update, {
    bool dub = false,
    String? metadata,
  }) async {
    final serverListRes = await get(
      Uri.parse("$_ajaxUrl/server/list?servers=$episodeId"),
      headers: _headers,
      cacheDuration: const Duration(hours: 1),
    );

    final serverListJson = jsonDecode(serverListRes.body);
    final serverListHtml = serverListJson['result'];
    if (serverListHtml is! String || serverListHtml.isEmpty) {
      throw Exception("AniSuge: Failed to fetch server list.");
    }

    final doc = parse(serverListHtml);
    final serverTypes = doc.querySelectorAll("div.server-type");
    final servers = <Map<String, String>>[];

    for (final type in serverTypes) {
      final isDub = type.attributes['data-type'] == 'dub';
      if (isDub != dub) continue;

      for (final node in type.querySelectorAll("div.server[data-link-id]")) {
        final linkId = node.attributes['data-link-id']?.trim();
        final name = node.text.trim();
        if (linkId != null && linkId.isNotEmpty) {
          servers.add({
            'srv_name': name.isEmpty ? 'AniSuge' : name,
            'link_id': linkId,
          });
        }
      }
    }

    for (final server in servers) {
      try {
        final serverRes = await get(
          Uri.parse("$_ajaxUrl/server?get=${server['link_id']}"),
          headers: _headers,
          cacheDuration: const Duration(hours: 1),
        );

        final serverJson = jsonDecode(serverRes.body);
        final embedUrl = serverJson['result']?['url']?.toString().trim();
        if (embedUrl == null || embedUrl.isEmpty) continue;

        final extracted = await Anikoto.extractStreams(
          embedUrl,
          server: server['srv_name'],
          isDub: dub,
          referer: _headers['Referer']!,
        );
        if (extracted.isNotEmpty) {
          update(extracted, false);
        }
      } catch (err) {
        Logs.app.log("[AniSuge] Server ${server['srv_name']} failed: $err");
      }
    }

    update([], true);
  }

  @override
  Future<void> getDownloadSources(
    String episodeUrl,
    Function(List<VideoStream>, bool) update, {
    bool dub = false,
    String? metadata,
  }) async {
    throw UnimplementedError();
  }
}
