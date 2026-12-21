import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:harvest/core/storage/hive_manager.dart';
import 'package:harvest/core/storage/storage_keys.dart';
import 'package:harvest/core/utils/utils.dart';

import 'ai_stream_service.dart';

/// 原生平台 AI 流式问答实现：dart:io HttpClient + SSE 块解析。
class AiStreamService {
  static HttpClient? _activeClient;

  /// 拉起 SSE 流式问答。取消订阅即断开连接，后端会同步取消生成。
  static Stream<AiStreamEvent> chat(String message, {String system = ''}) async* {
    HttpClient? client;
    try {
      client = HttpClient()
        ..autoUncompress = false
        ..connectionTimeout = const Duration(seconds: 15)
        ..idleTimeout = const Duration(seconds: 120);
      _activeClient = client;

      final baseUrl = HiveManager.get(StorageKeys.baseUrl);
      final request = await client.postUrl(Uri.parse('$baseUrl/api/ai/assistant/chat/stream'));

      final token = HiveManager.get(StorageKeys.accessToken);
      request.headers.set('Accept-Encoding', 'identity');
      request.headers.set('Content-Type', 'application/json');
      request.headers.set('Accept', 'text/event-stream');
      request.headers.set('Cache-Control', 'no-cache');
      if (token != null && token.toString().isNotEmpty) {
        request.headers.set('Authorization', 'Bearer $token');
      }

      final body = utf8.encode(jsonEncode({
        'message': message,
        if (system.trim().isNotEmpty) 'system': system.trim(),
      }));
      request.headers.set('Content-Length', body.length.toString());
      request.add(body);

      final response = await request.close();
      AppLogger.info('[AI-SSE] connected status=${response.statusCode}');
      if (response.statusCode != 200) {
        String detail = '';
        try {
          detail = await response.transform(utf8.decoder).join();
        } catch (_) {}
        String msg;
        try {
          final json = jsonDecode(detail);
          if (json is Map && json['msg'] is String && (json['msg'] as String).isNotEmpty) {
            msg = json['msg'] as String;
          } else {
            msg = '服务返回 HTTP ${response.statusCode}';
          }
        } catch (_) {
          msg = '服务返回 HTTP ${response.statusCode}';
        }
        // 连接级失败：交给上层降级到普通接口获取精确错误。
        throw Exception(msg);
      }

      String buffer = '';
      await for (final chunk in response) {
        buffer += utf8
            .decode(chunk, allowMalformed: true)
            .replaceAll('\r\n', '\n')
            .replaceAll('\r', '\n');
        final blocks = buffer.split('\n\n');
        buffer = blocks.removeLast();
        for (final block in blocks) {
          final event = parseAiStreamBlock(block);
          if (event != null) yield event;
        }
      }
      if (buffer.trim().isNotEmpty) {
        final event = parseAiStreamBlock(buffer);
        if (event != null) yield event;
      }
    } catch (e, trace) {
      AppLogger.error('[AI-SSE] stream error', e, trace);
      // 连接级失败向上抛出，由上层决定是否降级到普通接口。
      throw Exception('连接失败：$e');
    } finally {
      client?.close(force: true);
      if (_activeClient == client) _activeClient = null;
    }
  }

  /// 用户点击停止：强制断开当前连接。
  static void abort() {
    _activeClient?.close(force: true);
    _activeClient = null;
  }
}
