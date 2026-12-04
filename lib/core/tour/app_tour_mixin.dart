import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tutorial_coach_mark/tutorial_coach_mark.dart';
import '../di/injection.dart';
import '../services/app_tour_service.dart';
import '../theme/app_colors.dart';
import 'app_tour_controller.dart';
import 'app_tour_step.dart';
import 'app_tour_tooltip.dart';

/// Drop this mixin on any `State` to get a one-line, run-once walkthrough
/// for that screen.
///
/// ```dart
/// class _HomeScreenState extends State<HomeScreen> with AppTourMixin {
///   final _shopKey = GlobalKey();
///
///   @override
///   void initState() {
///     super.initState();
///     startTourOnce(
///       tourId: 'home_screen_tour',
///       steps: () => [
///         AppTourStep(
///           targetKey: _shopKey,
///           title: 'تسوق من هنا',
///           description: 'اضغط هنا للتسوق من أكثر من متجر في نفس الطلب.',
///         ),
///       ],
///     );
///   }
///   // ...wrap the target widget with `key: _shopKey`.
/// }
/// ```
///
/// [steps] is a factory (not a plain list) because the widgets carrying the
/// [GlobalKey]s haven't necessarily been laid out — or even exist — at
/// `initState` time; deferring construction to the post-frame callback,
/// right before the tour is shown, keeps that safe.
mixin AppTourMixin<T extends StatefulWidget> on State<T> {
  AppTourService get _tourService => getIt<AppTourService>();

  TutorialCoachMark? _activeTour;
  final tourController = AppTourController();

  /// True while a delayed first-time tour is preparing its overlay.
  final tourPreparing = ValueNotifier<bool>(false);
  AppTourRegistry? _tourRegistry;
  String? _tourId;
  List<AppTourStep> Function()? _steps;
  Future<void> Function()? _prepare;
  Duration _startDelay = Duration.zero;
  bool _available = true;
  bool _pending = false;
  bool _publishing = false;
  bool _replaying = false;
  bool? _blockedReplay;
  int _request = 0;
  Timer? _delayTimer;
  Completer<void>? _delayCompleter;

  /// Whether this screen is the frontmost route right now. A screen kept
  /// alive underneath another one (e.g. the cart screen still mounted while
  /// the item-entry screen is pushed on top of it, listening for cart
  /// updates) can rebuild and try to start its tour while it's not actually
  /// visible — the overlay would then paint on top of whatever screen the
  /// user is really looking at. Guards every tour start against that.
  bool get _isRouteCurrent =>
      mounted &&
      !AppTourBlocker.isBlocking(context) &&
      (ModalRoute.of(context)?.isCurrent ?? true) &&
      TickerMode.valuesOf(context).enabled &&
      (AppTourScope.maybeOf(context)?.isCurrent() ?? true);

  void _publishReplay() {
    if (!mounted || _publishing) return;
    _publishing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _publishing = false;
      if (!mounted) return;
      if (_blockedReplay case final replay?
          when _available && _isRouteCurrent) {
        _blockedReplay = null;
        _scheduleTour(replay: replay);
      }
      tourController.update(
        replay:
            _tourId != null &&
                _available &&
                _isRouteCurrent &&
                !_pending &&
                _activeTour == null
            ? replayTour
            : null,
        cancel: stopActiveTour,
      );
      _tourRegistry ??= AppTourScope.maybeOf(context)?.registry;
      if (_tourId != null) _tourRegistry?.register(_tourId!, tourController);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Safe to call from a data builder; header notifications happen after layout.
  void setTourAvailable(bool available) {
    if (_available == available) return;
    _available = available;
    if (!available && (_pending || _activeTour != null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_available) stopActiveTour();
      });
    }
    _publishReplay();
  }

  /// Schedules [tourId]'s tour to show after the first frame, but only if
  /// it hasn't already been completed on this device. Marks it completed
  /// as soon as it finishes or is skipped, so it never shows again.
  ///
  /// [startDelay] adds extra wait *before* anything is measured, on top of
  /// the route-transition wait — for a screen with content that shifts
  /// layout after an async load the transition can't account for (e.g. an
  /// ads carousel above the tour's target: it arrives after the network
  /// call resolves, and once it does, everything below it moves down —
  /// measuring before that settles points the spotlight at where the
  /// target *used to* be).
  void startTourOnce({
    required String tourId,
    required List<AppTourStep> Function() steps,
    Duration startDelay = Duration.zero,
    Future<void> Function()? prepare,
  }) {
    _tourId = tourId;
    _steps = steps;
    _startDelay = startDelay;
    _prepare = prepare;
    _publishReplay();
    if (_tourService.isCompleted(tourId)) return;
    _scheduleTour(replay: false);
  }

  /// Reuses this screen's current steps without resetting any completion flags.
  void replayTour() => _scheduleTour(replay: true);

  void _scheduleTour({required bool replay}) {
    if (!mounted ||
        !_available ||
        _tourId == null ||
        _pending ||
        _activeTour != null) {
      return;
    }
    _pending = true;
    _replaying = replay;
    tourPreparing.value = !replay && _startDelay > Duration.zero;
    final request = ++_request;
    _publishReplay();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (mounted &&
            request == _request &&
            AppTourBlocker.isBlocking(context)) {
          _blockedReplay = replay;
          return;
        }
        if (!_canContinue(request)) return;
        await _waitForRouteTransition();
        if (!_canContinue(request)) return;
        if (!replay && _startDelay > Duration.zero) {
          final delay = Completer<void>();
          _delayCompleter = delay;
          _delayTimer = Timer(_startDelay, delay.complete);
          await delay.future;
          _delayCompleter = null;
          _delayTimer = null;
        }
        if (!_canContinue(request)) return;
        if (!replay && _tourService.isCompleted(_tourId!)) return;
        FocusManager.instance.primaryFocus?.unfocus();
        await _prepare?.call();
        if (!_canContinue(request)) return;
        await _showTour(tourId: _tourId!, steps: _steps!(), request: request);
      } finally {
        if (request == _request) {
          _pending = false;
          tourPreparing.value = false;
          _publishReplay();
        }
      }
    });
  }

  bool _canContinue(int request) =>
      mounted && request == _request && _available && _isRouteCurrent;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if ((_pending || _activeTour != null) && !_isRouteCurrent) {
      final replay = AppTourBlocker.isBlocking(context) ? _replaying : null;
      stopActiveTour();
      _blockedReplay = replay;
    }
    _publishReplay();
  }

  /// Waits for this screen's enter transition (the push/pop animation) to
  /// finish before the tour measures anything. Without this, the first
  /// target gets measured mid-transition — while it's still sliding/fading
  /// in, at the wrong position and size — which is why only the *first*
  /// card of every tour used to render clipped/misplaced: by the time the
  /// user reaches later steps, the transition is long done, so it's always
  /// just the opening one that catches it. A short timeout guards against
  /// screens with no route animation (or a route that never reports
  /// "completed", e.g. mid-navigation-stack replacements).
  Future<void> _waitForRouteTransition() async {
    final animation = ModalRoute.of(context)?.animation;
    if (animation == null || animation.isCompleted) return;
    final completer = Completer<void>();
    void listener(AnimationStatus status) {
      if (status == AnimationStatus.completed && !completer.isCompleted) {
        completer.complete();
      }
    }

    animation.addStatusListener(listener);
    await completer.future.timeout(
      const Duration(milliseconds: 800),
      onTimeout: () {},
    );
    animation.removeStatusListener(listener);
  }

  /// A target taller than this fraction of the screen can't be centered
  /// with room to spare on both sides — centering it would leave only
  /// ~half its own height as clearance on either side, which usually isn't
  /// enough for the tooltip card and lets it run off the top or bottom of
  /// the screen.
  static const _tallTargetThreshold = 0.5;

  bool _isTallTarget(GlobalKey key) {
    final renderObject = key.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return false;
    final screenHeight = MediaQuery.of(context).size.height;
    return renderObject.size.height > screenHeight * _tallTargetThreshold;
  }

  /// The global rect of this screen's own content box.
  ///
  /// For a screen hosted inside the customer tab shell this is exactly the
  /// area the shell allocated to it — i.e. already excluding the app bar
  /// above and the bottom navigation bar below, measured on whatever device
  /// is running rather than guessed from constants. That's what keeps the
  /// tooltip off the nav bar for targets that aren't inside a scrollable
  /// (the history screen's filter chips, for instance).
  Rect? findScreenContentRect() {
    if (!mounted) return null;
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    return renderObject.localToGlobal(Offset.zero) & renderObject.size;
  }

  /// Scrolls [key]'s widget into view (inside any ancestor `Scrollable`s) so
  /// it's fully on-screen and measured accurately before the tour highlights
  /// it — `tutorial_coach_mark` only ever reads the target's *current*
  /// position, it never scrolls or re-measures on its own.
  ///
  /// Biased toward the *top* of the viewport (`alignment: 0.15`) rather
  /// than centered: a target sitting near the end of a screen's content
  /// (e.g. the last card before a couple of buttons) has more room above
  /// it than below when centered, so AppTourTooltip's own "pick the roomier
  /// side" logic puts the card above — covering whatever's between the top
  /// of the screen and the target. Biasing the scroll near-top instead
  /// means there's almost always more free space *below* the target, so
  /// "below" wins consistently and the card never has to climb back over
  /// content the user is meant to actually read. A genuinely tall target
  /// (see [_isTallTarget]) still scrolls fully to the top (`0.0`) so the
  /// entire remaining screen is free for its tooltip.
  bool _hasRenderableTarget(GlobalKey key) {
    final targetContext = key.currentContext;
    if (targetContext == null || !targetContext.mounted) return false;
    final box = targetContext.findRenderObject();
    return box is RenderBox && box.attached && box.hasSize && !box.size.isEmpty;
  }

  Future<bool> _ensureVisible(GlobalKey key, int request) async {
    if (!_canContinue(request)) return false;
    final targetContext = key.currentContext;
    if (targetContext == null || !targetContext.mounted) return false;
    await Scrollable.ensureVisible(
      targetContext,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      alignment: _isTallTarget(key) ? 0.0 : 0.15,
    );
    // Let the post-scroll frame settle so the render box reports its final
    // (not mid-animation) position.
    await Future<void>.delayed(const Duration(milliseconds: 16));
    if (!_canContinue(request)) return false;
    return _hasRenderableTarget(key);
  }

  Future<void> _showTour({
    required String tourId,
    required List<AppTourStep> steps,
    required int request,
    bool waitForLayout = true,
  }) async {
    if (steps.isEmpty) return;
    if (!_canContinue(request)) return;

    if (waitForLayout) {
      // Let any mount-time layout animations settle before measuring anything
      // — e.g. an `AnimatedSize` wrapping a conditionally-shown field block
      // is still growing to its final height right after the route
      // transition finishes, and measuring mid-animation bakes in a
      // spotlight that's shorter than the widget's real, settled size.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      if (!_canContinue(request)) return;
    }

    // Automatically ignore steps whose target widgets are not currently
    // mounted or have zero size (e.g. empty offers/recent-orders sections),
    // so step counters and navigation only include visible items.
    final activeSteps = <AppTourStep>[
      for (final step in steps)
        if (_hasRenderableTarget(step.targetKey)) step,
    ];
    while (activeSteps.isNotEmpty &&
        !await _ensureVisible(activeSteps.first.targetKey, request)) {
      if (!_canContinue(request)) return;
      activeSteps.removeAt(0);
    }
    if (activeSteps.isEmpty || !mounted) return;

    var advancing = false;

    final targets = <TargetFocus>[
      for (final (index, step) in activeSteps.indexed)
        TargetFocus(
          identify: '${tourId}_$index',
          keyTarget: step.targetKey,
          // Only Next scrolls and measures the following target safely.
          enableTargetTab: false,
          shape: step.shape == TourShape.circle
              ? ShapeLightFocus.Circle
              : ShapeLightFocus.RRect,
          radius: step.shape == TourShape.roundedRect ? step.borderRadius : 0,
          contents: [
            TargetContent(
              // The card positions itself — see [AppTourTooltip]. The
              // library's own top/bottom anchoring is fixed when the tour
              // is created (before later steps are scrolled into view) and
              // is never clamped to the screen, so a card that didn't fit
              // on the chosen side was silently clipped. Handing it the
              // whole screen at offset zero lets it measure the target live
              // and place itself where it actually fits.
              align: ContentAlign.custom,
              customPosition: CustomTargetContentPosition(top: 0, left: 0),
              padding: EdgeInsets.zero,
              builder: (context, controller) => AppTourTooltip(
                step: step,
                stepIndex: index,
                stepCount: activeSteps.length,
                isLast: index == activeSteps.length - 1,
                contentRegionResolver: findScreenContentRect,
                onNext: () async {
                  if (advancing || !_canContinue(request)) return;
                  advancing = true;
                  try {
                    final nextIndex = index + 1;
                    if (nextIndex >= activeSteps.length) {
                      if (_canContinue(request)) controller.next();
                      return;
                    }
                    final nextKey = activeSteps[nextIndex].targetKey;
                    if (await _ensureVisible(nextKey, request)) {
                      if (_canContinue(request)) controller.next();
                      return;
                    }
                    if (!_canContinue(request)) return;
                    // Target disappeared mid-tour: skip it and continue with
                    // any remaining renderable steps, or finish cleanly.
                    final remaining = <AppTourStep>[
                      for (var i = nextIndex + 1; i < activeSteps.length; i++)
                        if (_hasRenderableTarget(activeSteps[i].targetKey))
                          activeSteps[i],
                    ];
                    _activeTour?.removeOverlayEntry();
                    _activeTour = null;
                    if (remaining.isEmpty) {
                      _tourService.markCompleted(tourId);
                      _publishReplay();
                    } else {
                      await _showTour(
                        tourId: tourId,
                        steps: remaining,
                        request: request,
                        waitForLayout: false,
                      );
                    }
                  } finally {
                    advancing = false;
                  }
                },
                onSkip: controller.skip,
              ),
            ),
          ],
        ),
    ];

    final tour = TutorialCoachMark(
      targets: targets,
      colorShadow: AppColors.black,
      opacityShadow: 0.8,
      paddingFocus: 10,
      hideSkip: true,
      onFinish: () {
        if (request != _request || !mounted) return;
        _activeTour = null;
        _tourService.markCompleted(tourId);
        _publishReplay();
      },
      onSkip: () {
        if (request != _request || !mounted) return true;
        _activeTour = null;
        _tourService.markCompleted(tourId);
        _publishReplay();
        return true;
      },
    );
    _activeTour = tour;
    tour.show(context: context);
    // Keep preparation blocked until the library's deferred insertion, and
    // clean up if the route was disposed between show() and that insertion.
    await Future<void>.delayed(Duration.zero, () {
      if (!_canContinue(request)) tour.removeOverlayEntry();
    });
  }

  /// Dismisses an in-progress tour without waiting for the user to finish
  /// or skip it — call from `dispose()` if the screen can be popped mid-tour.
  void stopActiveTour() {
    _request++;
    _blockedReplay = null;
    _pending = false;
    tourPreparing.value = false;
    _delayTimer?.cancel();
    if (_delayCompleter case final delay? when !delay.isCompleted) {
      delay.complete();
    }
    _activeTour?.removeOverlayEntry();
    _activeTour = null;
    _publishReplay();
  }

  @override
  void dispose() {
    stopActiveTour();
    if (_tourId != null) _tourRegistry?.unregister(_tourId!, tourController);
    tourController.dispose();
    tourPreparing.dispose();
    super.dispose();
  }
}

/// An invisible, zero-size widget that starts a tour once mounted — for
/// `StatelessWidget` screens, which [AppTourMixin] can't attach to directly
/// since it needs a `State`. Drop it anywhere in the screen's tree (e.g.
/// as the first child of the outermost `Column`/`Stack`):
///
/// ```dart
/// class ProfileScreen extends StatelessWidget {
///   @override
///   Widget build(BuildContext context) {
///     return Column(
///       children: [
///         AppTourTrigger(tourId: 'profile_screen_tour', steps: () => [...]),
///         // ...rest of the screen
///       ],
///     );
///   }
/// }
/// ```
class AppTourTrigger extends StatefulWidget {
  final String tourId;
  final List<AppTourStep> Function() steps;
  final Duration startDelay;

  const AppTourTrigger({
    super.key,
    required this.tourId,
    required this.steps,
    this.startDelay = Duration.zero,
  });

  @override
  State<AppTourTrigger> createState() => _AppTourTriggerState();
}

class _AppTourTriggerState extends State<AppTourTrigger> with AppTourMixin {
  @override
  void initState() {
    super.initState();
    startTourOnce(
      tourId: widget.tourId,
      steps: widget.steps,
      startDelay: widget.startDelay,
    );
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
