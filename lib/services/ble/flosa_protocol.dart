import 'dart:convert';
import 'package:crypto/crypto.dart';

enum FlosaOcppWriteFormat {
  androidApp(false, true),
  androidAppWithSpace(true, true),
  protocolV1(true, false);

  const FlosaOcppWriteFormat(this.signatureSpace, this.sendsVersion);

  final bool signatureSpace;
  final bool sendsVersion;
}

/// Vendor V1.0 signature format. MD5 signing is NOT encryption.
/// Never log requests, replies, keys, signatures or passwords.
class FlosaProtocol {
  FlosaProtocol({required this.key, this.includeReadTimestamp = true,
    this.ocppWriteFormat = FlosaOcppWriteFormat.androidApp}) {
    if (key.isEmpty) throw ArgumentError('Geräteschlüssel fehlt.');
  }
  final String key;
  final bool includeReadTimestamp;
  final FlosaOcppWriteFormat ocppWriteFormat;
  static String timestamp(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return two(time.year % 100) + two(time.month) + two(time.day) +
        two(time.hour) + two(time.minute) + two(time.second);
  }
  String _sign(String content) =>
      md5.convert(utf8.encode(key + content)).toString().substring(0, 8);
  Map<String, Object> read(int cmd, DateTime time) {
    if (cmd != 36 && cmd != 57) throw ArgumentError('Unbekannter Lesebefehl.');
    final t = timestamp(time);
    return {'cmd': cmd, if (includeReadTimestamp) 't': t,
      'sign': _sign(cmd.toString() + t)};
  }
  /// Observed in Flosa's Android application. A command 48 is sent with
  /// connectorId and idTag; support/acknowledgement on our own hardware is
  /// not verified. Do not expose this as a consumer control until tested.
  Map<String, Object> start(int connectorId, String idTag, DateTime time) {
    if (connectorId < 1 || idTag.isEmpty || idTag.length > 32) {
      throw ArgumentError('Ungueltige lokale Startparameter.');
    }
    final t = timestamp(time);
    return {'cmd': 48, 'connectorId': connectorId, 'idTag': idTag,
      't': t, 'sign': _sign('48' + connectorId.toString() + idTag + t)};
  }
  Map<String, Object> wifi(String ssid, String password, DateTime time) {
    if (ssid.isEmpty || utf8.encode(ssid).length > 32) {
      throw ArgumentError('WLAN-Name muss 1 bis 32 Bytes enthalten.');
    }
    final t = timestamp(time);
    return {'cmd': 7, 'ssid': ssid, 'pwd': password, 't': t,
      'sign': _sign('7' + ssid + password + t)};
  }
  Map<String, Object> ocpp(OcppBleConfig config, DateTime time) {
    final t = timestamp(time);
    final port = config.port.toString();
    final secure = config.wss ? 2 : 1;
    final source = '34' + config.host + port + config.path +
        secure.toString() + config.user + config.password +
        (ocppWriteFormat.signatureSpace ? ' ' : '') + t;
    return {'cmd': 34, 'server': config.host,
      'server_port': ocppWriteFormat == FlosaOcppWriteFormat.protocolV1 ? port : config.port,
      'server_path': config.path, 'server_wss': secure, 'server_user': config.user,
      'server_pwd': config.password,
      if (ocppWriteFormat.sendsVersion) 'ocpp_ver': config.ocppVersion,
      't': t, 'sign': _sign(source)};
  }
}

class OcppBleConfig {
  factory OcppBleConfig.fromChargeVisor(Object? data) {
    if (data is! Map<String, dynamic> ||
        data['host'] is! String || data['port'] is! int ||
        data['path'] is! String || data['username'] is! String ||
        data['password'] is! String || data['wss'] != true) {
      throw const FormatException('Ungültige ChargeVisor-Konfiguration.');
    }
    final user = data['username'] as String;
    return OcppBleConfig(
      host: data['host'] as String,
      port: data['port'] as int,
      path: chargeVisorBase(data['path'] as String, user),
      user: user,
      password: data['password'] as String,
    );
  }

  // YclCharge assembles the URL from /<base>/<user>. Keep the full
  // ChargeVisor endpoint for validation only. Sign the actual BLE fields.
  static String chargeVisorBase(String endpoint, String identity) {
    if (!RegExp(r'^[A-Za-z0-9._-]{1,20}$').hasMatch(identity) ||
        identity == '.' || identity == '..' || endpoint != '/ocpp/$identity') {
      throw const FormatException('Ungültiger ChargeVisor-Pfad.');
    }
    return 'ocpp';
  }

  OcppBleConfig({required this.host, required this.port, required this.path,
    required this.user, required this.password, this.wss = true}) {
    if (!RegExp(r'^[A-Za-z0-9.-]+$').hasMatch(host) ||
        port < 1 || port > 65535 ||
        !RegExp(r'^[A-Za-z0-9._:/-]+$').hasMatch(path) ||
        user.isEmpty || user.length > 20 || password.isEmpty || password.length > 20) {
      throw ArgumentError('OCPP-Verbindungsdaten ungültig.');
    }
  }
  final String host, path, user, password;
  final int port;
  final bool wss;
  /// OCPP 1.6 = version 1 in the observed manufacturer BLE protocol.
  final int ocppVersion = 1;
  // The result may be copied into a diagnostic report. Only fixed labels,
  // never device-supplied values, may leave this comparison.
  List<String> differences(Map<String, dynamic> response) => [
    if (response['cmd'] != 37) 'Antwortcode',
    if (response['server'] != host) 'Server',
    if (response['server_port'].toString() != port.toString()) 'Port',
    if (response['server_path'] != path) 'Pfad',
    if (response['server_wss'].toString() != (wss ? 2 : 1).toString()) 'WSS',
    if (response['server_user'] != user) 'Geräte-ID',
    if (response['server_pwd'] != password) 'Passwort unbestätigt',
    if (response['ocpp_ver'] != null && response['ocpp_ver'] != '' &&
        response['ocpp_ver'].toString() != ocppVersion.toString()) 'OCPP-Version',
  ];

  bool matches(Map<String, dynamic> response) => differences(response).isEmpty;
}

/// Only non-secret network fields are exposed to the UI.
class BleNetworkStatus {
  BleNetworkStatus.fromResponse(Map<String, dynamic> data)
      : type = int.tryParse(data['net_type'].toString()),
        onlineCode = int.tryParse(data['online'].toString()),
        online = int.tryParse(data['online'].toString()) == 2,
        ssid = data['ssid'] is String ? data['ssid'] as String : '',
        lanIp = data['lan_ip'] is String ? data['lan_ip'] as String : '',
        lteRssi = int.tryParse(data['lte_rssi'].toString());
  final int? type, lteRssi, onlineCode;
  // Legacy interpretation only: Flosa's 'online' code has not been verified
  // as Wi-Fi association or internet/cloud connectivity on real firmware.
  final bool online;
  final String ssid, lanIp;
}

/// Bounded buffer for one JSON object. Notifications may split UTF-8 bytes.
class BleJsonResponse {
  final List<int> _bytes = [];
  void clear() => _bytes.clear();
  Map<String, dynamic>? add(List<int> chunk) {
    if (_bytes.length + chunk.length > 4096) {
      clear();
      throw const FormatException('BLE-Antwort zu groß.');
    }
    _bytes.addAll(chunk);
    Map<String, dynamic>? result;
    try {
      final value = jsonDecode(utf8.decode(_bytes));
      if (value is Map<String, dynamic>) result = value;
    } on FormatException {
      return null;
    }
    clear();
    if (result == null) throw const FormatException('Ungültige BLE-Antwort.');
    return result;
  }
}
