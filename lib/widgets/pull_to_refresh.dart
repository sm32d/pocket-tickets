import 'package:material_ui/material_ui.dart';

/// Pull down to refresh, shown with the Expressive [LoadingIndicator]: it
/// fills as the list is pulled, then morphs while refreshing.
class PullToRefresh extends StatefulWidget {
  const PullToRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.refreshing = false,
  });

  /// Shows the indicator as if refreshing, for an update the screen started
  /// itself, such as bringing a remembered ticket up to date.
  final bool refreshing;

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<PullToRefresh> createState() => _PullToRefreshState();
}

class _PullToRefreshState extends State<PullToRefresh> {
  /// Roughly how far a pull has to go before letting go refreshes.
  static const _armed = 100.0;

  /// How far the list moves down to make room for the indicator.
  static const _room = 72.0;

  static const _settle = Duration(milliseconds: 250);

  /// Pulled distance. Changes every frame, so only the indicator listens.
  final _pull = ValueNotifier<double>(0);
  bool _refreshing = false;

  bool get _busy => _refreshing || widget.refreshing;

  @override
  void dispose() {
    _pull.dispose();
    super.dispose();
  }

  bool _scrolled(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical || _refreshing) {
      return false;
    }
    if (n is OverscrollNotification && n.dragDetails != null) {
      _pull.value = (_pull.value - n.overscroll).clamp(0, _armed * 1.5);
    } else if (n is ScrollUpdateNotification && n.metrics.extentBefore > 0) {
      _pull.value = 0;
    } else if (n is ScrollEndNotification) {
      _pull.value = 0;
    }
    return false;
  }

  void _status(RefreshIndicatorStatus? status) {
    final refreshing = status == RefreshIndicatorStatus.refresh ||
        status == RefreshIndicatorStatus.snap;
    if (refreshing != _refreshing) {
      setState(() => _refreshing = refreshing);
    }
    if (status == RefreshIndicatorStatus.done ||
        status == RefreshIndicatorStatus.canceled) {
      _pull.value = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        // The list moves down to make room, so the indicator never sits
        // on top of its text.
        ValueListenableBuilder<double>(
          valueListenable: _pull,
          child: NotificationListener<ScrollNotification>(
            onNotification: _scrolled,
            child: RefreshIndicator.noSpinner(
              onRefresh: widget.onRefresh,
              onStatusChange: _status,
              child: widget.child,
            ),
          ),
          builder: (context, pull, child) {
            final dragging = !_busy && pull > 0;
            final drop =
                _busy ? _room : (pull / _armed).clamp(0.0, 1.0) * _room;
            return TweenAnimationBuilder<double>(
              tween: Tween(end: drop),
              duration: dragging ? Duration.zero : _settle,
              curve: Curves.easeOutCubic,
              builder: (context, drop, child) =>
                  Transform.translate(offset: Offset(0, drop), child: child),
              child: child,
            );
          },
        ),
        IgnorePointer(
          child: ValueListenableBuilder<double>(
            valueListenable: _pull,
            builder: (context, pull, _) {
              final progress = (pull / _armed).clamp(0.0, 1.0);
              return AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: _busy || progress > 0 ? 1 : 0,
                child: Padding(
                  // Below the status bar and camera cut-out, where the
                  // screen has no app bar of its own.
                  padding: EdgeInsets.only(
                    top: 8 + MediaQuery.paddingOf(context).top,
                  ),
                  child: Transform.scale(
                    scale: _busy ? 1 : 0.5 + progress * 0.5,
                    child: LoadingIndicator.contained(
                      value: _busy ? null : progress,
                      semanticsLabel: 'Refreshing',
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
