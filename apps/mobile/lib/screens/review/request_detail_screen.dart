import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../models/diagnosis.dart';
import '../../models/submission.dart';
import '../../services/api_client.dart';
import '../../services/submission_controller.dart';
import '../../widgets/authenticated_image.dart';
import '../../widgets/status_chip.dart';
import '../chat/chat_screen.dart';

class RequestDetailScreen extends StatefulWidget {
  const RequestDetailScreen({
    super.key,
    required this.submissionId,
    this.isNew = false,
  });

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
  String? _error;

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
      setState(() => _error = error.message);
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

  void _openChat(Submission submission) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => ChatScreen(submission: submission)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Submission? submission =
        context.watch<SubmissionController>().findById(widget.submissionId);

    if (submission == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Submission')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: _error == null
                ? const CircularProgressIndicator()
                : Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
          ),
        ),
      );
    }

    final Diagnosis? diagnosis = submission.diagnosis;
    final Correction? correction = diagnosis?.correction;

    return Scaffold(
      appBar: AppBar(
        title: Text('Submission #${submission.id}'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Discuss with an agronomist',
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
                color: AppColors.success,
                text: diagnosis != null
                    ? 'Your photo was analysed. An agronomist will review the result.'
                    : 'Your photo was received. The diagnosis appears here in a moment.',
              ),
            if (_error != null)
              _Banner(icon: Icons.cloud_off_rounded, color: AppColors.danger, text: _error!),
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: AspectRatio(
                aspectRatio: 16 / 10,
                child: AuthenticatedImage(url: submission.imageUrl),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    submission.title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                StatusChip(status: submission.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Submitted ${formatDateTime(submission.submittedAt)}',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            if (submission.description.isNotEmpty) ...<Widget>[
              const SizedBox(height: 16),
              _InfoBlock(
                icon: Icons.notes_rounded,
                title: 'Reported symptoms',
                child: Text(
                  submission.description,
                  style: const TextStyle(fontSize: 13, color: AppColors.ink, height: 1.45),
                ),
              ),
            ],
            if (correction != null) ...<Widget>[
              const SizedBox(height: 16),
              _VerdictCard(correction: correction),
            ],
            const SizedBox(height: 16),
            if (diagnosis != null)
              _DiagnosisCard(diagnosis: diagnosis)
            else
              _PendingCard(submission: submission),
            if (submission.isClosed) ...<Widget>[
              const SizedBox(height: 16),
              const _InfoBlock(
                icon: Icons.inventory_2_outlined,
                title: 'Case closed',
                child: Text(
                  'This case is archived. Its conversation stays readable.',
                  style: TextStyle(fontSize: 13, color: AppColors.ink, height: 1.45),
                ),
              ),
            ],
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () => _openChat(submission),
              icon: const Icon(Icons.forum_outlined, size: 20),
              label: const Text('Discuss with an agronomist'),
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
            child: Text(text, style: const TextStyle(fontSize: 12.5, color: AppColors.ink)),
          ),
        ],
      ),
    );
  }
}

class _DiagnosisCard extends StatelessWidget {
  const _DiagnosisCard({required this.diagnosis});

  final Diagnosis diagnosis;

  @override
  Widget build(BuildContext context) {
    final double confidence = diagnosis.confidence.clamp(0, 1).toDouble();
    final Color confidenceColor = confidence >= 0.85
        ? AppColors.success
        : confidence >= 0.6
            ? AppColors.warning
            : AppColors.danger;

    final List<MapEntry<String, double>> scores = diagnosis.scores.entries.toList()
      ..sort((MapEntry<String, double> a, MapEntry<String, double> b) =>
          b.value.compareTo(a.value));

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Icon(Icons.auto_awesome_rounded, size: 18, color: AppColors.primary),
              const SizedBox(width: 6),
              const Text(
                'AI diagnosis',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const Spacer(),
              if (diagnosis.inferenceMs != null)
                Text(
                  '${diagnosis.inferenceMs!.toStringAsFixed(0)} ms',
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            diagnosis.predictedClass,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Text(
                '${(confidence * 100).toStringAsFixed(1)}% confidence',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: confidenceColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: confidence,
              minHeight: 7,
              backgroundColor: AppColors.border,
              valueColor: AlwaysStoppedAnimation<Color>(confidenceColor),
            ),
          ),
          if (scores.length > 1) ...<Widget>[
            const SizedBox(height: 18),
            const Text(
              'Class probabilities',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
              ),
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
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: entry.value.clamp(0, 1).toDouble(),
                              minHeight: 5,
                              backgroundColor: AppColors.background,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                entry.key == diagnosis.predictedClass
                                    ? AppColors.primary
                                    : AppColors.muted.withValues(alpha: 0.45),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 42,
                          child: Text(
                            '${(entry.value * 100).toStringAsFixed(0)}%',
                            textAlign: TextAlign.right,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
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
              color: AppColors.primary.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Row(
                  children: <Widget>[
                    Icon(Icons.medical_information_outlined,
                        size: 15, color: AppColors.primary),
                    SizedBox(width: 6),
                    Text(
                      'Advisory',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  diagnosis.advice,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.ink,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          ],
          if (diagnosis.modelVersion != null) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              'Model ${diagnosis.modelVersion}',
              style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
            ),
          ],
          const SizedBox(height: 6),
          const Text(
            'AI output is decision support. An agronomist can confirm or correct it.',
            style: TextStyle(fontSize: 10.5, color: AppColors.muted, height: 1.35),
          ),
        ],
      ),
    );
  }
}

class _PendingCard extends StatelessWidget {
  const _PendingCard({required this.submission});

  final Submission submission;

  @override
  Widget build(BuildContext context) {
    final bool failed = submission.modelFailed;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (failed)
                const Icon(Icons.schedule_rounded, size: 18, color: AppColors.warning)
              else
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              const SizedBox(width: 8),
              Text(
                failed ? 'Analysis delayed' : 'Analysing your photo…',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            failed
                ? 'The diagnosis model could not process this photo yet. The server '
                    'keeps retrying for a few minutes, and an agronomist can run it '
                    'again or review the photo directly. You can ask them about it below.'
                : 'The AI model is diagnosing this leaf on the AgriSense server. '
                    'The result appears here automatically, usually within seconds.',
            style: const TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.45),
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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const Row(
            children: <Widget>[
              Icon(Icons.verified_rounded, size: 18, color: AppColors.success),
              SizedBox(width: 6),
              Text(
                'Agronomist review',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.ink),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            correction.confirmsPrediction
                ? '${correction.agronomistName} confirmed the diagnosis: '
                    '${correction.correctedClassName}.'
                : '${correction.agronomistName} corrected the diagnosis to '
                    '${correction.correctedClassName}.',
            style: const TextStyle(fontSize: 13, color: AppColors.ink, height: 1.45),
          ),
          if (correction.notes.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Text(
              correction.notes,
              style: const TextStyle(fontSize: 13, color: AppColors.ink, height: 1.45),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            formatDateTime(correction.createdAt),
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class _InfoBlock extends StatelessWidget {
  const _InfoBlock({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 16, color: AppColors.muted),
              const SizedBox(width: 6),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.muted,
                ),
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
