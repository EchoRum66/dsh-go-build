// 打包在 assets/themes 里的主题包：首次启动复制到
// `<appSupport>/themes/<id>/theme.json`，之后就跟用户自己装的主题一样由
// ThemeLibrary 读（`list()` 只认 `user-` 前缀的目录名，所以 id 用 user-*）。
//
// 已经有文件的目录一律不动：用户改过、或从商店装过同名的那一套，以磁盘为准。

import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

/// 主题 id → asset 路径。
const bundledThemes = <String, String>{
  'user-whale-deep': 'assets/themes/whale-deep.json',
};

/// 默认启用的主题包：装完就是它（用户随时可以在设置里换掉）。
const defaultThemePackId = 'user-whale-deep';

/// 把还没落盘的打包主题铺到磁盘上；已有的跳过，任何一步失败都只跳过这一套。
Future<void> seedBundledThemes() async {
  final Directory root;
  try {
    root = Directory('${(await getApplicationSupportDirectory()).path}/themes');
  } catch (_) {
    return;
  }
  for (final entry in bundledThemes.entries) {
    try {
      final file = File('${root.path}/${entry.key}/theme.json');
      if (await file.exists()) continue;
      final json = await rootBundle.loadString(entry.value);
      await file.parent.create(recursive: true);
      await file.writeAsString(json, flush: true);
    } catch (_) {
      // 读不到 asset、写不进磁盘：这一套就当没装。
    }
  }
}
