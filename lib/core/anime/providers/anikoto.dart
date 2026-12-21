import 'dart:convert';

import 'package:lexstream/core/anime/extractors/megaplayCrypto.dart';
import 'package:lexstream/core/anime/extractors/vidtube.dart';
import 'package:lexstream/core/anime/providers/models.dart';
import 'package:lexstream/core/app/logging.dart';
import 'package:html/parser.dart';
import 'package:lexstream/core/network/network.dart';

class Anikoto implements AnimeProvider {
  @override
  final String providerName = "Anikoto";

  //final _baseUrl = "https://anikototv.bz";
  final _ajaxUrl = "https://anikototv.bz/ajax";
  final _mapperUrl = "https://mapper.nekostream.site/";

  final _headers = {
    "Referer": "https://anikototv.bz/",
    "X-Requested-With": "XMLHttpRequest",
  };

  @override
  Future<List<Map<String, String?>>> search(String query) async {
    final encoded = Uri.encodeQueryComponent(query.trim());
    final url = "$_ajaxUrl/anime/search?keyword=$encoded";
    final sr = <Map<String, String?>>[];
    final res = await get(
      Uri.parse(url),
      headers: _headers,
      cacheDuration: const Duration(minutes: 5),
    );

    final json = jsonDecode(res.body);
    final htmlString = json['result']?['html'];

    if (htmlString == null) {
      throw Exception("Failed to fetch search results");
    }

    final html = parse(htmlString);

    final items = html.querySelector("div.scaff.items")?.children;

    if (items == null) {
      throw Exception("Failed to parse search results. No items found.");
    }

    for (final item in items) {
      final title = item.querySelector(".name.d-title")?.text.trim();
      final link = item.attributes['href'];
      final img = item.querySelector("img")?.attributes['src'];

      if (title != null && link != null) {
        sr.add({
          'name': title,
          'alias': link,
          'imageUrl': img,
        });
      }
    }

    return sr;
  }

  @override
  Future<List<Map<String, dynamic>>> getAnimeEpisodeLink(String aliasId, {bool dub = false}) async {
    final url = Uri.parse(aliasId);

    final webRes = await get(
      url,
      headers: _headers,
      cacheDuration: const Duration(minutes: 5),
    );

    final html = parse(webRes.body);
    final id = html.querySelector("div#watch-main")?.attributes['data-id']?.trim();

    if (id == null) {
      throw Exception("Failed to fetch anime episode link. No data-id found.");
    }

    final episodeListUrl = "$_ajaxUrl/episode/list/$id?vrf=";

    final episodeListRes = await get(
      Uri.parse(episodeListUrl),
      headers: _headers,
      cacheDuration: const Duration(minutes: 5),
    );

    final episodeListJson = jsonDecode(episodeListRes.body);
    final episodeListHtml = episodeListJson['result'];

    if (episodeListHtml == null) {
      throw Exception("Failed to fetch episode list. No HTML found.");
    }

    final episodeListDoc = parse(episodeListHtml);
    final episodeItems = episodeListDoc.querySelector("div.episodes")?.children;

    if (episodeItems == null) {
      throw Exception("Failed to parse episode list. No episodes found.");
    }

    final episodes = <Map<String, dynamic>>[];

    // atp its a list of ul, with each of max 100 entries
    for (final range in episodeItems) {
      for (final episode in range.children) {
        final title = episode.attributes['title']?.trim();
        final a = episode.querySelector("a");

        if (a == null) {
          continue;
        }

        final episodeId = a.attributes['data-ids']?.trim();
        final episodeLink = a.attributes['href'];
        final dataMal = a.attributes['data-mal']?.trim();
        final episodeNumber = a.attributes['data-num']?.trim();
        final dubAvailable = a.attributes['data-dub']?.trim() == '1';
        final isFiller = a.className.trim().contains('filler');

        if (episodeLink != null && episodeNumber != null) {
          episodes.add({
            'episodeLink': episodeId,
            'episodeNumber': episodeNumber,
            'episodeTitle': title,
            'thumbnail': null,
            'hasDub': dubAvailable,
            'isFiller': isFiller,
            'metadata': "$dataMal-$episodeNumber",
          });
        }
      }
    }

    return episodes;
  }

  @override
  Future<void> getStreams(String episodeId, Function(List<VideoStream>, bool) update,
      {bool dub = false, String? metadata}) async {
    // do this mf async-ly it should be giving a response till we got the other streams
    Future<Map<String, dynamic>>? kiwires;
    final splitMetadata = metadata?.split("-");
    if (splitMetadata != null && splitMetadata.length == 2) {
      final ep = int.tryParse(splitMetadata[1]) ?? 0;
      if (ep > 0) {
        kiwires = _getKiwiStreamId(splitMetadata[0], ep);
      }
    }

    final serverListUrl = "$_ajaxUrl/server/list?servers=$episodeId";

    final serverListRes = await get(
      Uri.parse(serverListUrl),
      headers: _headers,
      cacheDuration: const Duration(hours: 1),
    );

    final serverListJson = jsonDecode(serverListRes.body);
    final serverListHtml = serverListJson['result'];

    if (serverListHtml == null) {
      throw Exception("Failed to fetch server list. No HTML found.");
    }

    final serverListDoc = parse(serverListHtml);
    final groups = serverListDoc.querySelectorAll("div.servers");

    final servers = <Map<String, String?>>[];

    for (final group in groups) {
      final grpName = group.firstChild?.text?.trim();
      final types = group.querySelectorAll("div.type");

      for (final type in types) {
        // filter as per dub requirement
        final isDub = type.attributes['data-type'] == 'dub';

        if (isDub != dub) {
          continue;
        }

        final items = type.querySelector("ul")?.children;

        if (items == null) {
          continue;
        }

        for (final item in items) {
          final serverName = item.text.trim();
          final linkId = item.attributes['data-link-id']?.trim();

          servers.add({"srv_name": serverName, "link_id": linkId, "group_name": grpName});
        }

        // Do not let optional Kiwi mapper failure break Megaplay/Vidtube extraction.
        try {
          final kiwiresData = await kiwires;
          if (kiwiresData != null && kiwiresData.isNotEmpty) {
            servers.add({"srv_name": "Kiwi", "link_id": kiwiresData['sub']?['url']?.toString(), "group_name": "Kiwi"});
          }
        } catch (err) {
          Logs.app.log("[Anikoto] Kiwi mapper failed: $err");
        }
      }
    }

    final serverGetUrl = "$_ajaxUrl/server?get=";

    for (final server in servers) {
      final linkId = server['link_id'];
      if (linkId == null) {
        continue;
      }

      try {
        final serverRes = await get(
          Uri.parse("$serverGetUrl$linkId"),
          headers: _headers,
          cacheDuration: const Duration(hours: 1),
        );

        final serverJson = jsonDecode(serverRes.body);
        final streamUrl = serverJson['result']?['url']?.trim();

        if (streamUrl == null) {
          continue;
        }

        final extracted = await extractStreams(
          streamUrl,
          server: server['srv_name'],
          isDub: dub,
          referer: _headers['Referer']!,
        );
        if (extracted.isNotEmpty) {
          update(extracted, false);
        }
      } catch (err) {
        Logs.app.log("[Anikoto] Server ${server['srv_name']} failed: $err");
      }
    }

    update([], true);
  }

  static Future<List<VideoStream>> extractStreams(
    String streamUrl, {
    String quality = "multi-quality",
    String? server,
    bool isDub = false,
    String referer = "https://anikototv.bz/",
  }) async {
    final host = Uri.parse(streamUrl).host.toLowerCase().split(".").first;

    switch (host.toLowerCase()) {
      case "vidtube":
        return await VidtubeExtractor().extract(streamUrl, quality: quality, server: server);
      case "megaplay":
        return await extractMegaPlayStream(streamUrl, quality, server, isDub, referer: referer);
      // case "mewcdn":
      //   return Kwik().extract(streamUrl, quality: quality, server: server);
      default:
        {
          Logs.app.log("Couldnt find extractor for $host");
          return [];
        }
    }
  }

  static Future<List<VideoStream>> extractMegaPlayStream(
    String url,
    String quality,
    String? server,
    bool isDub, {
    String referer = "https://anikototv.bz/",
  }) async {
    final res = await get(
      Uri.parse(url),
      headers: {
        "Referer": referer,
        "X-Requested-With": "XMLHttpRequest",
      },
      cacheDuration: Duration(minutes: 30),
    );

    if (res.statusCode < 200 || res.statusCode >= 300) {
      return [];
    }

    final html = parse(res.body);
    final playerDiv = html.querySelector("#megaplay-player");

    if (playerDiv == null) {
      Logs.app.log("[Megaplay] Couldnt find player div");
      return [];
    }

    final mediaId = playerDiv.attributes['data-id'];

    if (mediaId == null) {
      Logs.app.log("[Megaplay] Couldnt find data-id");
      return [];
    }

    final pageUri = Uri.parse(url);
    Map<String, dynamic>? sourcesJson;
    String? streamUrl;
    for (final endpoint in ['getSources', 'getSourcesNew']) {
      try {
        final sourceUri = pageUri.resolve('/stream/$endpoint').replace(queryParameters: {
          'id': mediaId,
          if (pageUri.queryParameters['s'] != null) 's': pageUri.queryParameters['s']!,
        });
        final sourcesRes = await get(sourceUri,
            headers: {'X-Requested-With': 'XMLHttpRequest', 'Referer': url},
            cacheDuration: const Duration(minutes: 30));
        if (sourcesRes.statusCode < 200 || sourcesRes.statusCode >= 300) continue;
        final response = jsonDecode(sourcesRes.body) as Map<String, dynamic>;
        final file = MegaplayCrypto.sourceFile(response);
        if (file == null || file.isEmpty) continue;
        streamUrl = file;
        sourcesJson = response;
        break;
      } catch (error) {
        Logs.app.log('[Megaplay] Failed to extract $endpoint: $error');
      }
    }
    if (streamUrl == null || sourcesJson == null) {
      Logs.app.log('[Megaplay] No source file found.');
      return [];
    }

    final List<Map<String, dynamic>> subs = List.castFrom(sourcesJson['tracks'] ?? []);

    final engSub = subs.firstWhere(
      (it) => it['kind'] == "captions" && (it['label'] ?? "").toLowerCase() == "english",
      orElse: () {
        return subs.firstWhere((ite) => ite['kind'] == "captions" && ite['default'] == true, orElse: () => {});
      },
    );

    if (engSub.isEmpty) {
      print("No subs available");
    }

    final cleanedSubLink = (engSub['file'] as String?)?.replaceAll(r"\", "");

    const formats = {'srt', 'vtt', 'ass'};

    final uri = Uri.tryParse(cleanedSubLink ?? '');
    final fileName = uri != null && uri.pathSegments.isNotEmpty ? uri.pathSegments.last : null;
    final ext = fileName?.split('.').last.toLowerCase();

    final subtitleFormat = formats.contains(ext) ? ext : null;

    return [
      VideoStream(
        quality: quality,
        url: MegaplayCrypto.signUrl(streamUrl.replaceAll(r"\", "")),
        server: server ?? "Megaplay",
        backup: false,
        customHeaders: {
          'Referer': 'https://megaplay.buzz/',
          'Origin': 'https://megaplay.buzz',
        },
        subtitle: cleanedSubLink,
        dub: isDub,
        subtitleFormat: subtitleFormat ?? "vtt",
      )
    ];
  }

  Future<Map<String, dynamic>> _getKiwiStreamId(String malId, int ep) async {
    final mapperApiUrl = "$_mapperUrl/api/mal/$malId/$ep/${DateTime.now().millisecondsSinceEpoch ~/ 1000}";

    // remove the XMLHTTPRequest header if causing issues
    final mapperRes = await get(
      Uri.parse(mapperApiUrl),
      headers: _headers,
      cacheDuration: const Duration(hours: 1),
    );

    final mapperJson = jsonDecode(mapperRes.body);

    return Map.castFrom(mapperJson['Kiwi-Stream-'] ?? {});
  }

  @override
  Future<void> getDownloadSources(String episodeUrl, Function(List<VideoStream>, bool) update,
      {bool dub = false, String? metadata}) async {
    throw UnimplementedError();
  }
}
