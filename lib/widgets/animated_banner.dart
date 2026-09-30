import 'package:flutter/material.dart';

/// Wraps [child] with the app's shared "this banner just appeared/
/// disappeared" motion — fade + slide-down-from-above, with the occupied
/// space collapsing in step via [SizeTransition] — instead of a banner
/// popping in or vanishing outright. Plays forward when [visible] flips
/// true and reverses when it flips false, so a dismissal or a status change
/// animates out exactly like it animated in.
///
/// The widget is meant to always occupy a slot in the tree — callers should
/// not wrap it in an `if (condition) AnimatedBanner(...)`, since that
/// unmounts it immediately and skips the exit animation entirely. Pass
/// `visible: false` (and, once there's nothing left to show, `child: null`)
/// instead. [child] going `null` while a banner is mid-exit is handled: the
/// last non-null child is cached and kept on screen for the remainder of the
/// exit animation, so a banner's content doesn't have to outlive the data
/// that produced it just to let the animation finish.
///
/// [margin] is applied *inside* the animated transform (not around it), so
/// it collapses together with the content instead of leaving a static gap
/// behind once the banner is gone.
class AnimatedBanner extends StatefulWidget {
  final bool visible;
  final Widget? child;
  final EdgeInsetsGeometry margin;
  final Duration duration;

  const AnimatedBanner({
    super.key,
    required this.visible,
    required this.child,
    this.margin = EdgeInsets.zero,
    this.duration = const Duration(milliseconds: 420),
  });

  @override
  State<AnimatedBanner> createState() => _AnimatedBannerState();
}

class _AnimatedBannerState extends State<AnimatedBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _size;
  late final Animation<Offset> _slide;
  Widget? _lastChild;

  @override
  void initState() {
    super.initState();
    _lastChild = widget.child;
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _size = CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic);
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.08),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    if (widget.visible) {
      // Deferred a frame so the entrance always plays, even when this widget
      // is visible from the moment it first mounts (e.g. reopening a screen
      // where the underlying condition was already true).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.child != null) _lastChild = widget.child;
    if (widget.visible == oldWidget.visible) return;
    if (widget.visible) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final content = widget.child ?? _lastChild;
    if (content == null) return const SizedBox.shrink();
    return SizeTransition(
      sizeFactor: _size,
      child: FadeTransition(
        opacity: _fade,
        child: SlideTransition(
          position: _slide,
          child: Padding(padding: widget.margin, child: content),
        ),
      ),
    );
  }
}
