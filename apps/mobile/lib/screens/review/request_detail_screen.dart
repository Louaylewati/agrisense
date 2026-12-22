import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app.dart';
import '../../core/error_text.dart';
import '../../core/formatters.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../l10n/app_localizations.dart';
import '../../models/diagnosis.dart';
import '../../models/submission.dart';
import '../../services/api_client.dart';
import '../../services/submission_controller.dart';
import '../../widgets/authenticated_image.dart';
import '../../widgets/leaf_animation.dart';
import '../../widgets/status_chip.dart';

class RequestDetailScreen extends StatefulWidget {
  const RequestDetailScreen({super.key, required this.submissionId, this.isNew = false});

  final int submissionId;
  final bool isNew;

  @override
  State<RequestDetailScreen> createState() => _RequestDetailScreenState();
}

class _RequestDetailScreenState extends State<RequestDetailScreen> {
  /// How often to re-read the submission while the server's worker runs the model.
  static const Duration _pollInterval = Duration(seconds: 3);

  /// Stop polling after this long; pull to refresh still works.
  static const int _maxPolls = 40;

  Timer? _poll;
  int _polls = 0;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final Submission latest =
          await context.read<SubmissionController>().refresh(widget.submissionId);
      if (!mounted) return;
      setState(() => _error = null);
      _schedulePoll(latest);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error);
    }
  }

  void _schedulePoll(Submission submission) {
    _poll?.cancel();
    if (!submission.awaitingModel || _polls >= _maxPolls) return;
    _poll = Timer(_pollInterval, () {
      _polls++;
      _refresh();
    });
  }

  /// The chat covers the whole screen, so it goes on the root navigator.
  void _openChat(Submission submission) {
    AgriSenseApp.navigatorKey.currentState
        ?.pushNamed(Routes.chat, arguments: ChatArgs(submission.id));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final Submission? submission =
        context.watch<SubmissionController>().findById(widget.submissionId);

    if (submission == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l.submissionFallbackTitle)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _error == null
                ? const CircularProgressIndicator()
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(Icons.cloud_off_rounded, size: 40, color: p.muted),
                      const SizedBox(height: 12),
                      Text(
                        apiErrorText(l, _error!),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.muted),
                      ),
                      const SizedBox(height: 14),
                      OutlinedButton(
                        onPressed: _refresh,
                        style: OutlinedButton.styleFrom(minimumSize: const Size(140, 44)),
                        child: Text(l.retry),
                      ),
                    ],
                  ),
          ),
        ),
      );
    }

    final Diagnosis? diagnosis = submission.diagnosis;
    final Correction? correction = diagnosis?.correction;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.submissionTitle(submission.id)),
        actions: <Widget>[
          IconButton(
            tooltip: l.discussWithAgronomist,
            onPressed: () => _openChat(submission),
            icon: const Icon(Icons.chat_bubble_outline_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: <Widget>[
            if (widget.isNew)
              _Banner(
                icon: Icons.check_circle_outline_rounded,
                color: p.success,
                text: diagnosis != null ? l.bannerAnalysed : l.bannerReceived,
              ),
            if (_error != null)
              _Banner(icon: Icons.cloud_off_rounded, color: p.danger, text: apiErrorText(l, _error!)),
            Hero(
              tag: submission.heroTag,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: AuthenticatedImage(url: submission.imageUrl),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    submission.title,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink),
                  ),
                ),
                StatusChip(status: submission.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              l.submittedAt(formatDateTime(context, submission.submittedAt)),
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
            if (submission.description.isNotEmpty) ...<Widget>[
              const SizedBox(height: 16),
              _InfoBlock(
                icon: Icons.notes_rounded,
                title: l.reportedSymptoms,
                child: Text(
                  submission.description,
                  style: TextStyle(fontSize: 13, color: p.ink, height: 1.45),
                ),
              ),
            ],
            if (correction != null) ...<Widget>[
              const SizedBox(height: 16),
              _VerdictCard(correction: correction),
            ],
            const SizedBox(height: 16),
            // Cross-fades from the "analysing" card to the result when the model answers.
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              child: diagnosis != null
                  ? _DiagnosisCard(key: const ValueKey<String>('diagnosis'), diagnosis: diagnosis)
                  : _PendingCard(key: const ValueKey<String>('pending'), submission: submission),
            ),
            if (submission.isClosed) ...<Widget>[
              const SizedBox(height: 16),
              _InfoBlock(
                icon: Icons.inventory_2_outlined,
                title: l.caseClosedTitle,
                child: Text(
                  l.caseClosedBody,
                  style: TextStyle(fontSize: 13, color: p.ink, height: 1.45),
                ),
              ),
            ],
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () => _openChat(submission),
              icon: const Icon(Icons.forum_outlined, size: 20),
              label: Text(l.discussWithAgronomist),
            ),
          ],
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text});

  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 12.5, color: context.palette.ink)),
          ),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child, this.color, this.borderColor});

  final Widget child;
  final Color? color;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color ?? p.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor ?? p.border),
      ),
      child: child,
    );
  }
}

class _DiagnosisCard extends StatelessWidget {
  const _DiagnosisCard({super.key, required this.diagnosis});

  final Diagnosis diagnosis;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final double confidence = diagnosis.confidence.clamp(0, 1).toDouble();
    final Color confidenceColor = confidence >= 0.85
        ? p.success
        : confidence >= 0.6
            ? p.warning
            : p.danger;

    final List<MapEntry<String, double>> scores = diagnosis.scores.entries.toList()
      ..sort((MapEntry<String, double> a, MapEntry<String, double> b) => b.value.compareTo(a.value));

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.auto_awesome_rounded, size: 18, color: p.brand),
              const SizedBox(width: 6),
              Text(
                l.aiDiagnosis,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.ink),
              ),
              const Spacer(),
              if (diagnosis.inferenceMs != null)
                Text(
                  '${diagnosis.inferenceMs!.toStringAsFixed(0)} ms',
                  style: TextStyle(fontSize: 11, color: p.muted),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            diagnosis.predictedClass,
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: p.ink),
          ),
          const SizedBox(height: 8),
          Text(
            l.confidenceValue(formatPercent(context, confidence)),
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: confidenceColor),
          ),
          const SizedBox(height: 6),
          // The bar grows from zero when the result first appears.
          TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: confidence),
            duration: const Duration(milliseconds: 700),
            curve: Curves.easeOutCubic,
            builder: (BuildContext context, double value, _) => ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: value,
                minHeight: 7,
                backgroundColor: p.border,
                valueColor: AlwaysStoppedAnimation<Color>(confidenceColor),
              ),
            ),
          ),
          if (scores.length > 1) ...<Widget>[
            const SizedBox(height: 18),
            Text(
              l.classProbabilities,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.muted),
            ),
            const SizedBox(height: 8),
            ...scores.take(4).map(
                  (MapEntry<String, double> entry) => Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Row(
                      children: <Widget>[
                        SizedBox(
                          width: 86,
                          child: Text(
                            entry.key,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: p.ink),
                          ),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: entry.value.clamp(0, 1).toDouble(),
                              minHeight: 5,
                              backgroundColor: p.background,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                entry.key == diagnosis.predictedClass
                                    ? p.brand
                                    : p.muted.withValues(alpha: 0.45),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 46,
                          child: Text(
                            '${formatPercent(context, entry.value, decimals: 0)}%',
                            textAlign: TextAlign.end,
                            style: TextStyle(fontSize: 11, color: p.muted),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
          if (diagnosis.advice.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.brand.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Icon(Icons.medical_information_outlined, size: 15, color: p.brand),
                      const SizedBox(width: 6),
                      Text(
                        l.advisory,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.brand),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    diagnosis.advice,
                    style: TextStyle(fontSize: 12.5, color: p.ink, height: 1.45),
                  ),
                ],
              ),
            ),
          ],
          if (diagnosis.modelVersion != null) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              l.modelVersion(diagnosis.modelVersion!),
              style: TextStyle(fontSize: 10.5, color: p.muted),
            ),
          ],
          const SizedBox(height: 6),
          Text(l.aiDisclaimer, style: TextStyle(fontSize: 10.5, color: p.muted, height: 1.35)),
        ],
      ),
    );
  }
}

class _PendingCard extends StatelessWidget {
  const _PendingCard({super.key, required this.submission});

  final Submission submission;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final bool failed = submission.modelFailed;
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (failed)
                Icon(Icons.schedule_rounded, size: 18, color: p.warning)
              else
                const LeafAnimation(size: 34),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  failed ? l.analysisDelayed : l.analysingPhoto,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.ink),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            failed ? l.analysisDelayedBody : l.analysingBody,
            style: TextStyle(fontSize: 12.5, color: p.muted, height: 1.45),
          ),
        ],
      ),
    );
  }
}

class _VerdictCard extends StatelessWidget {
  const _VerdictCard({required this.correction});

  final Correction correction;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final String name =
        correction.agronomistName.isEmpty ? l.anAgronomist : correction.agronomistName;
    return _Panel(
      color: p.success.withValues(alpha: 0.07),
      borderColor: p.success.withValues(alpha: 0.3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.verified_rounded, size: 18, color: p.success),
              const SizedBox(width: 6),
              Text(
                l.agronomistReview,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.ink),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            correction.confirmsPrediction
                ? l.verdictConfirmed(name, correction.correctedClassName)
                : l.verdictCorrected(name, correction.correctedClassName),
            style: TextStyle(fontSize: 13, color: p.ink, height: 1.45),
          ),
          if (correction.notes.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Text(correction.notes, style: TextStyle(fontSize: 13, color: p.ink, height: 1.45)),
          ],
          const SizedBox(height: 8),
          Text(
            formatDateTime(context, correction.createdAt),
            style: TextStyle(fontSize: 11, color: p.muted),
          ),
        ],
      ),
    );
  }
}

class _InfoBlock extends StatelessWidget {
  const _InfoBlock({required this.icon, required this.title, required this.child});

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 16, color: p.muted),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.muted),
              ),
            ],
          ),
          const SizedBox(height: 7),
          child,
        ],
      ),
    );
  }
}
