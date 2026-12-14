import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/blitz_live_api.dart';
import '../config/build_config.dart';
import '../services/offline_charge_cache.dart';

class BlitzCharger {
  BlitzCharger({required this.id, required this.name, required this.model,
    required this.serial, this.online = true, this.firmware = '2.4.1',
    this.ocppStatus,
    this.maxKw = 11, this.maxAmps = 16, this.lastSeen = 'vor 8 Sekunden'});
  final String id;
  String name;
  final String model;
  final String serial;
  bool online;
  String firmware;
  /// Actual connector state reported by the backend, if available.
  String? ocppStatus;
  double maxKw;
  int maxAmps;
  String lastSeen;
}

enum ChargerDisplayState { ready, charging, paused, offline, unavailable, fault, preparing, connected }

class BlitzRfid {
  BlitzRfid({required this.id, required this.uid, required this.name,
    required this.user, this.kind = 'PRIVAT', this.enabled = true,
    this.chargePointId = 'BLITZ-11-ZUHAUSE'});
  final String id;
  final String uid;
  String name;
  String user;
  String kind;
  bool enabled;
  String chargePointId;
}

class BlitzSession {
  BlitzSession({required this.date, required this.user,
    required this.tag, required this.chargerId, required this.kwh,
    required this.durationMinutes, this.cost = 0});
  DateTime date;
  String user;
  String tag;
  String chargerId;
  double kwh;
  int durationMinutes;
  double cost;
}

class BlitzSchedule {
  BlitzSchedule({required this.id, required this.start, required this.end,
    required this.days, this.enabled = true});
  String id;
  String start;
  String end;
  String days;
  bool enabled;
}

class ChargingPoint {
  const ChargingPoint(this.seconds, this.kw);
  final int seconds;
  final double kw;
}

class BlitzDemoStore extends ChangeNotifier {
  static const firstRunKey = 'blitz_demo_setup_finished_v1';
  static const offlineModeKey = 'blitz_local_ble_mode_v1';
  bool offlineMode = false;
  List<BlitzCharger> offlineCachedChargers = [];
  List<BlitzSession> offlineCachedSessions = [];
  bool firstRunLoaded = false;
  bool firstRunComplete = false;

  Future<void> loadFirstRun() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      firstRunComplete = preferences.getBool(firstRunKey) ?? false;
      offlineMode = preferences.getBool(offlineModeKey) ?? false;
    } catch (_) {
      firstRunComplete = false;
    }
    // Cache contains only real completed OCPP sessions, never demo records.
    final offlineSnapshot = await OfflineChargeCache.load();
    offlineCachedChargers = offlineSnapshot.chargers;
    offlineCachedSessions = offlineSnapshot.sessions;
    // No backend request in user-selected offline BLE mode.
    if (!BlitzBuildConfig.demoOnly && !offlineMode) {
      await restoreLive();
    }
    firstRunLoaded = true;
    notifyListeners();
  }

  Future<void> setOfflineMode(bool enabled) async {
    if (offlineMode == enabled) return;
    offlineMode = enabled;
    _liveRefresh?.cancel();
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(offlineModeKey, enabled);
    } catch (_) {
      // Current-session preference still applies.
    }
    if (enabled || offlineMode) return;
    if (!liveMode) {
      await restoreLive();
    } else {
      await refreshLive();
      if (!offlineMode) {
        _liveRefresh = Timer.periodic(const Duration(seconds: 15), (_) {
          refreshLive();
        });
      }
    }
  }

  Future<void> restoreLive() async {
    if (BlitzBuildConfig.demoOnly || liveMode || liveLoading) return;
    liveLoading = true;
    notifyListeners();
    try {
      if (!await liveApi.restoreSession()) return;
      await _loadLiveData();
      if (liveChargers.isEmpty) return;
      liveMode = true;
      activeChargerId = liveChargers.first.id;
      if (BlitzBuildConfig.blePilot) {
        firstRunComplete = true;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(firstRunKey, true);
      }
      await refreshLive();
      _liveRefresh?.cancel();
      if (!offlineMode) {
        _liveRefresh = Timer.periodic(const Duration(seconds: 15), (_) {
          refreshLive();
        });
      }
    } catch (_) {
      // A temporary server outage should not erase the stored session.
      liveMode = false;
      liveChargers = [];
      liveSessions = [];
    } finally {
      liveLoading = false;
      notifyListeners();
    }
  }

  Future<bool> finishConsumerSetup(String id) async {
    if (liveMode) {
      await _refreshInProgress;
      if (!liveChargers.any((charger) => charger.id == id)) await refreshLive();
    } else {
      await restoreLive();
    }
    if (!liveMode || !liveChargers.any((c) => c.id == id)) return false;
    firstRunComplete = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(firstRunKey, true);
    selectCharger(id);
    await setOfflineMode(false);
    return true;
  }

  Future<void> finishFirstRun({String model = 'BLITZ 11'}) async {
    if (model == 'BLITZ 22') {
      activeChargerId = 'BLITZ-22-GARAGE';
      // The existing offline BLITZ 22 demo entry becomes a paired demo device.
      chargers.firstWhere((c) => c.id == activeChargerId).online = true;
    } else {
      activeChargerId = 'BLITZ-11-ZUHAUSE';
    }
    firstRunComplete = true;
    notifyListeners();
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.setBool(firstRunKey, true);
    } catch (_) {
      // The user can still explore the current session.
    }
  }

  Future<void> replayFirstRun() async {
    if (liveMode) return;
    firstRunComplete = false;
    notifyListeners();
    try {
      final preferences = await SharedPreferences.getInstance();
      await preferences.remove(firstRunKey);
    } catch (_) {}
  }

  final List<BlitzCharger> chargers = [
    BlitzCharger(id: 'BLITZ-11-ZUHAUSE', name: 'BLITZ Zuhause', model: 'BLITZ 11',
      serial: 'WAC11-4F2A-8831'),
    BlitzCharger(id: 'BLITZ-22-GARAGE', name: 'BLITZ Garage', model: 'BLITZ 22',
      serial: 'WAC22-91BC-2047', online: false, firmware: '2.3.8',
      maxKw: 22.1, maxAmps: 32, lastSeen: 'vor 4 Tagen'),
  ];
  final List<BlitzRfid> rfids = [
    BlitzRfid(id: 'rf-anna', uid: '04C9D12E3', name: 'Karte Anna',
      user: 'Anna Berger'),
    BlitzRfid(id: 'rf-ben', uid: '04A1B2C3D4', name: 'Firmenwagen Ben',
      user: 'Ben Maier', kind: 'FIRMENWAGEN'),
  ];

  // 32 coherent example sessions distributed across the screenshot's 30-day range.
  // Totals: 561.0 kWh at 0.32 EUR/kWh = 179.52 EUR.
  // Each snapshot keeps the original driver name and RFID even if cards change.
  final List<BlitzSession> sessions = [
    BlitzSession(date: DateTime(2026, 11, 7, 19, 3), user: 'Anna Berger',
      tag: '04C9D12E3', chargerId: 'BLITZ-11-ZUHAUSE',
      kwh: 2.3, durationMinutes: 19, cost: .74),
    BlitzSession(date: DateTime(2026, 11, 7, 14, 42), user: 'Ben Maier',
      tag: '04A1B2C3D4', chargerId: 'BLITZ-11-ZUHAUSE',
      kwh: .8, durationMinutes: 5, cost: .26),
    BlitzSession(date: DateTime(2026, 11, 6, 20, 21), user: 'Anna Berger',
      tag: '04C9D12E3', chargerId: 'BLITZ-11-ZUHAUSE',
      kwh: 0, durationMinutes: 1, cost: 0),
    BlitzSession(date: DateTime(2026, 11, 5, 18), user: 'Ben Maier',
      tag: '04A1B2C3D4', chargerId: 'BLITZ-22-GARAGE',
      kwh: 7.8, durationMinutes: 55, cost: 2.50),
    ...List<BlitzSession>.generate(28, (i) {
      const energies = <double>[
        14.3, 22.1, 18.5, 25.2, 19.8, 14.1, 23.6,
        24.2, 16.8, 17.4, 21.3, 18.7, 25.4, 15.5,
        21.9, 20.7, 18.4, 19.2, 23.8, 13.1, 24.1,
        20.5, 15.7, 17.9, 19.4, 22.6, 18.3, 17.6,
      ];
      final isAnna = i.isEven;
      final kwh = energies[i];
      return BlitzSession(
        date: DateTime(2026, 11, 4, 17 + i % 5, (i * 11) % 60)
          .subtract(Duration(days: i * 25 ~/ 27)),
        user: isAnna ? 'Anna Berger' : 'Ben Maier',
        tag: isAnna ? '04C9D12E3' : '04A1B2C3D4',
        chargerId: i % 3 == 0 ? 'BLITZ-22-GARAGE' : 'BLITZ-11-ZUHAUSE',
        kwh: kwh,
        durationMinutes: (kwh * 7.3).round(),
        cost: double.parse((kwh * .32).toStringAsFixed(2)),
      );
    }),
  ];
  final List<BlitzSchedule> schedules = [];
  String activeChargerId = 'BLITZ-11-ZUHAUSE';
  double tariff = .32;
  int currentAmps = 16;
  bool charging = false;
  int chargingElapsedSeconds = 0;
  double chargingEnergyKwh = 0;
  DateTime? chargingStartedAt;
  Timer? _demoChargeTimer;
  bool german = true;
  bool installerProtected = false;
  String? installerPin;
  final BlitzLiveApi liveApi = BlitzLiveApi();
  bool liveMode = false;
  bool liveLoading = false;
  bool liveTransactionOpen = false;
  bool liveCommandBusy = false;
  String? liveCommandMessage;
  bool liveCurrentBusy = false;
  int liveSelectedAmps = 16;
  int? liveRequestedAmps;
  double? liveMeasuredAmps;
  int? liveObservedPhases;
  Map<String, double> livePhaseCurrents = {};
  String? liveCurrentMessage;
  String? liveError;
  double? livePowerKw;
  double? liveEnergyKwh;
  int? liveDurationSeconds;
  DateTime? liveFetchedAt;
  List<BlitzCharger> liveChargers = [];
  List<BlitzSession> liveSessions = [];
  Timer? _liveRefresh;
  Future<void>? _refreshInProgress;

  BlitzSession? get lastDemoSessionForActive {
    // The newest session is at the beginning of the demo history.
    for (final session in sessions) {
      if (session.chargerId == activeChargerId) return session;
    }
    return null;
  }

  ChargerDisplayState chargerState(BlitzCharger device) {
    if (!device.online) return ChargerDisplayState.offline;
    if (!liveMode) {
      return device.id == activeChargerId && charging
          ? ChargerDisplayState.charging : ChargerDisplayState.ready;
    }
    // The OCPP WebSocket tells us the charger is connected, not necessarily
    // ready to charge. Show ONLINE if the backend has no connector status.
    switch (device.ocppStatus?.toLowerCase().trim()) {
      case 'available': return ChargerDisplayState.ready;
      case 'charging': return ChargerDisplayState.charging;
      case 'suspendedev':
      case 'suspendedevse': return ChargerDisplayState.paused;
      case 'faulted': return ChargerDisplayState.fault;
      case 'unavailable': return ChargerDisplayState.unavailable;
      case 'preparing':
      case 'finishing':
      case 'reserved': return ChargerDisplayState.preparing;
      default: return ChargerDisplayState.connected;
    }
  }

  String chargerStatusLabel(BlitzCharger device) {
    switch (chargerState(device)) {
      case ChargerDisplayState.ready: return 'BEREIT';
      case ChargerDisplayState.charging: return 'LÄDT';
      case ChargerDisplayState.paused: return 'PAUSIERT';
      case ChargerDisplayState.offline: return 'OFFLINE';
      case ChargerDisplayState.unavailable: return 'NICHT VERFÜGBAR';
      case ChargerDisplayState.fault: return 'FEHLER';
      case ChargerDisplayState.preparing: return 'VORBEREITUNG';
      case ChargerDisplayState.connected: return 'ONLINE';
    }
  }

  List<BlitzCharger> get visibleChargers => offlineMode
      ? offlineCachedChargers : liveMode ? liveChargers : chargers;
  List<BlitzSession> get visibleSessions => offlineMode
      ? offlineCachedSessions : liveMode ? liveSessions : sessions;

  Future<void> commandLive({required bool stop}) async {
    if (BlitzBuildConfig.demoOnly || !BlitzBuildConfig.liveControlsEnabled) {
      throw StateError('Live-Lesetest: Echte Ladebefehle sind in diesem Build gesperrt.');
    }
    if (!liveMode || liveCommandBusy || liveCurrentBusy) return;
    if (liveError != null || !active.online) {
      throw StateError('Wallbox offline oder Serververbindung gestört.');
    }
    final cpId = activeChargerId;
    final before = liveTransactionOpen;
    if (stop != before) {
      throw StateError(stop ? 'Keine laufende Transaktion vorhanden.'
        : 'Es läuft bereits eine Transaktion.');
    }
    liveCommandBusy = true;
    liveCommandMessage = stop
      ? 'Stop-Befehl wird an die Wallbox gesendet…'
      : 'Start-Befehl wird an die Wallbox gesendet…';
    notifyListeners();
    try {
      final reply = await liveApi.command(cpId, stop);
      final status = reply['status']?.toString() ?? 'Unbekannt';
      if (status != 'Accepted') {
        liveCommandMessage = 'Wallbox hat den OCPP-Befehl abgelehnt: $status.';
        return;
      }
      liveCommandMessage = 'OCPP hat $status gemeldet. Warte auf '
          + (stop ? 'StopTransaction…' : 'StartTransaction…');
      notifyListeners();
      var confirmed = false;
      // The real charge-point event, not the API command ACK, is authoritative.
      for (var attempt = 0; attempt < 12; attempt++) {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (!liveMode || activeChargerId != cpId) break;
        await refreshLive();
        if (liveError == null && liveTransactionOpen == !stop) {
          confirmed = true;
          break;
        }
      }
      liveCommandMessage = confirmed
        ? (stop
            ? 'StopTransaction bestätigt: Ladevorgang beendet.'
            : 'StartTransaction bestätigt: Transaktion eröffnet. Tatsächlichen Stromfluss am Fahrzeug prüfen.')
        : 'OCPP hat den Befehl angenommen, aber der Transaktionswechsel '
          'wurde nicht bestätigt. Bitte an Wallbox und Fahrzeug prüfen.';
    } catch (e) {
      liveCommandMessage = e.toString().replaceFirst('Bad state: ', '');
      rethrow;
    } finally {
      liveCommandBusy = false;
      notifyListeners();
    }
  }

  void previewLiveCurrent(double amps) {
    if (!liveMode || !BlitzBuildConfig.liveControlsEnabled) return;
    final next = amps.round().clamp(6, active.maxAmps.clamp(6, BlitzBuildConfig.blePilot ? 32 : 16));
    if (next != liveSelectedAmps) {
      liveSelectedAmps = next;
      notifyListeners();
    }
  }

  Future<void> requestLiveCurrent(int amps) async {
    if (BlitzBuildConfig.demoOnly || !BlitzBuildConfig.liveControlsEnabled) {
      throw StateError('Die Live-Stromregelung ist in diesem Build deaktiviert.');
    }
    if (!liveMode || liveCurrentBusy || liveCommandBusy) return;
    if (liveError != null || !active.online) {
      throw StateError('Stromregelung nur bei verbundenem Ladepunkt möglich.');
    }
    final cpId = activeChargerId;
    if (amps < 6 || amps > active.maxAmps) {
      throw StateError('Strom liegt außerhalb der freigegebenen Grenzen.');
    }
    if (BlitzBuildConfig.blePilot && !liveTransactionOpen) {
      throw StateError('Stromregelung erst während einer laufenden Ladung möglich.');
    }
    final duringTransaction = liveTransactionOpen;
    liveCurrentBusy = true;
    liveCurrentMessage = 'OCPP SetChargingProfile: $amps A angefordert…';
    notifyListeners();
    try {
      final reply = (duringTransaction || BlitzBuildConfig.blePilot)
        ? await liveApi.setCurrentLimit(cpId, amps)
        : await liveApi.operatorMutation(
            '/chargers/${Uri.encodeComponent(cpId)}/ops/default-current',
            {'current_a': amps}) as Map<String, dynamic>;
      final result = reply['status']?.toString() ?? 'Unbekannt';
      if (result != 'Accepted') {
        liveCurrentMessage = 'Stromregelung vom Ladepunkt abgelehnt: $result';
        return;
      }
      liveRequestedAmps = amps;
      liveSelectedAmps = amps;
      liveCurrentMessage = (duringTransaction || BlitzBuildConfig.blePilot)
        ? '$amps A von OCPP für laufende Ladung angenommen; Ist-Wert prüfen.'
        : '$amps A als OCPP-Standard für kommende Ladevorgänge angenommen.';
      await refreshLive();
    } catch (e) {
      liveCurrentMessage = e.toString().replaceFirst('Bad state: ', '');
      rethrow;
    } finally {
      liveCurrentBusy = false;
      notifyListeners();
    }
  }

  Future<void> connectLive(String password) async {
    // A per-device operator login is required; the binary itself grants no access.
    if (BlitzBuildConfig.demoOnly) {
      throw StateError('TestFlight-Demo: Die Verbindung zu echten Wallboxen ist deaktiviert.');
    }
    if (charging) _stopDemoCharging(save: true);
    liveLoading = true;
    notifyListeners();
    try {
      await liveApi.login(password);
      await _loadLiveData();
      if (liveChargers.isEmpty) {
        throw StateError('Keine freigegebene Wallbox auf dem Testserver gefunden.');
      }
      liveMode = true;
      activeChargerId = liveChargers.first.id;
      await refreshLive();
      _liveRefresh?.cancel();
      _liveRefresh = Timer.periodic(const Duration(seconds: 15), (_) {
        refreshLive();
      });
    } catch (_) {
      await liveApi.disconnect();
      liveMode = false;
      liveChargers = [];
      liveSessions = [];
      activeChargerId = chargers.first.id;
      rethrow;
    } finally {
      liveLoading = false;
      notifyListeners();
    }
  }

  Future<void> _loadLiveData() async {
    final devices = await liveApi.get('/chargers') as List<dynamic>;
    final history = await liveApi.get('/sessions?limit=200')
        as Map<String, dynamic>;
    final nextChargers = devices.map((raw) {
      final m = raw as Map<String, dynamic>;
      final id = m['charge_point_id']?.toString() ?? '';
      return BlitzCharger(
        id: id, name: (m['name'] ?? id).toString(), serial: (m['serial'] ?? id).toString(),
        model: (m['model'] ?? m['vendor'] ?? 'OCPP 1.6J').toString(),
        online: m['online'] == true,
        ocppStatus: (m['connector_status'] ?? m['ocpp_status'] ?? m['status'])?.toString(),
        firmware: (m['firmware'] ?? '–').toString(),
        maxKw: (m['max_kw'] as num?)?.toDouble() ?? 11, maxAmps: (m['max_amps'] as num?)?.toInt() ?? 16,
        lastSeen: m['last_seen']?.toString() ?? 'unbekannt',
      );
    }).where((c) => c.id.isNotEmpty).toList();
    final validIds = nextChargers.map((e) => e.id).toSet();
    final rows = (history['items'] as List<dynamic>? ?? [])
        .cast<Map<String, dynamic>>();
    final nextSessions = <BlitzSession>[];
    for (final m in rows) {
      // Open transactions without a final meter value are not billable.
      if (m['status'] != 'completed' || m['energy_kwh'] == null) continue;
      final date = DateTime.tryParse(m['started_at']?.toString() ?? '');
      if (date == null) continue;
      final cp = m['charge_point_id']?.toString() ?? '';
      if (!validIds.contains(cp)) continue;
      final seconds = (m['duration_seconds'] as num?)?.toInt() ?? 0;
      nextSessions.add(BlitzSession(
        date: date.toLocal(), user: (m['user_name'] ?? 'Unbekannt').toString(),
        tag: (m['rfid_tag'] ?? '').toString(), chargerId: cp,
        kwh: (m['energy_kwh'] as num).toDouble(),
        durationMinutes: (seconds / 60).ceil(),
      ));
    }
    liveChargers = nextChargers;
    liveSessions = nextSessions;
    offlineCachedChargers = nextChargers;
    offlineCachedSessions = nextSessions;
    // Store only non-sensitive metadata. Never cache sessions from the demo.
    try {
      await OfflineChargeCache.save(nextChargers, nextSessions);
    } catch (_) {
      // Online data remains usable if local storage is unavailable.
    }
    liveFetchedAt = DateTime.now();
    liveError = null;
    if (nextChargers.isNotEmpty &&
        !nextChargers.any((c) => c.id == activeChargerId)) {
      activeChargerId = nextChargers.first.id;
    }
    notifyListeners();
  }

  Future<void> refreshLive() async {
    if (!liveMode && !liveApi.connected) return;
    final currentRefresh = _refreshInProgress;
    if (currentRefresh != null) return currentRefresh;

    final refresh = _refreshLive();
    _refreshInProgress = refresh;
    try {
      await refresh;
    } finally {
      _refreshInProgress = null;
    }
  }

  Future<void> _refreshLive() async {
    try {
      await _loadLiveData();
      if (liveChargers.isNotEmpty) {
        final target = activeChargerId;
        final raw = await liveApi.get(
          '/chargers/${Uri.encodeComponent(target)}/live')
          as Map<String, dynamic>;
        if (target != activeChargerId || offlineMode) return;
        active.online = raw['online'] == true;
        liveEnergyKwh = (raw['session_energy_kwh'] as num?)?.toDouble();
        liveDurationSeconds = (raw['duration_seconds'] as num?)?.toInt();
        liveSelectedAmps = liveSelectedAmps.clamp(6, active.maxAmps);
        if (raw['ocpp_transaction_open'] != true && BlitzBuildConfig.blePilot) {
          liveRequestedAmps = null;
        }
        liveTransactionOpen = raw['ocpp_transaction_open'] == true;
        final connectorStatus = raw['connector_status'] ?? raw['ocpp_status'] ?? raw['status'];
        if (connectorStatus is String && connectorStatus.isNotEmpty) {
          active.ocppStatus = connectorStatus;
        }
        livePowerKw = (raw['measured_power_kw'] as num?)?.toDouble();
        liveMeasuredAmps = (raw['measured_current_a'] as num?)?.toDouble();
        final phaseValue = (raw['observed_active_phases'] as num?)?.toInt();
        liveObservedPhases = (phaseValue == 1 || phaseValue == 3)
            ? phaseValue : null;
        livePhaseCurrents = {};
        final rawPhaseCurrents = raw['measured_phase_currents_a'];
        if (rawPhaseCurrents is Map) {
          for (final entry in rawPhaseCurrents.entries) {
            final value = entry.value;
            if (value is num) {
              livePhaseCurrents[entry.key.toString()] = value.toDouble();
            }
          }
        }
        // Backend enforces freshness. Do not fall back to old session
        // samples when no current measurement is available.
        if (raw['online'] != true) {
          livePowerKw = null;
          liveMeasuredAmps = null;
          liveObservedPhases = null;
          livePhaseCurrents = {};
        }
      }
      liveError = null;
    } catch (e) {
      liveError = e.toString().replaceFirst('Bad state: ', '');
      livePowerKw = null;
      liveEnergyKwh = null;
      liveDurationSeconds = null;
      liveMeasuredAmps = null;
      liveObservedPhases = null;
      livePhaseCurrents = {};
      liveTransactionOpen = false;
      for (final c in liveChargers) { c.online = false; }
      if (!liveMode) rethrow;
    } finally {
      notifyListeners();
    }
  }

  Future<void> disconnectLive() async {
    _liveRefresh?.cancel();
    _liveRefresh = null;
    await liveApi.disconnect();
    liveMode = false;
    liveCommandMessage = null;
    liveCommandBusy = false;
    liveError = null;
    livePowerKw = null;
    liveMeasuredAmps = null;
    liveObservedPhases = null;
    livePhaseCurrents = {};
    liveRequestedAmps = null;
    liveSelectedAmps = 16;
    liveCurrentMessage = null;
    liveCurrentBusy = false;
    liveTransactionOpen = false;
    liveChargers = [];
    liveSessions = [];
    activeChargerId = chargers.first.id;
    notifyListeners();
  }

  int demoTick = 0;
  // Demo model: three-phase 230 V per phase. Actual measured kW will
  // come from OCPP MeterValues when hardware integration is implemented.
  static const int demoPhases = 3;
  static const double demoVolts = 230;
  final List<ChargingPoint> chargingCurve = [];
  double get targetPowerKw => (demoPhases * demoVolts * currentAmps / 1000)
      .clamp(0.0, active.maxKw).toDouble();
  double get displayedPowerKw => charging ? targetPowerKw : 0.0;
  void _recordPower(double kw) {
    chargingCurve.add(ChargingPoint(chargingElapsedSeconds, kw));
  }

  BlitzCharger get active => visibleChargers.firstWhere(
    (c) => c.id == activeChargerId, orElse: () => visibleChargers.first);
  String get activeLabel => active.name;
  void selectCharger(String id) {
    if (charging) _stopDemoCharging(save: true);
    if (!liveMode && id != activeChargerId) {
      // Never display another charger's last session as the active charger.
      chargingElapsedSeconds = 0;
      chargingEnergyKwh = 0;
      chargingCurve.clear();
    }
    if (liveMode && activeChargerId != id) {
      liveEnergyKwh = null;
      liveDurationSeconds = null;
      livePowerKw = null;
      liveMeasuredAmps = null;
      liveObservedPhases = null;
      livePhaseCurrents = {};
      liveRequestedAmps = null;
      liveCurrentMessage = null;
      liveCommandMessage = null;
      liveTransactionOpen = false;
      liveError = 'Aktueller Wallbox-Status wird geladen.';
    }
    activeChargerId = id;
    if (liveMode) refreshLive();
    notifyListeners();
  }
  void renameCharger(BlitzCharger c, String name) {
    if (name.trim().isEmpty) return;
    c.name = name.trim();
    notifyListeners();
  }
  void removeCharger(String id) {
    if (chargers.length < 2) return;
    chargers.removeWhere((c) => c.id == id);
    if (activeChargerId == id) activeChargerId = chargers.first.id;
    notifyListeners();
  }
  void addCharger() {
    final suffix = (chargers.length + 1).toString().padLeft(2, '0');
    final id = 'DEMO-' + suffix;
    chargers.add(BlitzCharger(id: id, name: 'BLITZ Neu', model: 'BLITZ 11',
      serial: 'DEMO-' + suffix, online: false,
      lastSeen: 'noch nie verbunden'));
    activeChargerId = id;
    notifyListeners();
  }
  void setCurrent(double amps) {
    if (liveMode) return; // Physical current control is NOT authorized yet.
    final next = amps.round().clamp(6, active.maxAmps);
    if (next == currentAmps) return;
    if (charging) _recordPower(displayedPowerKw);
    currentAmps = next;
    if (charging) _recordPower(targetPowerKw);
    notifyListeners();
  }
  void toggleCharging() {
    if (liveMode) return; // Physical remote start/stop is NOT authorized yet.
    if (!active.online) return;
    if (!charging) {
      charging = true;
      chargingElapsedSeconds = 0;
      chargingEnergyKwh = 0;
      chargingStartedAt = DateTime.now();
      chargingCurve
        ..clear()
        ..add(const ChargingPoint(0, 0))
        ..add(ChargingPoint(2, targetPowerKw));
      _demoChargeTimer?.cancel();
      _demoChargeTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        chargingElapsedSeconds += 1;
        chargingEnergyKwh += targetPowerKw / 3600;
        notifyListeners();
      });
    } else {
      _stopDemoCharging(save: true);
    }
    notifyListeners();
  }

  void _stopDemoCharging({required bool save}) {
    _demoChargeTimer?.cancel();
    _demoChargeTimer = null;
    if (save && chargingStartedAt != null && chargingElapsedSeconds > 0) {
      sessions.insert(0, BlitzSession(
        date: chargingStartedAt!,
        user: 'Demo-Nutzer',
        tag: '',
        chargerId: activeChargerId,
        kwh: double.parse(chargingEnergyKwh.toStringAsFixed(3)),
        durationMinutes: (chargingElapsedSeconds / 60).ceil(),
        cost: double.parse((chargingEnergyKwh * tariff).toStringAsFixed(2)),
      ));
    }
    charging = false;
    chargingStartedAt = null;
    chargingCurve.clear();
  }
  void setTariff(double value) { tariff = value; notifyListeners(); }
  void setLanguage(bool value) { german = value; notifyListeners(); }
  void addSchedule(String from, String to, String days) {
    schedules.add(BlitzSchedule(id: DateTime.now().microsecondsSinceEpoch.toString(),
      start: from, end: to, days: days));
    notifyListeners();
  }
  void toggleSchedule(BlitzSchedule item, bool on) { item.enabled = on; notifyListeners(); }
  void deleteSchedule(BlitzSchedule item) { schedules.remove(item); notifyListeners(); }
  void addCard(String label, String user, String kind, {String? scannedUid}) {
    final idx = (rfids.length + 1).toString().padLeft(2, '0');
    rfids.add(BlitzRfid(id: 'rf-' + idx, uid: scannedUid ?? ('DEMO' + idx),
      name: label, user: user, kind: kind, chargePointId: activeChargerId));
    notifyListeners();
  }
  void toggleCard(BlitzRfid item, bool on) { item.enabled = on; notifyListeners(); }
  void deleteCard(BlitzRfid item) { rfids.remove(item); notifyListeners(); }
  void reset() {
    _stopDemoCharging(save: false); currentAmps = 16; tariff = .32;
    schedules.clear();
    rfids.removeWhere((t) => t.id.startsWith('rf-') && t.id != 'rf-anna' && t.id != 'rf-ben');
    while (chargers.length > 2) { chargers.removeLast(); }
    activeChargerId = chargers.first.id;
    notifyListeners();
  }
  @override
  void dispose() {
    _demoChargeTimer?.cancel();
    _liveRefresh?.cancel();
    liveApi.dispose();
    super.dispose();
  }
}
