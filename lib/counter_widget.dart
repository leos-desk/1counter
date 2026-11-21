import 'package:flutter/services.dart';

import 'counter_data.dart';

const counterWidgetChannel = MethodChannel('cn.leosdesk.onecounter/widget');

class AndroidCounterPersistence implements CounterPersistence {
  const AndroidCounterPersistence();

  @override
  Future<String?> read() => counterWidgetChannel.invokeMethod<String>('read');

  @override
  Future<String> write(
    String content,
    int widgetRevision,
    bool replace,
  ) async => (await counterWidgetChannel.invokeMethod<String>('save', {
    'content': content,
    'revision': widgetRevision,
    'replace': replace,
  }))!;
}
