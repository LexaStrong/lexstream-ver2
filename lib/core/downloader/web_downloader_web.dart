import 'dart:js_interop';
import 'dart:typed_data';

import 'package:lexstream/core/network/http_client.dart' as http_client;
import 'package:lexstream/core/network/web_proxy.dart';
import 'package:lexstream/ui/models/snackBar.dart';
import 'package:web/web.dart' as web;

String _sanitizeFileName(String name) {
  return name.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '').trim();
}

void _triggerAnchorDownload(String href, String downloadName) {
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement;
  anchor.href = href;
  anchor.download = downloadName;
  anchor.style.display = 'none';
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
}

Future<void> downloadEpisodeOnWeb(
  String url,
  String fileName, {
  Map<String, String>? headers,
}) async {
  final safeName = _sanitizeFileName(fileName);
  final lowerUrl = url.toLowerCase();

  if (lowerUrl.contains('.m3u8')) {
    floatingSnackBar("Preparing $safeName.ts for download...");
    try {
      var playlistUri = Uri.parse(url);
      var res = await http_client.get(playlistUri, headers: headers);
      var lines = res.body.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();

      // If master playlist, pick the first/highest-bitrate variant
      if (lines.any((l) => l.startsWith('#EXT-X-STREAM-INF'))) {
        String? bestVariant;
        int bestBw = -1;
        for (int i = 0; i < lines.length - 1; i++) {
          if (lines[i].startsWith('#EXT-X-STREAM-INF')) {
            final bwMatch = RegExp(r'BANDWIDTH=(\d+)').firstMatch(lines[i]);
            final bw = int.tryParse(bwMatch?.group(1) ?? '') ?? 0;
            final next = lines[i + 1];
            if (!next.startsWith('#') && bw >= bestBw) {
              bestBw = bw;
              bestVariant = next;
            }
          }
        }
        if (bestVariant != null) {
          playlistUri = playlistUri.resolve(bestVariant);
          res = await http_client.get(playlistUri, headers: headers);
          lines = res.body.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
        }
      }

      final segmentUris = <Uri>[];
      for (final line in lines) {
        if (!line.startsWith('#')) {
          segmentUris.add(playlistUri.resolve(line));
        }
      }

      if (segmentUris.isEmpty) {
        floatingSnackBar("No downloadable video segments found.");
        return;
      }

      final builder = BytesBuilder(copy: false);
      const batchSize = 4;
      for (int i = 0; i < segmentUris.length; i += batchSize) {
        final end = (i + batchSize < segmentUris.length) ? i + batchSize : segmentUris.length;
        final batch = segmentUris.sublist(i, end);
        final responses = await Future.wait(
          batch.map((seg) => http_client.get(seg, headers: headers)),
        );
        for (final r in responses) {
          builder.add(r.bodyBytes);
        }
      }

      final bytes = builder.takeBytes();
      final blob = web.Blob(
        [bytes.toJS].toJS,
        web.BlobPropertyBag(type: 'video/mp2t'),
      );
      final objectUrl = web.URL.createObjectURL(blob);
      _triggerAnchorDownload(objectUrl, '$safeName.ts');
      Future.delayed(const Duration(minutes: 1), () => web.URL.revokeObjectURL(objectUrl));
      floatingSnackBar("Downloaded $safeName.ts");
      return;
    } catch (err) {
      floatingSnackBar("Download failed: $err");
      return;
    }
  }

  final parsed = Uri.tryParse(url);
  final path = parsed?.path.toLowerCase() ?? '';
  String ext = 'mp4';
  for (final candidate in ['mp4', 'mkv', 'webm', 'mov']) {
    if (path.endsWith('.$candidate')) {
      ext = candidate;
      break;
    }
  }

  final fullFileName = '$safeName.$ext';
  final downloadUrl = WebProxy.proxiedVideoUrl(
    url,
    headers: headers,
    filename: fullFileName,
  );
  _triggerAnchorDownload(downloadUrl, fullFileName);
  floatingSnackBar("Downloading $fullFileName");
}
