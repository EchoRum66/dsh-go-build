// 底部四项导航：对话 / 插件 / 酒馆 / 更多。挂在对话页最底、输入条之下，
// 键盘弹起时整体收起，把高度还给输入条和消息列表。
//
// ```
//  ┌────────────────────────────────────┐
//  │  对话      插件      酒馆      更多 │   60
//  └────────────────────────────────────┘
// ```
//
// 它取代了原先压在输入条上沿的胶囊行和聊天区浮层：那两处渲染出错（字形
// 错位、触摸串味）的入口都收进这里和「＋」面板，同一屏上只留一套导航。

import 'package:flutter/material.dart';

import '../../../l10n/l10n.dart';
import '../../theme/app_icons.dart';
import '../../theme/theme.dart';

/// 底栏的四项。
enum DockSection { chat, plugins, tavern, more }

/// 底栏几何，和几何测试共用。
abstract final class BottomDockMetrics {
  /// 底栏高度（56–64 之间）。
  static const height = 60.0;

  /// 一项里的图形。
  static const icon = 22.0;

  /// 图形与文字之间。
  static const gap = 4.0;

  /// 底边（手势条）之上留的一点空气。
  static const bottomAir = 4.0;

  /// 屏幕矮过这个（分屏、小窗、横屏一窄条）时底栏让位：输入条与消息
  /// 比导航重要，键盘弹起时同理。
  static const tightScreen = 520.0;

  /// 底栏连同它下面的空气、以及与输入条之间的 12 间隙一共占掉的高度；
  /// 侧栏靠它把底部几个键让到底栏之上（几何测试断言这一行）。
  static const totalHeight = height + bottomAir + 12;
}

/// 底栏。键盘弹起（[MediaQuery.viewInsetsOf] 的底边不为零）时收成零高：
/// 打字时不和输入条抢空间，也不在键盘上方多出一条导航。
class BottomDock extends StatelessWidget {
  const BottomDock({super.key, required this.current, required this.onSelect});

  /// 当前所在的一项。
  final DockSection current;

  final ValueChanged<DockSection> onSelect;

  @override
  Widget build(BuildContext context) {
    // 键盘弹起、屏幕矮（分屏 / 小窗 / 横屏一窄条）：直接收起，空间给输入条与
    // 消息。不套 AnimatedSize：键盘自己的升起就是过渡，而在 layout 里同步换
    // 尺寸会让 RenderAnimatedSize 报「mutated in its own performLayout」。
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;
    final tight = MediaQuery.sizeOf(context).height < BottomDockMetrics.tightScreen;
    if (typing || tight) return const SizedBox(width: double.infinity);
    return AnimatedSize(
      duration: AppMotion.of(context, AppMotion.quick),
      curve: AppMotion.std,
      alignment: Alignment.bottomCenter,
      child: _bar(context),
    );
  }

  Widget _bar(BuildContext context) {
    final l10n = context.l10n;
    return Semantics(
      container: true,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: BottomDockMetrics.bottomAir),
        child: SizedBox(
          height: BottomDockMetrics.height,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                for (final (section, icon, label) in [
                  (DockSection.chat, AppIcons.chat, l10n.hubSettingsChat),
                  (DockSection.plugins, AppIcons.plugin, l10n.hubPlugins),
                  (DockSection.tavern, AppIcons.tavern, l10n.tavernTitle),
                  (DockSection.more, AppIcons.more, l10n.commonMore),
                ])
                  Expanded(
                    child: _DockTab(
                      key: ValueKey('dock-${section.name}'),
                      icon: icon,
                      label: label,
                      selected: section == current,
                      onTap: () => onSelect(section),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 一项：图形在上、文字在下，整格都是点按目标；选中那一档用主色。
class _DockTab extends StatelessWidget {
  const _DockTab({super.key, required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dsh = DshColors.of(context);
    final color = selected ? theme.colorScheme.primary : dsh.textTertiary;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: AppShape.card,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: BottomDockMetrics.icon, color: color),
            const SizedBox(height: BottomDockMetrics.gap),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
