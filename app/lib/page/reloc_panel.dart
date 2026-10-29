import 'dart:math';

import 'package:flutter/material.dart';
import 'package:ros_flutter_gui_app/language/l10n/gen/app_localizations.dart';

/// 重定位右侧面板：三步清单 + 朝向转盘 + 取消/确认。
/// step：1 点位置、2 转方向、3 可确认；theta 为地图系朝向（弧度，逆时针为正）。
class RelocPanel extends StatelessWidget {
  const RelocPanel({
    super.key,
    required this.step,
    required this.theta,
    required this.onThetaChanged,
    required this.onCancel,
    required this.onConfirm,
    required this.onReplace,
  });

  static const double width = 210;

  final int step;
  final double theta;
  final ValueChanged<double> onThetaChanged;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;
  // 点第 1 步那一行：回到第 1 步重新选位置
  final VoidCallback onReplace;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final placed = step >= 2;
    final steps = [
      (l10n.reloc_step1_title, l10n.reloc_step1_sub),
      (l10n.reloc_step2_title, l10n.reloc_step2_sub),
      (l10n.reloc_step3_title, l10n.reloc_step3_sub),
    ];

    return Container(
      width: width,
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height - 24),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 2)),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 6),
              child: Text(
                l10n.reloc,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            for (int i = 0; i < steps.length; i++)
              _StepRow(
                index: i + 1,
                title: steps[i].$1,
                subtitle: steps[i].$2,
                state: i + 1 < step
                    ? _StepState.done
                    : i + 1 == step
                        ? _StepState.active
                        : _StepState.pending,
                replaceLabel: i == 0 && placed ? l10n.reloc_replace : null,
                onTap: i == 0 && placed ? onReplace : null,
              ),
            const SizedBox(height: 8),
            Opacity(
              opacity: placed ? 1.0 : 0.4,
              child: IgnorePointer(
                ignoring: !placed,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _TurnButton(
                      icon: Icons.rotate_left,
                      onTap: () => onThetaChanged(theta + pi / 36),
                    ),
                    _HeadingDial(size: 100, theta: theta, onChanged: onThetaChanged),
                    _TurnButton(
                      icon: Icons.rotate_right,
                      onTap: () => onThetaChanged(theta - pi / 36),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 44,
                    child: OutlinedButton(
                      onPressed: onCancel,
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(l10n.cancel, style: const TextStyle(fontSize: 14)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    height: 44,
                    decoration: step == 3
                        ? BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: theme.colorScheme.primary.withValues(alpha: 0.45),
                                blurRadius: 8,
                              ),
                            ],
                          )
                        : null,
                    child: FilledButton(
                      onPressed: placed ? onConfirm : null,
                      style: FilledButton.styleFrom(
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      child: Text(l10n.reloc_confirm, style: const TextStyle(fontSize: 14)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

enum _StepState { done, active, pending }

class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.index,
    required this.title,
    required this.subtitle,
    required this.state,
    this.replaceLabel,
    this.onTap,
  });

  final int index;
  final String title;
  final String subtitle;
  final _StepState state;
  final String? replaceLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    const grey = Color(0xFFA0A6B0);
    const green = Color(0xFF1EA05A);
    final active = state == _StepState.active;

    final Widget badge = switch (state) {
      _StepState.done => const CircleAvatar(
          radius: 10,
          backgroundColor: green,
          child: Icon(Icons.check, size: 14, color: Colors.white),
        ),
      _StepState.active => CircleAvatar(
          radius: 10,
          backgroundColor: primary,
          child: Text('$index', style: const TextStyle(fontSize: 12, color: Colors.white)),
        ),
      _StepState.pending => Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: grey, width: 1.5),
          ),
          child: Text('$index', style: const TextStyle(fontSize: 11, color: grey)),
        ),
    };

    final row = Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color: active ? primary.withValues(alpha: 0.1) : null,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          badge,
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                    color: active ? primary : state == _StepState.done ? null : grey,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: state == _StepState.pending ? grey : const Color(0xFF6A7280),
                  ),
                ),
              ],
            ),
          ),
          if (replaceLabel != null) ...[
            Icon(Icons.refresh, size: 14, color: primary),
            Text(replaceLabel!, style: TextStyle(fontSize: 11, color: primary)),
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: row);
  }
}

class _TurnButton extends StatelessWidget {
  const _TurnButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Material(
      color: primary.withValues(alpha: 0.1),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 42,
          height: 42,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: primary),
              Text('5°', style: TextStyle(fontSize: 10, color: primary, height: 1.0)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 朝向转盘：圆钮在屏幕上指向哪，车头就朝哪。
class _HeadingDial extends StatelessWidget {
  const _HeadingDial({required this.size, required this.theta, required this.onChanged});

  final double size;
  final double theta;
  final ValueChanged<double> onChanged;

  void _update(Offset local) {
    final d = local - Offset(size / 2, size / 2);
    if (d.distanceSquared < 1) return;
    // 屏幕 y 向下、地图 y 向上，所以取反
    onChanged(-atan2(d.dy, d.dx));
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    var deg = (theta * 180 / pi).round() % 360;
    if (deg > 180) deg -= 360;
    return GestureDetector(
      onPanDown: (d) => _update(d.localPosition),
      onPanUpdate: (d) => _update(d.localPosition),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            CustomPaint(
              size: Size(size, size),
              painter: _DialPainter(theta: theta, color: primary),
            ),
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: Text('$deg°', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      ),
    );
  }
}

class _DialPainter extends CustomPainter {
  _DialPainter({required this.theta, required this.color});

  final double theta;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 2;
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFFF0F4FA));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = const Color(0xFFCDD4DE)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    final tick = Paint()..color = const Color(0xFF969EAA);
    for (int i = 0; i < 36; i++) {
      final a = i * pi / 18;
      final major = i % 9 == 0;
      final dir = Offset(cos(a), sin(a));
      canvas.drawLine(
        c + dir * (r - (major ? 8 : 4)),
        c + dir * (r - 1),
        tick..strokeWidth = major ? 1.5 : 1,
      );
    }
    final screenAngle = -theta;
    final dir = Offset(cos(screenAngle), sin(screenAngle));
    canvas.drawLine(
      c,
      c + dir * (r - 14),
      Paint()
        ..color = color
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    final knob = c + dir * (r - 4);
    canvas.drawCircle(knob, 11, Paint()..color = Colors.white);
    canvas.drawCircle(
      knob,
      11,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(covariant _DialPainter oldDelegate) =>
      oldDelegate.theta != theta || oldDelegate.color != color;
}
