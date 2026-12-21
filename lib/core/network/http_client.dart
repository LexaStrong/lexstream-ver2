import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

export 'package:http/http.dart' hide Response, Client, get, post, put, patch, delete, head;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as pkg_http;
import 'package:lexstream/core/app/values.dart';
import 'package:lexstream/core/network/caching/cache_manager.dart';
import 'package:lexstream/core/network/caching/domain/cache_entry.dart';
import 'package:lexstream/core/network/http_response.dart';
import 'package:lexstream/core/network/web_proxy.dart';

class HTTP {
  HTTP._internal({CacheManager? cacheManager})
      : _client = kIsWeb ? null : HttpClient(),
        _webClient = kIsWeb ? pkg_http.Client() : null,
        _cache = cacheManager ?? CacheManager();

  static HTTP? _instance;

  factory HTTP({CacheManager? cacheManager}) {
    return _instance ??= HTTP._internal(cacheManager: cacheManager);
  }

  final HttpClient? _client;
  final pkg_http.Client? _webClient;
  final CacheManager? _cache;

  String _normalizeBody(String input) {
    return input.replaceAll(RegExp(r'(\s+|\\r|\\n|\\t)+'), ' ').trim();
  }

  String _buildKey(String url, Map<String, String>? query, Object? body) {
    final buffer = StringBuffer(url);

    if (query != null && query.isNotEmpty) {
      buffer.write('?');

      final keys = query.keys.toList()..sort();
      for (var i = 0; i < keys.length; i++) {
        if (i > 0) buffer.write('&');
        final key = keys[i];
        buffer
          ..write(key)
          ..write('=')
          ..write(query[key]);
      }
    }

    if (body != null) {
      buffer.write(query == null || query.isEmpty ? '?' : '&');
      buffer.write('body=');

      if (body is String) {
        buffer.write(_normalizeBody(body));
      } else {
        buffer.write(_normalizeBody(jsonEncode(body)));
      }
    }

    return buffer.toString();
  }

  Future<HttpResponse> _request(
    String method,
    Object urlInput, {
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
    Object? body,
    Duration? cacheDuration,
  }) async {
    final urlString = urlInput.toString();
    final shouldCache = _shouldCache(cacheDuration);
    final key = _buildKey(urlString, queryParameters, body);
    final uri = Uri.parse(urlString).replace(queryParameters: queryParameters);

    if (shouldCache && _cache != null && !_cache.cacheConfig.bypassCache && (method == 'GET' || method == 'POST')) {
      final cached = await _cache.get(key);
      if (cached != null) {
        final bodyStr = utf8.decode(cached.bodyBytes);
        return HttpResponse(
          200,
          bodyStr,
          bodyBytes: cached.bodyBytes,
          headers: {'content-type': 'application/json'},
          request: HttpRequestInfo(uri),
          cached: true,
        );
      }
    }

    if (kIsWeb) {
      final useProxy = WebProxy.shouldProxy(uri);
      final targetUri = useProxy ? WebProxy.proxiedRequestUri(uri, headers: headers) : uri;
      final webReq = pkg_http.Request(method, targetUri);
      if (!useProxy) {
        headers?.forEach((k, v) {
          final lower = k.toLowerCase();
          if (lower != 'user-agent' && lower != 'referer' && lower != 'origin') {
            webReq.headers[k] = v;
          }
        });
      } else {
        final contentType = headers?.entries
            .where((e) => e.key.toLowerCase() == 'content-type')
            .firstOrNull
            ?.value;
        if (contentType != null) {
          webReq.headers['content-type'] = contentType;
        }
      }

      if (body != null) {
        final contentTypeEntry = headers?.entries.where((e) => e.key.toLowerCase() == 'content-type').firstOrNull;
        final contentType = contentTypeEntry?.value.toLowerCase() ?? '';
        if (contentType.contains('application/x-www-form-urlencoded') && body is Map) {
          webReq.body = Uri(
            queryParameters: body.map((k, v) => MapEntry(k.toString(), v.toString())),
          ).query;
        } else {
          if (contentTypeEntry == null) {
            webReq.headers['content-type'] = 'application/json';
          }
          webReq.body = body is String ? body : jsonEncode(body);
        }
      }

      final streamedRes = await _webClient!.send(webReq).timeout(
            const Duration(seconds: 30),
            onTimeout: () => throw Exception('Request timeout'),
          );
      final bytes = await streamedRes.stream.toBytes();
      final resBody = utf8.decode(bytes, allowMalformed: true);
      final responseHeaders = <String, String>{
        for (final entry in streamedRes.headers.entries) entry.key.toLowerCase(): entry.value,
      };
      final response = HttpResponse(
        streamedRes.statusCode,
        resBody,
        bodyBytes: bytes,
        reasonPhrase: streamedRes.reasonPhrase,
        headers: responseHeaders,
        request: HttpRequestInfo(uri),
      );
      if (shouldCache &&
          _cache != null &&
          (method == 'GET' || method == 'POST') &&
          streamedRes.statusCode >= 200 &&
          streamedRes.statusCode < 300 &&
          resBody.trim().isNotEmpty) {
        await _cache.put(
          key,
          CacheEntry(
            key: key,
            bodyBytes: bytes,
            etag: responseHeaders['etag'],
            lastModified: responseHeaders['last-modified'],
            expiry: DateTime.now().add(cacheDuration!),
          ),
          cacheDuration,
        );
      }
      return response;
    }

    final req = await _client!.openUrl(method, uri);

    if (AppValues.defaultClientUserAgent.isNotEmpty &&
        !(headers?.keys.any((k) => k.toLowerCase() == 'user-agent') ?? false)) {
      req.headers.set(
        HttpHeaders.userAgentHeader,
        AppValues.defaultClientUserAgent,
      );
    }

    headers?.forEach(req.headers.set);

    if (body != null) {
      final contentTypeEntry = headers?.entries.where((e) => e.key.toLowerCase() == 'content-type').firstOrNull;
      final contentType = contentTypeEntry?.value.toLowerCase() ?? '';

      if (contentType.contains('application/x-www-form-urlencoded') && body is Map) {
        final queryStr = Uri(
          queryParameters: body.map(
            (k, v) => MapEntry(k.toString(), v.toString()),
          ),
        ).query;
        req.write(queryStr);
      } else {
        if (contentTypeEntry == null) {
          req.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
        }
        req.write(body is String ? body : jsonEncode(body));
      }
    }

    final res = await req.close().timeout(
          const Duration(seconds: 30),
          onTimeout: () => throw HttpException('Request timeout'),
        );

    final bytes = (await res.fold<BytesBuilder>(
      BytesBuilder(copy: false),
      (builder, chunk) => builder..add(chunk),
    ))
        .takeBytes();
    final resBody = utf8.decode(bytes, allowMalformed: true);

    final responseHeaders = <String, String>{};
    res.headers.forEach((name, values) {
      responseHeaders[name.toLowerCase()] = values.join(', ');
    });

    final response = HttpResponse(
      res.statusCode,
      resBody,
      bodyBytes: bytes,
      reasonPhrase: res.reasonPhrase,
      headers: responseHeaders,
      request: HttpRequestInfo(uri),
    );

    if (shouldCache &&
        _cache != null &&
        (method == 'GET' || method == 'POST') &&
        res.statusCode >= 200 &&
        res.statusCode < 300 &&
        resBody.trim().isNotEmpty) {
      await _cache.put(
        key,
        CacheEntry(
          key: key,
          bodyBytes: bytes,
          etag: res.headers.value(HttpHeaders.etagHeader),
          lastModified: res.headers.value(HttpHeaders.lastModifiedHeader),
          expiry: DateTime.now().add(cacheDuration!),
        ),
        cacheDuration,
      );
    }
    return response;
  }

  Future<HttpResponse> get(
    Object url, {
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
    Duration? cacheDuration = Duration.zero,
  }) {
    return _request(
      'GET',
      url,
      headers: headers,
      queryParameters: queryParameters,
      cacheDuration: cacheDuration,
    );
  }

  Future<HttpResponse> post(
    Object url, {
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
    Object? body,
    Duration? cacheDuration,
  }) {
    return _request(
      'POST',
      url,
      headers: headers,
      body: body,
      queryParameters: queryParameters,
      cacheDuration: cacheDuration,
    );
  }

  Future<HttpResponse> put(
    Object url, {
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
    Object? body,
  }) {
    return _request(
      'PUT',
      url,
      headers: headers,
      body: body,
      queryParameters: queryParameters,
    );
  }

  Future<HttpResponse> patch(
    Object url, {
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
    Object? body,
  }) {
    return _request(
      'PATCH',
      url,
      headers: headers,
      body: body,
      queryParameters: queryParameters,
    );
  }

  Future<HttpResponse> delete(
    Object url, {
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
  }) {
    return _request(
      'DELETE',
      url,
      headers: headers,
      queryParameters: queryParameters,
    );
  }

  Future<HttpResponse> head(
    Object url, {
    Map<String, String>? headers,
    Map<String, String>? queryParameters,
  }) {
    return _request(
      'HEAD',
      url,
      headers: headers,
      queryParameters: queryParameters,
    );
  }

  void close() {}

  bool _shouldCache(Duration? cacheDuration) {
    // Check the duration first: reading the config touches Hive, which isn't available in isolates
    if (cacheDuration == null || cacheDuration <= Duration.zero) return false;
    return _cache != null && _cache.cacheConfig.enableCaching;
  }
}

final httpClient = HTTP();

typedef Client = HTTP;

Future<HttpResponse> get(
  Object url, {
  Map<String, String>? headers,
  Map<String, String>? queryParameters,
  Duration? cacheDuration = Duration.zero,
}) =>
    httpClient.get(
      url,
      headers: headers,
      queryParameters: queryParameters,
      cacheDuration: cacheDuration,
    );

Future<HttpResponse> post(
  Object url, {
  Map<String, String>? headers,
  Map<String, String>? queryParameters,
  Object? body,
  Duration? cacheDuration,
}) =>
    httpClient.post(
      url,
      headers: headers,
      queryParameters: queryParameters,
      body: body,
      cacheDuration: cacheDuration,
    );

Future<HttpResponse> put(
  Object url, {
  Map<String, String>? headers,
  Map<String, String>? queryParameters,
  Object? body,
}) =>
    httpClient.put(
      url,
      headers: headers,
      queryParameters: queryParameters,
      body: body,
    );

Future<HttpResponse> patch(
  Object url, {
  Map<String, String>? headers,
  Map<String, String>? queryParameters,
  Object? body,
}) =>
    httpClient.patch(
      url,
      headers: headers,
      queryParameters: queryParameters,
      body: body,
    );

Future<HttpResponse> delete(
  Object url, {
  Map<String, String>? headers,
  Map<String, String>? queryParameters,
}) =>
    httpClient.delete(
      url,
      headers: headers,
      queryParameters: queryParameters,
    );

Future<HttpResponse> head(
  Object url, {
  Map<String, String>? headers,
  Map<String, String>? queryParameters,
}) =>
    httpClient.head(
      url,
      headers: headers,
      queryParameters: queryParameters,
    );
