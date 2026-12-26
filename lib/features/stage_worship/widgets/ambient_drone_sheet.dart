import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/audio/ambient_drone_engine.dart';
import '../../../ui/widgets/double_tap_reset_wrapper.dart';

/// Bottom Sheet pemutar Ambient Worship Drone Pad (12 kunci nada C..B) dengan fade-in/out halus.
class AmbientDroneSheet extends StatelessWidget {
  const AmbientDroneSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final drone = context.watch<AmbientDroneEngine>();

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 22),
      decoration: const BoxDecoration(
        color: Color(0xFF111622),
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.waves, color: Color(0xFF00E5FF)),
              const SizedBox(width: 8),
              const Text(
                'Ambient Worship Drone Pad',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              if (drone.isPlaying)
                FilledButton.tonalIcon(
                  onPressed: () => drone.stopWithFade(),
                  icon: const Icon(Icons.stop, size: 18),
                  label: const Text('FADE OUT'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFF3D57),
                    foregroundColor: Colors.white,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: AmbientDroneEngine.keys.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 6,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
              childAspectRatio: 1.35,
            ),
            itemBuilder: (context, index) {
              final keyName = AmbientDroneEngine.keys[index];
              final isSelected = drone.activeKey == keyName;
              return Material(
                color: isSelected
                    ? const Color(0xFF00E5FF)
                    : const Color(0xFF1B2335),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => drone.toggleKey(keyName),
                  child: Center(
                    child: Text(
                      keyName,
                      style: TextStyle(
                        color: isSelected ? Colors.black : Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const SizedBox(
                width: 72,
                child: Text('Volume', style: TextStyle(color: Colors.white70)),
              ),
              Expanded(
                child: DoubleTapResetWrapper(
                  tooltip: 'Double-klik untuk reset Volume (50%)',
                  onReset: () => drone.setVolume(0.5),
                  child: Slider(
                    value: drone.volume,
                    activeColor: const Color(0xFF00E5FF),
                    onChanged: drone.setVolume,
                  ),
                ),
              ),
              Text(
                '${(drone.volume * 100).round()}%',
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ),
          Row(
            children: [
              const SizedBox(
                width: 72,
                child: Text('Shimmer', style: TextStyle(color: Colors.white70)),
              ),
              Expanded(
                child: DoubleTapResetWrapper(
                  tooltip: 'Double-klik untuk reset Shimmer (40%)',
                  onReset: () => drone.setShimmer(0.4),
                  child: Slider(
                    value: drone.shimmer,
                    activeColor: const Color(0xFF7C4DFF),
                    onChanged: drone.setShimmer,
                  ),
                ),
              ),
              Text(
                '${(drone.shimmer * 100).round()}%',
                style: const TextStyle(color: Colors.white),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
