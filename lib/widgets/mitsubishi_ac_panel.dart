import 'package:flutter/material.dart';
import 'package:irblaster_controller/ir/protocols/mitsubishi136.dart';
import 'package:irblaster_controller/l10n/l10n.dart';
import 'package:irblaster_controller/state/haptics.dart';
import 'package:irblaster_controller/state/last_action_strip.dart';
import 'package:irblaster_controller/utils/ir.dart';
import 'package:irblaster_controller/utils/remote.dart';

/// Control panel for Mitsubishi Electric air conditioners using the
/// Mitsubishi136 protocol (PAR-FA32MA remote).
///
/// Mitsubishi136 has no per-key codes: every transmission carries the complete
/// A/C state, so each control re-sends the full frame.
class MitsubishiAcPanel extends StatefulWidget {
  const MitsubishiAcPanel({
    super.key,
    required this.remoteName,
    required this.button,
    this.onButtonUpdated,
  });

  final String remoteName;

  /// Button that stores the current A/C state for this remote.
  final IRButton? button;

  /// Called after a successful send so the owner can persist the new state.
  final ValueChanged<IRButton>? onButtonUpdated;

  @override
  State<MitsubishiAcPanel> createState() => _MitsubishiAcPanelState();
}

class _MitsubishiAcPanelState extends State<MitsubishiAcPanel> {
  late Mitsubishi136State _state;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _state = Mitsubishi136State.fromParams(widget.button?.protocolParams);
  }

  @override
  void didUpdateWidget(MitsubishiAcPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.button, widget.button)) return;
    if (oldWidget.button?.protocolParams == widget.button?.protocolParams) {
      return;
    }
    _state = Mitsubishi136State.fromParams(widget.button?.protocolParams);
  }

  IRButton _buildButton(Mitsubishi136State state) {
    final params = state.toParams();
    final base = widget.button;
    if (base == null) {
      return IRButton(
        id: 'mitsubishi136_${widget.remoteName.hashCode}',
        image: context.l10n.power,
        isImage: false,
        protocol: Mitsubishi136ProtocolEncoder.protocolId,
        protocolParams: params,
        frequency: kMitsubishi136FrequencyHz,
      );
    }
    return base.copyWith(
      protocol: Mitsubishi136ProtocolEncoder.protocolId,
      protocolParams: params,
      frequency: kMitsubishi136FrequencyHz,
    );
  }

  Future<void> _apply(Mitsubishi136State next) async {
    if (next == _state) return;
    setState(() => _state = next);
    await _send();
  }

  Future<void> _send() async {
    if (_sending) return;
    final button = _buildButton(_state);
    final title = _stateSummary(context, _state);
    setState(() => _sending = true);
    try {
      await Haptics.lightImpact();
      await sendIR(button);
      showLastActionForButton(
        button: button,
        title: title,
        remoteName: widget.remoteName,
      );
      widget.onButtonUpdated?.call(button);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.remoteFailedToSend(e.toString()))),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _modeLabel(Mitsubishi136Mode mode) {
    final l10n = context.l10n;
    switch (mode) {
      case Mitsubishi136Mode.auto:
        return l10n.acModeAuto;
      case Mitsubishi136Mode.cool:
        return l10n.acModeCool;
      case Mitsubishi136Mode.heat:
        return l10n.acModeHeat;
      case Mitsubishi136Mode.dry:
        return l10n.acModeDry;
      case Mitsubishi136Mode.fan:
        return l10n.acModeFan;
    }
  }

  String _fanLabel(Mitsubishi136FanSpeed fan) {
    final l10n = context.l10n;
    switch (fan) {
      case Mitsubishi136FanSpeed.quiet:
        return l10n.acFanQuiet;
      case Mitsubishi136FanSpeed.low:
        return l10n.acFanLow;
      case Mitsubishi136FanSpeed.medium:
        return l10n.acFanMedium;
      case Mitsubishi136FanSpeed.max:
        return l10n.acFanMax;
    }
  }

  String _swingLabel(Mitsubishi136SwingV swingV) {
    final l10n = context.l10n;
    switch (swingV) {
      case Mitsubishi136SwingV.lowest:
        return l10n.acSwingLowest;
      case Mitsubishi136SwingV.low:
        return l10n.acSwingLow;
      case Mitsubishi136SwingV.high:
        return l10n.acSwingHigh;
      case Mitsubishi136SwingV.highest:
        return l10n.acSwingHighest;
      case Mitsubishi136SwingV.auto:
        return l10n.acSwingAuto;
    }
  }

  String _stateSummary(BuildContext context, Mitsubishi136State state) {
    if (!state.power) return context.l10n.acPowerOff;
    return '${_modeLabel(state.mode)} · '
        '${context.l10n.acTemperatureValue(state.temperature)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final l10n = context.l10n;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        16 + MediaQuery.of(context).padding.bottom,
      ),
      children: [
        _PowerCard(
          on: _state.power,
          onLabel: l10n.acPowerOn,
          offLabel: l10n.acPowerOff,
          onToggle: () => _apply(_state.copyWith(power: !_state.power)),
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: l10n.acModeLabel,
          icon: Icons.mode_fan_off_rounded,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final mode in Mitsubishi136Mode.values)
                ChoiceChip(
                  label: Text(_modeLabel(mode)),
                  selected: _state.mode == mode,
                  onSelected: (_) => _apply(_state.copyWith(mode: mode)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: l10n.acTemperatureLabel,
          icon: Icons.thermostat_rounded,
          child: Row(
            children: [
              IconButton.filledTonal(
                tooltip: l10n.acTemperatureDown,
                onPressed: _state.temperature > kMitsubishi136MinTemp
                    ? () => _apply(
                          _state.copyWith(temperature: _state.temperature - 1),
                        )
                    : null,
                icon: const Icon(Icons.remove_rounded),
              ),
              Expanded(
                child: Text(
                  l10n.acTemperatureValue(_state.temperature),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: cs.primary,
                  ),
                ),
              ),
              IconButton.filledTonal(
                tooltip: l10n.acTemperatureUp,
                onPressed: _state.temperature < kMitsubishi136MaxTemp
                    ? () => _apply(
                          _state.copyWith(temperature: _state.temperature + 1),
                        )
                    : null,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: l10n.acFanSpeedLabel,
          icon: Icons.air_rounded,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final fan in Mitsubishi136FanSpeed.values)
                ChoiceChip(
                  label: Text(_fanLabel(fan)),
                  selected: _state.fan == fan,
                  onSelected: (_) => _apply(_state.copyWith(fan: fan)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _SectionCard(
          title: l10n.acSwingVLabel,
          icon: Icons.swap_vert_rounded,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final swingV in Mitsubishi136SwingV.values)
                ChoiceChip(
                  label: Text(_swingLabel(swingV)),
                  selected: _state.swingV == swingV,
                  onSelected: (_) => _apply(_state.copyWith(swingV: swingV)),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Icon(
              _sending ? Icons.wifi_tethering_rounded : Icons.info_outline,
              size: 16,
              color: cs.onSurface.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                l10n.acSendsFullStateHint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurface.withValues(alpha: 0.7),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          l10n.acProtocolBadge,
          style: theme.textTheme.labelSmall?.copyWith(
            color: cs.onSurface.withValues(alpha: 0.55),
            letterSpacing: 0.4,
          ),
        ),
      ],
    );
  }
}

class _PowerCard extends StatelessWidget {
  const _PowerCard({
    required this.on,
    required this.onLabel,
    required this.offLabel,
    required this.onToggle,
  });

  final bool on;
  final String onLabel;
  final String offLabel;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final bg = on
        ? cs.primaryContainer.withValues(alpha: 0.9)
        : cs.surfaceContainerHighest.withValues(alpha: 0.6);
    final fg = on ? cs.onPrimaryContainer : cs.onSurface;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onToggle,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: fg.withValues(alpha: 0.12),
                child: Icon(Icons.power_settings_new_rounded, color: fg),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.l10n.power,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      on ? onLabel : offLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: fg.withValues(alpha: 0.8),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(value: on, onChanged: (_) => onToggle()),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Material(
      color: cs.surfaceContainerHighest.withValues(alpha: 0.45),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: cs.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: cs.onSurface.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}
