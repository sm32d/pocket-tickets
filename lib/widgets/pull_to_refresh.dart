import 'package:material_ui/material_ui.dart';

/// Pull down to refresh, shown with the Expressive [LoadingIndicator]: it
/// fills as the list is pulled, then morphs while refreshing.
class PullToRefresh extends StatefulWidget {
  const PullToRefresh(
      {super.key, required this.onRefresh, required this.child});

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<PullToRefresh> createState() => _PullToRefreshState();
}

class _PullToRefreshState extends State<PullToRefresh> {
  /// Roughly how far a pull has to go before letting go refreshes.
  static const _armed = 100.0;

  /// Pulled distance. Changes every frame, so only the indicator listens.
  final _pull = ValueNotifier<double>(0);
  bool _refreshing = false;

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
        NotificationListener<ScrollNotification>(
          onNotification: _scrolled,
          child: RefreshIndicator.noSpinner(
            onRefresh: widget.onRefresh,
            onStatusChange: _status,
            child: widget.child,
          ),
        ),
        IgnorePointer(
          child: ValueListenableBuilder<double>(
            valueListenable: _pull,
            builder: (context, pull, _) {
              final progress = (pull / _armed).clamp(0.0, 1.0);
              final shown = _refreshing || progress > 0;
              return AnimatedOpacity(
                duration: const Duration(milliseconds: 150),
                opacity: shown ? 1 : 0,
                child: Padding(
                  padding: EdgeInsets.only(
                    top: 8 + (_refreshing ? 40 : progress * 40),
                  ),
                  child: Transform.scale(
                    scale: _refreshing ? 1 : 0.5 + progress * 0.5,
                    child: LoadingIndicator.contained(
                      value: _refreshing ? null : progress,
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
