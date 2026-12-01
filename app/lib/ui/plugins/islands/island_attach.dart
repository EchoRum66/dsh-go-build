// 网页岛把照片交上来之后落到哪（`{t:'attach'}`, island_messages.dart）。
//
// 聊天页显示时登记自己的输入框：照片直接进那个对话的草稿托盘，和「＋ → 拍照」
// 同一条路。聊天页不在（插件页、市场里的岛）时没有接手的人，座位改送进新对话
// 的输入框队列（compose_inbox.dart）。

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../state/attachments.dart';

/// 收下一张照片；false 表示这一页收不下（草稿已满、只读页）。
typedef IslandAttachSink = bool Function(DraftAttachment attachment);

/// The page on screen that takes an island's photo; null when none does.
class IslandAttachSinkState extends Notifier<IslandAttachSink?> {
  @override
  IslandAttachSink? build() => null;

  void set(IslandAttachSink? sink) {
    if (state != sink) state = sink;
  }
}

final islandAttachSinkProvider = NotifierProvider<IslandAttachSinkState, IslandAttachSink?>(
  IslandAttachSinkState.new,
);
