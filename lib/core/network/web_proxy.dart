import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Routes cross-origin Web requests and video streams through `/api/proxy` on Vercel.
class WebProxy {
  static const Set<String> _directCorsHosts = {
    'graphql.anilist.co',
    'api.aniskip.com',
    'api.jikan.moe',
    's4.anilist.co',
  };

  static bool get _canUseSameOriginProxy =>
      kIsWeb &&
      (Uri.base.scheme == 'http' || Uri.base.scheme == 'https') &&
      Uri.base.host.isNotEmpty;

  static bool shouldProxy(Uri uri) {
    if (!kIsWeb || !_canUseSameOriginProxy) return false;
    if (uri.host == Uri.base.host) return false;
    if (uri.host == 'localhost' || uri.host == '127.0.0.1') return false;
    if (_directCorsHosts.contains(uri.host.toLowerCase())) return false;
    return uri.scheme == 'http' || uri.scheme == 'https';
  }

  static Uri proxiedRequestUri(Uri target, {Map<String, String>? headers}) {
    if (!shouldProxy(target)) return target;
    final params = <String, String>{'url': target.toString()};
    if (headers != null && headers.isNotEmpty) {
      params['headers'] = jsonEncode(headers);
    }
    return Uri.base.replace(path: '/api/proxy', queryParameters: params);
  }

  static String proxiedVideoUrl(String url, {Map<String, String>? headers}) {
    if (!kIsWeb) return url;
    final parsed = Uri.tryParse(url);
    if (parsed == null || !shouldProxy(parsed)) return url;
    return proxiedRequestUri(parsed, headers: headers).toString();
  }
}
