// 设置 › 主题 › 启动画面: the user's own launch screens (lib/launch/custom_launch.dart):
// 存下的几套（launchGalleryProvider）、正在用的那一套（customLaunchProvider）。

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../launch/custom_launch.dart';
import '../launch/launch_import.dart';

final launchImportProvider = Provider<LaunchImport>((ref) => LaunchImport());

/// 存下的全部几套；[LaunchGallery.active] 是正在用的那套。
final launchGalleryProvider = AsyncNotifierProvider<LaunchGalleryController, LaunchGallery>(
  LaunchGalleryController.new,
);

class LaunchGalleryController extends AsyncNotifier<LaunchGallery> {
  @override
  Future<LaunchGallery> build() => LaunchGallery.load();

  /// 记下一份（通常在 [CustomLaunchController.choose] 之后）。
  Future<void> replace(LaunchGallery gallery) async {
    state = AsyncData(gallery);
    await gallery.save();
  }

  /// 用 [path] 那一套；null：回到默认启动画面。
  Future<void> select(String? path) async {
    final gallery = state.value;
    if (gallery == null) return;
    if (path != null && !gallery.items.any((c) => c.path == path)) return;
    if (gallery.current == path) return;
    await replace(gallery.selecting(path));
  }

  /// 删掉一套（文件一起删）。
  Future<void> remove(String path) async {
    final gallery = state.value;
    if (gallery == null) return;
    final gone = gallery.items.where((c) => c.path == path).firstOrNull;
    await replace(gallery.without(path));
    if (gone != null) await LaunchImport.removeFiles(gone);
  }
}

/// The stored custom launch screen in use (null: the default one).
final customLaunchProvider = AsyncNotifierProvider<CustomLaunchController, CustomLaunch?>(
  CustomLaunchController.new,
);

class CustomLaunchController extends AsyncNotifier<CustomLaunch?> {
  @override
  Future<CustomLaunch?> build() async {
    final gallery = await ref.watch(launchGalleryProvider.future);
    return gallery.active;
  }

  LaunchGallery? get _gallery => ref.read(launchGalleryProvider).value;

  /// The system picker; the pick is added to the gallery and becomes the one in use. Null when it
  /// did, else why not ([LaunchImportProblem.cancelled] included).
  Future<LaunchImportProblem?> choose() async {
    final gallery = _gallery;
    final previous = gallery?.active ?? state.value;
    final (custom, problem) = await ref.read(launchImportProvider).pick(previous: previous);
    if (custom == null) return problem ?? LaunchImportProblem.unreadable;
    final next = (gallery ?? const LaunchGallery()).withItem(custom);
    await ref.read(launchGalleryProvider.notifier).replace(next);
    state = AsyncData(next.active);
    return null;
  }

  /// The custom one in use (true) or the default (false); the file stays either way.
  /// After the default was chosen, `true` switches back to the last stored one.
  Future<void> use(bool custom) async {
    final gallery = _gallery ?? const LaunchGallery();
    final current = gallery.active ?? state.value ?? gallery.items.lastOrNull;
    if (current == null) return;
    final target = custom ? current.path : null;
    if (gallery.current == target) return;
    final next = gallery.selecting(target);
    await ref.read(launchGalleryProvider.notifier).replace(next);
    state = AsyncData(next.active);
  }

  Future<void> setFit(LaunchFit fit) async {
    final current = state.value;
    if (current == null || current.fit == fit) return;
    await _store(current.copyWith(fit: fit));
  }

  Future<void> setBackdrop(LaunchBackdrop backdrop) async {
    final current = state.value;
    if (current == null || current.backdrop == backdrop) return;
    await _store(current.copyWith(backdrop: backdrop));
  }

  /// Where the screen sits in a [LaunchFit.fill] picture.
  Future<void> frame({required double zoom, required double alignX, required double alignY}) async {
    final current = state.value;
    if (current == null) return;
    await _store(
      current.copyWith(
        zoom: zoom.clamp(1.0, CustomLaunch.maxZoom),
        alignX: alignX.clamp(-1.0, 1.0),
        alignY: alignY.clamp(-1.0, 1.0),
      ),
    );
  }

  /// 改了当前那一套的摆法：写回它在库里的那一项，正在用的还是它。
  Future<void> _store(CustomLaunch custom) async {
    final gallery = _gallery;
    final next = (gallery ?? LaunchGallery(items: [custom])).withItem(custom, select: false);
    await ref.read(launchGalleryProvider.notifier).replace(next);
    state = AsyncData(next.active);
  }
}
