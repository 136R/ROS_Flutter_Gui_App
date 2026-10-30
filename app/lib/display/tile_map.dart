import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:vector_math/vector_math_64.dart' as vm;
import 'package:ros_flutter_gui_app/basic/nav_point.dart';
import 'package:ros_flutter_gui_app/basic/RobotPose.dart';
import 'package:ros_flutter_gui_app/basic/tile_map_meta.dart';
import 'package:ros_flutter_gui_app/basic/topology_map.dart';
import 'package:ros_flutter_gui_app/display/costmap.dart';
import 'package:ros_flutter_gui_app/display/grid.dart' show WorldToLatLngFn;
import 'package:ros_flutter_gui_app/display/laser.dart' hide WorldToLatLngFn;
import 'package:ros_flutter_gui_app/display/live_map.dart';
import 'package:ros_flutter_gui_app/display/path.dart';
import 'package:ros_flutter_gui_app/display/pointcloud.dart' hide WorldToLatLngFn;
import 'package:ros_flutter_gui_app/display/polygon.dart' hide WorldToLatLngFn;
import 'package:ros_flutter_gui_app/display/robot.dart' hide WorldToLatLngFn;
import 'package:ros_flutter_gui_app/display/topology_line.dart' hide WorldToLatLngFn;
import 'package:ros_flutter_gui_app/global/setting.dart';
import 'package:ros_flutter_gui_app/provider/global_state.dart';
import 'package:ros_flutter_gui_app/provider/http_channel.dart';
import 'package:ros_flutter_gui_app/provider/mapping_channel.dart';
import 'package:ros_flutter_gui_app/provider/ws_channel.dart';
import 'package:ros_flutter_gui_app/language/l10n/gen/app_localizations.dart';

enum ObstacleEditTool {
  None,
  Brush,
  Eraser,
}

class TileMap extends StatefulWidget {
  final Function(NavPoint?)? onNavPointTap;
  final ValueChanged<TopologyRoute>? onRouteTap;
  final TopologyRoute? selectedRoute;
  final VoidCallback? onTap;
  final void Function(double worldX, double worldY)? onTapWorld;
  final bool enableMapInteraction;
  final bool editMode;
  final ObstacleEditTool obstacleEditTool;
  final double obstacleBrushSizeMeters;
  final void Function(NavPoint oldPoint, NavPoint newPoint)? onNavPointEditEnd;
  final void Function(Map<int, int> oldEdits, Map<int, int> newEdits)? onObstacleEditEnd;
  final String? selectedNavPointName;
  final bool followRobot;
  final bool enlargeNavPointMarkers;
  final String mapName;
  // 重定位：第 1 步拖/缩放地图找位置、点一下放机器人；之后地图锁住，只许缩放
  final bool relocMode;
  // 右侧被重定位面板遮住的宽度，可见区域中心据此左移
  final double relocRightInset;
  // 建图模式：不画瓦片和点位，改画实时地图（MappingChannel.liveMap）
  final bool liveMap;

  const TileMap({
    super.key,
    this.onNavPointTap,
    this.onRouteTap,
    this.selectedRoute,
    this.onTap,
    this.onTapWorld,
    this.enableMapInteraction = true,
    this.editMode = false,
    this.obstacleEditTool = ObstacleEditTool.None,
    this.obstacleBrushSizeMeters = 0.25,
    this.onNavPointEditEnd,
    this.onObstacleEditEnd,
    this.selectedNavPointName,
    this.followRobot = false,
    this.enlargeNavPointMarkers = false,
    this.mapName = '',
    this.relocMode = false,
    this.relocRightInset = 0,
    this.liveMap = false,
  });

  @override
  State<TileMap> createState() => TileMapState();
}

class TileMapState extends State<TileMap> {
  MapMeta? _meta;
  String? _error;
  final MapController _mapController = MapController();
  final ValueNotifier<TopologyMap> _topologyMap = ValueNotifier(TopologyMap(points: []));
  String _currentMapName = '';
  bool _isLoadingMeta = false;
  double _currentZoom = 2.0;
  final ValueNotifier<RobotPose?> relocPose = ValueNotifier(null);
  // 1 点位置、2 转方向、3 可确认
  final ValueNotifier<int> relocStep = ValueNotifier(1);
  final Map<String, NavPoint> _draggingNavPoints = {};
  final Map<String, NavPoint> _draggingNavPointsStart = {};
  final Map<int, int> _obstacleEdits = {};
  final Map<int, int> _obstacleStrokeOldEdits = {};
  final Map<int, int> _obstacleStrokeNewEdits = {};
  Offset? _lastObstaclePaintLocal;
  WsChannel? _wsChannelRef;
  GlobalState? _globalStateRef;
  ValueNotifier<TopologyMap>? _mapManagerTopologyRef;
  ValueNotifier<bool>? _manualCtrlRef;
  bool _robotFollowListenerAttached = false;
  bool _topologyListenerAttached = false;
  bool _manualRefreshListenerAttached = false;
  bool _mapTileStyleListenerAttached = false;
  Timer? _autoRefreshTimer;
  int _tileCacheBuster = DateTime.now().millisecondsSinceEpoch ~/ 5000;

  @override
  void initState() {
    super.initState();
    _syncMapDataFromWidget();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _wsChannelRef ??= context.read<WsChannel>();
    _globalStateRef ??= context.read<GlobalState>();
    _syncRobotFollowListener();
    _syncTopologyListener();
    _syncManualRefreshListener();
    _syncMapTileStyleListener();
  }

  @override
  void didUpdateWidget(TileMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncRobotFollowListener();
    _syncTopologyListener();
    _syncManualRefreshListener();
    if (oldWidget.mapName != widget.mapName || oldWidget.liveMap != widget.liveMap) {
      // 画笔按上一张图的格子编号记录，带到新图会落在错误位置
      _obstacleEdits.clear();
      _obstacleStrokeOldEdits.clear();
      _obstacleStrokeNewEdits.clear();
      _syncMapDataFromWidget();
    }
    if (widget.followRobot && !oldWidget.followRobot) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _snapCameraToRobot(zoom: 6.0));
    }
    if (widget.relocMode != oldWidget.relocMode) {
      // 放到帧后：build 期间改 ValueNotifier 会触发 markNeedsBuild 断言
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.relocMode) {
          _enterReloc();
        } else {
          relocPose.value = null;
        }
      });
    }
  }

  void _syncMapDataFromWidget() {
    _loadMetaByMapName();
  }

  Future<void> _loadMetaByMapName() async {
    if (!mounted) return;
    if (widget.liveMap) {
      setState(() {
        _meta = liveMapMeta;
        _error = null;
        _currentMapName = '';
      });
      _topologyMap.value = TopologyMap(points: []);
      WidgetsBinding.instance.addPostFrameCallback((_) => _snapCameraToRobot(zoom: liveMapInitialZoom));
      return;
    }
    if (_isLoadingMeta) return;
    _isLoadingMeta = true;
    try {
      final httpChannel = context.read<HttpChannel>();
      var targetMapName = widget.mapName;
      if (targetMapName.isEmpty) {
        targetMapName = await httpChannel.getCurrentMap();
      }
      final topologyMap = await httpChannel.getTopologyMap(
        mapName: targetMapName.isEmpty ? null : targetMapName,
      );
      final meta = await MapMeta.fetch(
        globalSetting.tileServerUrl,
        mapName: targetMapName.isEmpty ? null : targetMapName,
      );
      if (!mounted || widget.liveMap) return; // 加载途中进了建图模式，别把实时地图的坐标系盖掉
      final fromLive = identical(_meta, liveMapMeta);
      setState(() {
        _meta = meta;
        _error = null;
        _currentMapName = targetMapName;
      });
      _topologyMap.value = topologyMap;
      if (fromLive) {
        // 刚从建图模式回来：相机还停在建图坐标系里（位置、缩放都不对），按新图整张重新取景
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _mapController.fitCamera(CameraFit.bounds(
            bounds: LatLngBounds(
              worldToLatLng(meta, meta.originX, meta.originY + meta.height * meta.resolution),
              worldToLatLng(meta, meta.originX + meta.width * meta.resolution, meta.originY),
            ),
            padding: const EdgeInsets.all(24),
            maxZoom: meta.maxZoom.toDouble(),
          ));
        });
      }
      if (widget.followRobot) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _snapCameraToRobot(zoom: 6.0));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _meta = null;
        _error = e.toString();
        _currentMapName = widget.mapName;
      });
      _topologyMap.value = TopologyMap(points: []);
    } finally {
      _isLoadingMeta = false;
    }
  }

  void _syncRobotFollowListener() {
    final ws = _wsChannelRef;
    if (ws == null) return;
    final want = widget.followRobot;
    if (want && !_robotFollowListenerAttached) {
      _robotFollowListenerAttached = true;
      ws.robotPoseMap.addListener(_onRobotPoseForFollow);
    } else if (!want && _robotFollowListenerAttached) {
      ws.robotPoseMap.removeListener(_onRobotPoseForFollow);
      _robotFollowListenerAttached = false;
    }
  }

  void _syncTopologyListener() {
    final ws = _wsChannelRef;
    if (ws == null) return;
    final notifier = ws.mapManager.topologyMap;
    if (_mapManagerTopologyRef != notifier) {
      if (_topologyListenerAttached && _mapManagerTopologyRef != null) {
        _mapManagerTopologyRef!.removeListener(_onMapManagerTopologyChanged);
      }
      _mapManagerTopologyRef = notifier;
      _topologyListenerAttached = false;
    }
    if (!_topologyListenerAttached) {
      notifier.addListener(_onMapManagerTopologyChanged);
      _topologyListenerAttached = true;
    }
  }

  void _onMapManagerTopologyChanged() {
    final notifier = _mapManagerTopologyRef;
    if (!mounted || notifier == null) return;
    _topologyMap.value = notifier.value;
  }

  void _syncMapTileStyleListener() {
    if (!_mapTileStyleListenerAttached) {
      globalSetting.MapTileStyleEpoch.addListener(_onMapTileStyleChanged);
      _mapTileStyleListenerAttached = true;
    }
  }

  void _onMapTileStyleChanged() {
    if (!mounted) return;
    setState(() {
      _tileCacheBuster = DateTime.now().millisecondsSinceEpoch;
    });
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = null;
    if (_manualRefreshListenerAttached && _manualCtrlRef != null) {
      _manualCtrlRef!.removeListener(_onManualControlChanged);
      _manualRefreshListenerAttached = false;
    }
    if (_mapTileStyleListenerAttached) {
      globalSetting.MapTileStyleEpoch.removeListener(_onMapTileStyleChanged);
      _mapTileStyleListenerAttached = false;
    }
    if (_robotFollowListenerAttached && _wsChannelRef != null) {
      _wsChannelRef!.robotPoseMap.removeListener(_onRobotPoseForFollow);
      _robotFollowListenerAttached = false;
    }
    if (_topologyListenerAttached && _mapManagerTopologyRef != null) {
      _mapManagerTopologyRef!.removeListener(_onMapManagerTopologyChanged);
      _topologyListenerAttached = false;
    }
    _topologyMap.dispose();
    relocPose.dispose();
    relocStep.dispose();
    super.dispose();
  }

  void _syncManualRefreshListener() {
    final gs = _globalStateRef;
    if (gs == null) return;
    final notifier = gs.isManualCtrl;
    if (_manualCtrlRef != notifier) {
      if (_manualRefreshListenerAttached && _manualCtrlRef != null) {
        _manualCtrlRef!.removeListener(_onManualControlChanged);
      }
      _manualCtrlRef = notifier;
      _manualRefreshListenerAttached = false;
    }
    if (!_manualRefreshListenerAttached) {
      notifier.addListener(_onManualControlChanged);
      _manualRefreshListenerAttached = true;
    }
    _setAutoRefreshEnabled(notifier.value);
  }

  void _onManualControlChanged() {
    final notifier = _manualCtrlRef;
    if (notifier == null) return;
    _setAutoRefreshEnabled(notifier.value);
  }

  // 原本这里有个 5s 定时器，遥控期间不断改 _tileCacheBuster 来强制刷新瓦片 —— 那是整图
  // 闪烁的根源，而且 localization 下地图本就是静态的，遥控时根本没有需要刷新的东西。
  // 现在 _tileCacheBuster 只在"地图保存成功"这个离散事件上变（见 _onMapTileStyleChanged），
  // 定时刷新彻底取消。
  void _setAutoRefreshEnabled(bool enabled) {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = null;
  }

  void _onRobotPoseForFollow() {
    if (!mounted || !widget.followRobot || _meta == null) return;
    final zoom = _mapController.camera.zoom;
    _snapCameraToRobot(zoom: zoom);
  }

  void _snapCameraToRobot({required double zoom}) {
    final meta = _meta;
    final ws = _wsChannelRef;
    if (!mounted || meta == null || ws == null) return;
    final pose = ws.robotPoseMap.value;
    _mapController.move(
      worldToLatLng(meta, pose.x, pose.y),
      zoom,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => _syncMapDataFromWidget(),
              child: Text(AppLocalizations.of(context)!.retry),
            ),
          ],
        ),
      );
    }
    if (_meta == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final meta = _meta!;
    final crs = createLocalMapCrs(meta);
    final sw = worldToLatLng(
      meta,
      meta.originX,
      meta.originY + meta.height * meta.resolution,
    );
    final ne = worldToLatLng(
      meta,
      meta.originX + meta.width * meta.resolution,
      meta.originY,
    );
    var mapBounds = LatLngBounds(sw, ne);
    if (widget.liveMap) {
      // 建图坐标系是 205 m 的大方块，按它取景整张新图只剩几个像素；改成取景车周围 ±6 m
      final p = _wsChannelRef?.robotPoseMap.value;
      final cx = p?.x ?? 0;
      final cy = p?.y ?? 0;
      mapBounds = LatLngBounds(worldToLatLng(meta, cx - 6, cy - 6), worldToLatLng(meta, cx + 6, cy + 6));
    }

    return ValueListenableBuilder<Mode>(
      valueListenable: context.read<GlobalState>().mode,
      builder: (context, mode, _) {
        final enableObstacleEdit = widget.obstacleEditTool != ObstacleEditTool.None;
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (e) {
            if (!enableObstacleEdit) return;
            _obstacleStrokeOldEdits.clear();
            _obstacleStrokeNewEdits.clear();
            _lastObstaclePaintLocal = e.localPosition;
            _paintObstacleAtLocal(e.localPosition);
          },
          onPointerMove: (e) {
            if (!enableObstacleEdit) return;
            final prev = _lastObstaclePaintLocal;
            _lastObstaclePaintLocal = e.localPosition;
            if (prev != null) {
              const stepPx = 6.0;
              final d = (e.localPosition - prev).distance;
              final steps = (d / stepPx).ceil().clamp(1, 64);
              for (var i = 1; i <= steps; i++) {
                final t = i / steps;
                _paintObstacleAtLocal(Offset(
                  prev.dx + (e.localPosition.dx - prev.dx) * t,
                  prev.dy + (e.localPosition.dy - prev.dy) * t,
                ));
              }
            } else {
              _paintObstacleAtLocal(e.localPosition);
            }
          },
          onPointerUp: (_) {
            if (!enableObstacleEdit) return;
            _lastObstaclePaintLocal = null;
            if (widget.onObstacleEditEnd != null &&
                _obstacleStrokeNewEdits.isNotEmpty) {
              widget.onObstacleEditEnd!(
                Map<int, int>.from(_obstacleStrokeOldEdits),
                Map<int, int>.from(_obstacleStrokeNewEdits),
              );
            }
            _obstacleStrokeOldEdits.clear();
            _obstacleStrokeNewEdits.clear();
          },
          onPointerCancel: (_) {
            _lastObstaclePaintLocal = null;
            _obstacleStrokeOldEdits.clear();
            _obstacleStrokeNewEdits.clear();
          },
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              backgroundColor: globalSetting.mapTileUnknownColor,
              crs: crs,
              initialCameraFit: CameraFit.bounds(
                bounds: mapBounds,
                padding: const EdgeInsets.all(24),
                maxZoom: meta.maxZoom.toDouble(),
              ),
              minZoom: 0,
              maxZoom: meta.maxZoom.toDouble(),
              cameraConstraint: const CameraConstraint.unconstrained(),
              onMapEvent: (event) {
                if (event is MapEventWithMove) {
                  _currentZoom = event.camera.zoom;
                }
                if (widget.relocMode) _onRelocMapEvent(event);
              },
              onTap: (tapPosition, latLng) {
                if (widget.relocMode) {
                  if (relocStep.value == 1) {
                    final world = latLngToWorld(meta, latLng);
                    _relocPlaceAt(world.x, world.y);
                  }
                  return;
                }
                widget.onTap?.call();
                _handleTap(latLng);
              },
              interactionOptions: InteractionOptions(
                // 重定位第 1 步地图随便拖、缩放（不旋转）；放好位置后只许缩放，位置不再被手势改掉
                flags: !widget.enableMapInteraction
                    ? InteractiveFlag.none
                    : !widget.relocMode
                        ? InteractiveFlag.all
                        : relocStep.value == 1
                            ? InteractiveFlag.all & ~InteractiveFlag.rotate
                            : InteractiveFlag.pinchZoom |
                                InteractiveFlag.scrollWheelZoom |
                                InteractiveFlag.doubleTapZoom,
              ),
            ),
            children: [
              if (!widget.liveMap)
                TileLayer(
                  // key 里**不能**放 _tileCacheBuster：它一变整个瓦片图层就连同 key 一起重建、
                  // 清空 fallback 缓存 → 小图(请求高 zoom 而瓦片只生成到 z=5)整图空白闪烁。
                  // 但 URL 里**必须**放：后端保存画笔后瓦片是原地重写的，URL 不变浏览器就一直
                  // 吃缓存、画笔不显示。所以 key 保持稳定、只让 URL 带上 ?_ts=。
                  // _tileCacheBuster 现在只在"地图保存成功"时变一次，不再有 5s 定时器。
                  key: ValueKey('tile_layer_$_currentMapName'),
                  keepBuffer: 8,
                  urlTemplate: _currentMapName.isNotEmpty
                      ? '${globalSetting.tileServerUrl}/tiles/{map_name}/{z}/{x}/{y}.png?_ts=$_tileCacheBuster'
                      : '${globalSetting.tileServerUrl}/tiles/{z}/{x}/{y}.png?_ts=$_tileCacheBuster',
                  additionalOptions: {'map_name': _currentMapName},
                  userAgentPackageName: 'ros_flutter_gui_app',
                  tileBounds: getTileBounds(),
                  tileProvider: NetworkTileProvider(
                    cachingProvider: const DisabledMapCachingProvider(),
                  ),
                  tileBuilder: (context, child, tileImage) {
                    if (tileImage.imageInfo?.image != null && !tileImage.loadError) {
                      return RawImage(
                        image: tileImage.imageInfo!.image,
                        fit: BoxFit.fill,
                        filterQuality: FilterQuality.none,
                        opacity: tileImage.opacity == 1
                            ? null
                            : AlwaysStoppedAnimation(tileImage.opacity),
                      );
                    }
                    return child;
                  },
                ),
              _buildOverlayLayers(meta),
            ],
          ),
        );
      },
    );
  }

  void _handleTap(LatLng latLng) {
    if (_meta == null) return;
    final world = latLngToWorld(_meta!, latLng);
    final worldX = world.x;
    final worldY = world.y;
    widget.onTapWorld?.call(worldX, worldY);

    final navPoints = _topologyMap.value.points;
    const hitRadius = 0.5;
    for (final p in navPoints) {
      if ((p.x - worldX).abs() < hitRadius && (p.y - worldY).abs() < hitRadius) {
        widget.onNavPointTap?.call(p);
        return;
      }
    }
    widget.onNavPointTap?.call(null);
  }

  WorldToLatLngFn _worldToLatLng(MapMeta meta) => (x, y) => worldToLatLng(meta, x, y);

  Map<int, int> getObstacleEdits() => Map.unmodifiable(_obstacleEdits);

  void clearObstacleEdits() {
    if (_obstacleEdits.isEmpty) return;
    setState(() {
      _obstacleEdits.clear();
    });
  }

  void applyObstacleEdits(Map<int, int> edits) {
    if (edits.isEmpty) return;
    setState(() {
      for (final entry in edits.entries) {
        final key = entry.key;
        final value = entry.value;
        // value 0 表示清除；100 表示障碍物。
        // 为了让“原图障碍”也能被覆盖，这里要显式存储 0。
        if (value < 0) {
          _obstacleEdits.remove(key);   // -1 = 这一笔之前本没改动：撤销后不发这一格，磁盘上原样保留
        } else {
          _obstacleEdits[key] = value;
        }
      }
    });
  }

  void _paintObstacleAtLocal(Offset localPosition) {
    final meta = _meta;
    if (meta == null) return;
    final tool = widget.obstacleEditTool;
    if (tool == ObstacleEditTool.None) return;
    final camera = _mapController.camera;

    final latLng = camera.unprojectAtZoom(localPosition + camera.pixelOrigin);
    final world = latLngToWorld(meta, latLng);
    _applyObstacleBrush(world.x, world.y);
  }

  void _applyObstacleBrush(double worldX, double worldY) {
    final meta = _meta;
    if (meta == null) return;

    final tool = widget.obstacleEditTool;
    if (tool == ObstacleEditTool.None) return;
    // 障碍物编辑值语义：
    // 100: 有障碍物（黑色单元）
    // 0: 无障碍物（白色单元，表示清除）
    // 100: 有障碍（黑色）；0: 无障碍（白色，覆盖原障碍）
    final value = tool == ObstacleEditTool.Brush ? 100 : 0;

    final res = meta.resolution;
    final radius = widget.obstacleBrushSizeMeters;
    final rCells = (radius / res).ceil();
    final centerCol = ((worldX - meta.originX) / res).floor();
    final centerRow = ((worldY - meta.originY) / res).floor();

    bool changed = false;
    for (var dy = -rCells; dy <= rCells; dy++) {
      for (var dx = -rCells; dx <= rCells; dx++) {
        final col = centerCol + dx;
        final row = centerRow + dy;
        if (col < 0 || col >= meta.width || row < 0 || row >= meta.height) continue;
        final cx = meta.originX + (col + 0.5) * res;
        final cy = meta.originY + (row + 0.5) * res;
        final ddx = cx - worldX;
        final ddy = cy - worldY;
        if (ddx * ddx + ddy * ddy > radius * radius) continue;

        final key = row * meta.width + col;
        final hasPrev = _obstacleEdits.containsKey(key);
        final prev = hasPrev ? (_obstacleEdits[key] as int) : 0;
        if (hasPrev && prev == value) continue;

        _obstacleStrokeOldEdits[key] ??= hasPrev ? prev : -1;
        _obstacleEdits[key] = value;
        _obstacleStrokeNewEdits[key] = value;
        changed = true;
      }
    }
    if (changed && mounted) setState(() {});
  }

  Widget _buildOverlayLayers(MapMeta meta) {
    final toLatLng = _worldToLatLng(meta);
    return Consumer2<WsChannel, GlobalState>(
      builder: (context, wsChannel, globalState, _) {
        final layers = <Widget>[];

        // 建图时导航已停：代价地图、路径、车身轮廓都是停之前最后一帧，不画
        final nav = !widget.liveMap;
        if (widget.liveMap) {
          layers.add(ValueListenableBuilder<LiveMap?>(
            valueListenable: context.read<MappingChannel>().liveMap,
            builder: (_, m, __) => buildLiveMapLayer(m, toLatLng),
          ));
        }

        if (nav && globalState.isLayerVisible('localCostmap')) {
          layers.add(ValueListenableBuilder(
            valueListenable: wsChannel.localCostmap,
            builder: (_, cm, ___) => buildLocalCostMapOverlayLayer(
                  cm,
                  0.5,
                  toLatLng,
                  globalState.localCostmapMapStyle(),
                ),
          ));
        }
        if (_obstacleEdits.isNotEmpty) {
          layers.add(_buildObstacleEditLayer(meta, toLatLng));
        }

        if (nav && !widget.editMode && globalState.isLayerVisible('globalPath')) {
          final pathColor = globalState.layerColorFor(
              'globalPath', const Color(0xFF2196F3));
          layers.add(ValueListenableBuilder<List<vm.Vector2>>(
            valueListenable: wsChannel.globalPath,
            builder: (_, path, __) => buildPathLayer(
              path.map((p) => worldToLatLng(meta, p.x, p.y)).toList(),
              pathColor,
            ),
          ));
        }

        if (nav && !widget.editMode && globalState.isLayerVisible('localPath')) {
          final pathColor =
              globalState.layerColorFor('localPath', Colors.green);
          layers.add(ValueListenableBuilder<List<vm.Vector2>>(
            valueListenable: wsChannel.localPath,
            builder: (_, path, __) => buildPathLayer(
              path.map((p) => worldToLatLng(meta, p.x, p.y)).toList(),
              pathColor,
            ),
          ));
        }

        if (nav && !widget.editMode && globalState.isLayerVisible('tracePath')) {
          final pathColor =
              globalState.layerColorFor('tracePath', Colors.yellow);
          layers.add(ValueListenableBuilder<List<vm.Vector2>>(
            valueListenable: wsChannel.tracePath,
            builder: (_, path, __) => buildPathLayer(
              path.map((p) => worldToLatLng(meta, p.x, p.y)).toList(),
              pathColor,
            ),
          ));
        }

        if (!widget.editMode && globalState.isLayerVisible('laser')) {
          final laserColor =
              globalState.layerColorFor('laser', Colors.red);
          final dotR = globalState.layerLaserDotRadius();
          layers.add(ValueListenableBuilder<RobotPose?>(
            valueListenable: relocPose,
            builder: (_, reloc, __) => ValueListenableBuilder(
              valueListenable: wsChannel.laserPointData,
              builder: (_, ___, ____) => buildLaserLayer(
                wsChannel,
                toLatLng,
                robotPoseOverride: reloc,
                color: laserColor,
                dotRadius: dotR,
              ),
            ),
          ));
        }
        if (globalState.isLayerVisible('pointCloud')) {
          layers.add(ValueListenableBuilder(
            valueListenable: wsChannel.pointCloud2Data,
            builder: (_, __, ___) => buildPointCloudLayer(wsChannel, toLatLng),
          ));
        }
        if (nav && !widget.editMode &&
            globalState.isLayerVisible('robotFootprint')) {
          layers.add(ValueListenableBuilder<List<vm.Vector2>>(
            valueListenable: wsChannel.robotFootprint,
            builder: (_, __, ___) => buildRobotFootprintLayer(wsChannel, toLatLng),
          ));
        }
        if (!widget.liveMap && globalState.isLayerVisible('topology')) {
          layers.add(ValueListenableBuilder(
            valueListenable: _topologyMap,
            builder: (_, topologyMap, ___) {
              final navPoints = topologyMap.points
                  .map((p) => _draggingNavPoints[p.name] ?? p)
                  .toList();
              return buildTopologyLineLayer(
                navPoints,
                topologyMap.routes,
                toLatLng,
                // 重定位时点到点位图标也算"放位置"，不弹点位信息
                onNavPointTap: widget.relocMode
                    ? (p) {
                        if (p != null && relocStep.value == 1) _relocPlaceAt(p.x, p.y);
                      }
                    : widget.onNavPointTap,
                onRouteTap: widget.relocMode ? null : widget.onRouteTap,
                isEditMode: widget.editMode,
                enlargeNavPointMarkers: widget.enlargeNavPointMarkers,
                selectedNavPointName: widget.selectedNavPointName,
                selectedRoute: widget.selectedRoute,
                onNavPointChanged: widget.editMode
                    ? (updated) {
                        final base = _draggingNavPoints[updated.name] ?? updated;
                        final dragging = NavPoint(
                          name: updated.name,
                          x: base.x,
                          y: base.y,
                          theta: updated.theta,
                          type: base.type,
                        );
                        _draggingNavPoints[updated.name] = dragging;
                        _draggingNavPointsStart[updated.name] ??=
                            wsChannel.mapManager.getNavPoint(updated.name) ?? updated;
                        setState(() {});
                      }
                    : null,
                onNavPointMoveDelta: widget.editMode
                    ? (point, delta) {
                        final meta = _meta;
                        if (meta == null) return;
                        final camera = _mapController.camera;
                        final base = _draggingNavPoints[point.name] ?? point;
                        final currentLatLng = toLatLng(base.x, base.y);
                        final currentOffset =
                            camera.getOffsetFromOrigin(currentLatLng);
                        final newLatLng = camera.unprojectAtZoom(
                          currentOffset + delta + camera.pixelOrigin,
                        );
                        final world = latLngToWorld(meta, newLatLng);
                        final newX = world.x;
                        final newY = world.y;
                        final dragging = NavPoint(
                          name: point.name,
                          x: newX,
                          y: newY,
                          theta: base.theta,
                          type: base.type,
                        );
                        _draggingNavPoints[point.name] = dragging;
                        _draggingNavPointsStart[point.name] ??= point;
                        widget.onNavPointTap?.call(dragging);
                        setState(() {});
                      }
                    : null,
                onNavPointThetaEnd: widget.editMode
                    ? (p) {
                        final start = _draggingNavPointsStart[p.name];
                        final current = _draggingNavPoints[p.name] ?? p;
                        if (start != null) {
                          widget.onNavPointEditEnd?.call(start, current);
                        }
                        _draggingNavPoints.remove(p.name);
                        _draggingNavPointsStart.remove(p.name);
                        setState(() {});
                      }
                    : null,
                onNavPointMoveEnd: widget.editMode
                    ? (p) {
                        final start = _draggingNavPointsStart[p.name];
                        final current = _draggingNavPoints[p.name] ?? p;
                        if (start != null) {
                          widget.onNavPointEditEnd?.call(start, current);
                        }
                        _draggingNavPoints.remove(p.name);
                        _draggingNavPointsStart.remove(p.name);
                        setState(() {});
                      }
                    : null,
              );
            },
          ));
        }

        if(!widget.editMode) {

        layers.add(ValueListenableBuilder(
          valueListenable: wsChannel.robotPoseMap,
          builder: (_, __, ___) => ValueListenableBuilder<RobotPose?>(
            valueListenable: relocPose,
            builder: (_, reloc, ___) {
              final robotLayer = buildRobotMarkerLayer(
                wsChannel,
                toLatLng,
                poseOverride: reloc,
                sizeScale: reloc != null ? 1.5 : 1.0,
              );
              if (reloc == null) return robotLayer;
              return Stack(children: [
                MarkerLayer(markers: [
                  Marker(
                    point: toLatLng(reloc.x, reloc.y),
                    width: 100,
                    height: 100,
                    child: const IgnorePointer(
                      child: CustomPaint(painter: _RelocCrosshairPainter()),
                    ),
                  ),
                ]),
                robotLayer,
              ]);
            },
          ),
        ));
        }

        return Stack(children: layers);
      },
    );
  }

  Widget _buildObstacleEditLayer(MapMeta meta, WorldToLatLngFn toLatLng) {
    final res = meta.resolution;
    final polygons = <Polygon>[];
    _obstacleEdits.forEach((key, value) {
      final col = key % meta.width;
      final row = key ~/ meta.width;
      final cx = meta.originX + col * res;
      final cy = meta.originY + row * res;
      final color = value > 0
          ? const Color(0xFF000000)
          : const Color(0xFFFFFFFF);
      polygons.add(Polygon(
        points: [
          toLatLng(cx, cy),
          toLatLng(cx + res, cy),
          toLatLng(cx + res, cy + res),
          toLatLng(cx, cy + res),
        ],
        color: color,
        borderColor: color,
        borderStrokeWidth: 0,
      ));
    });

    if (polygons.isEmpty) return const SizedBox.shrink();
    return PolygonLayer(polygons: polygons);
  }

  void moveToRobot() {
    if (_meta != null) {
      _snapCameraToRobot(zoom: 6.0);
    }
  }

  void zoomIn() {
    _mapController.move(_mapController.camera.center, _currentZoom + 0.5);
  }

  void zoomOut() {
    _mapController.move(_mapController.camera.center, _currentZoom - 0.5);
  }

  Future<void> reloadMeta() async {
    await _loadMetaByMapName();
  }


  RobotPose getRelocRobotPose() {
    return relocPose.value ?? context.read<WsChannel>().robotPoseMap.value;
  }

  void setRelocTheta(double theta) {
    final p = relocPose.value;
    if (p == null) return;
    relocPose.value = RobotPose(p.x, p.y, theta);
    if (relocStep.value == 2) relocStep.value = 3;
  }

  void _enterReloc() {
    final pose = context.read<WsChannel>().robotPoseMap.value;
    relocPose.value = RobotPose(pose.x, pose.y, pose.theta);
    setState(() => relocStep.value = 1);
    _centerOnReloc();
  }

  // 面板上点「重选」：回到第 1 步，地图又能拖
  void relocBackToStep1() {
    setState(() => relocStep.value = 1);
  }

  // 第 1 步点中的位置就是机器人位置，点完进入第 2 步、地图锁住
  void _relocPlaceAt(double x, double y) {
    final theta = relocPose.value?.theta ?? 0;
    relocPose.value = RobotPose(x, y, theta);
    setState(() => relocStep.value = 2);
    _centerOnReloc();
  }

  void _centerOnReloc() {
    final meta = _meta;
    final p = relocPose.value;
    if (meta == null || p == null) return;
    _mapController.move(
      worldToLatLng(meta, p.x, p.y),
      _mapController.camera.zoom,
      offset: Offset(-widget.relocRightInset / 2, 0),
    );
  }

  void _onRelocMapEvent(MapEvent event) {
    if (relocStep.value == 1) return;
    if (event is MapEventScrollWheelZoom ||
        event is MapEventDoubleTapZoomEnd ||
        (event is MapEventMoveEnd && event.source == MapEventSource.multiFingerEnd)) {
      // 第 2 步起只许缩放；缩放绕手指/光标进行会把机器人带离中心，缩放完再拉回来
      WidgetsBinding.instance.addPostFrameCallback((_) => _centerOnReloc());
    }
  }

  void flushDraggingNavPoints() {
    if (_draggingNavPoints.isEmpty) return;
    final wsChannel = context.read<WsChannel>();
    final mapManager = wsChannel.mapManager;
    _draggingNavPoints.forEach((name, navPoint) {
      mapManager.updateNavPoint(name, navPoint);
    });
    _draggingNavPoints.clear();
  }
}


/// 重定位时围着机器人的四段准星，提示"机器人固定在这里"。
class _RelocCrosshairPainter extends CustomPainter {
  const _RelocCrosshairPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = const Color(0xCC282C34)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final d in const [Offset(1, 0), Offset(-1, 0), Offset(0, 1), Offset(0, -1)]) {
      canvas.drawLine(c + d * 36, c + d * 48, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RelocCrosshairPainter oldDelegate) => false;
}
