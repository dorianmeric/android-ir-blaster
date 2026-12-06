import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:irblaster_controller/ir/protocols/mitsubishi136.dart';
import 'package:irblaster_controller/l10n/app_localizations.dart';
import 'package:irblaster_controller/remotes/predefined_remotes.dart';
import 'package:irblaster_controller/utils/ir.dart';
import 'package:irblaster_controller/utils/remote.dart';
import 'package:irblaster_controller/widgets/mitsubishi_ac_panel.dart';
import 'package:irblaster_controller/widgets/remote_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    );

void main() {
  late List<Map<String, dynamic>> transmissions;

  setUp(() {
    transmissions = <Map<String, dynamic>>[];
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(platform, (call) async {
      if (call.method == 'transmitRaw') {
        transmissions.add(<String, dynamic>{
          'frequency': call.arguments['frequency'],
          'list': List<int>.from(call.arguments['list'] as List),
        });
        return true;
      }
      if (call.method == 'hasInternalIr') return true;
      return true;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(platform, null);
  });

  test('template seeds a Mitsubishi136 remote with its current state', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final remote = buildPredefinedRemote(kPredefinedRemoteTemplates.first, l10n);

    expect(remote.templateId, kMitsubishiAcTemplateId);
    expect(remote.name, 'Mitsubishi Electric AC');
    expect(remote.buttons, hasLength(1));
    final button = remote.buttons.single;
    expect(button.protocol, Mitsubishi136ProtocolEncoder.protocolId);
    expect(button.frequency, kMitsubishi136FrequencyHz);
    expect(Mitsubishi136State.fromParams(button.protocolParams),
        const Mitsubishi136State());
    expect(predefinedRemoteTemplateForId(remote.templateId),
        same(kPredefinedRemoteTemplates.first));
  });

  testWidgets('every control re-sends the complete A/C frame',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final remote = buildPredefinedRemote(kPredefinedRemoteTemplates.first, l10n);
    IRButton? persisted;

    await tester.pumpWidget(_app(MitsubishiAcPanel(
      remoteName: remote.name,
      button: remote.buttons.single,
      onButtonUpdated: (button) => persisted = button,
    )));
    await tester.pumpAndSettle();

    Future<Mitsubishi136State> send(Finder target) async {
      await tester.tap(target);
      await tester.pumpAndSettle();
      final sent = transmissions.last;
      expect(sent['frequency'], kMitsubishi136FrequencyHz);
      expect(sent['list'], hasLength(276));
      expect(persisted, isNotNull);
      return Mitsubishi136State.fromParams(persisted!.protocolParams);
    }

    // Power on (the panel starts powered off).
    expect((await send(find.byType(Switch))).power, isTrue);

    expect((await send(find.text(l10n.acModeHeat))).mode,
        Mitsubishi136Mode.heat);
    expect((await send(find.byTooltip(l10n.acTemperatureUp))).temperature, 23);
    expect((await send(find.byTooltip(l10n.acTemperatureDown))).temperature, 22);
    expect((await send(find.text(l10n.acFanQuiet))).fan,
        Mitsubishi136FanSpeed.quiet);
    // "Low" labels both a fan speed and a vane position; the vane row is last.
    expect((await send(find.text(l10n.acSwingLow).last)).swingV,
        Mitsubishi136SwingV.low);

    expect(transmissions, hasLength(6));
    // Let the "last action" strip timer expire.
    await tester.pump(const Duration(seconds: 7));
  });

  testWidgets('template remotes open the panel instead of a button grid',
      (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final remote = buildPredefinedRemote(kPredefinedRemoteTemplates.first, l10n);

    await tester.pumpWidget(_app(RemoteView(remote: remote)));
    await tester.pumpAndSettle();

    expect(find.byType(MitsubishiAcPanel), findsOneWidget);
    expect(find.text(l10n.predefinedRemoteMitsubishiAcDescription),
        findsOneWidget);
    expect(find.text(l10n.reorderButtons), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 7));
  });
}
