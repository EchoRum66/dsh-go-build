// Web overlays belong to the chat surface, below native drawers and routes.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../plugins/seams/seams.dart';
import '../../../state/chat_state.dart';

/// Only explicitly enabled, budgeted entries get a platform view. Web-link
/// fallbacks stay in plugin details; never paint a full-screen error card here.
///
/// [enabled] false keeps the layer out of the chat entirely: 浮层盖住消息、
/// 触摸串味，聊天页默认不传它（ChatScreen 读设置里的「插件浮层」，默认关）；
/// 组件本身默认照旧渲染，别的调用点行为不变。
class PluginOverlayLayer extends ConsumerWidget {
  const PluginOverlayLayer({super.key, this.sessionId, this.enabled = true});

  final String? sessionId;
  final bool enabled;

  static const request = SeatRequest(slot: Slots.shellOverlay, placement: SeatPlacement.overlay);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!enabled) return const SizedBox.shrink();
    final id = sessionId;
    if (id != null && ref.watch(chatProvider(id).select((s) => s.openApproval != null || s.questions.isNotEmpty))) {
      return const SizedBox.shrink();
    }
    final inventory = ref.watch(seatInventoryProvider);
    if (inventory == null || inventory.occupancyStale) return const SizedBox.shrink();
    final plan = ref.watch(seatPlanProvider(request));
    final render = ref.watch(seatRenderersProvider).island;
    if (render == null) return const SizedBox.shrink();
    final islands = <IslandSpec, List<SeatItem>>{};
    for (final item in plan.items) {
      if (item.mode == SeatMode.island && inventory.infoOf(item.occupant.package).enabled) {
        (islands[item.island!] ??= []).add(item);
      }
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        for (final MapEntry(key: spec, value: items) in islands.entries)
          Positioned.fill(
            key: ValueKey('plugin-overlay|${spec.key}'),
            child: render(context, spec, items, (_) => const SizedBox.shrink()),
          ),
      ],
    );
  }
}
