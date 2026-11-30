import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:ros_flutter_gui_app/global/setting.dart';

/// 模式管家（ROS 侧 my_bot_hw/autostart/robot_mode.py）的状态，经后端 /mode/status 转发。
class ModeStatus {
  ModeStatus.fromJson(Map<String, dynamic> j)
      : mode = j['mode'] as String? ?? 'navigation',
        busy = j['busy'] as String?,
        step = j['step'] as String? ?? '',
        error = j['error'] as String? ?? '',
        saved = j['saved'] as String?,
        saveError = j['save_error'] as String? ?? '',
        mappingElapsedSec = (j['mapping_elapsed_sec'] as num?)?.toInt(),
        mappingProgress = j['mapping_progress'] == null
            ? null
            : MappingProgress.fromJson(j['mapping_progress'] as Map<String, dynamic>),
        needReloc = j['need_reloc'] as bool? ?? false;

  final String mode; // navigation / mapping
  final String? busy; // null / switching / saving
  final String step;
  final String error;
  final String? saved; // 这次建图最新存下的地图名
  final String saveError; // 上一次存图失败的原因
  final int? mappingElapsedSec; // 实机单调时钟计算的建图已用秒数
  final MappingProgress? mappingProgress;
  final bool needReloc;

  bool get isMapping => mode == 'mapping';
  bool get isSwitching => busy == 'switching';
}

class MappingProgress {
  MappingProgress.fromJson(Map<String, dynamic> j)
      : stage = (j['stage'] as num).toInt(),
        failed = j['failed'] as bool,
        recovery = j['recovery'] as String?;

  final int stage; // 0 停导航，1 起建图，2 等地图，3 完成
  final bool failed;
  final String? recovery;
}

/// 建图时的实时地图：后端把内存里最新一帧 /map 编成整张 PNG。
class LiveMap {
  LiveMap(this.png, this.resolution, this.originX, this.originY)
      : image = MemoryImage(png),
        // PNG 的 IHDR 紧跟在 8 字节签名后：宽高是第 16–23 字节，大端
        width = ByteData.sublistView(png, 16, 20).getUint32(0),
        height = ByteData.sublistView(png, 20, 24).getUint32(0);

  final Uint8List png;
  final MemoryImage image;
  final double resolution;
  final double originX;
  final double originY;
  final int width;
  final int height;
}

/// 建图 / 导航模式切换的通道。状态 1Hz 轮询（和 TaskChannel 一样），建图时再 2s 拉一次实时地图。
class MappingChannel {
  static const double mappingMaxVx = 0.25;
  static const double mappingMaxVw = 0.6;

  /// null = 连不上模式管家（没起 robot_mode.py，或后端是旧版）。
  final ValueNotifier<ModeStatus?> status = ValueNotifier(null);
  final ValueNotifier<LiveMap?> liveMap = ValueNotifier(null);

  Timer? _statusTimer;
  Timer? _mapTimer;
  bool _statusInFlight = false;
  bool _mapInFlight = false;
  String? _etag;

  bool get isMapping => status.value?.isMapping ?? false;

  String get _base => globalSetting.tileServerUrl;

  void start() {
    _statusTimer?.cancel();
    _mapTimer?.cancel();
    _pollStatus();
    _statusTimer = Timer.periodic(const Duration(seconds: 1), (_) => _pollStatus());
    _mapTimer = Timer.periodic(const Duration(seconds: 2), (_) => _pollLiveMap());
  }

  void stop() {
    _statusTimer?.cancel();
    _mapTimer?.cancel();
    _statusTimer = _mapTimer = null;
    status.value = null;
    _clearLiveMap();
  }

  Future<void> _pollStatus() async {
    if (_statusInFlight) return;
    _statusInFlight = true;
    try {
      final r = await http
          .get(Uri.parse('$_base/mode/status'))
          .timeout(const Duration(seconds: 2));
      status.value = r.statusCode == 200
          ? ModeStatus.fromJson(jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>)
          : null;
    } catch (_) {
      status.value = null;
    } finally {
      _statusInFlight = false;
    }
    if (!isMapping) {
      _clearLiveMap();
    } else if (liveMap.value == null) {
      _pollLiveMap(); // 刚进建图模式就拉一帧，别干等 2 秒
    }
  }

  Future<void> _pollLiveMap() async {
    if (!isMapping || _mapInFlight) return;
    _mapInFlight = true;
    try {
      final r = await http.get(
        Uri.parse('$_base/mapping/live_map'),
        headers: {if (_etag != null) 'If-None-Match': _etag!},
      ).timeout(const Duration(seconds: 5));
      if (r.statusCode != 200 || !isMapping) return;
      final h = r.headers;
      final next = LiveMap(
        r.bodyBytes,
        double.parse(h['x-map-resolution'] ?? '0.05'),
        double.parse(h['x-map-origin-x'] ?? '0'),
        double.parse(h['x-map-origin-y'] ?? '0'),
      );
      liveMap.value?.image.evict(); // 旧帧的解码结果别留在图片缓存里，手机内存吃不消
      liveMap.value = next;
      _etag = h['etag'];
    } catch (_) {
      // 304、超时、后端没起都走这里，等下一轮
    } finally {
      _mapInFlight = false;
    }
  }

  void _clearLiveMap() {
    if (liveMap.value == null) return;
    liveMap.value!.image.evict();
    liveMap.value = null;
    _etag = null;
  }

  Future<String?> startMapping() => _post('/mode/start_mapping');

  /// 存图在机器人那边后台跑（几秒到几十秒），这里等状态里的 busy 落下来再看结果。
  Future<String?> save(String name) async {
    final err = await _post('/mode/save', body: {'name': name});
    if (err != null) return err;
    final deadline = DateTime.now().add(const Duration(minutes: 4));
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(seconds: 1));
      final st = status.value;
      if (st == null || st.busy == 'saving') continue;
      if (st.saved == name) return null;
      return st.saveError.isNotEmpty ? st.saveError : '存图失败';
    }
    return '存图超时';
  }

  Future<String?> finish() => _post('/mode/finish');

  Future<String?> cancel() => _post('/mode/cancel');

  /// 成功返回 null，失败返回原因（模式管家给的中文说明）。
  Future<String?> _post(String path, {Map<String, dynamic>? body}) async {
    try {
      final r = await http
          .post(
            Uri.parse('$_base$path'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(body ?? {}),
          )
          .timeout(const Duration(seconds: 5));
      await _pollStatus(); // 立刻刷新，别等下一个轮询周期，否则按钮像没反应
      if (r.statusCode == 200) return null;
      try {
        return (jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>)['error'] as String? ??
            'HTTP ${r.statusCode}';
      } catch (_) {
        return 'HTTP ${r.statusCode}';
      }
    } catch (e) {
      return '$e';
    }
  }
}
