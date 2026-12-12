import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/demo_store.dart';

/// Offline reports contain only real, completed sessions previously received
/// from ChargeVisor. This is NOT a reader for a charger's internal BLE history.
/// Names and RFID IDs are deliberately not persisted in SharedPreferences.
class OfflineChargeCache {
  OfflineChargeCache._();
  static const _key = 'blitz_verified_charge_cache_v1';

  static Future<OfflineChargeSnapshot> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final json = prefs.getString(_key);
      if (json == null) return const OfflineChargeSnapshot([], []);
      final m = jsonDecode(json) as Map<String, dynamic>;
      final chargers = <BlitzCharger>[];
      for (final raw in (m['chargers'] as List<dynamic>? ?? [])) {
        final data = raw as Map<String, dynamic>;
        final id = data['id']?.toString() ?? '';
        if (id.isEmpty) continue;
        chargers.add(BlitzCharger(
          id: id, name: data['name']?.toString() ?? id,
          serial: data['serial']?.toString() ?? id,
          model: data['model']?.toString() ?? 'OCPP',
          online: false, lastSeen: 'Nur lokal gespeichert',
        ));
      }
      final sessions = <BlitzSession>[];
      final ids = chargers.map((c) => c.id).toSet();
      for (final raw in (m['sessions'] as List<dynamic>? ?? [])) {
        final data = raw as Map<String, dynamic>;
        final date = DateTime.tryParse(data['date']?.toString() ?? '');
        final cp = data['chargerId']?.toString() ?? '';
        final kwh = data['kwh'];
        if (date == null || !ids.contains(cp) ||
            kwh is! num || !kwh.toDouble().isFinite ||
            kwh < 0 || data['durationMinutes'] is! num) continue;
        sessions.add(BlitzSession(
          date: date, user: 'Lokal gespeichert', tag: '',
          chargerId: cp, kwh: kwh.toDouble(),
          durationMinutes: (data['durationMinutes'] as num).toInt(),
        ));
      }
      return OfflineChargeSnapshot(chargers, sessions);
    } catch (_) {
      // Corrupt local data must never become fabricated session records.
      return const OfflineChargeSnapshot([], []);
    }
  }

  static Future<void> save(List<BlitzCharger> chargers, List<BlitzSession> sessions) async {
    final ids = chargers.map((c) => c.id).toSet();
    final prefs = await SharedPreferences.getInstance();
    final data = {
      'version': 1,
      'chargers': [for (final c in chargers) {
        'id': c.id, 'name': c.name, 'serial': c.serial, 'model': c.model,
      }],
      'sessions': [
        for (final s in sessions.take(200))
          if (ids.contains(s.chargerId) && s.kwh.isFinite && s.kwh >= 0)
            {
              'date': s.date.toIso8601String(), 'chargerId': s.chargerId,
              'kwh': s.kwh, 'durationMinutes': s.durationMinutes,
            },
      ],
    };
    await prefs.setString(_key, jsonEncode(data));
  }
}

class OfflineChargeSnapshot {
  const OfflineChargeSnapshot(this.chargers, this.sessions);
  final List<BlitzCharger> chargers;
  final List<BlitzSession> sessions;
}
