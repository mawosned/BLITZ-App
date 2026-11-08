import 'package:flutter/foundation.dart';

class BlitzCharger {
  BlitzCharger({required this.id, required this.name, required this.model,
    required this.serial, this.online = true, this.firmware = '2.4.1',
    this.maxKw = 11, this.maxAmps = 16, this.lastSeen = 'vor 8 Sekunden'});
  final String id;
  String name;
  final String model;
  final String serial;
  bool online;
  String firmware;
  double maxKw;
  int maxAmps;
  String lastSeen;
}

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

class BlitzDemoStore extends ChangeNotifier {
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
  final List<BlitzSession> sessions = [
    BlitzSession(date: DateTime(2026, 11, 7, 19, 3), user: 'Nicht zugeordnet',
      tag: '', chargerId: 'BLITZ-11-ZUHAUSE', kwh: 2.3, durationMinutes: 19, cost: .72),
    BlitzSession(date: DateTime(2026, 11, 7, 14, 42), user: 'Nicht zugeordnet',
      tag: '', chargerId: 'BLITZ-11-ZUHAUSE', kwh: .8, durationMinutes: 5, cost: .26),
    BlitzSession(date: DateTime(2026, 11, 5, 19, 29), user: 'Anna Berger',
      tag: '04A1B2C3D4', chargerId: 'BLITZ-11-ZUHAUSE',
      kwh: 0, durationMinutes: 1, cost: 0),
    BlitzSession(date: DateTime(2026, 11, 5, 18), user: 'Ben Maier',
      tag: '04C9D12E3', chargerId: 'BLITZ-11-ZUHAUSE',
      kwh: 7.8, durationMinutes: 55, cost: 2.49),
  ];
  final List<BlitzSchedule> schedules = [];
  String activeChargerId = 'BLITZ-11-ZUHAUSE';
  double tariff = .32;
  int currentAmps = 16;
  bool charging = false;
  bool german = true;
  bool installerProtected = false;
  String? installerPin;
  int demoTick = 0;

  BlitzCharger get active => chargers.firstWhere((c) => c.id == activeChargerId,
      orElse: () => chargers.first);
  String get activeLabel => active.name;
  void selectCharger(String id) { activeChargerId = id; notifyListeners(); }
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
  void setCurrent(double amps) { currentAmps = amps.round(); notifyListeners(); }
  void toggleCharging() { charging = !charging; notifyListeners(); }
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
    charging = false; currentAmps = 16; tariff = .32;
    schedules.clear();
    rfids.removeWhere((t) => t.id.startsWith('rf-') && t.id != 'rf-anna' && t.id != 'rf-ben');
    while (chargers.length > 2) { chargers.removeLast(); }
    activeChargerId = chargers.first.id;
    notifyListeners();
  }
}
