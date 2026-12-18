import 'dart:math';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../services/jira_api_service.dart';
import '../widgets/onboarding_stage.dart';
import '../widgets/screen_reveal.dart';
import 'sign_in_page.dart';

/// Introduction and sign-in. One ticket, the one from the app icon, travels
/// through three pages: it drops into the pocket, opens into a card whose
/// status can be tapped, then joins a page of search results. The last step
/// is the sign-in form. With no [service] it is a replay of the three pages.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    this.service,
    this.onConnected,
    this.onSample,
    this.onDone,
    this.onReachedSignIn,
    this.onCancel,
    this.onLeaveFrom,
    this.startAtSignIn = false,
  });

  final JiraApiService? service;
  final VoidCallback? onConnected;
  final VoidCallback? onSample;

  /// Closes a replay.
  final VoidCallback? onDone;

  /// The pages have been got past.
  final VoidCallback? onReachedSignIn;

  /// Goes back to the app, when sign-in was opened from inside it.
  final VoidCallback? onCancel;

  /// Told where the pressed button is, just before leaving, so the next
  /// screen can grow out of it.
  final ValueChanged<Rect>? onLeaveFrom;

  /// For someone who has seen the pages already.
  final bool startAtSignIn;

  bool get replay => service == null;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with TickerProviderStateMixin {
  static const _pages = [
    (
      'Your tickets, in your pocket',
      'A third-party app to keep up with Jira Cloud from your phone.',
    ),
    (
      'Move work along',
      'Tap the status on the ticket. In the app, closing one asks first.',
    ),
    (
      'Find any ticket',
      'Search by key, words or label, or write JQL.',
    ),
  ];

  late var _controller = PageController()..addListener(_scrolled);
  late bool _signIn = widget.startAtSignIn;
  Rect? _grewFrom;
  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2700),
  );
  late final _typing = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  int _page = 0;
  int _status = 0;
  bool _started = false;

  bool get _still => MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _still ? _intro.value = 1 : _intro.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    _intro.dispose();
    _pulse.dispose();
    _typing.dispose();
    super.dispose();
  }

  void _arrived(int page) {
    setState(() => _page = page);
    // A few rings round the status, until it is tapped.
    page == 1 && _status == 0 && !_still
        ? _pulse.forward(from: 0)
        : _pulse.reset();
    // Not from the start, as a swipe can waver across the halfway point.
    if (page == 2) _still ? _typing.value = 1 : _typing.forward();
  }

  /// The search is cleared only once its page is out of sight.
  void _scrolled() {
    if (_position <= 1) _typing.reset();
  }

  void _go(int page) {
    if (_still) {
      _controller.jumpToPage(page);
    } else {
      _controller.animateToPage(
        page,
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeInOutCubicEmphasized,
      );
    }
  }

  static Rect _rectOf(BuildContext context) {
    final box = context.findRenderObject()! as RenderBox;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  /// Skip, or the last page's main button.
  void _finish(BuildContext button) {
    if (widget.replay) {
      widget.onDone?.call();
      return;
    }
    _grewFrom = _rectOf(button);
    widget.onReachedSignIn?.call();
    setState(() => _signIn = true);
  }

  void _sample(Rect button) {
    widget.onLeaveFrom?.call(button);
    widget.onSample?.call();
  }

  void _backToPages() {
    // Not seen on this visit, so the ticket drops in again.
    if (widget.startAtSignIn && !_still) _intro.forward(from: 0);
    // A fresh controller, so the pages return where they were left.
    final used = _controller;
    WidgetsBinding.instance.addPostFrameCallback((_) => used.dispose());
    _controller = PageController(initialPage: _page, keepPage: false)
      ..addListener(_scrolled);
    setState(() => _signIn = false);
  }

  Rect? _takeOrigin() {
    final origin = _grewFrom;
    _grewFrom = null;
    return origin;
  }

  void _move() {
    final next = (_status + 1) % 3;
    next == 2 ? HapticFeedback.mediumImpact() : HapticFeedback.selectionClick();
    _pulse.reset();
    setState(() => _status = next);
  }

  /// How far the pages have been scrolled, from 0 to 2.
  double get _position {
    final page = _controller.hasClients && _controller.position.haveDimensions
        ? _controller.page!
        : _page.toDouble();
    // Without animations, pages cut rather than morph.
    return _still ? page.roundToDouble() : page;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cancel = widget.onCancel;
    // Back from sign-in goes to the app it was opened from; signed out, to
    // the pages.
    final back = cancel ?? _backToPages;
    return PopScope(
      // Back steps back through the pages before it leaves.
      canPop: !_signIn && _page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _signIn ? back() : _go(_page - 1);
      },
      child: ScreenReveal(
        takeOrigin: _takeOrigin,
        child: _signIn
            ? SignInPage(
                service: widget.service!,
                onBack: back,
                onSample: cancel == null ? _sample : null,
                onConnected: (button) {
                  widget.onLeaveFrom?.call(button);
                  widget.onConnected?.call();
                },
              )
            : KeyedSubtree(
                key: const ValueKey('pages'),
                child: _tour(theme),
              ),
      ),
    );
  }

  Widget _tour(ThemeData theme) {
    final last = _page == _pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 12, 0),
                child: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => _finish(context),
                    child: Text(widget.replay ? 'Close' : 'Skip'),
                  ),
                ),
              ),
            ),
            Expanded(child: _story(theme)),
            _dots(theme.colorScheme),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
              child: _actions(last),
            ),
          ],
        ),
      ),
    );
  }

  /// The words swipe underneath; the picture above follows the swipe.
  Widget _story(ThemeData theme) {
    return Stack(
      children: [
        PageView.builder(
          controller: _controller,
          onPageChanged: _arrived,
          itemCount: _pages.length,
          itemBuilder: (context, index) => Column(
            children: [
              const Spacer(flex: 13),
              Expanded(
                flex: 7,
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    final away = (_position - index).clamp(-1.0, 1.0);
                    return Opacity(
                      opacity: 1 - away.abs(),
                      // The words trail the swipe a little.
                      child: Transform.translate(
                        offset: Offset(-48 * away, 0),
                        child: child,
                      ),
                    );
                  },
                  // Slid and faded without being redrawn.
                  child: RepaintBoundary(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(
                        children: [
                          Text(
                            _pages[index].$1,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.headlineMedium,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _pages[index].$2,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.topCenter,
          child: FractionallySizedBox(
            heightFactor: 0.65,
            widthFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              // The picture's animations repaint it alone.
              child: RepaintBoundary(
                child: FittedBox(
                  child: AnimatedBuilder(
                    animation: Listenable.merge(
                      [_controller, _intro, _pulse, _typing],
                    ),
                    builder: (context, _) => OnboardingStage(
                      position: _position,
                      intro: _intro.value,
                      pulse: _pulse.value,
                      typing: _typing.value,
                      status: _status,
                      onMove: _move,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The current page's dot stretches into a bar as it arrives.
  Widget _dots(ColorScheme scheme) {
    return Semantics(
      label: 'Page ${_page + 1} of ${_pages.length}',
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < _pages.length; i++)
              Builder(
                builder: (context) {
                  final near = max(0.0, 1 - (_position - i).abs());
                  return Container(
                    width: lerpDouble(8, 28, near),
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      color: Color.lerp(
                        scheme.outlineVariant,
                        scheme.primary,
                        near,
                      ),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _actions(bool last) {
    final String label;
    if (!last) {
      label = 'Next';
    } else {
      label = widget.replay ? 'Done' : 'Connect to Jira';
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Builder(
          builder: (context) => FilledButton(
            onPressed: last ? () => _finish(context) : () => _go(_page + 1),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Text(label, key: ValueKey(label)),
            ),
          ),
        ),
        const SizedBox(height: 4),
        // Keeps its room, so the main button does not jump.
        Visibility(
          visible: last && !widget.replay,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => _sample(_rectOf(context)),
              child: const Text('Try sample tickets'),
            ),
          ),
        ),
      ],
    );
  }
}
