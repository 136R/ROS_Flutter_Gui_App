import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// 主要靠手指操作的设备（手机、平板）才自动全屏；电脑用鼠标，不动
bool get isTouchPrimary => web.window.matchMedia('(pointer: coarse)').matches;

/// 当前是否全屏；切后台、返回手势都会退出全屏
final ValueNotifier<bool> isFullscreen =
    ValueNotifier(web.document.fullscreenElement != null);

/// 本次打开页面后成功进过全屏，才说明浏览器支持；退出后才提示恢复
bool fullscreenEverEntered = false;

bool _listening = false;

/// 必须在用户点击的处理里直接调用：浏览器只认用户手势触发的全屏
void enterFullscreenLandscape() {
  if (!isTouchPrimary) return;
  if (!_listening) {
    _listening = true;
    web.document.addEventListener(
      'fullscreenchange',
      ((web.Event _) {
        isFullscreen.value = web.document.fullscreenElement != null;
      }).toJS,
    );
  }
  final root = web.document.documentElement;
  if (root == null || web.document.fullscreenElement != null) return;
  _lockAfter(root.requestFullscreen().toDart);
}

Future<void> _lockAfter(Future<JSAny?> request) async {
  try {
    await request;
    fullscreenEverEntered = true;
    isFullscreen.value = true;
    // 锁方向只在全屏下有效；系统没开自动旋转也会转成横屏
    await web.window.screen.orientation.lock('landscape').toDart;
  } catch (_) {
    // 浏览器不支持全屏或锁方向（如 iPhone）时静默跳过
  }
}
