import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'app_tour_step.dart';

/// The branded tooltip card shown next to each spotlighted target —
/// title, description, a step counter, and Next/Skip actions.
///
/// This widget positions itself. `tutorial_coach_mark` normally anchors a
/// step's content with a bare `Positioned(top:)`/`Positioned(bottom:)`
/// relative to the target and never clamps it, so a card that doesn't fit
/// on the chosen side simply overflows off-screen and gets clipped. The
/// mixin therefore hands the whole overlay to this widget (via
/// `ContentAlign.custom` at offset zero) and lets it do the placement.
///
/// Two things make that reliable:
///
/// * **Host coordinate space.** `tutorial_coach_mark` measures targets
///   relative to the nearest `Navigator` and injects its overlay into that
///   Navigator's `Overlay` — not the screen. With `StatefulNavigationShell`
///   every tab branch has its own nested Navigator, laid out *below* the app
///   bar and *above* the bottom navigation bar. Positioning with global
///   screen coordinates therefore pushed the card down by the whole app-bar
///   height on those screens and clipped it off the bottom. Everything here
///   is converted into the host Navigator's local space first.
/// * **A band bounded on both edges.** The card renders inside a region with
///   both `top` and `bottom` fixed, so its height is constrained by layout
///   and overflow is impossible; if space is tight it shrinks and scrolls
///   its text rather than spilling past an edge.
class AppTourTooltip extends StatelessWidget {
  final AppTourStep step;
  final int stepIndex;
  final int stepCount;
  final bool isLast;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  /// The screen's own content box (global coordinates), used to keep the
  /// card clear of surrounding chrome for targets that aren't inside a
  /// scrollable — see AppTourMixin.findScreenContentRect.
  final Rect? Function()? contentRegionResolver;

  const AppTourTooltip({
    super.key,
    required this.step,
    required this.stepIndex,
    required this.stepCount,
    required this.isLast,
    required this.onNext,
    required this.onSkip,
    this.contentRegionResolver,
  });

  /// Breathing room between the spotlight and the card. Bigger than the
  /// gap the target rect itself would need, because the visible glow
  /// tutorial_coach_mark paints around the target is inflated past its
  /// actual bounds by `paddingFocus` (see AppTourMixin) plus a soft blur.
  static const _gap = 26.0;

  static const _titleStyle = TextStyle(
    fontFamily: 'Cairo',
    fontSize: 16,
    fontWeight: FontWeight.bold,
    color: AppColors.textPrimary,
    height: 1.5,
  );
  static const _descriptionStyle = TextStyle(
    fontFamily: 'Cairo',
    fontSize: 13,
    color: AppColors.textSecondary,
    height: 1.4,
  );

  @override
  Widget build(BuildContext context) {
    // Measure during overlay layout so rotation uses the new host bounds,
    // not the Navigator's dimensions from the previous frame.
    return LayoutBuilder(
      builder: (context, constraints) {
        final media = MediaQuery.of(context);

        // The overlay this card lives in is anchored to the nearest Navigator,
        // so all geometry has to be expressed in that Navigator's local space.
        final hostBox = _hostBox(context);
        final hostSize = hostBox?.size ?? media.size;
        final hostOrigin = hostBox?.localToGlobal(Offset.zero) ?? Offset.zero;
        final compact = hostSize.width < 380 || hostSize.height < 650;
        final margin = compact ? 12.0 : 16.0;
        final cardPadding = compact ? 12.0 : 16.0;
        final gap = compact ? 20.0 : _gap;

        final allowed = _allowedRegion(media, hostSize, hostOrigin);
        final horizontalMargin = math.min(margin, allowed.width / 2);
        final maxCardWidth = math.min(
          380.0,
          math.max(0.0, allowed.width - horizontalMargin * 2),
        );
        final textWidth = math.max(1.0, maxCardWidth - cardPadding * 2);
        final scaler = media.textScaler;
        final headerHeight = math.max(48.0, scaler.scale(13) * 1.5 + 16);
        final buttonHeight = math.max(48.0, scaler.scale(14) * 1.5 + 20);

        double textHeight(String text, TextStyle style) {
          final painter = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: TextDirection.rtl,
            textScaler: scaler,
            locale: Localizations.maybeLocaleOf(context),
          )..layout(maxWidth: textWidth);
          final height = painter.height;
          painter.dispose();
          return height;
        }

        final bodyHeight =
            textHeight(step.title, _titleStyle) +
            6 +
            textHeight(step.description, _descriptionStyle);
        final chromeHeight =
            cardPadding * 2 + headerHeight + 10 + 14 + buttonHeight;
        // Reserve readable text space as well as the actions. Long copy can scroll,
        // but must never be squeezed out by the fixed header and button.
        final readableHeight =
            chromeHeight + math.min(bodyHeight, scaler.scale(120));
        final globalTarget = _globalTargetRect();
        final targetRect = globalTarget?.shift(-hostOrigin);

        final limitTop = allowed.top + margin;
        final limitBottom = allowed.bottom - margin;

        double bandTop;
        double bandBottom;
        Alignment alignment;

        if (targetRect == null) {
          // No measurable target (it was rebuilt away mid-tour) — centre the
          // card in the allowed region rather than guessing a side.
          bandTop = limitTop;
          bandBottom = limitBottom;
          alignment = Alignment.center;
        } else {
          final belowStart = math.max(targetRect.bottom + gap, limitTop);
          final aboveEnd = math.min(targetRect.top - gap, limitBottom);
          final spaceBelow = limitBottom - belowStart;
          final spaceAbove = aboveEnd - limitTop;

          // An explicit preference is honoured only while that side can
          // actually fit a readable card; otherwise the roomier side wins.
          final preferred = step.preferBelow ?? (spaceBelow >= spaceAbove);
          final bool placeBelow;
          if (preferred && spaceBelow >= readableHeight) {
            placeBelow = true;
          } else if (!preferred && spaceAbove >= readableHeight) {
            placeBelow = false;
          } else {
            placeBelow = spaceBelow >= spaceAbove;
          }

          if (placeBelow) {
            bandTop = belowStart;
            bandBottom = limitBottom;
            alignment = Alignment.topCenter;
          } else {
            bandTop = limitTop;
            bandBottom = aboveEnd;
            alignment = Alignment.bottomCenter;
          }
        }

        if (bandBottom - bandTop < readableHeight) {
          // Neither side fits: use the screen's content area, even if this partly
          // covers the target. A tiny nested viewport must not hide the instructions.
          final fallback = _allowedRegion(
            media,
            hostSize,
            hostOrigin,
            includeViewport: false,
          );
          bandTop = fallback.top + math.min(margin, fallback.height / 2);
          bandBottom = fallback.bottom - math.min(margin, fallback.height / 2);
          alignment = Alignment.bottomCenter;
        }

        return SizedBox(
          width: hostSize.width,
          height: hostSize.height,
          child: Stack(
            children: [
              Positioned(
                left: allowed.left + horizontalMargin,
                right: hostSize.width - allowed.right + horizontalMargin,
                // Both edges bound → the card is height-constrained to this
                // band and cannot overflow no matter what.
                top: bandTop,
                bottom: hostSize.height - bandBottom,
                child: Align(
                  alignment: alignment,
                  child: _buildCard(
                    maxWidth: maxCardWidth,
                    padding: cardPadding,
                    headerHeight: headerHeight,
                    buttonHeight: buttonHeight,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// The render box of the `Overlay` hosting this card —
  /// the coordinate space `tutorial_coach_mark` positions content in.
  RenderBox? _hostBox(BuildContext context) {
    final renderObject = Overlay.maybeOf(context)?.context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    return renderObject;
  }

  /// The band the card may occupy, in host-local coordinates.
  ///
  /// Starts as the whole host, then trims anything the host shares with
  /// system chrome (only relevant when the host *is* the full screen — for
  /// a nested branch Navigator the app bar and navigation bar are already
  /// outside it), and finally narrows to the target's scroll viewport so
  /// the card stays inside the actual content area.
  Rect _allowedRegion(
    MediaQueryData media,
    Size hostSize,
    Offset hostOrigin, {
    bool includeViewport = true,
  }) {
    var top = 0.0;
    var bottom = hostSize.height;

    // Status bar / notch, expressed relative to the host.
    final statusInset =
        math.max(media.viewPadding.top, media.viewInsets.top) - hostOrigin.dy;
    if (statusInset > top) top = statusInset;

    // Gesture bar / system navigation buttons.
    final screenBottom =
        media.size.height -
        math.max(media.viewPadding.bottom, media.viewInsets.bottom);
    final hostBottom = hostOrigin.dy + hostSize.height;
    if (hostBottom > screenBottom) {
      bottom = hostSize.height - (hostBottom - screenBottom);
    }

    void narrowTo(Rect? globalRect) {
      if (globalRect == null || globalRect.height <= 0) return;
      final local = globalRect.shift(-hostOrigin);
      top = math.max(top, local.top);
      bottom = math.min(bottom, local.bottom);
    }

    narrowTo(contentRegionResolver?.call());

    final targetContext = step.targetKey.currentContext;
    if (includeViewport && targetContext != null) {
      final scrollable = _verticalScrollableOf(targetContext);
      final renderObject = scrollable?.context.findRenderObject();
      if (renderObject is RenderBox && renderObject.hasSize) {
        narrowTo(renderObject.localToGlobal(Offset.zero) & renderObject.size);
      }
    }

    top = top.clamp(0.0, hostSize.height);
    bottom = bottom.clamp(top, hostSize.height);
    final left =
        (math.max(media.viewPadding.left, media.viewInsets.left) -
                hostOrigin.dx)
            .clamp(0.0, hostSize.width);
    final right =
        (media.size.width -
                math.max(media.viewPadding.right, media.viewInsets.right) -
                hostOrigin.dx)
            .clamp(left, hostSize.width);
    return Rect.fromLTRB(left, top, right, bottom);
  }

  /// The nearest *vertically* scrolling ancestor of [context].
  ///
  /// Only a vertical viewport says anything useful about how much vertical
  /// room the card has. A horizontal one — a filter-chip strip, an ads
  /// carousel — is only as tall as its own row, and narrowing the band to it
  /// collapsed the card to a few pixels (it simply never appeared). Those
  /// are skipped in favour of the vertical scrollable further up, if any.
  ScrollableState? _verticalScrollableOf(BuildContext context) {
    var scrollable = Scrollable.maybeOf(context);
    // Bounded rather than `while (true)`: deeply nested viewports are fine,
    // but a malformed tree must never spin here during build.
    for (var depth = 0; scrollable != null && depth < 8; depth++) {
      if (scrollable.position.axis == Axis.vertical) return scrollable;
      scrollable = Scrollable.maybeOf(scrollable.context);
    }
    return null;
  }

  /// The spotlighted widget's rect in global coordinates, or null if it
  /// isn't laid out (the tour guards against this, but a target can be
  /// rebuilt away mid-tour).
  Rect? _globalTargetRect() {
    final renderObject = step.targetKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return null;
    return renderObject.localToGlobal(Offset.zero) & renderObject.size;
  }

  Widget _buildCard({
    required double maxWidth,
    required double padding,
    required double headerHeight,
    required double buttonHeight,
  }) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        padding: EdgeInsets.all(padding),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: AppColors.black.withValues(alpha: 0.15),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final text = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(step.title, style: _titleStyle),
                const SizedBox(height: 6),
                Text(step.description, style: _descriptionStyle),
              ],
            );
            // In short windows, put both actions in one footer to leave room
            // for text without making Next or Skip scroll out of reach.
            final compactActions =
                constraints.maxHeight <
                headerHeight +
                    10 +
                    MediaQuery.textScalerOf(context).scale(80) +
                    14 +
                    buttonHeight;
            final skip = TextButton(
              onPressed: onSkip,
              style: TextButton.styleFrom(
                minimumSize: Size(48, headerHeight),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                visualDensity: VisualDensity.standard,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: const Text(
                'تخطي',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
            );
            final next = SizedBox(
              width: double.infinity,
              height: buttonHeight,
              child: ElevatedButton(
                onPressed: onNext,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  minimumSize: Size(48, buttonHeight),
                  visualDensity: VisualDensity.standard,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  isLast ? 'إنهاء' : 'التالي',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryDeep,
                    height: 1.5,
                  ),
                ),
              ),
            );
            final stackedActions =
                constraints.maxWidth <
                MediaQuery.textScalerOf(context).scale(110);
            final actions = !compactActions
                ? next
                : stackedActions
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [skip, const SizedBox(height: 8), next],
                  )
                : Row(
                    children: [
                      Flexible(child: skip),
                      const SizedBox(width: 12),
                      Expanded(child: next),
                    ],
                  );
            final actionsHeight = compactActions && stackedActions
                ? headerHeight + 8 + buttonHeight
                : buttonHeight;
            // A keyboard can leave less room than the controls themselves.
            // Scroll the whole card only then, rather than clipping the exit.
            if (constraints.maxHeight <
                actionsHeight +
                    10 +
                    MediaQuery.textScalerOf(context).scale(24)) {
              return SingleChildScrollView(
                primary: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [text, const SizedBox(height: 10), actions],
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!compactActions) ...[
                  SizedBox(
                    height: headerHeight,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryLightTint,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              '${stepIndex + 1}/$stepCount',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryDark,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ),
                        Flexible(child: skip),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                // Title and description share whatever height is left after
                // the fixed badge row and button, and scroll if the text is
                // long enough to need it — so the button is always reachable.
                Flexible(
                  child: SingleChildScrollView(primary: false, child: text),
                ),
                SizedBox(height: compactActions ? 10 : 14),
                actions,
              ],
            );
          },
        ),
      ),
    );
  }
}
