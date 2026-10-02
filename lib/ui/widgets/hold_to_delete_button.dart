import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

class HoldToDeleteButton extends StatefulWidget {
  final Duration duration;
  final VoidCallback onConfirmed;
  final String label;

  const HoldToDeleteButton({
    super.key,
    this.duration = const Duration(seconds: 3),
    required this.onConfirmed,
    this.label = 'Hold to delete',
  });

  @override
  State<HoldToDeleteButton> createState() => _HoldToDeleteButtonState();
}

class _HoldToDeleteButtonState extends State<HoldToDeleteButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);

    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_completed) {
        _completed = true;
        HapticFeedback.heavyImpact();
        widget.onConfirmed();
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_completed) return;
    HapticFeedback.lightImpact();
    _controller.forward();
  }

  void _onPointerUp(PointerUpEvent event) {
    _stopHolding();
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _stopHolding();
  }

  void _stopHolding() {
    if (_completed) return;
    _controller.reverse();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      key: const Key('hold-to-delete-gesture'),
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onPointerDown,
      onPointerUp: _onPointerUp,
      onPointerCancel: _onPointerCancel,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final progress = _controller.value;

          return Container(
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.dangerBg,
              borderRadius: BorderRadius.circular(36),
              border: Border.all(
                color: AppColors.dangerRed,
                width: 1.5,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(34),
              child: Stack(
                children: [
                  // Base background label (red text on dark red background)
                  Center(
                    child: Text(
                      widget.label.toUpperCase(),
                      style: AppTypography.display(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.dangerRed,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),

                  // Progress fill bar (fills left to right with danger red)
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: progress,
                    child: Container(
                      color: AppColors.dangerRed,
                      alignment: Alignment.center,
                      child: ClipRect(
                        child: OverflowBox(
                          maxWidth: 400,
                          child: Center(
                            child: Text(
                              widget.label.toUpperCase(),
                              style: AppTypography.display(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textDark,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
