// Mitsubishi Electric 136-bit A/C protocol ("Mitsubishi136"), used by the
/// PAR-FA32MA remote.
///
/// Ported from IRremoteESP8266 (`ir_Mitsubishi.h` / `ir_Mitsubishi.cpp`):
/// `IRMitsubishi136` for the state layout and `IRsend::sendMitsubishi136` for
/// the wire format.
///
/// Frame layout (17 bytes, sent MSB first):
/// ```
/// [0..4]   23 CB 26 21 00   signature
/// [5]      ..P.....         power (bit 6)
/// [6]      TTTT.MMM         temp field = degrees - 16 (bits 4-7), mode (bits 0-2)
/// [7]      SSSS.F..         swingV (bits 4-7), fan (bits 1-2), bit 0 fixed
/// [8]      0x04             constant (from the library's known-good state)
/// [9..10]  00 00            constant
/// [11..16] ~[5..10]         inverted payload, the protocol's checksum
/// ```
///
// Every button press re-sends the whole state; there is no per-key code.

import '../ir_protocol_types.dart';

/// Native mode values (`kMitsubishi136*`).
enum Mitsubishi136Mode {
  auto(0x3),
  cool(0x1),
  heat(0x2),
  dry(0x5),
  fan(0x0);

  const Mitsubishi136Mode(this.nativeValue);

  final int nativeValue;
}

/// Native fan speed values (`kMitsubishi136Fan*`).
enum Mitsubishi136FanSpeed {
  quiet(0x0),
  low(0x1),
  medium(0x2),
  max(0x3);

  const Mitsubishi136FanSpeed(this.nativeValue);

  final int nativeValue;
}

/// Native vertical vane positions (`kMitsubishi136SwingV*`).
enum Mitsubishi136SwingV {
  lowest(0x0),
  low(0x1),
  high(0x2),
  highest(0x3),
  auto(0xC);

  const Mitsubishi136SwingV(this.nativeValue);

  final int nativeValue;
}

/// Immutable A/C state for the Mitsubishi136 protocol.
class Mitsubishi136State {
  const Mitsubishi136State({
    this.power = false,
    this.mode = Mitsubishi136Mode.cool,
    this.temperature = kMitsubishi136DefaultTemp,
    this.fan = Mitsubishi136FanSpeed.medium,
    this.swingV = Mitsubishi136SwingV.auto,
  });

  /// Builds a state from stored encoder params, tolerating legacy/DB values.
  factory Mitsubishi136State.fromParams(Map<String, dynamic>? params) {
    final p = params ?? const <String, dynamic>{};
    return Mitsubishi136State(
      power: _readPower(p['power']),
      mode: _readMode(p['mode']),
      temperature: _readTemperature(p['temperature'] ?? p['temp']),
      fan: _readFan(p['fan'] ?? p['fanSpeed']),
      swingV: _readSwingV(p['swingV'] ?? p['swing']),
    );
  }

  final bool power;
  final Mitsubishi136Mode mode;
  final int temperature;
  final Mitsubishi136FanSpeed fan;
  final Mitsubishi136SwingV swingV;

  Mitsubishi136State copyWith({
    bool? power,
    Mitsubishi136Mode? mode,
    int? temperature,
    Mitsubishi136FanSpeed? fan,
    Mitsubishi136SwingV? swingV,
  }) {
    return Mitsubishi136State(
      power: power ?? this.power,
      mode: mode ?? this.mode,
      temperature: temperature ?? this.temperature,
      fan: fan ?? this.fan,
      swingV: swingV ?? this.swingV,
    );
  }

  Map<String, dynamic> toParams() => <String, dynamic>{
        'power': power,
        'mode': mode.name,
        'temperature': temperature,
        'fan': fan.name,
        'swingV': swingV.name,
      };

  /// Encodes the 17-byte protocol state, checksum included.
  List<int> toBytes() {
    final bytes = List<int>.filled(kMitsubishi136StateLength, 0);
    bytes[0] = 0x23;
    bytes[1] = 0xCB;
    bytes[2] = 0x26;
    bytes[3] = 0x21;
    bytes[4] = 0x00;
    bytes[kMitsubishi136PowerByte] = power ? 0x40 : 0x00;
    bytes[6] = (mode.nativeValue & 0x07) |
        (((temperature.clamp(kMitsubishi136MinTemp, kMitsubishi136MaxTemp) -
                    kMitsubishi136TempOffset) &
                0x0F) <<
            4);
    // Bit 0 is padding that the library never clears: the known-good state
    // ships 0xC7, so every frame it produces keeps that bit set.
    bytes[7] = 0x01 |
        ((fan.nativeValue & 0x03) << 1) |
        ((swingV.nativeValue & 0x0F) << 4);
    bytes[8] = 0x04;
    // Bytes 11..16 are the inverted payload (bytes 5..10).
    for (int i = 0; i < 6; i++) {
      bytes[kMitsubishi136PowerByte + 6 + i] =
          (~bytes[kMitsubishi136PowerByte + i]) & 0xFF;
    }
    return bytes;
  }

  @override
  bool operator ==(Object other) {
    return other is Mitsubishi136State &&
        other.power == power &&
        other.mode == mode &&
        other.temperature == temperature &&
        other.fan == fan &&
        other.swingV == swingV;
  }

  @override
  int get hashCode => Object.hash(power, mode, temperature, fan, swingV);
}

const int kMitsubishi136StateLength = 17;
const int kMitsubishi136PowerByte = 5;
const int kMitsubishi136MinTemp = 17;
const int kMitsubishi136MaxTemp = 30;

/// The library stores `degrees - kMitsubishiAcMinTemp`, i.e. 16.
const int kMitsubishi136TempOffset = 16;
const int kMitsubishi136DefaultTemp = 22;

const int kMitsubishi136FrequencyHz = 38000;
const int kMitsubishi136HdrMark = 3324;
const int kMitsubishi136HdrSpace = 1474;
const int kMitsubishi136BitMark = 467;
const int kMitsubishi136OneSpace = 1137;
const int kMitsubishi136ZeroSpace = 351;

/// `kDefaultMessageGap` in IRremoteESP8266.
const int kMitsubishi136Gap = 100000;

/// Renders the 136-bit frame as a mark/space pattern.
List<int> mitsubishi136Pattern(List<int> bytes) {
  if (bytes.length != kMitsubishi136StateLength) {
    throw ArgumentError.value(
      bytes.length,
      'bytes',
      'Mitsubishi136 needs exactly $kMitsubishi136StateLength bytes',
    );
  }
  final pattern = <int>[kMitsubishi136HdrMark, kMitsubishi136HdrSpace];
  for (final byte in bytes) {
    for (int bit = 7; bit >= 0; bit--) {
      pattern.add(kMitsubishi136BitMark);
      pattern.add(((byte >> bit) & 1) == 1
          ? kMitsubishi136OneSpace
          : kMitsubishi136ZeroSpace);
    }
  }
  pattern.add(kMitsubishi136BitMark);
  pattern.add(kMitsubishi136Gap);
  return pattern;
}

const IrProtocolDefinition mitsubishi136ProtocolDefinition =
    IrProtocolDefinition(
  id: Mitsubishi136ProtocolEncoder.protocolId,
  displayName: 'Mitsubishi136 (A/C)',
  description:
      'Mitsubishi Electric 136-bit air conditioner protocol (PAR-FA32MA '
      'remote). 38 kHz. Each press sends the full state: power, mode, '
      'temperature (17–30 °C), fan and vertical vane. Header 3324/1474, bit '
      'mark 467, one space 1137, zero space 351.',
  implemented: true,
  defaultFrequencyHz: kMitsubishi136FrequencyHz,
  fields: <IrFieldDef>[
    IrFieldDef(
      id: 'power',
      label: 'Power',
      type: IrFieldType.boolean,
      defaultValue: true,
    ),
    IrFieldDef(
      id: 'mode',
      label: 'Mode',
      type: IrFieldType.choice,
      defaultValue: 'cool',
      options: <String>['auto', 'cool', 'heat', 'dry', 'fan'],
    ),
    IrFieldDef(
      id: 'temperature',
      label: 'Temperature (°C)',
      type: IrFieldType.intDecimal,
      min: kMitsubishi136MinTemp,
      max: kMitsubishi136MaxTemp,
      defaultValue: kMitsubishi136DefaultTemp,
      helperText: '$kMitsubishi136MinTemp–$kMitsubishi136MaxTemp °C',
    ),
    IrFieldDef(
      id: 'fan',
      label: 'Fan speed',
      type: IrFieldType.choice,
      defaultValue: 'medium',
      options: <String>['quiet', 'low', 'medium', 'max'],
    ),
    IrFieldDef(
      id: 'swingV',
      label: 'Vertical vane',
      type: IrFieldType.choice,
      defaultValue: 'auto',
      options: <String>['lowest', 'low', 'high', 'highest', 'auto'],
    ),
  ],
);

class Mitsubishi136ProtocolEncoder implements IrProtocolEncoder {
  static const String protocolId = 'mitsubishi136';
  const Mitsubishi136ProtocolEncoder();

  @override
  String get id => protocolId;

  @override
  IrProtocolDefinition get definition => mitsubishi136ProtocolDefinition;

  @override
  IrEncodeResult encode(Map<String, dynamic> params) {
    final state = Mitsubishi136State.fromParams(params);
    return IrEncodeResult(
      frequencyHz: kMitsubishi136FrequencyHz,
      pattern: mitsubishi136Pattern(state.toBytes()),
    );
  }
}

bool _readPower(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final v = value.trim().toLowerCase();
    return v == 'on' || v == 'true' || v == '1' || v == 'yes';
  }
  return false;
}

Mitsubishi136Mode _readMode(dynamic value) {
  if (value is num) {
    for (final mode in Mitsubishi136Mode.values) {
      if (mode.nativeValue == value.toInt()) return mode;
    }
    return Mitsubishi136Mode.auto;
  }
  final v = value?.toString().trim().toLowerCase();
  for (final mode in Mitsubishi136Mode.values) {
    if (mode.name == v) return mode;
  }
  return Mitsubishi136Mode.auto;
}

Mitsubishi136FanSpeed _readFan(dynamic value) {
  if (value is num) {
    for (final fan in Mitsubishi136FanSpeed.values) {
      if (fan.nativeValue == value.toInt()) return fan;
    }
    return Mitsubishi136FanSpeed.medium;
  }
  final v = value?.toString().trim().toLowerCase();
  for (final fan in Mitsubishi136FanSpeed.values) {
    if (fan.name == v) return fan;
  }
  return Mitsubishi136FanSpeed.medium;
}

Mitsubishi136SwingV _readSwingV(dynamic value) {
  if (value is num) {
    for (final swing in Mitsubishi136SwingV.values) {
      if (swing.nativeValue == value.toInt()) return swing;
    }
    return Mitsubishi136SwingV.auto;
  }
  final v = value?.toString().trim().toLowerCase();
  for (final swing in Mitsubishi136SwingV.values) {
    if (swing.name == v) return swing;
  }
  return Mitsubishi136SwingV.auto;
}

int _readTemperature(dynamic value) {
  final parsed = value is num ? value.toInt() : int.tryParse('$value');
  final temp = parsed ?? kMitsubishi136DefaultTemp;
  return temp.clamp(kMitsubishi136MinTemp, kMitsubishi136MaxTemp);
}
