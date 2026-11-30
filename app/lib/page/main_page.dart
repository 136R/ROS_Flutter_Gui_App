import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:oktoast/oktoast.dart';
import 'package:provider/provider.dart';
import 'package:ros_flutter_gui_app/display/tile_map.dart';
import 'package:ros_flutter_gui_app/provider/global_state.dart';
import 'package:ros_flutter_gui_app/provider/http_channel.dart';
import 'package:ros_flutter_gui_app/provider/ws_channel.dart';
import 'package:ros_flutter_gui_app/basic/action_status.dart';
import 'package:ros_flutter_gui_app/basic/RobotPose.dart';
import 'package:ros_flutter_gui_app/page/map_edit_page.dart';
import 'package:ros_flutter_gui_app/basic/nav_point.dart';
import 'package:ros_flutter_gui_app/basic/topology_map.dart';
import 'package:toastification/toastification.dart';
import 'package:ros_flutter_gui_app/global/setting.dart';
import 'package:ros_flutter_gui_app/page/gamepad_widget.dart';
import 'package:ros_flutter_gui_app/page/camera_view.dart';
import 'package:ros_flutter_gui_app/basic/diagnostic_status.dart';
import 'package:ros_flutter_gui_app/page/diagnostic_page.dart';
import 'package:ros_flutter_gui_app/provider/diagnostic_manager.dart';
import 'package:ros_flutter_gui_app/language/l10n/gen/app_localizations.dart';
import 'package:ros_flutter_gui_app/page/setting_page.dart';
import 'package:ros_flutter_gui_app/page/ssh_quick_commands_page.dart';
import 'package:ros_flutter_gui_app/page/ssh_terminal_page.dart';
import 'package:ros_flutter_gui_app/page/ssh_widgets.dart';
import 'package:ros_flutter_gui_app/page/task_card.dart';
import 'package:ros_flutter_gui_app/page/reloc_panel.dart';
import 'package:ros_flutter_gui_app/global/fullscreen.dart';
import 'package:ros_flutter_gui_app/provider/task_channel.dart';
import 'package:ros_flutter_gui_app/provider/mapping_channel.dart';
import 'package:ros_flutter_gui_app/page/mapping_panel.dart';

// 静止时里程计有 ±0.001 级噪声，toStringAsFixed 会显示成 -0.00，统一成 0.00
String _fmtSpeed(double v) {
  final s = v.toStringAsFixed(2);
  return s == '-0.00' ? '0.00' : s;
}

// 速度读数：里程计 100 Hz 直接刷新会乱跳，改成取最近 0.5 s 平均、每 0.25 s 刷新一次；
// 宽度按最长读数（widest）撑开，数字位数变了也不挤动旁边的框
class _SmoothedSpeedText extends StatefulWidget {
  const _SmoothedSpeedText({
    required this.speed,
    required this.widest,
    required this.format,
  });

  final ValueListenable<RobotSpeed> speed;
  final String widest;
  final String Function(double vx, double vw) format;

  @override
  State<_SmoothedSpeedText> createState() => _SmoothedSpeedTextState();
}

class _SmoothedSpeedTextState extends State<_SmoothedSpeedText> {
  final List<(int, double, double)> _samples = [];
  Timer? _timer;
  double _vx = 0;
  double _vw = 0;

  @override
  void initState() {
    super.initState();
    widget.speed.addListener(_onSpeed);
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _refresh());
  }

  @override
  void dispose() {
    widget.speed.removeListener(_onSpeed);
    _timer?.cancel();
    super.dispose();
  }

  void _onSpeed() {
    final s = widget.speed.value;
    _samples.add((DateTime.now().millisecondsSinceEpoch, s.vx, s.vw));
  }

  void _refresh() {
    final cutoff = DateTime.now().millisecondsSinceEpoch - 500;
    _samples.removeWhere((e) => e.$1 < cutoff);
    double vx, vw;
    if (_samples.isEmpty) {
      // 没新数据（断线时会被置 0）就显示最后一次的值
      vx = widget.speed.value.vx;
      vw = widget.speed.value.vw;
    } else {
      vx = _samples.fold(0.0, (a, e) => a + e.$2) / _samples.length;
      vw = _samples.fold(0.0, (a, e) => a + e.$3) / _samples.length;
    }
    if (vx == _vx && vw == _vw) return;
    setState(() {
      _vx = vx;
      _vw = vw;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.centerRight,
      children: [
        Opacity(opacity: 0, child: Text(widget.widest)),
        Text(widget.format(_vx, _vw)),
      ],
    );
  }
}

class MainFlamePage extends StatefulWidget {
  @override
  _MainFlamePageState createState() => _MainFlamePageState();
}

class _MainFlamePageState extends State<MainFlamePage> {
  final GlobalKey<TileMapState> _tileMapKey = GlobalKey<TileMapState>();
  bool showCamera = false;
  NavPoint? selectedNavPoint;
  TopologyRoute? _selectedRoute;
  RouteInfo? _editingRouteInfo;
  bool _isRecoveringConnection = false;
  bool _sshRailExpanded = false;
  ModeStatus? _lastModeStatus;
  MappingChannel? _mappingChannel;

  // 相机相关变量
  Offset camPosition = Offset(30, 10); // 初始位置
  bool isCamFullscreen = false; // 是否全屏
  Offset camPreviousPosition = Offset(30, 10); // 保存进入全屏前的位置
  late double camWidgetWidth;
  late double camWidgetHeight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _recoverConnectionIfNeeded();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<GlobalState>().loadLayerSettings();
      _setupDiagnosticListener();
      context.read<TaskChannel>().start();   // 1Hz 轮询任务层的 :8090
      _mappingChannel = context.read<MappingChannel>()
        ..status.addListener(_onModeStatus)
        ..start();                           // 1Hz 轮询模式管家（经后端 /mode/status）
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        final httpChannel = context.read<HttpChannel>();
        final mapManager = context.read<WsChannel>().mapManager;
        final topo = await httpChannel.getTopologyMap();
        mapManager.updateTopologyMap(topo);
      } catch (_) {}
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final screenSize = MediaQuery.of(context).size;
        camWidgetWidth = screenSize.width / 3.5;
        camWidgetHeight = camWidgetWidth / (globalSetting.imageWidth / globalSetting.imageHeight);
      }
    });
  }

  Future<void> _recoverConnectionIfNeeded() async {
    if (!mounted || _isRecoveringConnection) return;
    final wsChannel = context.read<WsChannel>();
    if (wsChannel.rosConnectState_ == Status.connected ||
        wsChannel.rosConnectState_ == Status.connecting) {
      return;
    }

    _isRecoveringConnection = true;
    try {
      final host = globalSetting.robotIp.trim();
      final port = int.tryParse(globalSetting.httpServerPort.trim()) ?? 8080;
      if (host.isEmpty) {
        _redirectToConnectPage();
        return;
      }

      String error = '';
      const maxAttempts = 4;
      for (int i = 0; i < maxAttempts; i++) {
        if (!mounted) return;
        error = await wsChannel.connectBackend(host, port);
        if (error.isEmpty) {
          return;
        }
        if (i < maxAttempts - 1) {
          await Future<void>.delayed(Duration(milliseconds: 350 * (i + 1)));
        }
      }

      if (!mounted) return;
      toastification.show(
        context: context,
        title: Text(AppLocalizations.of(context)!.init_error(error)),
        autoCloseDuration: const Duration(seconds: 4),
      );
      _redirectToConnectPage();
    } finally {
      _isRecoveringConnection = false;
    }
  }

  // 建图 / 导航模式切换的善后：报错、回到导航后重新加载新图并提示下一步
  void _onModeStatus() {
    final st = _mappingChannel?.status.value;
    final prev = _lastModeStatus;
    if (st == null || !mounted) return;
    _lastModeStatus = st;
    if (st.isMapping && prev?.isMapping != true) {
      final globalState = context.read<GlobalState>();
      final wsChannel = context.read<WsChannel>();
      wsChannel.setVx(0);
      wsChannel.setVy(0);
      wsChannel.setVw(0);
      if (!globalState.isManualCtrl.value) {
        globalState.isManualCtrl.value = true;
        wsChannel.startMunalCtrl();
      }
      if (globalState.mode.value == Mode.reloc) globalState.mode.value = Mode.normal;
      setState(() {});
    }
    final l10n = AppLocalizations.of(context)!;
    if (st.error.isNotEmpty && st.error != prev?.error && st.mappingProgress?.failed != true) {
      toastification.show(
        context: context,
        type: ToastificationType.error,
        alignment: Alignment.topCenter,
        title: Text(st.error),
        autoCloseDuration: const Duration(seconds: 8),
      );
    }
    if (prev == null || prev.isMapping == st.isMapping) return;
    final globalState = context.read<GlobalState>();
    if (globalState.mode.value == Mode.reloc) globalState.mode.value = Mode.normal;
    if (st.isMapping) return;
    _reloadData();
    if (st.needReloc) {
      toastification.show(
        context: context,
        type: ToastificationType.warning,
        alignment: Alignment.topCenter,
        title: Text(l10n.mapping_need_reloc),
        autoCloseDuration: const Duration(seconds: 8),
      );
    } else if (prev.saved != null) {
      toastification.show(
        context: context,
        type: ToastificationType.success,
        alignment: Alignment.topCenter,
        title: Text(l10n.mapping_nav_ready(prev.saved!)),
        description: Text(l10n.mapping_no_points_hint),
        autoCloseDuration: const Duration(seconds: 15),
      );
    }
  }

  void _redirectToConnectPage() {
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, "/connect", (route) => false);
  }

  Widget _MapToolbarShell(
    ThemeData theme, {
    required Widget child,
    Color? backgroundColor,
  }) {
    final ColorScheme scheme = theme.colorScheme;
    return Material(
      elevation: 0,
      shadowColor: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      color: backgroundColor ?? scheme.surfaceContainerHigh.withOpacity(0.55),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  Future<void> _reloadData() async {
    try {
      final httpChannel = context.read<HttpChannel>();
      final wsChannel = context.read<WsChannel>();
      final topo = await httpChannel.getTopologyMap();
      wsChannel.mapManager.updateTopologyMap(topo);
    } catch (_) {}
    _tileMapKey.currentState?.reloadMeta();
  }

  Future<bool> _pullLatestGuiSettingsForSsh(BuildContext context) async {
    try {
      final s = await HttpChannel().getGuiSettings();
      globalSetting.applyBackendGuiSettings(s);
      return true;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), duration: const Duration(seconds: 4)),
        );
      }
      return false;
    }
  }

  Future<bool> _ensureSshCredentialsInteractive(BuildContext context) async {
    if (globalSetting.sshCredentialsConfigured) return true;
    final l10n = AppLocalizations.of(context)!;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.ssh_required_title),
        content: Text(l10n.ssh_required_body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.ssh_go_configure),
          ),
        ],
      ),
    );
    if (go != true || !context.mounted) return false;
    await ShowSshConfigSheet(context);
    return globalSetting.sshCredentialsConfigured;
  }

  Future<void> _openSSHQuickCommands(BuildContext context) async {
    if (!await _pullLatestGuiSettingsForSsh(context)) return;
    if (!context.mounted) return;
    if (!await _ensureSshCredentialsInteractive(context)) return;
    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const SSHQuickCommandsPage()),
    );
  }

  Future<void> _openSshTerminal(BuildContext context) async {
    if (!await _pullLatestGuiSettingsForSsh(context)) return;
    if (!context.mounted) return;
    if (!await _ensureSshCredentialsInteractive(context)) return;
    if (!context.mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const SshTerminalPage()),
    );
  }

  void _openLayerSettings(BuildContext context) {
    Navigator.pushNamed(
      context,
      '/setting',
      arguments: kSettingsRouteArgLayers,
    );
  }

  void _openSettings(BuildContext context) {
    Navigator.pushNamed(context, '/setting');
  }

  // 设置诊断数据监听器
  void _setupDiagnosticListener() {
    context.read<WsChannel>().diagnosticManager.setOnNewErrorsWarnings(_onNewErrorsWarnings);
  }


  // 新错误/警告/失活回调
  void _onNewErrorsWarnings(List<Map<String, dynamic>> newErrorsWarnings) {
    for (var errorWarning in newErrorsWarnings) {
      final hardwareId = errorWarning['hardwareId'] as String;
      final componentName = errorWarning['componentName'] as String;
      final state = errorWarning['state'] as DiagnosticState;
      
      // 建图时导航、任务层是故意停掉的，它们"超时未更新"的失活提示不弹
      if (state.level == DiagnosticStatus.STALE && (_mappingChannel?.isMapping ?? false)) continue;
      // 只对错误、警告和失活状态显示toast
      if (state.level == DiagnosticStatus.ERROR || 
          state.level == DiagnosticStatus.WARN || 
          state.level == DiagnosticStatus.STALE) {
        _showDiagnosticToast(hardwareId, componentName, state);
      }
    }
  }

  // 显示诊断toast通知
  void _showDiagnosticToast(String hardwareId, String componentName, DiagnosticState state) {
    if (!mounted) return;
    
    String levelText;
    Color levelColor;
    ToastificationType toastType;
    IconData iconData;
    
    switch (state.level) {
      case DiagnosticStatus.WARN:
        levelText = AppLocalizations.of(context)!.diagnostic_warning;
        levelColor = Colors.orange;
        toastType = ToastificationType.warning;
        iconData = Icons.warning;
        break;
      case DiagnosticStatus.ERROR:
        levelText = AppLocalizations.of(context)!.diagnostic_error;
        levelColor = Colors.red;
        toastType = ToastificationType.error;
        iconData = Icons.error;
        break;
      case DiagnosticStatus.STALE:
        levelText = AppLocalizations.of(context)!.diagnostic_stale;
        levelColor = Colors.grey;
        toastType = ToastificationType.info;
        iconData = Icons.schedule;
        break;
      default:
        return; // 其他状态不显示toast
    }
    
    final l10n = AppLocalizations.of(context)!;
    final hwId = hardwareId == 'unknown_hardware' ? l10n.unknown_hardware : hardwareId;
    final msg = state.message == 'data_stale' ? l10n.data_stale : state.message;
    toastification.show(
      context: context,
      type: toastType,
      title: Text(l10n.diagnostic_health(levelText, componentName)),
      description: Text(l10n.diagnostic_hardware(hwId, msg)),
      autoCloseDuration: const Duration(seconds: 5),
      icon: Icon(
        iconData,
        color: levelColor,
      ),
    );
  }

    @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    
    final globalState = Provider.of<GlobalState>(context, listen: true);
    return Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: globalState.isManualCtrl,
            builder: (context, _, __) => ValueListenableBuilder<Mode>(
            valueListenable: globalState.mode,
            builder: (context, mode, _) => ValueListenableBuilder<ModeStatus?>(
            valueListenable: context.read<MappingChannel>().status,
            builder: (context, modeStatus, _) {
              // 建图模式：只留建图用得到的东西（摇杆、停车、缩放、居中），导航相关的全藏起来
              final mapping = modeStatus?.isMapping ?? false;
              return Stack(
                children: [
                  TileMap(
                    key: _tileMapKey,
                    onTap: () {
                      setState(() {
                        selectedNavPoint = null;
                        _selectedRoute = null;
                        _editingRouteInfo = null;
                      });
                    },
                    onNavPointTap: (NavPoint? point) {
                      setState(() {
                        selectedNavPoint = point;
                        if (point != null) {
                          _selectedRoute = null;
                          _editingRouteInfo = null;
                          _showNavPointDialog(context, point);
                        }
                      });
                    },
                    selectedRoute: _selectedRoute,
                    onRouteTap: (route) {
                      setState(() {
                        _selectedRoute = route;
                        _editingRouteInfo = RouteInfo(controller: route.routeInfo.controller);
                        selectedNavPoint = null;
                      });
                    },
                    selectedNavPointName: selectedNavPoint?.name,
                    followRobot: mode == Mode.robotFixedCenter,
                    relocMode: !mapping && mode == Mode.reloc,
                    relocRightInset: RelocPanel.width + 24,
                    liveMap: mapping,
                  ),
                  if (!mapping) _buildTopMenuBar(context, theme),
                  _buildLeftToolbar(context, theme, mapping: mapping),
                  if (mapping)
                    _buildRightToolbar(context, theme, mapping: true)
                  else if (mode != Mode.reloc) ...[
                    _buildRightToolbar(context, theme),
                    Positioned(
                      top: 60,
                      right: 5,
                      child: _buildSelectionPanel(theme),
                    ),
                  ] else
                    ..._buildRelocOverlay(context),
                  if (!mapping) _buildBottomControls(context, theme),
                  if (!mapping) _buildCameraWidget(context, theme),
                  _buildGamepadWidget(context, theme),
                  if (mapping) Positioned.fill(child: MappingOverlay(status: modeStatus!)),
                  if (!mapping && mode != Mode.reloc) _buildMapLegend(context, theme),
                  // 底部居中的任务卡（垃圾桶召唤状态 + 「我倒完了」按钮）。
                  // 待命时它自己整张隐藏，不占地方。
                  if (!mapping) const TaskCard(),
                  if (modeStatus != null)
                    ModeSwitchingOverlay(key: const ValueKey('mode-switching'), status: modeStatus),
                  // 手机上退出了全屏（切后台、返回手势）：盖一层，第一下点击只用来恢复全屏，
                  // 不落到地图上。没成功进过全屏（浏览器不支持）就不盖，免得点什么都被拦住
                  ValueListenableBuilder<bool>(
                    valueListenable: isFullscreen,
                    builder: (context, full, _) {
                      if (full || !fullscreenEverEntered) {
                        return const SizedBox.shrink();
                      }
                      return Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () async {
                            final manualRotationHint = AppLocalizations.of(context)!
                                .manual_landscape_hint;
                            final success = await enterFullscreenLandscape();
                            if (!mounted) return;
                            if (!success) {
                              setState(() {});
                              showToast(manualRotationHint,
                                  duration: const Duration(seconds: 5),
                                  textStyle: const TextStyle(
                                    fontFamily: 'Roboto',
                                    fontFamilyFallback: ['DroidSansFallback'],
                                    fontSize: 15,
                                    color: Colors.white,
                                  ));
                            }
                          },
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: Container(
                              margin: const EdgeInsets.only(top: 56),
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                              decoration: BoxDecoration(
                                color: const Color(0xE6202630),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Text(
                                AppLocalizations.of(context)!.tap_to_restore_fullscreen,
                                style: const TextStyle(color: Colors.white, fontSize: 13),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              );
            },
          ),
          ),
          ),
        );
  }

  // 重定位：顶部分步提示 + 右侧面板（停车等右侧按钮此时整列藏起来）
  List<Widget> _buildRelocOverlay(BuildContext context) {
    final tileMap = _tileMapKey.currentState;
    if (tileMap == null) return const [];
    final l10n = AppLocalizations.of(context)!;
    final hints = [l10n.reloc_hint1, l10n.reloc_hint2, l10n.reloc_hint3];
    void exitReloc() =>
        Provider.of<GlobalState>(context, listen: false).mode.value = Mode.normal;

    return [
      Positioned(
        top: 56,
        left: 0,
        right: RelocPanel.width + 24,
        child: IgnorePointer(
          child: Center(
            child: ValueListenableBuilder<int>(
              valueListenable: tileMap.relocStep,
              builder: (_, step, __) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xE6202630),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  hints[step - 1],
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        top: 12,
        right: 12,
        child: ValueListenableBuilder<int>(
          valueListenable: tileMap.relocStep,
          builder: (_, step, __) => ValueListenableBuilder<RobotPose?>(
            valueListenable: tileMap.relocPose,
            builder: (_, pose, __) => RelocPanel(
              step: step,
              theta: pose?.theta ?? 0,
              onThetaChanged: tileMap.setRelocTheta,
              onCancel: exitReloc,
              onReplace: tileMap.relocBackToStep1,
              onConfirm: () {
                final pose = tileMap.getRelocRobotPose();
                Provider.of<WsChannel>(context, listen: false).sendRelocPose(pose);
                exitReloc();
                // 等退出重定位这一帧重建完再弹，同一帧里弹出的提示会被立即收掉
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (!mounted) return;
                  toastification.show(
                    context: this.context,
                    alignment: Alignment.topCenter,
                    title: Text(l10n.reloc_sent),
                    autoCloseDuration: const Duration(seconds: 4),
                  );
                });
              },
            ),
          ),
        ),
      ),
    ];
  }

  Widget _buildSelectionPanel(ThemeData theme) {
    final route = _selectedRoute;
    if (route != null) {
      final info = _editingRouteInfo ?? route.routeInfo;

      return Card(
        elevation: 3,
        shadowColor: Colors.black.withOpacity(0.08),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 320,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        AppLocalizations.of(context)!.route_properties,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: AppLocalizations.of(context)!.close,
                      onPressed: () {
                        setState(() {
                          _selectedRoute = null;
                          _editingRouteInfo = null;
                        });
                      },
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(AppLocalizations.of(context)!.direction(route.fromPoint, route.toPoint)),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: info.controller,
                  readOnly: true,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context)!.controller_readonly,
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildTopMenuBar(BuildContext context, ThemeData theme) {
    final Color chipBackgroundColor =
        theme.colorScheme.surfaceContainerHigh.withOpacity(0.55);
    return Positioned(
      left: 25,
      top: 2,
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              // 线速度显示
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4.0),
                child: RawChip(
                  avatar: Icon(
                    const IconData(0xe606, fontFamily: "Speed"),
                    color: Colors.green[400],
                  ),
                  backgroundColor: chipBackgroundColor,
                  label: _SmoothedSpeedText(
                    speed: Provider.of<WsChannel>(context, listen: true).robotSpeed_,
                    widest: '-0.00 m/s',
                    format: (vx, vw) => '${_fmtSpeed(vx)} m/s',
                  ),
                ),
              ),
              // 角速度显示
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4.0),
                child: RawChip(
                  avatar: const Icon(IconData(0xe680, fontFamily: "Speed")),
                  backgroundColor: chipBackgroundColor,
                  label: _SmoothedSpeedText(
                    speed: Provider.of<WsChannel>(context, listen: true).robotSpeed_,
                    widest: '-0.00 rad/s',
                    format: (vx, vw) => '${_fmtSpeed(vw)} rad/s',
                  ),
                ),
              ),
              // 电池电量显示
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4.0),
                child: RawChip(
                  avatar: Icon(
                    const IconData(0xe995, fontFamily: "Battery"),
                    color: Colors.amber[300],
                  ),
                  backgroundColor: chipBackgroundColor,
                  label: ValueListenableBuilder<double>(
                    valueListenable:
                        Provider.of<WsChannel>(context, listen: false)
                            .battery_,
                    builder: (context, battery, child) {
                      return Text('${battery.toStringAsFixed(0)} %');
                    },
                  ),
                ),
              ),
              // 导航状态显示
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4.0),
                child: RawChip(
                  avatar: const Icon(
                    Icons.navigation,
                    color: Colors.green,
                    size: 16,
                  ),
                  backgroundColor: chipBackgroundColor,
                  label: ValueListenableBuilder<ActionStatus>(
                    valueListenable:
                        Provider.of<WsChannel>(context, listen: true)
                            .navStatus_,
                    builder: (context, navStatus, child) {
                      return Text('${navStatus.toString()}');
                    },
                  ),
                ),
              ),
              // 诊断状态显示（监听 DiagnosticManager，而非仅 Consumer<WsChannel>）
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4.0),
                child: Builder(
                  builder: (BuildContext context) {
                    final WsChannel ws =
                        Provider.of<WsChannel>(context, listen: false);
                    return ListenableBuilder(
                      listenable: ws.diagnosticManager,
                      builder: (BuildContext context, Widget? child) {
                        final Map<int, int> statusCounts =
                            ws.diagnosticManager.getStatusCounts();
                        final int errorCount =
                            statusCounts[DiagnosticStatus.ERROR] ?? 0;
                        final int warnCount =
                            statusCounts[DiagnosticStatus.WARN] ?? 0;
                        final AppLocalizations l10n =
                            AppLocalizations.of(context)!;

                        Color chipColor = Colors.green;
                        IconData chipIcon = Icons.check_circle;
                        String chipText = l10n.diagnostic_normal;

                        if (errorCount > 0) {
                          chipColor = Colors.red;
                          chipIcon = Icons.error;
                          chipText =
                              l10n.error_count(errorCount.toString());
                        } else if (warnCount > 0) {
                          chipColor = Colors.orange;
                          chipIcon = Icons.warning;
                          chipText =
                              l10n.warn_count(warnCount.toString());
                        }

                        return RawChip(
                          avatar: Icon(
                            chipIcon,
                            color: chipColor,
                            size: 16,
                          ),
                          label: Text(chipText),
                          backgroundColor: chipBackgroundColor,
                          elevation: 0,
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (BuildContext context) =>
                                    const DiagnosticPage(),
                              ),
                            );
                          },
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLeftToolbar(BuildContext context, ThemeData theme, {bool mapping = false}) {
    return Positioned(
      left: 10,
      top: 60,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 280),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
          if (!mapping) ...[
          _MapToolbarShell(
            theme,
            child: IconButton(
              style: IconButton.styleFrom(
                minimumSize: const Size(44, 44),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.all(10),
              ),
              icon: Icon(Icons.layers_outlined, color: theme.iconTheme.color),
              tooltip: AppLocalizations.of(context)!.layers,
              onPressed: () => _openLayerSettings(context),
            ),
          ),
          const SizedBox(height: 6),
          ValueListenableBuilder(
            valueListenable: Provider.of<GlobalState>(context, listen: false).mode,
            builder: (context, mode, _) {
              return _MapToolbarShell(
                theme,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      style: IconButton.styleFrom(
                        minimumSize: const Size(44, 44),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.all(10),
                      ),
                      onPressed: () {
                        var globalState =
                            Provider.of<GlobalState>(context, listen: false);
                        globalState.mode.value =
                            mode == Mode.reloc ? Mode.normal : Mode.reloc;
                      },
                      icon: Icon(
                        const IconData(0xe60f, fontFamily: "Reloc"),
                        color: mode == Mode.reloc
                            ? Colors.green
                            : theme.iconTheme.color,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 6),
          _MapToolbarShell(
            theme,
            child: IconButton(
              style: IconButton.styleFrom(
                minimumSize: const Size(44, 44),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.all(10),
              ),
              icon: Icon(
                Icons.photo_camera_outlined,
                color: showCamera ? Colors.green : theme.iconTheme.color,
              ),
              onPressed: () {
                setState(() {
                  showCamera = !showCamera;
                });
              },
              tooltip: AppLocalizations.of(context)!.camera_image,
            ),
          ),
          const SizedBox(height: 6),
          ],
          _MapToolbarShell(
            theme,
            child: IconButton(
              style: IconButton.styleFrom(
                minimumSize: const Size(44, 44),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.all(10),
              ),
              icon: Icon(
                const IconData(0xea45, fontFamily: "GamePad"),
                color: Provider.of<GlobalState>(context, listen: false)
                        .isManualCtrl
                        .value
                    ? Colors.green
                    : theme.iconTheme.color,
              ),
              onPressed: () {
                if (Provider.of<GlobalState>(context, listen: false)
                    .isManualCtrl
                    .value) {
                  Provider.of<GlobalState>(context, listen: false)
                      .isManualCtrl
                      .value = false;
                  Provider.of<WsChannel>(context, listen: false)
                      .stopMunalCtrl();
                  setState(() {});
                } else {
                  Provider.of<GlobalState>(context, listen: false)
                      .isManualCtrl
                      .value = true;
                  Provider.of<WsChannel>(context, listen: false)
                      .startMunalCtrl();
                  setState(() {});
                }
              },
            ),
          ),
          if (!mapping) ...[
            const SizedBox(height: 6),
            // 新建地图：换场地时才用，确认后机器人切到建图模式
            _MapToolbarShell(
              theme,
              child: IconButton(
                style: IconButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.all(10),
                ),
                icon: Icon(Icons.add_location_alt_outlined, color: theme.iconTheme.color),
                tooltip: AppLocalizations.of(context)!.mapping_new_map,
                onPressed: () => confirmStartMapping(context),
              ),
            ),
          ],
        ],
      ),
    ),
    );
  }

  void _showNavPointDialog(BuildContext context, NavPoint point) {
    final theme = Theme.of(context);
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Icon(Icons.location_on, color: Colors.blue[700], size: 24),
            const SizedBox(width: 10),
            Text(AppLocalizations.of(context)!.nav_point_info),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.blue[50],
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.blue[200]!),
                ),
                child: Row(
                  children: [
                    Icon(Icons.label, color: Colors.blue[700], size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            point.name,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Colors.blue[800],
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: _getTypeColor(point.type),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _getTypeText(point.type),
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _buildInfoSection(ctx, theme, AppLocalizations.of(context)!.position_coords, Icons.gps_fixed, [
                _buildInfoRow(AppLocalizations.of(context)!.coord_x, '${point.x.toStringAsFixed(2)} m'),
                _buildInfoRow(AppLocalizations.of(context)!.coord_y, '${point.y.toStringAsFixed(2)} m'),
                _buildInfoRow(AppLocalizations.of(context)!.heading, '${(point.theta * 180 / 3.14159).toStringAsFixed(1)}°'),
              ]),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(AppLocalizations.of(context)!.cancel),
          ),
          FilledButton.icon(
            onPressed: () {
              if (Provider.of<GlobalState>(context, listen: false).isManualCtrl.value) {
                toastification.show(
                  context: context,
                  title: Text(AppLocalizations.of(context)!.stop_manual_first),
                  autoCloseDuration: const Duration(seconds: 3),
                );
                return;
              }
              Provider.of<WsChannel>(context, listen: false).sendNavigationGoal(
                RobotPose(point.x, point.y, point.theta),
              );
              toastification.show(
                context: context,
                title: Text(AppLocalizations.of(context)!.nav_goal_sent(point.name)),
                autoCloseDuration: const Duration(seconds: 3),
              );
              Navigator.of(ctx).pop();
              setState(() => selectedNavPoint = null);
            },
            icon: const Icon(Icons.navigation, size: 20),
            label: Text(AppLocalizations.of(context)!.send_nav_goal),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.blue[600],
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRightToolbar(BuildContext context, ThemeData theme, {bool mapping = false}) {
    final AppLocalizations l10n = AppLocalizations.of(context)!;
    final ButtonStyle tbStyle = IconButton.styleFrom(
      minimumSize: const Size(44, 44),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.all(10),
    );
    // 竖着放不下（手机横屏、浏览器地址栏占高度）就往左再排一列，停车始终在最右上角
    return Positioned(
      right: 10,
      top: 40,
      bottom: 10,
      child: Wrap(
        direction: Axis.vertical,
        textDirection: TextDirection.rtl,
        spacing: 6,
        runSpacing: 6,
        // rtl 下 start 是右边：每列都靠右对齐
        crossAxisAlignment: WrapCrossAlignment.start,
        children: [
          // 停车：任何时候都显示（手动模式、没在导航时也在），原地停 + 清空任务队列
          _MapToolbarShell(
            theme,
            backgroundColor: Colors.red,
            child: IconButton(
              style: tbStyle,
              icon: const Icon(Icons.pan_tool, color: Colors.white),
              tooltip: l10n.stop_robot,
              onPressed: () async {
                Provider.of<WsChannel>(context, listen: false).sendStopBurst();
                if (mapping) {
                  // 建图时任务层没在跑，只发零速
                  toastification.show(
                    context: context,
                    alignment: Alignment.topCenter,
                    title: Text(l10n.mapping_robot_stopped),
                    autoCloseDuration: const Duration(seconds: 3),
                  );
                  return;
                }
                final ok = await context.read<TaskChannel>().stopAll();
                if (!context.mounted) return;
                // 弹在顶部中间：默认右上角会正好盖住这个按钮，3 秒内再按就按不到
                toastification.show(
                  context: context,
                  alignment: Alignment.topCenter,
                  title: Text(ok ? l10n.robot_stopped : l10n.task_layer_no_response),
                  autoCloseDuration: const Duration(seconds: 3),
                );
              },
            ),
          ),
          // 建图时设置、地图编辑、SSH 都用不上
          if (!mapping) ...[
          _MapToolbarShell(
            theme,
            child: IconButton(
              style: tbStyle,
              icon: Icon(Icons.settings, color: theme.iconTheme.color),
              tooltip: l10n.setting,
              onPressed: () => _openSettings(context),
            ),
          ),
          _MapToolbarShell(
            theme,
            child: IconButton(
              style: tbStyle,
              icon: Icon(
                Icons.edit_document,
                color: (Provider.of<GlobalState>(context, listen: false)
                            .mode
                            .value ==
                        Mode.mapEdit)
                    ? Colors.orange
                    : theme.iconTheme.color,
              ),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => MapEditPage(
                      onExit: () {
                        _reloadData();
                      },
                    ),
                  ),
                );
              },
              tooltip: l10n.map_edit,
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AnimatedSize(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                alignment: Alignment.centerRight,
                child: _sshRailExpanded
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _MapToolbarShell(
                            theme,
                            child: IconButton(
                              style: tbStyle,
                              onPressed: () async {
                                setState(() => _sshRailExpanded = false);
                                await _openSSHQuickCommands(context);
                              },
                              icon: Icon(Icons.bolt_rounded,
                                  color: theme.iconTheme.color),
                              tooltip: l10n.ssh_quick_commands_tooltip,
                            ),
                          ),
                          const SizedBox(width: 6),
                          _MapToolbarShell(
                            theme,
                            child: IconButton(
                              style: tbStyle,
                              onPressed: () async {
                                setState(() => _sshRailExpanded = false);
                                await _openSshTerminal(context);
                              },
                              icon: Icon(Icons.terminal_rounded,
                                  color: theme.iconTheme.color),
                              tooltip: l10n.ssh_terminal_tooltip,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                      )
                    : const SizedBox(height: 44),
              ),
              _MapToolbarShell(
                theme,
                child: IconButton(
                  style: tbStyle,
                  onPressed: () {
                    setState(() => _sshRailExpanded = !_sshRailExpanded);
                  },
                  icon: Icon(
                    _sshRailExpanded
                        ? Icons.keyboard_arrow_right_rounded
                        : Icons.hub_outlined,
                    color: theme.colorScheme.primary,
                  ),
                  tooltip: l10n.ssh_remote_section,
                ),
              ),
            ],
          ),
          ],
          _MapToolbarShell(
            theme,
            child: IconButton(
              style: tbStyle,
              onPressed: () {
                _tileMapKey.currentState?.zoomIn();
              },
              icon: Icon(Icons.zoom_in_rounded, color: theme.iconTheme.color),
              tooltip: l10n.zoom_in,
            ),
          ),
          _MapToolbarShell(
            theme,
            child: IconButton(
              style: tbStyle,
              onPressed: () {
                _tileMapKey.currentState?.zoomOut();
              },
              icon: Icon(Icons.zoom_out_rounded, color: theme.iconTheme.color),
              tooltip: l10n.zoom_out,
            ),
          ),
          _MapToolbarShell(
            theme,
            child: IconButton(
              style: tbStyle,
              onPressed: () {
                var globalState =
                    Provider.of<GlobalState>(context, listen: false);
                if (globalState.mode.value == Mode.robotFixedCenter) {
                  globalState.mode.value = Mode.normal;
                } else {
                  globalState.mode.value = Mode.robotFixedCenter;
                }
                setState(() {});
              },
              icon: Icon(
                Icons.location_searching_rounded,
                color:
                    Provider.of<GlobalState>(context, listen: false).mode.value ==
                            Mode.robotFixedCenter
                        ? Colors.green
                        : theme.iconTheme.color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomControls(BuildContext context, ThemeData theme) {
    return Positioned(
      left: 5,
      bottom: 10,
      child: Consumer<GlobalState>(
        builder: (context, globalState, child) {
          return Visibility(
            visible: !globalState.isManualCtrl.value,
            child: Row(
              children: [
                // 停止导航按钮
                Consumer<WsChannel>(
                  builder: (context, wsChannel, child) {
                    return ValueListenableBuilder<ActionStatus>(
                      valueListenable: wsChannel.navStatus_,
                      builder: (context, navStatus, child) {
                        return Visibility(
                          visible: navStatus == ActionStatus.executing ||
                              navStatus == ActionStatus.accepted,
                          child: _MapToolbarShell(
                            theme,
                            backgroundColor: Colors.blue,
                            child: SizedBox(
                              width: 50,
                              height: 50,
                              child: IconButton(
                                style: IconButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon: const Icon(
                                  Icons.stop_circle_rounded,
                                  size: 30,
                                  color: Colors.white,
                                ),
                                onPressed: () {
                                  Provider.of<WsChannel>(context,
                                          listen: false)
                                      .sendCancelNav();
                                  toastification.show(
                                    context: context,
                                    title: Text(AppLocalizations.of(context)!.nav_stopped),
                                    autoCloseDuration: const Duration(seconds: 3),
                                  );
                                },
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildInfoSection(BuildContext context, ThemeData theme, String title, IconData icon, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: Colors.grey[600], size: 18),
            const SizedBox(width: 8),
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.grey[50],
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: Colors.grey[200]!),
          ),
          child: Column(
            children: children,
          ),
        ),
      ],
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label, 
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Colors.grey[600],
            ),
          ),
          Text(
            value, 
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: Colors.grey[800],
            ),
          ),
        ],
      ),
    );
  }


  Color _getTypeColor(NavPointType type) {
    switch (type) {
      case NavPointType.navGoal:
        return Colors.blue[600]!;
      case NavPointType.chargeStation:
        return Colors.green[600]!;
    }
  }

  String _getTypeText(NavPointType type) {
    switch (type) {
      case NavPointType.navGoal:
        return AppLocalizations.of(context)!.nav_goal;
      case NavPointType.chargeStation:
        return AppLocalizations.of(context)!.charge_station;
    }
  }
  
  // 构建相机显示组件
  Widget _buildCameraWidget(BuildContext context, ThemeData theme) {
    if (!showCamera) return const SizedBox.shrink();
    
    final screenSize = MediaQuery.of(context).size;
    
    return Positioned(
      left: camPosition.dx,
      top: camPosition.dy,
      child: GestureDetector(
        onPanUpdate: (details) {
          if (!isCamFullscreen) {
            setState(() {
              double newX = camPosition.dx + details.delta.dx;
              double newY = camPosition.dy + details.delta.dy;
              // 限制位置在屏幕范围内
              newX = newX.clamp(0.0, screenSize.width - camWidgetWidth);
              newY = newY.clamp(0.0, screenSize.height - camWidgetHeight);
              camPosition = Offset(newX, newY);
            });
          }
        },
        child: Container(
          child: Stack(
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  // 在非全屏状态下，获取屏幕宽高
                  double containerWidth = isCamFullscreen
                      ? screenSize.width
                      : camWidgetWidth;
                  double containerHeight = isCamFullscreen
                      ? screenSize.height
                      : camWidgetHeight;

                  return CameraView(
                    width: containerWidth,
                    height: containerHeight,
                  );
                },
              ),
              Positioned(
                right: 0,
                top: 0,
                child: IconButton(
                  icon: Icon(
                    isCamFullscreen
                        ? Icons.fullscreen_exit
                        : Icons.fullscreen,
                    color: Colors.black,
                  ),
                  constraints: BoxConstraints(), // 移除按钮的默认大小约束，变得更加紧凑
                  onPressed: () {
                    setState(() {
                      isCamFullscreen = !isCamFullscreen;
                      if (isCamFullscreen) {
                        // 进入全屏时，保存当前位置，并将位置设为 (0, 0)
                        camPreviousPosition = camPosition;
                        camPosition = Offset(0, 0);
                      } else {
                        // 退出全屏时，恢复之前的位置
                        camPosition = camPreviousPosition;
                      }
                    });
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
  
  Widget _buildGamepadWidget(BuildContext context, ThemeData theme) {
    return Positioned.fill(
      child: GamepadWidget(),
    );
  }

  // 构建地图图例组件
  Widget _buildMapLegend(BuildContext context, ThemeData theme) {
    final AppLocalizations? l10n = AppLocalizations.of(context);
    final double maxLegendWidth =
        MediaQuery.sizeOf(context).width * 0.62;
    return Positioned(
      right: 30,
      top: 5,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxLegendWidth),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildCompactLegendItem(
                l10n?.legend_free ?? 'Free',
                _getFreeAreaColor(),
              ),
              const SizedBox(width: 12),
              _buildCompactLegendItem(
                l10n?.legend_occupied ?? 'Occupied',
                _getOccupiedAreaColor(),
              ),
              const SizedBox(width: 12),
              _buildCompactLegendItem(
                l10n?.legend_unknown ?? 'Unknown',
                _getUnknownAreaColor(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // 构建精简图例项目
  Widget _buildCompactLegendItem(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
            border: Border.all(
              color: Colors.grey.shade400,
              width: 0.5,
            ),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 7,
            fontWeight: FontWeight.w500,
            color: Colors.grey.shade700,
          ),
        ),
      ],
    );
  }

  Color _getFreeAreaColor() => globalSetting.mapTileFreeColor;

  Color _getOccupiedAreaColor() => globalSetting.mapTileOccColor;

  Color _getUnknownAreaColor() => globalSetting.mapTileUnknownColor;

  @override
  void dispose() {
    context.read<TaskChannel>().stop();
    _mappingChannel?.status.removeListener(_onModeStatus);
    _mappingChannel?.stop();
    super.dispose();
  }
}
