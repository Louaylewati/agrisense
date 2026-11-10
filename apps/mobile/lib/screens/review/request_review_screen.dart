import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../core/theme.dart';
import '../../models/reference.dart';
import '../../models/submission.dart';
import '../../services/api_client.dart';
import '../../services/submission_controller.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/labeled_dropdown.dart';
import '../../widgets/primary_button.dart';
import 'request_detail_screen.dart';

/// Capture a leaf photo, tag it with crop and region, and send it to the
/// server, which diagnoses it and queues it for agronomist review.
class RequestReviewScreen extends StatefulWidget {
  const RequestReviewScreen({super.key});

  @override
  State<RequestReviewScreen> createState() => _RequestReviewScreenState();
}

class _RequestReviewScreenState extends State<RequestReviewScreen> {
  final TextEditingController _symptoms = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  Crop? _crop;
  Region? _region;
  XFile? _photo;

  /// The picked photo, read once for both the preview and the upload.
  Uint8List? _photoBytes;
  bool _picking = false;
  String? _referenceError;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _loadReferenceData();
  }

  @override
  void dispose() {
    _symptoms.dispose();
    super.dispose();
  }

  Future<void> _loadReferenceData() async {
    setState(() => _referenceError = null);
    try {
      await context.read<SubmissionController>().loadReferenceData();
    } on ApiException catch (error) {
      if (mounted) setState(() => _referenceError = error.message);
    }
  }

  Future<void> _chooseSource() async {
    FocusScope.of(context).unfocus();
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Padding(
              padding: EdgeInsets.only(bottom: 6),
              child: Text(
                'Add a leaf photo',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined, color: AppColors.primary),
              title: const Text('Take a photo'),
              subtitle: const Text('Use the phone camera'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined, color: AppColors.primary),
              title: const Text('Choose from gallery'),
              subtitle: const Text('Pick an existing picture'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null) return;
    await _pick(source);
  }

  Future<void> _pick(ImageSource source) async {
    setState(() => _picking = true);
    try {
      // Downscaled and re-compressed on the phone, which keeps uploads well under
      // the server's 5 MB limit and fast on rural connections.
      final XFile? file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (file == null) return;

      final Uint8List bytes = await file.readAsBytes();
      final int size = bytes.length;
      if (!mounted) return;
      if (size == 0) {
        _snack('The selected image could not be read. Please try another photo.');
        return;
      }
      if (size > AppConfig.maxUploadBytes) {
        _snack('That image is larger than 5 MB. Please choose a smaller photo.');
        return;
      }
      setState(() {
        _photo = file;
        _photoBytes = bytes;
        _submitError = null;
      });
    } catch (_) {
      if (mounted) _snack('Could not open the camera or gallery. Check app permissions.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final XFile? photo = _photo;
    final Uint8List? bytes = _photoBytes;
    final Crop? crop = _crop;
    if (photo == null || bytes == null) {
      _snack('Add a photo of the affected leaf first.');
      return;
    }
    if (crop == null) {
      _snack('Select the crop first.');
      return;
    }

    setState(() => _submitError = null);
    final SubmissionController controller = context.read<SubmissionController>();
    try {
      final Submission created = await controller.create(
        cropId: crop.id,
        regionId: _region?.id,
        description: _symptoms.text,
        imageBytes: bytes,
        filename: photo.name,
      );
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => RequestDetailScreen(submissionId: created.id, isNew: true),
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _submitError = error.fieldErrors['image'] ?? error.message);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final SubmissionController controller = context.watch<SubmissionController>();
    final bool busy = controller.submitting;
    final bool referenceReady = controller.crops.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Check a crop'),
        actions: <Widget>[
          if (_photo != null && !busy)
            IconButton(
              tooltip: 'Remove photo',
              onPressed: () => setState(() {
                _photo = null;
                _photoBytes = null;
              }),
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: Stack(
        children: <Widget>[
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: <Widget>[
              _PhotoPicker(
                imageBytes: _photoBytes,
                picking: _picking,
                onTap: busy ? null : _chooseSource,
              ),
              const SizedBox(height: 18),
              const _SectionLabel(
                icon: Icons.eco_outlined,
                label: 'Crop details',
              ),
              const SizedBox(height: 10),
              if (_referenceError != null) ...<Widget>[
                ErrorBanner(message: _referenceError!),
                TextButton.icon(
                  onPressed: _loadReferenceData,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Try again'),
                ),
              ] else if (!referenceReady)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...<Widget>[
                LabeledDropdown<Crop>(
                  label: 'Crop',
                  icon: Icons.grass_rounded,
                  value: _crop,
                  items: controller.crops,
                  itemLabel: (Crop crop) => crop.name,
                  onChanged: busy ? null : (Crop? value) => setState(() => _crop = value),
                ),
                const SizedBox(height: 12),
                LabeledDropdown<Region>(
                  label: 'Region (optional)',
                  icon: Icons.place_outlined,
                  value: _region,
                  items: controller.regions,
                  itemLabel: (Region region) => region.label,
                  hint: controller.regions.isEmpty ? 'No regions configured yet' : 'Select your region',
                  onChanged: busy || controller.regions.isEmpty
                      ? null
                      : (Region? value) => setState(() => _region = value),
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _symptoms,
                enabled: !busy,
                minLines: 3,
                maxLines: 5,
                maxLength: 5000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Symptoms (optional)',
                  hintText: 'e.g. yellow spots on lower leaves, spreading for 5 days',
                  alignLabelWithHint: true,
                  counterText: '',
                ),
              ),
              const SizedBox(height: 18),
              const _AiNotice(),
              if (_submitError != null) ...<Widget>[
                const SizedBox(height: 14),
                ErrorBanner(message: _submitError!),
              ],
              const SizedBox(height: 22),
              PrimaryButton(
                label: 'Submit for diagnosis',
                icon: Icons.auto_awesome_rounded,
                loading: busy,
                onPressed: busy || !referenceReady ? null : _submit,
              ),
              const SizedBox(height: 10),
              const Text(
                'Your photo is stored privately on the AgriSense server. Only you '
                'and the agronomists can see it.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ],
          ),
          if (busy)
            Container(
              color: Colors.black.withValues(alpha: 0.25),
              alignment: Alignment.center,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    CircularProgressIndicator(),
                    SizedBox(height: 14),
                    Text(
                      'Uploading your leaf photo…',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PhotoPicker extends StatelessWidget {
  const _PhotoPicker({
    required this.imageBytes,
    required this.picking,
    required this.onTap,
  });

  final Uint8List? imageBytes;
  final bool picking;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool hasImage = imageBytes != null;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 210,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: hasImage ? AppColors.border : AppColors.primary.withValues(alpha: 0.35),
            width: hasImage ? 1 : 1.4,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: picking
            ? const Center(child: CircularProgressIndicator())
            : hasImage
                ? Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      Image.memory(imageBytes!, fit: BoxFit.cover),
                      Positioned(
                        right: 10,
                        bottom: 10,
                        child: Material(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(20),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(Icons.edit_outlined, color: Colors.white, size: 15),
                                SizedBox(width: 5),
                                Text(
                                  'Change photo',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Container(
                        width: 58,
                        height: 58,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.add_a_photo_outlined,
                          color: AppColors.primary,
                          size: 28,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Add a leaf photo',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'Take a clear close-up of the affected leaf',
                        style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                      ),
                    ],
                  ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
      ],
    );
  }
}

class _AiNotice extends StatelessWidget {
  const _AiNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.15)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.info_outline_rounded, size: 18, color: AppColors.primary),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'AI results are decision support, not a definitive diagnosis. '
              'An agronomist can review the case and confirm the result.',
              style: TextStyle(fontSize: 12, color: AppColors.ink, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
