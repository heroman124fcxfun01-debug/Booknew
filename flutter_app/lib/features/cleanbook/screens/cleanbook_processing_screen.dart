import 'package:flutter/material.dart' hide StepState;
import '../../../core/widgets/neo_controls.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/neo_components.dart';
import '../models/cleanbook_models.dart';
import '../state/cleanbook_controller.dart';
import 'cleanbook_review_screen.dart';

/// 5-Step Cleanbook Processing Screen ported from `ProcessingScreen.kt`.
/// Automatically transitions into `CleanbookReviewScreen` once processing completes.
class CleanbookProcessingScreen extends StatefulWidget {
  const CleanbookProcessingScreen({
    super.key,
    required this.controller,
    required this.onOpenLibraryBook,
  });

  final CleanbookController controller;
  final void Function(String? libraryBookId) onOpenLibraryBook;

  @override
  State<CleanbookProcessingScreen> createState() =>
      _CleanbookProcessingScreenState();
}

class _CleanbookProcessingScreenState extends State<CleanbookProcessingScreen> {
  bool _navigatedToReview = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_checkCompletion);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_checkCompletion);
    super.dispose();
  }

  void _checkCompletion() {
    if (!_navigatedToReview &&
        widget.controller.snapshot.phase == ProcessingPhase.completed &&
        mounted) {
      _navigatedToReview = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => CleanbookReviewScreen(
              controller: widget.controller,
              onOpenLibraryBook: widget.onOpenLibraryBook,
            ),
          ),
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final snap = widget.controller.snapshot;
        final neo = context.neo;
        final cs = Theme.of(context).colorScheme;
        final pct = (snap.progressFraction.clamp(0.0, 1.0) * 100).round();

        return PopScope(
          canPop: snap.phase != ProcessingPhase.running,
          child: Scaffold(
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: Column(
                    children: [
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                          children: [
                            // Header
                            Row(
                              children: [
                                const Expanded(
                                  child: Text(
                                    'Quét & Xử lý',
                                    style: TextStyle(
                                        fontSize: 21, fontWeight: FontWeight.w900),
                                  ),
                                ),
                                if (snap.phase == ProcessingPhase.running)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(boxShadow: neoDrop(context),
                                      color: cs.primaryContainer,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                          color: neo.inkBorder, width: 1.4),
                                    ),
                                    child: Text(
                                      'Chạy nền trên máy',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                        color: cs.primary,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              snap.sourceFileName,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 13, color: cs.onSurfaceVariant),
                            ),
                            const SizedBox(height: 14),

                            // Overall Progress Card
                            NeoCard(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      Text(
                                        '$pct%',
                                        style: TextStyle(
                                          fontSize: 34,
                                          fontWeight: FontWeight.w900,
                                          color: snap.phase == ProcessingPhase.error
                                              ? cs.error
                                              : cs.primary,
                                        ),
                                      ),
                                      if (snap.stats.totalChapters > 0)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(boxShadow: neoDrop(context),
                                            color: neo.secondaryPaper,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                                color: neo.inkBorder, width: 1.2),
                                          ),
                                          child: Text(
                                            '${snap.stats.totalChapters} chương',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(999),
                                    child: LinearProgressIndicator(
                                      value: snap.progressFraction.clamp(0.0, 1.0),
                                      minHeight: 8,
                                      backgroundColor: neo.secondaryPaper,
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        snap.phase == ProcessingPhase.error
                                            ? cs.error
                                            : cs.primary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    snap.statusDetail.isEmpty
                                        ? 'Đang chuẩn bị…'
                                        : snap.statusDetail,
                                    style: TextStyle(
                                        fontSize: 12, color: cs.onSurfaceVariant),
                                  ),
                                  if (snap.bookContext != null) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 11, vertical: 6),
                                      decoration: BoxDecoration(boxShadow: neoDrop(context),
                                        color: neo.secondaryPaper,
                                        borderRadius: BorderRadius.circular(999),
                                        border: Border.all(
                                            color: neo.inkBorder, width: 1.2),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(Icons.auto_awesome_rounded,
                                              size: 15, color: cs.primary),
                                          const SizedBox(width: 7),
                                          Expanded(
                                            child: Text(
                                              '${snap.bookContext!.genre} · Bảo vệ ${snap.bookContext!.properNouns.length} tên riêng',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 12),

                            // 3 Live Counters
                            Row(
                              children: [
                                Expanded(
                                  child: _LiveMetricCard(
                                    icon: Icons.link_off_rounded,
                                    tint: cs.tertiary,
                                    bg: cs.tertiaryContainer,
                                    count: snap.stats.junkLinksRemoved,
                                    label: 'Link rác',
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _LiveMetricCard(
                                    icon: Icons.space_bar_rounded,
                                    tint: cs.primary,
                                    bg: cs.primaryContainer,
                                    count: snap.stats.whitespaceFixes,
                                    label: 'Khoảng trắng',
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: _LiveMetricCard(
                                    icon: Icons.spellcheck_rounded,
                                    tint: cs.secondary,
                                    bg: cs.secondaryContainer,
                                    count: snap.stats.spellingFixes,
                                    label: 'Chính tả',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),

                            if (snap.phase == ProcessingPhase.error &&
                                snap.errorMessage != null) ...[
                              NeoCard(
                                backgroundColor: BooknewColors.coralRedSoft,
                                padding: const EdgeInsets.all(12),
                                child: Text(
                                  snap.errorMessage!,
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                      color: BooknewColors.coralRed),
                                ),
                              ),
                              const SizedBox(height: 12),
                            ],

                            // 5-Step Pipeline Checklist
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 5),
                                decoration: neoRaised(context, radius: 99),
                                child: const Text('TIẾN TRÌNH 5 BƯỚC',
                                    style: TextStyle(fontSize: 11.5)),
                              ),
                            ),
                            const SizedBox(height: 8),
                            NeoCard(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Column(
                                children: List.generate(
                                  PipelineStep.values.length,
                                  (idx) {
                                    final step = PipelineStep.values[idx];
                                    final state =
                                        snap.stepStates[step] ?? StepState.pending;
                                    return Column(
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 14, vertical: 11),
                                          child: Row(
                                            children: [
                                              _stepIcon(ctx: context, idx: idx, state: state),
                                              const SizedBox(width: 10),
                                              Expanded(
                                                child: Text(
                                                  step.label,
                                                  style: TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight:
                                                        state == StepState.running
                                                            ? FontWeight.w800
                                                            : FontWeight.w600,
                                                    color: state ==
                                                            StepState.running
                                                        ? cs.primary
                                                        : state ==
                                                                StepState.pending
                                                            ? cs.onSurfaceVariant
                                                            : cs.onSurface,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (idx < PipelineStep.values.length - 1)
                                          Divider(
                                            height: 1,
                                            indent: 44,
                                            color: cs.outlineVariant,
                                          ),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Bottom Actions
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                        child: snap.phase == ProcessingPhase.running
                            ? NeoBlockButton(
                                text: 'Hủy xử lý',
                                fill: BooknewColors.coralRedSoft,
                                foreground: BooknewColors.coralRed,
                                onTap: () {
                                  widget.controller.cancelSingleClean();
                                  Navigator.of(context).pop();
                                },
                              )
                            : Row(
                                children: [
                                  Expanded(
                                    child: NeoSurfacePillButton(
                                      text: 'Quay lại',
                                      height: 46,
                                      onTap: () {
                                        widget.controller.resetSnapshotToIdle();
                                        Navigator.of(context).pop();
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: NeoPrimaryButton(
                                      text: 'Thử lại',
                                      height: 46,
                                      onTap: widget.controller.retrySingleClean,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _stepIcon({
    required BuildContext ctx,
    required int idx,
    required StepState state,
  }) {
    final cs = Theme.of(ctx).colorScheme;
    switch (state) {
      case StepState.completed:
        return Icon(Icons.check_circle_rounded,
            size: 20, color: BooknewColors.emeraldGreen);
      case StepState.running:
        return SizedBox(
          width: 19,
          height: 19,
          child: CircularProgressIndicator(strokeWidth: 2.2, color: cs.primary),
        );
      case StepState.failed:
        return Icon(Icons.error_rounded, size: 20, color: cs.error);
      case StepState.pending:
        return Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: ctx.neo.secondaryPaper,
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            '$idx',
            style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: cs.onSurfaceVariant),
          ),
        );
    }
  }
}

class _LiveMetricCard extends StatelessWidget {
  const _LiveMetricCard({
    required this.icon,
    required this.tint,
    required this.bg,
    required this.count,
    required this.label,
  });

  final IconData icon;
  final Color tint;
  final Color bg;
  final int count;
  final String label;

  @override
  Widget build(BuildContext context) {
    final neo = context.neo;
    return NeoCard(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(boxShadow: neoDrop(context),
              color: bg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: neo.inkBorder, width: 1.2),
            ),
            child: Icon(icon, size: 15, color: tint),
          ),
          const SizedBox(height: 6),
          Text(
            '$count',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
          ),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
