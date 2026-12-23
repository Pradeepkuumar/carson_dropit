import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

/// Reusable horizontal swipe pager that sizes tightly to the currently visible
/// child (avoiding fixed-height PageView gaps inside bottom sheets) while
/// delivering smooth, finger-following slide + subtle fade/scale transitions.
class IncomingOrderSwipePager extends StatefulWidget {
  const IncomingOrderSwipePager({
    required this.itemCount,
    required this.currentIndex,
    required this.itemKeyBuilder,
    required this.itemBuilder,
    required this.onIndexChanged,
    this.onTransitionChanged,
    this.animationDuration = const Duration(milliseconds: 260),
    super.key,
  });

  final int itemCount;
  final int currentIndex;
  final String Function(int index) itemKeyBuilder;
  final Widget Function(BuildContext context, int index) itemBuilder;
  final ValueChanged<int> onIndexChanged;
  final ValueChanged<bool>? onTransitionChanged;
  final Duration animationDuration;

  @override
  State<IncomingOrderSwipePager> createState() =>
      _IncomingOrderSwipePagerState();
}

class _IncomingOrderSwipePagerState extends State<IncomingOrderSwipePager>
    with SingleTickerProviderStateMixin {
  static const double _swipeDistanceThreshold = 0.20;
  static const double _swipeVelocityThreshold = 300.0;
  static const double _edgeResistance = 0.25;
  static const double _scaleDrop = 0.08;
  static const double _opacityDrop = 0.25;
  static const double _maxYRotation = 50 * math.pi / 180;
  static const double _perspective = 0.0012;

  late final AnimationController _settleController;
  Animation<double>? _settleAnimation;

  double _viewportWidth = 0;
  double _dragOffset = 0;
  double _settleStartOffset = 0;
  double _settleEndOffset = 0;
  int? _incomingIndex;
  int? _pendingCommitIndex;
  int _slideDirection = 0; // 1 = next (slide left), -1 = prev (slide right)
  bool _isDragging = false;
  bool _isSettling = false;
  bool _transitionReported = false;
  bool _committingFromSwipe = false;

  // Used to smoothly animate the next card in when the active item is removed
  // (accepted, rejected, or closed).
  String? _lastActiveKey;
  Widget? _exitingWidget;
  int _removalDirection = 1;
  bool _isRemovalTransition = false;

  int get _safeCurrentIndex => widget.itemCount <= 0
      ? 0
      : widget.currentIndex.clamp(0, widget.itemCount - 1);

  @override
  void initState() {
    super.initState();
    _settleController =
        AnimationController(vsync: this, duration: widget.animationDuration)
          ..addListener(_handleSettleTick)
          ..addStatusListener(_handleSettleStatus);
    if (widget.itemCount > 0) {
      _lastActiveKey = widget.itemKeyBuilder(_safeCurrentIndex);
    }
  }

  @override
  void didUpdateWidget(covariant IncomingOrderSwipePager oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.itemCount <= 0) {
      _resetGestureState();
      _lastActiveKey = null;
      _exitingWidget = null;
      _isRemovalTransition = false;
      return;
    }

    final newIndex = _safeCurrentIndex;
    final newKey = widget.itemKeyBuilder(newIndex);
    final oldKey = _lastActiveKey;

    if (_committingFromSwipe) {
      _committingFromSwipe = false;
      _lastActiveKey = newKey;
      return;
    }

    // If the active item changed externally (e.g. accepted/rejected/closed),
    // animate the new item in smoothly instead of jumping.
    if (oldKey != null && oldKey != newKey) {
      final oldIndex = oldWidget.itemCount <= 0
          ? 0
          : oldWidget.currentIndex.clamp(0, oldWidget.itemCount - 1);
      _removalDirection = newIndex >= oldIndex ? 1 : -1;
      _exitingWidget = oldIndex < oldWidget.itemCount
          ? KeyedSubtree(
              key: ValueKey('exiting-$oldKey'),
              child: oldWidget.itemBuilder(context, oldIndex),
            )
          : null;
      _resetGestureState(notify: false);
      _lastActiveKey = newKey;
      if (_exitingWidget != null && _viewportWidth > 0) {
        _startRemovalTransition();
      } else {
        _exitingWidget = null;
        _isRemovalTransition = false;
        _notifyTransition(false);
      }
      return;
    }

    _lastActiveKey = newKey;

    // If items were added/removed while dragging, keep the incoming index in
    // bounds without interrupting the gesture.
    if (_incomingIndex != null) {
      if (_incomingIndex! < 0 || _incomingIndex! >= widget.itemCount) {
        _incomingIndex = null;
        _slideDirection = 0;
        _pendingCommitIndex = null;
      } else if (_incomingIndex == newIndex) {
        _incomingIndex = null;
        _slideDirection = 0;
        _pendingCommitIndex = null;
      }
    }
  }

  @override
  void dispose() {
    _settleController
      ..removeListener(_handleSettleTick)
      ..removeStatusListener(_handleSettleStatus)
      ..dispose();
    super.dispose();
  }

  void _notifyTransition(bool active) {
    if (_transitionReported == active) return;
    _transitionReported = active;
    final callback = widget.onTransitionChanged;
    if (callback == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) callback(active);
    });
  }

  void _resetGestureState({bool notify = true}) {
    _settleController.stop();
    _settleAnimation = null;
    _dragOffset = 0;
    _settleStartOffset = 0;
    _settleEndOffset = 0;
    _incomingIndex = null;
    _pendingCommitIndex = null;
    _slideDirection = 0;
    _isDragging = false;
    _isSettling = false;
    if (notify) {
      _notifyTransition(false);
    }
  }

  void _startRemovalTransition() {
    _isRemovalTransition = true;
    _isSettling = true;
    _slideDirection = _removalDirection;
    _settleStartOffset = 0;
    _settleEndOffset = -_removalDirection * _viewportWidth;
    _dragOffset = 0;
    _notifyTransition(true);
    _settleAnimation = CurvedAnimation(
      parent: _settleController,
      curve: Curves.easeOutCubic,
    );
    _settleController.forward(from: 0);
  }

  void _handleDragStart(DragStartDetails details) {
    if (widget.itemCount <= 1 || _isSettling || _isRemovalTransition) return;
    _isDragging = true;
    _notifyTransition(true);
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    if (!_isDragging || _isSettling || _isRemovalTransition) return;
    final delta = details.primaryDelta ?? 0;
    if (delta == 0) return;

    final current = _safeCurrentIndex;
    final nextOffset = _dragOffset + delta;

    final draggingToNext = nextOffset < 0;
    final draggingToPrev = nextOffset > 0;
    final canGoNext = current < widget.itemCount - 1;
    final canGoPrev = current > 0;

    setState(() {
      if ((draggingToNext && !canGoNext) || (draggingToPrev && !canGoPrev)) {
        _dragOffset += delta * _edgeResistance;
        _incomingIndex = null;
        _slideDirection = 0;
      } else {
        _dragOffset = _viewportWidth > 0
            ? nextOffset.clamp(-_viewportWidth, _viewportWidth)
            : nextOffset;
        if (draggingToNext) {
          _slideDirection = 1;
          _incomingIndex = current + 1;
        } else if (draggingToPrev) {
          _slideDirection = -1;
          _incomingIndex = current - 1;
        } else {
          _slideDirection = 0;
          _incomingIndex = null;
        }
      }
    });
  }

  void _handleDragEnd(DragEndDetails details) {
    if (!_isDragging) return;
    _isDragging = false;

    final width = _viewportWidth;
    final current = _safeCurrentIndex;
    if (width <= 0 || _incomingIndex == null) {
      _animateTo(endOffset: 0, commitIndex: null);
      return;
    }

    final velocity = details.primaryVelocity ?? 0;
    final progress = (_dragOffset.abs() / width).clamp(0.0, 1.0);
    final movingToNext = _slideDirection == 1 && current < widget.itemCount - 1;
    final movingToPrev = _slideDirection == -1 && current > 0;

    final shouldCommitNext =
        movingToNext &&
        (progress > _swipeDistanceThreshold ||
            velocity < -_swipeVelocityThreshold);
    final shouldCommitPrev =
        movingToPrev &&
        (progress > _swipeDistanceThreshold ||
            velocity > _swipeVelocityThreshold);

    if (shouldCommitNext) {
      _animateTo(endOffset: -width, commitIndex: current + 1);
    } else if (shouldCommitPrev) {
      _animateTo(endOffset: width, commitIndex: current - 1);
    } else {
      _animateTo(endOffset: 0, commitIndex: null);
    }
  }

  void _handleDragCancel() {
    if (!_isDragging) return;
    _isDragging = false;
    _animateTo(endOffset: 0, commitIndex: null);
  }

  void _animateTo({required double endOffset, required int? commitIndex}) {
    _isSettling = true;
    _settleStartOffset = _dragOffset;
    _settleEndOffset = endOffset;
    _pendingCommitIndex = commitIndex;
    _notifyTransition(true);
    _settleAnimation = CurvedAnimation(
      parent: _settleController,
      curve: Curves.easeOutCubic,
    );
    _settleController.forward(from: 0);
  }

  void _handleSettleTick() {
    final animation = _settleAnimation;
    if (animation == null) return;
    setState(() {
      _dragOffset =
          lerpDouble(_settleStartOffset, _settleEndOffset, animation.value) ??
          _settleEndOffset;
    });
  }

  void _handleSettleStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;

    if (_isRemovalTransition) {
      setState(() {
        _isRemovalTransition = false;
        _exitingWidget = null;
        _dragOffset = 0;
        _slideDirection = 0;
        _isSettling = false;
      });
      _notifyTransition(false);
      return;
    }

    final commitIndex = _pendingCommitIndex;
    setState(() {
      _dragOffset = 0;
      _incomingIndex = null;
      _pendingCommitIndex = null;
      _slideDirection = 0;
      _isSettling = false;
    });
    _notifyTransition(false);

    if (commitIndex != null &&
        commitIndex >= 0 &&
        commitIndex < widget.itemCount &&
        commitIndex != _safeCurrentIndex) {
      _committingFromSwipe = true;
      widget.onIndexChanged(commitIndex);
    }
  }

  Widget _transformCard({
    required Widget child,
    required double dx,
    required double progress,
  }) {
    final clamped = progress.clamp(0.0, 1.0);
    final scale = 1.0 - (_scaleDrop * clamped);
    final opacity = 1.0 - (_opacityDrop * clamped);
    final rotationDirection = dx.isNegative ? 1.0 : -1.0;
    final transform = Matrix4.identity()
      ..setEntry(3, 2, _perspective)
      ..rotateY(rotationDirection * _maxYRotation * clamped);

    return Transform.translate(
      offset: Offset(dx, 0),
      child: Transform(
        alignment: Alignment.center,
        transform: transform,
        child: Transform.scale(
          scale: scale,
          child: Opacity(
            opacity: opacity,
            child: RepaintBoundary(child: child),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.itemCount <= 0) {
      return const SizedBox.shrink();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        _viewportWidth = constraints.maxWidth;
        final currentIndex = _safeCurrentIndex;
        final currentKey = widget.itemKeyBuilder(currentIndex);
        final currentChild = KeyedSubtree(
          key: ValueKey('order-page-$currentKey'),
          child: widget.itemBuilder(context, currentIndex),
        );

        final width = _viewportWidth > 0 ? _viewportWidth : 1.0;
        final progress = (_dragOffset.abs() / width).clamp(0.0, 1.0);

        Widget content;
        if (_isRemovalTransition && _exitingWidget != null) {
          final incomingDx = (_removalDirection * width) + _dragOffset;
          content = ClipRect(
            child: Stack(
              children: [
                _transformCard(
                  child: currentChild,
                  dx: incomingDx,
                  progress: 1.0 - progress,
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: _transformCard(
                      child: _exitingWidget!,
                      dx: _dragOffset,
                      progress: progress,
                    ),
                  ),
                ),
              ],
            ),
          );
        } else {
          final incomingIdx = _incomingIndex;
          final hasIncoming =
              incomingIdx != null &&
              incomingIdx >= 0 &&
              incomingIdx < widget.itemCount &&
              _slideDirection != 0;

          if (!hasIncoming && _dragOffset == 0) {
            content = RepaintBoundary(child: currentChild);
          } else {
            content = ClipRect(
              child: Stack(
                children: [
                  _transformCard(
                    child: currentChild,
                    dx: _dragOffset,
                    progress: progress,
                  ),
                  if (hasIncoming)
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: _transformCard(
                          child: KeyedSubtree(
                            key: ValueKey(
                              'order-page-${widget.itemKeyBuilder(incomingIdx)}',
                            ),
                            child: widget.itemBuilder(context, incomingIdx),
                          ),
                          dx: (_slideDirection * width) + _dragOffset,
                          progress: 1.0 - progress,
                        ),
                      ),
                    ),
                ],
              ),
            );
          }
        }

        final isInteractive = widget.itemCount > 1;
        return AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: isInteractive
              ? GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragStart: _handleDragStart,
                  onHorizontalDragUpdate: _handleDragUpdate,
                  onHorizontalDragEnd: _handleDragEnd,
                  onHorizontalDragCancel: _handleDragCancel,
                  child: IgnorePointer(
                    ignoring: _isDragging || _isSettling,
                    child: content,
                  ),
                )
              : content,
        );
      },
    );
  }
}
