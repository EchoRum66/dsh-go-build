// 把 App 的能力接到网页岛的桥上（island_native.dart 的
// IslandNativeHooks）：通知、扫码、定位。启动时装一次；没装时岛拿到的是
// `unavailable`，不会一直等。

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../notify/notify_channel.dart';
import '../../../state/hosts_state.dart';
import '../../../state/notify_state.dart' show notifyChannelProvider;
import '../../../state/sessions_state.dart';
import 'island_native.dart';
import 'island_scan_page.dart';

/// `Navigator` of the app, for the abilities that need to open a page from a
/// place with no BuildContext (a WebView's message).
final islandRootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'island root navigator');

bool _installed = false;

/// 装一次。之后再调用什么都不做（热重载、主题切换都会重跑 build）。
void installIslandNativeHooks(WidgetRef ref) {
  if (_installed) return;
  _installed = true;
  IslandNativeHooks.notify = (title, body) async {
    final host = ref.read(activeHostProvider);
    final sessionId = ref.read(currentSessionProvider) ?? 'island';
    await ref
        .read(notifyChannelProvider)
        .tryShow(
          NotifyPost(
            group: notifyGroup(host, sessionId),
            key: 'island:${DateTime.now().millisecondsSinceEpoch}',
            attention: false,
            title: title,
            text: body,
            // 锁屏上只写标题：网页递进来的正文不进锁屏。
            publicText: title,
            sessionId: sessionId,
            host: host,
            kind: 'island',
          ),
        );
  };
  IslandNativeHooks.scan = () async {
    final navigator = islandRootNavigatorKey.currentState;
    final context = navigator?.overlay?.context;
    if (navigator == null || context == null) return null;
    return IslandScanPage.open(context);
  };
  IslandNativeHooks.locate = () async {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) return null;
    final fix = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
    );
    return {
      'lat': fix.latitude,
      'lng': fix.longitude,
      'accuracy': fix.accuracy,
      'time': fix.timestamp.millisecondsSinceEpoch,
    };
  };
}
