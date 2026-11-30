import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// 主要靠手指操作的设备（手机、平板）才自动全屏；电脑用鼠标，不动
bool get isTouchPrimary => web.window.matchMedia('(pointer: coarse)').matches;

/// 当前是否全屏；切后台、返回手势都会退出全屏
final ValueNotifier<bool> isFullscreen =
    ValueNotifier(web.document.fullscreenElement != null);

/// 全屏成功后才提示恢复；恢复失败时取消提示，避免一直遮挡地图
bool fullscreenEverEntered = false;

bool _listening = false;

/// 必须在用户点击时直接调用，返回 false 表示需要手动旋转手机
Future<bool> enterFullscreenLandscape() async {
  if (!isTouchPrimary) return true;
  if (!_listening) {
    _listening = true;
    web.document.addEventListener(
      'fullscreenchange',
      ((web.Event _) {
        isFullscreen.value = web.document.fullscreenElement != null;
      }).toJS,
    );
  }
  try {
    final root = web.document.documentElement;
    if (root == null) return false;
    if (web.document.fullscreenElement == null) {
      if (!root.getProperty<JSAny?>('requestFullscreen'.toJS).isA<JSFunction>()) {
        throw UnsupportedError('Fullscreen API unavailable');
      }
      await root.requestFullscreen().toDart;
    }
    final full = web.document.fullscreenElement != null;
    fullscreenEverEntered = full;
    isFullscreen.value = full;
    if (!full) return false;

    final orientation =
        web.window.screen.getProperty<JSObject?>('orientation'.toJS);
    if (orientation == null ||
        !orientation.getProperty<JSAny?>('lock'.toJS).isA<JSFunction>()) {
      return false;
    }
    await web.window.screen.orientation.lock('landscape').toDart;
    return true;
  } catch (_) {
    if (web.document.fullscreenElement == null) {
      fullscreenEverEntered = false;
      isFullscreen.value = false;
    }
    return false;
  }
}
