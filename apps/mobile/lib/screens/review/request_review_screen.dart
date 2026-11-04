import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../core/theme.dart';
import '../../models/review_request.dart';
import '../../services/auth_controller.dart';
import '../../services/image_store.dart';
import '../../services/review_controller.dart';
import '../../widgets/labeled_dropdown.dart';
import '../../widgets/primary_button.dart';
import 'request_detail_screen.dart';

/// Capture a leaf photo, tag it with crop/region, and submit it for AI
/// diagnosis and (when needed) expert review.
class RequestReviewScreen extends StatefulWidget {
  const RequestReviewScreen({super.key});

  @override
  State<RequestReviewScreen> createState() => _RequestReviewScreenState();
}

class _RequestReviewScreenState extends State<RequestReviewScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _symptoms = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  String? _crop;
  String? _region;
  String? _imagePath;
  bool _picking = false;

  @override
  void initState() {
    super.initState();
    _region = context.read<AuthController>().user?.region;
  }

  @override
  void dispose() {
    _symptoms.dispose();
    super.dispose();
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
      final XFile? file = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 88,
      );
      if (file == null) return;

      final String saved = await ImageStore.persist(file.path);
      final File savedFile = File(saved);
      final bool exists = await savedFile.exists();
      final int size = exists ? await savedFile.length() : 0;

      if (!mounted) return;
      if (!exists || size == 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('The selected image could not be read. Please try another photo.'),
          ),
        );
        return;
      }
      if (size > AppConfig.maxUploadBytes) {
        await savedFile.delete();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'That image is larger than 15 MB. Please choose a smaller photo.',
            ),
          ),
        );
        return;
      }

      setState(() => _imagePath = saved);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not open the camera or gallery. Check app permissions.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_crop == null || _region == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a crop and a region first.')),
      );
      return;
    }

    final ReviewController reviews = context.read<ReviewController>();
    final ReviewRequest? request = await reviews.createRequest(
      crop: _crop!,
      region: _region!,
      symptoms: _symptoms.text,
      imagePath: _imagePath,
    );

    if (!mounted) return;
    if (request == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(reviews.error ?? 'Could not submit your request.')),
      );
      return;
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => RequestDetailScreen(requestId: request.id, isNew: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ReviewController reviews = context.watch<ReviewController>();
    final bool busy = reviews.submitting;

    return Scaffold(
      appBar: AppBar(
        title: const Text('New sickness review'),
        actions: <Widget>[
          if (_imagePath != null && !busy)
            IconButton(
              tooltip: 'Remove photo',
              onPressed: () => setState(() => _imagePath = null),
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: Stack(
        children: <Widget>[
          Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: <Widget>[
                _PhotoPicker(
                  imagePath: _imagePath,
                  picking: _picking,
                  onTap: busy ? null : _chooseSource,
                ),
                const SizedBox(height: 18),
                const _SectionLabel(
                  icon: Icons.eco_outlined,
                  label: 'Crop details',
                ),
                const SizedBox(height: 10),
                LabeledDropdown(
                  label: 'Crop',
                  icon: Icons.grass_rounded,
                  value: _crop,
                  items: AppConfig.crops,
                  onChanged: (String? value) => setState(() => _crop = value),
                ),
                const SizedBox(height: 12),
                LabeledDropdown(
                  label: 'Region',
                  icon: Icons.place_outlined,
                  value: _region,
                  items: AppConfig.regions,
                  onChanged: (String? value) => setState(() => _region = value),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _symptoms,
                  minLines: 3,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Symptoms (optional)',
                    hintText: 'e.g. yellow spots on lower leaves, spreading for 5 days',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 18),
                const _AiNotice(),
                const SizedBox(height: 22),
                PrimaryButton(
                  label: 'Submit for diagnosis',
                  icon: Icons.auto_awesome_rounded,
                  loading: busy,
                  onPressed: busy ? null : _submit,
                ),
                const SizedBox(height: 10),
                Text(
                  _imagePath == null
                      ? 'Without a photo the case is queued directly for expert review.'
                      : 'Your photo is analysed on the AgriSense ML service. If it is '
                          'unreachable, the case is queued for expert review instead.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
                ),
              ],
            ),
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
                      'Analysing your leaf photo…',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'This usually takes a few seconds.',
                      style: TextStyle(fontSize: 11.5, color: AppColors.muted),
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
    required this.imagePath,
    required this.picking,
    required this.onTap,
  });

  final String? imagePath;
  final bool picking;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bool hasImage = imagePath != null && File(imagePath!).existsSync();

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
                      Image.file(File(imagePath!), fit: BoxFit.cover),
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
