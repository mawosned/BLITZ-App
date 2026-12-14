import 'package:flutter/material.dart';

import 'brand.dart';

class BluetoothSearchPulse extends StatefulWidget {
  const BluetoothSearchPulse({super.key});

  @override
  State<BluetoothSearchPulse> createState() => _BluetoothSearchPulseState();
}

class _BluetoothSearchPulseState extends State<BluetoothSearchPulse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1850),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 232,
        height: 232,
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, center) => Stack(
            alignment: Alignment.center,
            children: [
              for (var ring = 2; ring >= 0; ring--)
                _ring((_pulse.value + ring / 3) % 1),
              center!,
            ],
          ),
          child: Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(
                colors: [Color(0xFF176A59), Color(0xFF0E302B)],
              ),
              border:
                  Border.all(color: BlitzStyle.mint.withAlpha(145), width: 1.3),
              boxShadow: [
                BoxShadow(
                  color: BlitzStyle.mint.withAlpha(35),
                  blurRadius: 36,
                  spreadRadius: 3,
                ),
              ],
            ),
            child: const Icon(
              Icons.bluetooth_searching,
              size: 54,
              color: BlitzStyle.mint,
            ),
          ),
        ),
      );

  Widget _ring(double phase) => Container(
        width: 112 + 116 * phase,
        height: 112 + 116 * phase,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
              color: BlitzStyle.mint.withAlpha((100 * (1 - phase)).round())),
        ),
      );
}
