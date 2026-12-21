import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:harvest/core/storage/hive_manager.dart';
import 'package:harvest/core/storage/storage_keys.dart';
import 'package:harvest/core/utils/utils.dart';
import 'package:web/web.dart' as web;

import 'ai_stream_service.dart';

/// Web 平台 AI 流式问答实现：fetch + ReadableStream 真流式读取。
class AiStreamService {
  static web.AbortController? _activeAbort;

  /// 拉起 SSE 流式问答。取消订阅停止渲染，[abort] 可断开连接。
  static Stream<AiStreamEvent> chat(String message, {String system = ''}) async* {
    final abort = web.AbortController();
    _activeAbort = abort;
    try {
      final baseUrl = HiveManager.get(StorageKeys.baseUrl) ?? '';
      final uri = '$baseUrl/api/ai/assistant/chat/stream';

      final token = HiveManager.get(StorageKeys.accessToken);
      final headers = web.Headers();
      headers.append('Accept', 'text/event-stream');
      headers.append('Cache-Control', 'no-cache');
      headers.append('Content-Type', 'application/json');
      if (token != null && token.toString().isNotEmpty) {
        headers.append('Authorization', 'Bearer $token');
      }

      final init = web.RequestInit(
        method: 'POST',
        headers: headers,
        body: jsonEncode({
          'message': message,
          if (system.trim().isNotEmpty) 'system': system.trim(),
        }).toJS,
      );
      init.signal = abort.signal;

      final response = await web.window.fetch(uri.toJS, init).toDart;
      AppLogger.info('[AI-SSE-web] connected status=${response.status}');
      if (!response.ok) {
        throw Exception('服务返回 HTTP ${response.status}');
      }

      final body = response.body;
      if (body == null) {
        throw Exception('响应无内容流');
      }

      final reader = body.getReader() as web.ReadableStreamDefaultReader;
      String buffer = '';

      while (true) {
        final result = await reader.read().toDart;
        if (result.done) break;

        final value = result.value;
        Uint8List chunk;
        if (value.isA<JSUint8Array>()) {
          chunk = (value as JSUint8Array).toDart;
        } else {
          chunk = Uint8List.fromList(utf8.encode((value.dartify() ?? '').toString()));
        }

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
      AppLogger.error('[AI-SSE-web] stream error', e, trace);
      throw Exception('连接失败：$e');
    } finally {
      if (_activeAbort == abort) _activeAbort = null;
    }
  }

  /// 用户点击停止：中断 fetch 连接。
  static void abort() {
    _activeAbort?.abort();
    _activeAbort = null;
  }
}
