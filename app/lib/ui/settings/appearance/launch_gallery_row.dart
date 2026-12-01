// 设置 › 主题 › 启动画面 › 存下的几套：横滑卡片，一张一套；点一张就用它，
// 右上角的小 × 删掉（文件一起删）。正在用的那张描一圈主题色。

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../launch/custom_launch.dart';
import '../../../state/launch_screen_state.dart';
import '../../common/pressable.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';
import 'launch_screen_section.dart' show launchThumbProvider;

class LaunchGalleryRow extends ConsumerWidget {
  const LaunchGalleryRow({super.key});

  static const _height = 118.0;
  static const _cardWidth = 68.0;
  static const _gap = 10.0;
  static const _radius = 12.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gallery = ref.watch(launchGalleryProvider).value;
    if (gallery == null || gallery.items.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: _height,
      child: ListView.separated(
        key: const ValueKey('launch-gallery'),
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        itemCount: gallery.items.length,
        separatorBuilder: (_, _) => const SizedBox(width: _gap),
        itemBuilder: (context, index) {
          final custom = gallery.items[index];
          return _Card(
            custom: custom,
            selected: gallery.current == custom.path,
            onUse: () => unawaited(ref.read(launchGalleryProvider.notifier).select(custom.path)),
            onRemove: () => unawaited(ref.read(launchGalleryProvider.notifier).remove(custom.path)),
          );
        },
      ),
    );
  }
}

class _Card extends ConsumerWidget {
  const _Card({required this.custom, required this.selected, required this.onUse, required this.onRemove});

  final CustomLaunch custom;
  final bool selected;
  final VoidCallback onUse;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final dsh = DshColors.of(context);
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final thumb = ref.watch(launchThumbProvider(custom.poster ?? custom.path));
    return Semantics(
      button: true,
      selected: selected,
      label: switch (custom.kind) {
        LaunchMediaKind.video => 'video',
        LaunchMediaKind.animation => 'animation',
        LaunchMediaKind.image => 'image',
      },
      child: SizedBox(
        width: LaunchGalleryRow._cardWidth,
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Pressable(
                      onTap: onUse,
                      child: Container(
                        decoration: ShapeDecoration(
                          color: custom.background(dark: dark),
                          shape: RoundedSuperellipseBorder(
                            borderRadius: BorderRadius.circular(LaunchGalleryRow._radius),
                            side: BorderSide(
                              color: selected ? scheme.primary : scheme.outlineVariant,
                              width: selected ? 2 : 0.5,
                            ),
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: switch (thumb) {
                          AsyncData(value: final image?) => RawImage(image: image, fit: BoxFit.cover),
                          _ => const SizedBox.expand(),
                        },
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: GestureDetector(
                      key: ValueKey('launch-gallery-remove|${custom.path}'),
                      onTap: onRemove,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: DecoratedBox(
                          decoration: BoxDecoration(color: scheme.surface.withValues(alpha: 0.8), shape: BoxShape.circle),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(AppIcons.close, size: 12, color: dsh.textTertiary),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Icon(
              switch (custom.kind) {
                LaunchMediaKind.video => AppIcons.play,
                LaunchMediaKind.animation => AppIcons.image,
                LaunchMediaKind.image => AppIcons.camera,
              },
              size: 12,
              color: selected ? scheme.primary : dsh.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}
