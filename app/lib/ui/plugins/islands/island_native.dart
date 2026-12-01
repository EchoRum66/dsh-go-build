import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// App 侧接进岛的能力：通知、扫码、定位。`main.dart` 启动时装一次；没装
/// （widget 测试、桌面）时，`notify` / `scan` / `locate` 一律回
/// `unavailable`，网页拿得到明确失败，不会一直等。
class IslandNativeHooks {
  /// 发一条本地通知（标题 + 正文）。
  static Future<void> Function(String title, String body)? notify;

  /// 打开扫码界面，返回扫到的内容；null = 用户取消。
  static Future<String?> Function()? scan;

  /// 取一次当前位置：`{lat, lng, accuracy?, time?}`；null = 没有权限或失败。
  static Future<Map<String, Object?>?> Function()? locate;
}

/// Native capabilities a web island may call through `window.dshGoNative`.
///
/// The page posts `{t:'native', i:<id>, m:<method>, a:{…}}`; [call] runs the
/// method and hands the outcome back through [reply], which the island then
/// resolves its JS promise with. Every method is explicitly named here — a page
/// cannot reach an API this class does not expose.
class IslandNativeHost {
  IslandNativeHost({required this.reply, ImagePicker? picker}) : _picker = picker ?? ImagePicker();

  /// Delivers one `{i, ok, v}` or `{i, ok:false, e}` JSON payload to the page.
  final Future<void> Function(Map<String, Object?> result) reply;

  final ImagePicker _picker;

  /// Largest image the page gets inline, in bytes. A phone photo is far bigger
  /// than a page can usefully hold, so it is downscaled before encoding.
  static const maxInlineImageBytes = 900 * 1024;

  /// Largest file the page may hand back through `saveFile`.
  static const maxSaveFileBytes = 12 * 1024 * 1024;

  /// Methods this host answers. Anything else is `unsupported-method`.
  static const methods = {
    'camera',
    'pickImage',
    'clipboard.read',
    'clipboard.write',
    'share',
    'haptic',
    'notify',
    'scan',
    'locate',
    'saveFile',
    'openExternal',
  };

  Future<void> call(int id, String method, Map<String, Object?>? args) async {
    final a = args ?? const <String, Object?>{};
    try {
      final value = switch (method) {
        'camera' => await _image(ImageSource.camera, a),
        'pickImage' => await _image(ImageSource.gallery, a),
        'clipboard.read' => {'text': (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? ''},
        'clipboard.write' => _writeClipboard(a),
        'share' => await _share(a),
        'haptic' => await _haptic(a),
        'notify' => await _notify(a),
        'scan' => await _scan(),
        'locate' => await _locate(),
        'saveFile' => await _saveFile(a),
        'openExternal' => await _openExternal(a),
        _ => throw const _NativeFailure('unsupported-method'),
      };
      await reply({'i': id, 'ok': true, 'v': value});
    } on _NativeFailure catch (failure) {
      await reply({'i': id, 'ok': false, 'e': failure.code});
    } on PlatformException catch (error) {
      // The OS refused (permission denied, camera busy, no app to handle it).
      await reply({'i': id, 'ok': false, 'e': error.code});
    } catch (_) {
      await reply({'i': id, 'ok': false, 'e': 'failed'});
    }
  }

  /// `{dataUrl, width?, height?, bytes}` — the image inline as a data URL.
  Future<Map<String, Object?>> _image(ImageSource source, Map<String, Object?> args) async {
    final wanted = (args['maxWidth'] as num?)?.toInt() ?? 1280;
    final maxWidth = wanted.clamp(240, 2048);
    final file = await _picker.pickImage(
      source: source,
      maxWidth: maxWidth.toDouble(),
      imageQuality: (args['quality'] as num?)?.toInt().clamp(40, 95) ?? 82,
      preferredCameraDevice: args['front'] == true ? CameraDevice.front : CameraDevice.rear,
    );
    if (file == null) throw const _NativeFailure('cancelled');
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) throw const _NativeFailure('empty');
    if (bytes.length > maxInlineImageBytes) throw const _NativeFailure('too-large');
    final mime = _mimeOf(file);
    return {
      'dataUrl': 'data:$mime;base64,${base64Encode(bytes)}',
      'bytes': bytes.length,
      'name': file.name,
    };
  }

  static String _mimeOf(XFile file) {
    final n = file.name.toLowerCase();
    if (n.endsWith('.png')) return 'image/png';
    if (n.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

  Future<Map<String, Object?>> _writeClipboard(Map<String, Object?> args) async {
    final text = args['text'];
    if (text is! String || text.length > 200000) throw const _NativeFailure('bad-args');
    await Clipboard.setData(ClipboardData(text: text));
    return {'ok': true};
  }

  Future<Map<String, Object?>> _share(Map<String, Object?> args) async {
    final text = args['text'];
    final url = args['url'];
    if (text is! String && url is! String) throw const _NativeFailure('bad-args');
    final subject = args['title'];
    await SharePlus.instance.share(
      ShareParams(
        text: text is String && text.isNotEmpty ? text : null,
        subject: subject is String && subject.isNotEmpty ? subject : null,
        uri: url is String && url.isNotEmpty ? Uri.tryParse(url) : null,
      ),
    );
    return {'ok': true};
  }

  Future<Map<String, Object?>> _haptic(Map<String, Object?> args) async {
    switch (args['kind']) {
      case 'medium':
        await HapticFeedback.mediumImpact();
      case 'heavy':
        await HapticFeedback.heavyImpact();
      case 'select':
        await HapticFeedback.selectionClick();
      case 'error':
        await HapticFeedback.vibrate();
      default:
        await HapticFeedback.lightImpact();
    }
    return {'ok': true};
  }

  /// `notify(title, body)`：一条本地通知（app 的通知通道，见 notify/）。
  Future<Map<String, Object?>> _notify(Map<String, Object?> args) async {
    final title = args['title'];
    if (title is! String) throw const _NativeFailure('bad-args');
    final clean = title.trim();
    if (clean.isEmpty || clean.length > 120) throw const _NativeFailure('bad-args');
    final body = args['body'];
    final text = body is String ? (body.length > 500 ? body.substring(0, 500) : body) : '';
    final hook = IslandNativeHooks.notify;
    if (hook == null) throw const _NativeFailure('unavailable');
    await hook(clean, text);
    return {'ok': true};
  }

  /// `scan()`：扫码，回扫到的字。
  Future<Map<String, Object?>> _scan() async {
    final hook = IslandNativeHooks.scan;
    if (hook == null) throw const _NativeFailure('unavailable');
    final code = await hook();
    if (code == null || code.isEmpty) throw const _NativeFailure('cancelled');
    return {'code': code.length > 4096 ? code.substring(0, 4096) : code, 'bytes': code.length};
  }

  /// `locate()`：一次定位，回 `{lat, lng, accuracy?, time?}`。
  Future<Map<String, Object?>> _locate() async {
    final hook = IslandNativeHooks.locate;
    if (hook == null) throw const _NativeFailure('unavailable');
    final fix = await hook();
    if (fix == null) throw const _NativeFailure('denied');
    return fix;
  }

  /// `saveFile(name, dataUrl)`：存进应用的私有目录（岛不能往任意位置写），
  /// 回 `{path, bytes}`。
  Future<Map<String, Object?>> _saveFile(Map<String, Object?> args) async {
    final name = args['name'];
    if (name is! String) throw const _NativeFailure('bad-args');
    final safe = name
        .split(RegExp(r'[\\/]'))
        .last
        .replaceAll(RegExp(r'[^\w.\-\u4e00-\u9fff ]'), '_')
        .trim();
    if (safe.isEmpty || safe.length > 120) throw const _NativeFailure('bad-args');
    final bytes = _decodeData(args['dataUrl']);
    if (bytes.isEmpty) throw const _NativeFailure('bad-data');
    if (bytes.length > maxSaveFileBytes) throw const _NativeFailure('too-large');
    final dir = await getApplicationDocumentsDirectory();
    final out = Directory('${dir.path}${Platform.pathSeparator}island');
    if (!await out.exists()) await out.create(recursive: true);
    final file = File('${out.path}${Platform.pathSeparator}$safe');
    await file.writeAsBytes(bytes, flush: true);
    return {'path': file.path, 'bytes': bytes.length};
  }

  /// `data:…;base64,…` 或裸 base64。
  static Uint8List _decodeData(Object? raw) {
    if (raw is! String || raw.isEmpty) return Uint8List(0);
    final comma = raw.indexOf(',');
    final payload = raw.startsWith('data:') && comma >= 0 ? raw.substring(comma + 1) : raw;
    try {
      return base64Decode(payload);
    } on FormatException {
      return Uint8List(0);
    }
  }

  /// `openExternal(url)`：交给系统（只收 http / https）。
  Future<Map<String, Object?>> _openExternal(Map<String, Object?> args) async {
    final url = args['url'];
    if (url is! String || url.length > 2048) throw const _NativeFailure('bad-args');
    final uri = Uri.tryParse(url);
    if (uri == null || !(uri.isScheme('https') || uri.isScheme('http')) || uri.host.isEmpty) {
      throw const _NativeFailure('bad-url');
    }
    bool ok;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      ok = false;
    }
    return {'ok': ok};
  }
}

/// A refusal this host turns into an `{ok:false, e:<code>}` reply.
final class _NativeFailure implements Exception {
  const _NativeFailure(this.code);
  final String code;
}
