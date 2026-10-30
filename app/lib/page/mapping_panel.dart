import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:ros_flutter_gui_app/language/l10n/gen/app_localizations.dart';
import 'package:ros_flutter_gui_app/provider/http_channel.dart';
import 'package:ros_flutter_gui_app/provider/mapping_channel.dart';
import 'package:toastification/toastification.dart';

// APP 建图：入口确认框、建图中的横幅和底部按钮、保存框、切换进度。状态全在机器人那边
// （robot_mode.py），这里只照 MappingChannel.status 画，换手机打开也是同一个界面。

const Color _orange = Color(0xFFEF6C00);
const Color _green = Color(0xFF2E7D32);

void _toastError(BuildContext context, String msg) {
  toastification.show(
    context: context,
    type: ToastificationType.error,
    alignment: Alignment.topCenter,
    title: Text(msg),
    autoCloseDuration: const Duration(seconds: 6),
  );
}

Widget _bullets(List<String> lines, {int warnFrom = 99}) {
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < lines.length; i++)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('•  '),
              Expanded(
                child: Text(
                  lines[i],
                  style: i >= warnFrom ? TextStyle(color: Colors.orange[900]) : null,
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

/// 左列「新建地图」按钮：确认后让机器人切到建图模式。
Future<void> confirmStartMapping(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(children: [
        const Icon(Icons.map, color: _orange),
        const SizedBox(width: 8),
        Text(l10n.mapping_confirm_title),
      ]),
      content: _bullets([
        l10n.mapping_confirm_body1,
        l10n.mapping_confirm_body2,
        l10n.mapping_confirm_body3,
        l10n.mapping_confirm_body4,
      ], warnFrom: 3),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: _orange),
          onPressed: () => Navigator.pop(ctx, true),
          icon: const Icon(Icons.play_arrow),
          label: Text(l10n.mapping_start),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final err = await context.read<MappingChannel>().startMapping();
  if (err != null && context.mounted) _toastError(context, err);
}

Future<void> _confirmCancel(BuildContext context) async {
  final l10n = AppLocalizations.of(context)!;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l10n.mapping_cancel_title),
      content: Text(l10n.mapping_cancel_body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.mapping_cancel)),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final err = await context.read<MappingChannel>().cancel();
  if (err != null && context.mounted) _toastError(context, err);
}

Future<void> _finish(BuildContext context) async {
  final err = await context.read<MappingChannel>().finish();
  if (err != null && context.mounted) _toastError(context, err);
}

Future<void> _saveFlow(BuildContext context) async {
  final name = await showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _SaveMapDialog(),
  );
  if (name == null || !context.mounted) return;
  final l10n = AppLocalizations.of(context)!;
  final finish = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Row(children: [
        const Icon(Icons.task_alt, color: _green),
        const SizedBox(width: 8),
        Flexible(child: Text(l10n.mapping_saved_title(name))),
      ]),
      content: _bullets([l10n.mapping_saved_finish_desc, l10n.mapping_saved_continue_desc]),
      actions: [
        OutlinedButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.mapping_continue)),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: _green),
          onPressed: () => Navigator.pop(ctx, true),
          icon: const Icon(Icons.navigation),
          label: Text(l10n.mapping_finish),
        ),
      ],
    ),
  );
  if (finish == true && context.mounted) await _finish(context);
}

class _SaveMapDialog extends StatefulWidget {
  const _SaveMapDialog();

  @override
  State<_SaveMapDialog> createState() => _SaveMapDialogState();
}

class _SaveMapDialogState extends State<_SaveMapDialog> {
  final TextEditingController _name = TextEditingController();
  List<String> _existing = [];
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    HttpChannel().getAllMapList().then((v) {
      if (mounted) setState(() => _existing = v);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  // 与 save_map.sh、后端 /saveMapEdit 同一套规则，当场提示，不用等机器人回话
  String? _validate(String n, AppLocalizations l10n) {
    if (n.isEmpty) return l10n.mapping_name_empty;
    if (n == 'map') return l10n.mapping_name_reserved;
    if (n.contains('/') || n.contains('..') || n.contains(RegExp(r'\s'))) {
      return l10n.mapping_name_invalid;
    }
    if (_existing.contains(n)) return l10n.mapping_name_exists;
    return null;
  }

  Future<void> _save() async {
    final l10n = AppLocalizations.of(context)!;
    final n = _name.text.trim();
    final bad = _validate(n, l10n);
    if (bad != null) {
      setState(() => _error = bad);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final err = await context.read<MappingChannel>().save(n);
    if (!mounted) return;
    if (err == null) {
      Navigator.pop(context, n);
    } else {
      setState(() {
        _saving = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Row(children: [
        const Icon(Icons.save, color: _orange),
        const SizedBox(width: 8),
        Text(l10n.mapping_save),
      ]),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              enabled: !_saving,
              decoration: InputDecoration(
                labelText: l10n.mapping_name_label,
                errorText: _error,
                errorMaxLines: 4,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _saving ? null : _save(),
            ),
            const SizedBox(height: 10),
            Text(l10n.mapping_save_hint,
                style: TextStyle(fontSize: 12.5, color: Colors.grey[700])),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: _orange),
          onPressed: _saving ? null : _save,
          child: _saving
              ? Row(mainAxisSize: MainAxisSize.min, children: [
                  const SizedBox(
                      width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 8),
                  Text(l10n.mapping_saving),
                ])
              : Text(l10n.mapping_save),
        ),
      ],
    );
  }
}

/// 建图中：顶部横幅 + 提示 + 底部「放弃 / 保存」（存过之后变「保存 / 完成，开始导航」）。
class MappingOverlay extends StatelessWidget {
  const MappingOverlay({super.key, required this.status});

  final ModeStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final idle = status.busy == null;
    final saved = status.saved != null;
    return Stack(children: [
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: IgnorePointer(
          child: Container(
            height: 30,
            color: _orange,
            alignment: Alignment.center,
            child: _ElapsedText(
              since: status.mappingSince,
              builder: (t) => Text(
                l10n.mapping_banner(t),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ),
      ),
      Positioned(
        top: 38,
        left: 0,
        right: 0,
        child: IgnorePointer(
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.9),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(l10n.mapping_tip, style: const TextStyle(fontSize: 12.5)),
            ),
          ),
        ),
      ),
      Positioned(
        bottom: 14,
        left: 0,
        right: 0,
        child: Center(
          child: Material(
            elevation: 3,
            color: Colors.white.withOpacity(0.95),
            borderRadius: BorderRadius.circular(26),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (!saved)
                  OutlinedButton.icon(
                    onPressed: idle ? () => _confirmCancel(context) : null,
                    icon: const Icon(Icons.close),
                    label: Text(l10n.mapping_cancel),
                  ),
                if (saved)
                  OutlinedButton.icon(
                    onPressed: idle ? () => _saveFlow(context) : null,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(l10n.mapping_save),
                  ),
                const SizedBox(width: 12),
                if (!saved)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _orange),
                    onPressed: idle ? () => _saveFlow(context) : null,
                    icon: const Icon(Icons.save),
                    label: Text(l10n.mapping_save),
                  ),
                if (saved)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _green),
                    onPressed: idle ? () => _finish(context) : null,
                    icon: const Icon(Icons.navigation),
                    label: Text(l10n.mapping_finish),
                  ),
              ]),
            ),
          ),
        ),
      ),
    ]);
  }
}

class _ElapsedText extends StatefulWidget {
  const _ElapsedText({required this.since, required this.builder});

  final double? since;
  final Widget Function(String) builder;

  @override
  State<_ElapsedText> createState() => _ElapsedTextState();
}

class _ElapsedTextState extends State<_ElapsedText> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final since = widget.since;
    var secs = since == null
        ? 0
        : (DateTime.now().millisecondsSinceEpoch / 1000 - since).round();
    if (secs < 0) secs = 0; // 手机和机器人的钟不一定对得上
    final t = '${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}';
    return widget.builder(t);
  }
}

/// 切换模式中：整屏遮住，显示机器人那边正在做哪一步。
class ModeSwitchingOverlay extends StatelessWidget {
  const ModeSwitchingOverlay({super.key, required this.status});

  final ModeStatus status;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Positioned.fill(
      child: AbsorbPointer(
        child: Container(
          color: Colors.black38,
          alignment: Alignment.center,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
              child: SizedBox(
                width: 340,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const SizedBox(
                        width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
                    const SizedBox(width: 10),
                    Text(l10n.mapping_switching,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                  ]),
                  const SizedBox(height: 12),
                  Text(status.step, style: const TextStyle(fontSize: 14)),
                  const SizedBox(height: 10),
                  Text(l10n.mapping_switching_note,
                      style: TextStyle(fontSize: 12, color: Colors.grey[600])),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
