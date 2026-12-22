import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../core/error_text.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../l10n/app_localizations.dart';
import '../../models/reference.dart';
import '../../models/submission.dart';
import '../../services/api_client.dart';
import '../../services/submission_controller.dart';
import '../../widgets/error_banner.dart';
import '../../widgets/labeled_dropdown.dart';
import '../../widgets/primary_button.dart';

/// Capture a leaf photo, tag it with crop and region, and send it to the
/// server, which diagnoses it and queues it for agronomist review.
class RequestReviewScreen extends StatefulWidget {
  const RequestReviewScreen({super.key});

  @override
  State<RequestReviewScreen> createState() => _RequestReviewScreenState();
}

class _RequestReviewScreenState extends State<RequestReviewScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _symptoms = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  /// Loads crops and regions once; the form waits on it (FutureBuilder).
  late Future<void> _referenceData = _loadReferenceData();

  Crop? _crop;
  Region? _region;
  XFile? _photo;

  /// The picked photo, read once for both the preview and the upload.
  Uint8List? _photoBytes;
  bool _picking = false;
  ApiException? _submitError;

  @override
  void dispose() {
    _symptoms.dispose();
    super.dispose();
  }

  Future<void> _loadReferenceData() => context.read<SubmissionController>().loadReferenceData();

  Future<void> _chooseSource() async {
    final AppLocalizations l = AppLocalizations.of(context);
    FocusScope.of(context).unfocus();
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                l.addLeafPhoto,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
            ListTile(
              leading: Icon(Icons.photo_camera_outlined, color: context.palette.brand),
              title: Text(l.takePhoto),
              subtitle: Text(l.takePhotoSubtitle),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            ListTile(
              leading: Icon(Icons.photo_library_outlined, color: context.palette.brand),
              title: Text(l.chooseGallery),
              subtitle: Text(l.chooseGallerySubtitle),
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
    final AppLocalizations l = AppLocalizations.of(context);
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
      if (!mounted) return;
      if (bytes.isEmpty) {
        _snack(l.imageUnreadable);
        return;
      }
      if (bytes.length > AppConfig.maxUploadBytes) {
        _snack(l.imageTooLarge);
        return;
      }
      setState(() {
        _photo = file;
        _photoBytes = bytes;
        _submitError = null;
      });
      _formKey.currentState?.validate();
    } catch (_) {
      if (mounted) _snack(l.pickerFailed);
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final AppLocalizations l = AppLocalizations.of(context);

    setState(() => _submitError = null);
    final SubmissionController controller = context.read<SubmissionController>();
    try {
      final Submission created = await controller.create(
        cropId: _crop!.id,
        regionId: _region?.id,
        description: _symptoms.text,
        imageBytes: _photoBytes!,
        filename: _photo!.name,
      );
      if (!mounted) return;
      _snack(l.requestSent);
      Navigator.of(context).pushReplacementNamed(
        Routes.requestDetail,
        arguments: RequestDetailArgs(created.id, isNew: true),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _submitError = error);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final Validators validators = Validators(l);
    final SubmissionController controller = context.watch<SubmissionController>();
    final bool busy = controller.submitting;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.navNewCheck),
        actions: <Widget>[
          if (_photo != null && !busy)
            IconButton(
              tooltip: l.removePhoto,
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
          Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: <Widget>[
                FormField<Uint8List>(
                  validator: (_) => _photoBytes == null ? l.validationPhotoRequired : null,
                  builder: (FormFieldState<Uint8List> field) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      _PhotoPicker(
                        imageBytes: _photoBytes,
                        picking: _picking,
                        hasError: field.hasError,
                        onTap: busy ? null : _chooseSource,
                      ),
                      if (field.hasError)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(start: 12, top: 6),
                          child: Text(
                            field.errorText!,
                            style: TextStyle(color: p.danger, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _SectionLabel(icon: Icons.eco_outlined, label: l.cropDetails),
                const SizedBox(height: 10),
                FutureBuilder<void>(
                  future: _referenceData,
                  builder: (BuildContext context, AsyncSnapshot<void> snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snapshot.hasError) {
                      return ErrorBanner(
                        message: apiErrorText(l, snapshot.error!),
                        onRetry: () => setState(() => _referenceData = _loadReferenceData()),
                      );
                    }
                    return Column(
                      children: <Widget>[
                        LabeledDropdown<Crop>(
                          label: l.cropLabel,
                          hint: l.selectCrop,
                          icon: Icons.grass_rounded,
                          value: _crop,
                          items: controller.crops,
                          itemLabel: (Crop crop) => crop.name,
                          validator: validators.required<Crop>(l.validationCropRequired),
                          onChanged: busy ? null : (Crop? value) => setState(() => _crop = value),
                        ),
                        const SizedBox(height: 12),
                        LabeledDropdown<Region>(
                          label: l.regionLabel,
                          icon: Icons.place_outlined,
                          value: _region,
                          items: controller.regions,
                          itemLabel: (Region region) => region.label,
                          hint: controller.regions.isEmpty ? l.noRegions : l.regionHint,
                          onChanged: busy || controller.regions.isEmpty
                              ? null
                              : (Region? value) => setState(() => _region = value),
                        ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _symptoms,
                  enabled: !busy,
                  minLines: 3,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  validator: validators.maxLength(AppConfig.maxSymptomsLength),
                  decoration: InputDecoration(
                    labelText: l.symptomsLabel,
                    hintText: l.symptomsHint,
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 18),
                const _AiNotice(),
                if (_submitError != null) ...<Widget>[
                  const SizedBox(height: 14),
                  ErrorBanner(
                    message: _submitError!.fieldErrors['image'] ?? apiErrorText(l, _submitError!),
                  ),
                ],
                const SizedBox(height: 22),
                PrimaryButton(
                  label: l.submitForDiagnosis,
                  icon: Icons.auto_awesome_rounded,
                  loading: busy,
                  onPressed: busy || controller.crops.isEmpty ? null : _submit,
                ),
                const SizedBox(height: 10),
                Text(
                  l.privacyNote,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: p.muted),
                ),
              ],
            ),
          ),
          if (busy)
            Container(
              color: Colors.black.withValues(alpha: 0.3),
              alignment: Alignment.center,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const CircularProgressIndicator(),
                    const SizedBox(height: 14),
                    Text(
                      l.uploading,
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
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
    required this.hasError,
    required this.onTap,
  });

  final Uint8List? imageBytes;
  final bool picking;
  final bool hasError;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l = AppLocalizations.of(context);
    final AppPalette p = context.palette;
    final bool hasImage = imageBytes != null;
    final Color borderColor = hasError
        ? p.danger
        : hasImage
            ? p.border
            : p.brand.withValues(alpha: 0.4);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      // The border animates to red when the form asks for a photo.
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        height: 210,
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: borderColor, width: hasImage ? 1 : 1.6),
        ),
        clipBehavior: Clip.antiAlias,
        child: picking
            ? const Center(child: CircularProgressIndicator())
            : hasImage
                ? Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      Image.memory(imageBytes!, fit: BoxFit.cover),
                      PositionedDirectional(
                        end: 10,
                        bottom: 10,
                        child: Material(
                          color: Colors.black.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(20),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                const Icon(Icons.edit_outlined, color: Colors.white, size: 15),
                                const SizedBox(width: 5),
                                Text(
                                  l.changePhoto,
                                  style: const TextStyle(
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
                          color: (hasError ? p.danger : p.brand).withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.add_a_photo_outlined,
                          color: hasError ? p.danger : p.brand,
                          size: 28,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        l.addLeafPhoto,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink),
                      ),
                      const SizedBox(height: 3),
                      Text(l.photoHint, style: TextStyle(fontSize: 12.5, color: p.muted)),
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
    final AppPalette p = context.palette;
    return Row(
      children: <Widget>[
        Icon(icon, size: 18, color: p.brand),
        const SizedBox(width: 6),
        Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: p.ink)),
      ],
    );
  }
}

class _AiNotice extends StatelessWidget {
  const _AiNotice();

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: p.brand.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.brand.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(Icons.info_outline_rounded, size: 18, color: p.brand),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              AppLocalizations.of(context).aiNotice,
              style: TextStyle(fontSize: 12, color: p.ink, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}
