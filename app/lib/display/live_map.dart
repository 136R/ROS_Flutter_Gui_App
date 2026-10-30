import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:ros_flutter_gui_app/basic/tile_map_meta.dart';
import 'package:ros_flutter_gui_app/display/grid.dart' show WorldToLatLngFn;
import 'package:ros_flutter_gui_app/provider/mapping_channel.dart';

/// 建图模式下 TileMap 用的坐标系：以 map 原点为中心、边长约 205 m 的方块。
/// 瓦片坐标系是按当前地图的范围建的，超出范围的点会被压到边上；建图时新图的范围事先不知道，
/// 所以给一块足够大的固定范围（slam 建图的 map 原点就是开始建图时里程计的原点）。
final MapMeta liveMapMeta = MapMeta(
  resolution: 0.05,
  originX: -102.4,
  originY: -102.4,
  width: 4096,
  height: 4096,
  maxZoom: 9, // 4096 格 = 256 × 2^4，再加 5 级放大
  extraZoomLevels: 5,
);

/// 默认缩放：一格 4 个像素，手机横屏约看 11 m 宽。
const double liveMapInitialZoom = 6.0;

Widget buildLiveMapLayer(LiveMap? m, WorldToLatLngFn toLatLng) {
  if (m == null) return const SizedBox.shrink();
  return OverlayImageLayer(
    overlayImages: [
      OverlayImage(
        bounds: LatLngBounds(
          toLatLng(m.originX, m.originY),
          toLatLng(m.originX + m.width * m.resolution, m.originY + m.height * m.resolution),
        ),
        imageProvider: m.image,
        // 新一帧解码出来之前先留着旧的，否则每 2 秒闪一下
        gaplessPlayback: true,
        filterQuality: FilterQuality.none,
      ),
    ],
  );
}
