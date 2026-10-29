// 手机网页端：点击时进全屏并锁横屏；非网页平台全是空操作
export 'fullscreen_web.dart' if (dart.library.io) 'fullscreen_stub.dart';
