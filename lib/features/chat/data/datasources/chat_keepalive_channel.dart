import 'package:flutter/services.dart';

/// AI 对话保活的 MethodChannel 封装：Dart 侧只负责借还，活体由原生前台服务持有。
///
/// invokeMethod 的异常一律吞掉并降级为失败结果——保活不可用不能影响对话本身。
class ChatKeepaliveChannel {
  const ChatKeepaliveChannel({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('aisupass/chat_keepalive');

  final MethodChannel _channel;

  /// 在请求发出前借用保活；失败时返回 reason，调用方不必特殊处理。
  Future<ChatKeepaliveResult> acquire() async {
    try {
      final Object? raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'acquire',
      );
      return ChatKeepaliveResult._from(raw);
    } on Object {
      // MethodChannel 未实现、原生抛错、平台不支持：都按「没保活」降级。
      return const ChatKeepaliveResult(success: false, reason: 'channel error');
    }
  }

  /// 流结束（含取消）后归还；无论结果如何调用方都只能执行一次。
  Future<ChatKeepaliveResult> release() async {
    try {
      final Object? raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'release',
      );
      return ChatKeepaliveResult._from(raw);
    } on Object {
      return const ChatKeepaliveResult(success: false, reason: 'channel error');
    }
  }
}

/// acquire/release 的强类型结果：成功与否由原生决定，reason 可选。
class ChatKeepaliveResult {
  const ChatKeepaliveResult({required this.success, this.reason});

  factory ChatKeepaliveResult._from(Object? raw) {
    if (raw is! Map) {
      return const ChatKeepaliveResult(success: false, reason: 'bad result');
    }
    final Object? success = raw['success'];
    final Object? reason = raw['reason'];
    return ChatKeepaliveResult(
      success: success == true,
      reason: reason?.toString(),
    );
  }

  final bool success;
  final String? reason;
}
