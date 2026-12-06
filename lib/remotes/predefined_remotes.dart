import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../ir/protocols/mitsubishi136.dart';
import '../l10n/app_localizations.dart';
import '../utils/remote.dart';

/// Identifier stored on [Remote.templateId] for the Mitsubishi Electric A/C.
const String kMitsubishiAcTemplateId = 'mitsubishi_electric_ac';

/// A ready-made remote the user can add without building buttons by hand.
///
/// Template remotes are rendered by a dedicated panel instead of the button
/// grid, so they still carry one button that holds the current protocol state.
class PredefinedRemoteTemplate {
  const PredefinedRemoteTemplate({
    required this.id,
    required this.icon,
    required this.protocolLabel,
    required this.name,
    required this.description,
    required this.buildButtons,
  });

  final String id;
  final IconData icon;

  /// Short technical badge, e.g. `Mitsubishi136`.
  final String protocolLabel;

  final String Function(AppLocalizations l10n) name;
  final String Function(AppLocalizations l10n) description;

  /// Seed buttons; the first one doubles as the persisted protocol state.
  final List<IRButton> Function(AppLocalizations l10n) buildButtons;
}

final List<PredefinedRemoteTemplate> kPredefinedRemoteTemplates =
    <PredefinedRemoteTemplate>[
  PredefinedRemoteTemplate(
    id: kMitsubishiAcTemplateId,
    icon: Icons.ac_unit_rounded,
    protocolLabel: 'Mitsubishi136',
    name: (l10n) => l10n.predefinedRemoteMitsubishiAcName,
    description: (l10n) => l10n.predefinedRemoteMitsubishiAcDescription,
    buildButtons: (l10n) => <IRButton>[
      IRButton(
        id: const Uuid().v4(),
        image: l10n.power,
        isImage: false,
        protocol: Mitsubishi136ProtocolEncoder.protocolId,
        protocolParams: const Mitsubishi136State().toParams(),
        frequency: kMitsubishi136FrequencyHz,
      ),
    ],
  ),
];

PredefinedRemoteTemplate? predefinedRemoteTemplateForId(String? id) {
  final wanted = id?.trim();
  if (wanted == null || wanted.isEmpty) return null;
  for (final template in kPredefinedRemoteTemplates) {
    if (template.id == wanted) return template;
  }
  return null;
}

Remote buildPredefinedRemote(
  PredefinedRemoteTemplate template,
  AppLocalizations l10n,
) {
  return Remote(
    name: template.name(l10n),
    buttons: template.buildButtons(l10n),
    templateId: template.id,
  );
}
