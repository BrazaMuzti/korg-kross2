import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/kross2_editor_state.dart';

/// Meneruskan overscroll vertikal dari list/tabel internal ke [Scrollable] induk
/// (misal layar utama / [NestedScrollView]) agar panel internal tidak mengunci
/// scroll layar utama di Android Portrait maupun Landscape.
class ParentScrollPropagator extends StatelessWidget {
  final Widget child;
  const ParentScrollPropagator({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return NotificationListener<OverscrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis != Axis.vertical) return false;
        final parentScrollable = Scrollable.maybeOf(context);
        if (parentScrollable == null) return false;
        final pos = parentScrollable.position;
        if (pos.axis != Axis.vertical || !pos.hasPixels) return false;
        final nextPixels = (pos.pixels + notification.overscroll)
            .clamp(pos.minScrollExtent, pos.maxScrollExtent);
        if ((nextPixels - pos.pixels).abs() > 0.1) {
          pos.jumpTo(nextPixels);
        }
        return false;
      },
      child: child,
    );
  }
}

/// Universal Minimize System + History Snapshot (BACK Undo & RESET) pada header kanan.
/// Dirancang padat (compact padding/margin/header) untuk Android Portrait & Landscape.
class CollapsiblePanel extends StatelessWidget {
  final String panelId;
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color accentColor;
  final Widget child;
  final Widget? headerTrailing;
  final String? historyGroupKey;
  final bool defaultCollapsed;
  final EdgeInsetsGeometry contentPadding;

  const CollapsiblePanel({
    super.key,
    required this.panelId,
    required this.title,
    this.subtitle,
    this.icon,
    this.accentColor = const Color(0xFF00E5FF),
    required this.child,
    this.headerTrailing,
    this.historyGroupKey,
    this.defaultCollapsed = false,
    this.contentPadding = const EdgeInsets.all(6),
  });

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();
    final collapsed = editor.isCollapsed(
      panelId,
      defaultCollapsed: defaultCollapsed,
    );
    final isCompactScreen = MediaQuery.sizeOf(context).width < 700;

    return Container(
      margin: EdgeInsets.only(bottom: isCompactScreen ? 4 : 5),
      decoration: BoxDecoration(
        color: const Color(0xFF141923),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: collapsed ? const Color(0xFF222B3D) : const Color(0xFF2B3852),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: () => editor.toggleCollapse(
              panelId,
              defaultCollapsed: defaultCollapsed,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: isCompactScreen ? 6 : 8,
                vertical: isCompactScreen ? 3.5 : 4.5,
              ),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 14, color: accentColor),
                    const SizedBox(width: 5),
                  ],
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: isCompactScreen ? 11.0 : 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.2,
                            height: 1.15,
                          ),
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty)
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 9.5,
                              height: 1.1,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (historyGroupKey != null) ...[
                    _TinyHeaderAction(
                      label: 'BACK',
                      enabled: editor.canUndoGroup(historyGroupKey!),
                      color: const Color(0xFFFFC107),
                      onTap: () => editor.undoGroup(historyGroupKey!),
                    ),
                    const SizedBox(width: 3),
                    _TinyHeaderAction(
                      label: 'RESET',
                      enabled: true,
                      color: const Color(0xFFFF5252),
                      onTap: () => editor.resetGroup(historyGroupKey!),
                    ),
                    const SizedBox(width: 4),
                  ],
                  if (headerTrailing != null) ...[
                    const SizedBox(width: 3),
                    Flexible(
                      flex: 4,
                      fit: FlexFit.loose,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: headerTrailing!,
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B0F17),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      collapsed ? '▼' : '▲',
                      style: TextStyle(
                        color: accentColor,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 160),
            crossFadeState:
                collapsed ? CrossFadeState.showFirst : CrossFadeState.showSecond,
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(padding: contentPadding, child: child),
          ),
        ],
      ),
    );
  }
}

class _TinyHeaderAction extends StatelessWidget {
  final String label;
  final bool enabled;
  final Color color;
  final VoidCallback onTap;

  const _TinyHeaderAction({
    required this.label,
    required this.enabled,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          color: enabled
              ? Color.fromRGBO(color.red, color.green, color.blue, 0.18)
              : const Color(0xFF1A202E),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: enabled ? color : const Color(0xFF283244),
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: enabled ? color : Colors.white30,
            fontSize: 8.5,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}
