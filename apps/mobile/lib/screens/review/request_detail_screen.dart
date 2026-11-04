import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../models/diagnosis.dart';
import '../../models/review_request.dart';
import '../../services/review_controller.dart';
import '../../widgets/status_chip.dart';
import '../chat/chat_screen.dart';

class RequestDetailScreen extends StatelessWidget {
  const RequestDetailScreen({
    super.key,
    required this.requestId,
    this.isNew = false,
  });

  final String requestId;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    final ReviewController reviews = context.watch<ReviewController>();
    final ReviewRequest? request = reviews.findById(requestId);

    if (request == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Request details')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'This request is no longer available.',
              style: TextStyle(color: AppColors.muted),
            ),
          ),
        ),
      );
    }

    final Diagnosis? diagnosis = request.diagnosis;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Request details'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Chat with expert about this case',
            onPressed: () => _openChat(context, request),
            icon: const Icon(Icons.chat_bubble_outline_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: <Widget>[
          if (isNew)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.success.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.check_circle_outline_rounded,
                      color: AppColors.success, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      diagnosis != null
                          ? 'Your photo was analysed successfully.'
                          : (reviews.notice ??
                              'Your request was submitted and queued for expert review.'),
                      style: const TextStyle(fontSize: 12.5, color: AppColors.ink),
                    ),
                  ),
                ],
              ),
            ),
          _Photo(request: request),
          const SizedBox(height: 16),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '${request.crop} · ${request.region}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
              ),
              StatusChip(status: request.status),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Submitted ${formatDateTime(request.createdAt)}',
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          if (request.symptoms.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
            _InfoBlock(
              icon: Icons.notes_rounded,
              title: 'Reported symptoms',
              child: Text(
                request.symptoms,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.ink,
                  height: 1.45,
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (diagnosis != null)
            _DiagnosisCard(diagnosis: diagnosis)
          else
            _PendingCard(
              request: request,
              retrying: reviews.isRetrying(request.id),
              lastAttempt: reviews.lastSyncAttempt,
              canRetry: AppConfig.usesMl &&
                  request.imagePath != null &&
                  File(request.imagePath!).existsSync(),
              onRetry: () => _retryDiagnosis(context, request.id),
            ),
          if (request.expertNote != null && request.expertNote!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 16),
            _InfoBlock(
              icon: Icons.verified_user_outlined,
              title: 'Expert note',
              child: Text(
                request.expertNote!,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.ink,
                  height: 1.45,
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () => _openChat(context, request),
            icon: const Icon(Icons.forum_outlined, size: 20),
            label: const Text('Discuss this case with an expert'),
          ),
        ],
      ),
    );
  }

  void _openChat(BuildContext context, ReviewRequest request) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(caseRequest: request),
      ),
    );
  }

  Future<void> _retryDiagnosis(BuildContext context, String requestId) async {
    final ReviewController reviews = context.read<ReviewController>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool ok = await reviews.retryDiagnosis(requestId);
    if (!context.mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Diagnosis ready — the AI result is now attached to this case.'
              : 'The AI service is still unavailable. The case remains queued for '
                  'expert review.',
        ),
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({required this.request});

  final ReviewRequest request;

  @override
  Widget build(BuildContext context) {
    final bool hasImage =
        request.imagePath != null && File(request.imagePath!).existsSync();

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: AspectRatio(
        aspectRatio: 16 / 10,
        child: hasImage
            ? Image.file(File(request.imagePath!), fit: BoxFit.cover)
            : Container(
                color: AppColors.primary.withValues(alpha: 0.07),
                child: const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(Icons.eco_rounded, size: 42, color: AppColors.primary),
                    SizedBox(height: 8),
                    Text(
                      'No photo attached',
                      style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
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
                  diagnosis.advisory,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.ink,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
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
  const _PendingCard({
    required this.request,
    required this.retrying,
    required this.lastAttempt,
    required this.canRetry,
    required this.onRetry,
  });

  final ReviewRequest request;
  final bool retrying;
  final DateTime? lastAttempt;
  final bool canRetry;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final bool hasPhoto =
        request.imagePath != null && File(request.imagePath!).existsSync();

    final String message;
    if (!hasPhoto) {
      message = 'No photo is attached, so this case can only be reviewed by an '
          'agronomist. You can still discuss it in the case chat.';
    } else if (!AppConfig.usesMl) {
      message = 'AI analysis is not configured in this build. An agronomist will '
          'review your photo and symptoms, then reply with a diagnosis and advice.';
    } else {
      message = 'The AI service could not analyse this photo yet. You can retry '
          'now, or leave the case queued for an agronomist.';
    }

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
          const Row(
            children: <Widget>[
              Icon(Icons.schedule_rounded, size: 18, color: AppColors.warning),
              SizedBox(width: 6),
              Text(
                'Queued for expert review',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColors.muted,
              height: 1.45,
            ),
          ),
          if (lastAttempt != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              'Last AI attempt ${timeAgo(lastAttempt!)}',
              style: const TextStyle(fontSize: 11, color: AppColors.muted),
            ),
          ],
          if (canRetry) ...<Widget>[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: retrying ? null : onRetry,
              icon: retrying
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded, size: 18),
              label: Text(retrying ? 'Retrying AI analysis…' : 'Retry AI analysis'),
            ),
          ],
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
