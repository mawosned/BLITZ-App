import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'config/build_config.dart';
import 'models/demo_store.dart';
import 'screens/ble_provisioning_screen.dart';
import 'screens/chargers_screen.dart';
import 'screens/dashboard_screen.dart';
import 'screens/history_screen.dart';
import 'screens/installer_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/first_run_setup_screen.dart';
import 'screens/offline_charger_screen.dart';
import 'screens/schedule_screen.dart';
import 'screens/settings_screen.dart';
import 'services/ble/flosa_ble_client.dart';
import 'services/consumer_api.dart';
import 'ui/brand.dart';

void main() => runApp(const BlitzApp());

class BlitzApp extends StatefulWidget {
  const BlitzApp({super.key});
  @override
  State<BlitzApp> createState() => _BlitzAppState();
}

class _BlitzAppState extends State<BlitzApp> {
  final ValueNotifier<bool> darkMode = ValueNotifier<bool>(true);
  final BlitzDemoStore store = BlitzDemoStore();

  static const _themePreference = 'blitz_dark_mode_v1';

  @override
  void initState() {
    super.initState();
    darkMode.addListener(_persistTheme);
    _restoreTheme();
  }

  Future<void> _restoreTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (mounted) darkMode.value = prefs.getBool(_themePreference) ?? true;
    } catch (_) {
      // Keep the default dark theme if preferences are unavailable.
    }
  }

  Future<void> _persistTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_themePreference, darkMode.value);
    } catch (_) {
      // Theme still changes in the active session.
    }
  }

  @override
  void dispose() {
    darkMode.removeListener(_persistTheme);
    darkMode.dispose();
    store.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: darkMode,
    builder: (context, dark, _) {
      final bg = dark ? BlitzStyle.midnight : BlitzStyle.light;
      final scheme = ColorScheme.fromSeed(
        seedColor: BlitzStyle.mint,
        brightness: dark ? Brightness.dark : Brightness.light,
      ).copyWith(surface: bg);
      return MaterialApp(
        title: 'BLITZ',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          brightness: dark ? Brightness.dark : Brightness.light,
          colorScheme: scheme,
          scaffoldBackgroundColor: bg,
          dividerColor: dark ? const Color(0xFF223133) : const Color(0xFFD8E6E1),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: dark ? const Color(0xFF141F22) : Colors.white,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
          ),
          sliderTheme: const SliderThemeData(
            activeTrackColor: BlitzStyle.mint,
            thumbColor: BlitzStyle.mint,
          ),
        ),
        home: BlitzShell(store: store, darkMode: darkMode),
      );
    },
  );
}

class BlitzShell extends StatefulWidget {
  const BlitzShell({
    super.key,
    required this.store,
    required this.darkMode,
    this.offlineBleClient,
  });
  final BlitzDemoStore store;
  final ValueNotifier<bool> darkMode;
  final FlosaBleClient? offlineBleClient;
  @override
  State<BlitzShell> createState() => _BlitzShellState();
}

class _BlitzShellState extends State<BlitzShell> {
  int selected = 0;
  bool splashVisible = true;
  Timer? splashTimer;

  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStoreChanged);
    widget.store.loadFirstRun();
    splashTimer = Timer(const Duration(milliseconds: 1900), () {
      if (mounted) setState(() => splashVisible = false);
    });
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    splashTimer?.cancel();
    widget.store.removeListener(_onStoreChanged);
    super.dispose();
  }

  Future<void> openOnboarding() async {
    if (BlitzBuildConfig.blePilot && !BlitzBuildConfig.demoOnly) {
      final id = await Navigator.of(context).push(MaterialPageRoute<String>(
        builder: (_) => const BleProvisioningScreen(),
      ));
      if (!mounted || id == null) return;
      if (!await showCharger(id) && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Start konnte nicht geladen werden. Öffne deine Wallbox erneut.'),
        ));
      }
      return;
    }
    final activated = await Navigator.of(context).push(MaterialPageRoute<bool>(
      builder: (_) => OnboardingScreen(store: widget.store),
    ));
    if (mounted && activated == true) switchTab(0);
  }

  Future<OnlineWallboxResult> openAssignedWallbox(String serial) async {
    final api = ConsumerApi();
    try {
      final id = await api.assignedChargerId(serial, reconnect: true);
      if (!mounted) return (error: null, reference: null);
      if (id == null) {
        return (
          error: 'Für dieses Gerät fehlt die Online-Freigabe der Wallbox.',
          reference: await api.reconnectReference(serial),
        );
      }
      final ready = await showCharger(id);
      return (
        error: ready ? null : 'Start konnte nicht geladen werden. Versuche es erneut.',
        reference: null,
      );
    } on ConsumerApiException catch (error) {
      return (error: error.message, reference: null);
    } on Exception {
      return (error: 'ChargeVisor ist gerade nicht erreichbar.', reference: null);
    } finally {
      api.dispose();
    }
  }

  Future<bool> showCharger(String id) async {
    final ready = await widget.store.finishConsumerSetup(id);
    if (mounted && ready) switchTab(0);
    return ready;
  }

  void switchTab(int tab) => setState(() => selected = tab);

  Future<void> openInstaller() async {
    if (widget.store.installerProtected) {
      final ctrl = TextEditingController();
      final entered = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Installateurbereich entsperren'),
          content: TextField(
            controller: ctrl, obscureText: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'PIN'),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx),
              child: const Text('Abbrechen')),
            FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text),
              child: const Text('Entsperren')),
          ],
        ),
      );
      ctrl.dispose();
      if (!mounted || entered == null) return;
      if (entered != widget.store.installerPin) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('PIN nicht korrekt. Support-Reset später über das Backend.')));
        return;
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => InstallerScreen(store: widget.store)));
  }

  @override
  Widget build(BuildContext context) {
    if (splashVisible || !widget.store.firstRunLoaded) {
      return Scaffold(
        backgroundColor: const Color(0xFF030809),
        body: Center(child: Column(
          mainAxisSize: MainAxisSize.min, children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: .15, end: 1),
              duration: const Duration(milliseconds: 1400),
              curve: Curves.easeOutCubic,
              builder: (context, value, child) => Opacity(
                opacity: value,
                child: Transform.scale(
                  scale: .78 + .22 * value, child: child)),
              child: const BlitzLogo(width: 225),
            ),
            const SizedBox(height: 27),
            const Text('SMARTES LADEN. EINFACH BLITZ.',
              style: TextStyle(
                fontSize: 10, letterSpacing: 3.2,
                color: BlitzStyle.mint, fontWeight: FontWeight.w700)),
            const SizedBox(height: 60),
            const SizedBox(height: 18, width: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2, color: BlitzStyle.mint)),
          ])),
      );
    }
    if (!widget.store.firstRunComplete && !widget.store.liveMode &&
        !widget.store.offlineMode) {
      return FirstRunSetupScreen(store: widget.store);
    }
    final items = const [
      (Icons.home_outlined, Icons.home, 'Start'),
      (Icons.bar_chart_outlined, Icons.bar_chart, 'Verlauf'),
      (Icons.calendar_month_outlined, Icons.calendar_month, 'Zeitplan'),
      (Icons.ev_station_outlined, Icons.ev_station, 'Wallboxen'),
      (Icons.settings_outlined, Icons.settings, 'Einstellungen'),
    ];
    return Scaffold(
      backgroundColor: BlitzStyle.background(context),
      body: GlowBackground(child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Column(children: [
          Container(
            height: 57 + MediaQuery.paddingOf(context).top,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              gradient: BlitzStyle.cardGradient(context, glow: true),
              border: Border(bottom: BorderSide(color: BlitzStyle.line(context))),
            ),
            child: SafeArea(bottom: false, child: Row(children: [
              const BlitzLogo(width: 84),
              const Spacer(),
              AnimatedBuilder(
                animation: widget.store,
                builder: (_, __) => widget.store.offlineMode
                  ? const Text('MODUS: OFFLINE', style: TextStyle(
                      fontSize: 9, color: BlitzStyle.mint,
                      fontWeight: FontWeight.w800))
                  : widget.store.liveMode
                    ? const Text(BlitzBuildConfig.blePilot ? '● ONLINE' : '● LIVE / TEST', style: TextStyle(
                        fontSize: 9, color: BlitzStyle.mint,
                        fontWeight: FontWeight.w800))
                    : const DemoPill(),
              ),
              const SizedBox(width: 7),
              InkWell(
                onTap: () => widget.darkMode.value = !widget.darkMode.value,
                borderRadius: BorderRadius.circular(30),
                child: Container(
                  width: 32, height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle, color: BlitzStyle.panel2(context),
                    border: Border.all(color: BlitzStyle.line(context))),
                  child: Icon(
                    widget.darkMode.value ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                    size: 17, color: BlitzStyle.muted(context)),
                ),
              ),
            ])),
          ),
          Expanded(child: IndexedStack(index: selected, children: [
            widget.store.offlineMode
              ? OfflineChargerScreen(
                  client: widget.offlineBleClient,
                  onOpenOnline: BlitzBuildConfig.blePilot && !BlitzBuildConfig.demoOnly
                    ? openAssignedWallbox
                    : null,
                )
              : DashboardScreen(store: widget.store, openSchedule: () => switchTab(2)),
            HistoryScreen(store: widget.store),
            widget.store.offlineMode
              ? const Center(child: Padding(
                  padding: EdgeInsets.all(20),
                  child: BNotice('Zeitpläne sind im Online-Modus verfügbar.')))
              : ScheduleScreen(store: widget.store),
            widget.store.offlineMode
              ? Center(child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const BHeading('Wallboxen offline',
                      subtitle: 'BLE-Geräte werden lokal erkannt, nicht aus der Cloud geladen.'),
                    const SizedBox(height: 18),
                    BButton(label: 'Wallbox suchen und verbinden',
                      icon: Icons.bluetooth_searching,
                      onPressed: () => switchTab(0)),
                  ])))
              : ChargersScreen(store: widget.store, onAdd: openOnboarding),
            SettingsScreen(store: widget.store, darkMode: widget.darkMode,
              onInstaller: openInstaller),
          ])),
          Container(
            key: const ValueKey('blitz-footer'),
            // Full-bleed footer: no floating card, side gap or rounded corners.
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            decoration: BoxDecoration(
              gradient: BlitzStyle.cardGradient(context, glow: true),
              border: Border(top: BorderSide(color: BlitzStyle.line(context))),
            ),
            child: SafeArea(top: false, child: Row(children: [
              for (var i = 0; i < items.length; i++)
                Expanded(child: InkWell(
                  onTap: () => switchTab(i),
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      gradient: i == selected ? LinearGradient(
                        colors: BlitzStyle.dark(context)
                          ? const [Color(0xFF0B3831), Color(0xFF0E2928)]
                          : const [Color(0xFFDCF6EC), Color(0xFFCCEEE4)],
                      ) : null,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(i == selected ? items[i].$2 : items[i].$1,
                        size: 19,
                        color: i == selected ? BlitzStyle.mint :
                          BlitzStyle.muted(context)),
                      const SizedBox(height: 3),
                      Text(items[i].$3, maxLines: 1,
                        style: TextStyle(fontSize: 9,
                          fontWeight: i == selected ? FontWeight.w800 : FontWeight.w500,
                          color: i == selected ? BlitzStyle.mint :
                            BlitzStyle.muted(context))),
                    ]),
                  ),
                )),
            ])),
          ),
        ]),
      ))),
    );
  }
}

// Keeps the SVG asset in the analyzer/widget tree across app themes.
Widget blitzBrandAsset() => SvgPicture.asset('assets/branding/blitz_logo.svg');
