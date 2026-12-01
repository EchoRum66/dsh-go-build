import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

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

  /// Methods this host answers. Anything else is `unsupported-method`.
  static const methods = {
    'camera',
    'pickImage',
    'clipboard.read',
    'clipboard.write',
    'share',
    'haptic',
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
}

/// A refusal this host turns into an `{ok:false, e:<code>}` reply.
final class _NativeFailure implements Exception {
  const _NativeFailure(this.code);
  final String code;
}
