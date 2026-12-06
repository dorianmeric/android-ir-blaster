import 'package:flutter_test/flutter_test.dart';
import 'package:irblaster_controller/ir/ir_protocol_registry.dart';
import 'package:irblaster_controller/ir/protocols/mitsubishi136.dart';

void main() {
  test('matches the IRremoteESP8266 known-good state for the same settings', () {
    // IRMitsubishi136::stateReset() =
    //   23 CB 26 21 00 40 C2 C7 04 (then the inverted payload).
    // 0x40 -> power on, 0xC2 -> heat + 28 C, 0xC7 -> fan max + swing auto.
    const state = Mitsubishi136State(
      power: true,
      mode: Mitsubishi136Mode.heat,
      temperature: 28,
      fan: Mitsubishi136FanSpeed.max,
      swingV: Mitsubishi136SwingV.auto,
    );

    expect(
      state.toBytes(),
      <int>[
        0x23, 0xCB, 0x26, 0x21, 0x00, //
        0x40, 0xC2, 0xC7, 0x04, 0x00, 0x00, //
        0xBF, 0x3D, 0x38, 0xFB, 0xFF, 0xFF,
      ],
    );
  });

  test('payload bytes are mirrored inverted as the protocol checksum', () {
    const state = Mitsubishi136State(
      power: false,
      mode: Mitsubishi136Mode.dry,
      temperature: 17,
      fan: Mitsubishi136FanSpeed.quiet,
      swingV: Mitsubishi136SwingV.lowest,
    );
    final bytes = state.toBytes();

    expect(bytes.length, kMitsubishi136StateLength);
    expect(bytes.sublist(0, 5), <int>[0x23, 0xCB, 0x26, 0x21, 0x00]);
    expect(bytes[5] & 0x40, 0, reason: 'power bit must be clear');
    expect(bytes[6] & 0x07, 0x05, reason: 'dry mode');
    expect(bytes[6] >> 4, 17 - kMitsubishi136TempOffset);
    expect((bytes[7] >> 1) & 0x03, 0x00, reason: 'quiet fan');
    expect((bytes[7] >> 4) & 0x0F, 0x00, reason: 'lowest vane');

    for (int i = 0; i < 6; i++) {
      expect(bytes[kMitsubishi136PowerByte + 6 + i],
          (~bytes[kMitsubishi136PowerByte + i]) & 0xFF);
    }
  });

  test('encoder emits the Mitsubishi136 wire format', () {
    const encoder = Mitsubishi136ProtocolEncoder();
    final result = encoder.encode(<String, dynamic>{
      'power': true,
      'mode': 'cool',
      'temperature': 22,
      'fan': 'medium',
      'swingV': 'auto',
    });

    expect(result.frequencyHz, 38000);
    // header (2) + 136 bits * 2 + footer mark + gap
    expect(result.pattern.length, 2 + 136 * 2 + 2);
    expect(result.pattern.sublist(0, 2),
        <int>[kMitsubishi136HdrMark, kMitsubishi136HdrSpace]);
    expect(result.pattern.sublist(result.pattern.length - 2),
        <int>[kMitsubishi136BitMark, kMitsubishi136Gap]);

    final expected = const Mitsubishi136State(
      power: true,
      mode: Mitsubishi136Mode.cool,
      temperature: 22,
      fan: Mitsubishi136FanSpeed.medium,
      swingV: Mitsubishi136SwingV.auto,
    ).toBytes();
    expect(_decodeBytes(result.pattern), expected);
  });

  test('accepts native integer values and clamps the temperature', () {
    const encoder = Mitsubishi136ProtocolEncoder();
    final result = encoder.encode(<String, dynamic>{
      'power': 1,
      'mode': 0x2,
      'temperature': 99,
      'fan': 0x3,
      'swingV': 0xC,
    });
    final state = Mitsubishi136State.fromParams(<String, dynamic>{
      'power': 1,
      'mode': 0x2,
      'temperature': 99,
      'fan': 0x3,
      'swingV': 0xC,
    });

    expect(state.mode, Mitsubishi136Mode.heat);
    expect(state.fan, Mitsubishi136FanSpeed.max);
    expect(state.swingV, Mitsubishi136SwingV.auto);
    expect(state.temperature, kMitsubishi136MaxTemp);
    expect(_decodeBytes(result.pattern), state.toBytes());
  });

  test('is registered as an implemented protocol', () {
    expect(IrProtocolRegistry.isImplemented(IrProtocolIds.mitsubishi136), isTrue);
    expect(IrProtocolRegistry.displayName(IrProtocolIds.mitsubishi136),
        contains('Mitsubishi136'));
    expect(
      IrProtocolRegistry.encoderFor(IrProtocolIds.mitsubishi136),
      isA<Mitsubishi136ProtocolEncoder>(),
    );
  });
}

List<int> _decodeBytes(List<int> pattern) {
  final bytes = <int>[];
  int current = 0;
  int bitCount = 0;
  for (int i = 2; i < pattern.length - 2; i += 2) {
    expect(pattern[i], kMitsubishi136BitMark);
    final space = pattern[i + 1];
    final bit = switch (space) {
      kMitsubishi136OneSpace => 1,
      kMitsubishi136ZeroSpace => 0,
      _ => throw StateError('unexpected bit space $space'),
    };
    current = (current << 1) | bit;
    bitCount++;
    if (bitCount == 8) {
      bytes.add(current);
      current = 0;
      bitCount = 0;
    }
  }
  expect(bitCount, 0, reason: 'frame must be a whole number of bytes');
  return bytes;
}
