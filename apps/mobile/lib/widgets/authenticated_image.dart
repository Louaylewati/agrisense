import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../services/submission_controller.dart';

/// A submission photo. Photos are private on the server, so they are fetched
/// with the farmer's token rather than as a plain network image, and kept in
/// memory so lists do not download them again on every rebuild.
class AuthenticatedImage extends StatefulWidget {
  const AuthenticatedImage({super.key, required this.url, this.fit = BoxFit.cover});

  final String? url;
  final BoxFit fit;

  static final Map<String, Future<Uint8List>> _cache = <String, Future<Uint8List>>{};

  /// Forget cached photos, e.g. when the account changes.
  static void clearCache() => _cache.clear();

  @override
  State<AuthenticatedImage> createState() => _AuthenticatedImageState();
}

class _AuthenticatedImageState extends State<AuthenticatedImage> {
  Future<Uint8List>? _bytes;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _bytes ??= _load();
  }

  @override
  void didUpdateWidget(AuthenticatedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _bytes = _load();
  }

  Future<Uint8List>? _load() {
    final String? url = widget.url;
    if (url == null) return null;
    final SubmissionController controller = context.read<SubmissionController>();
    return AuthenticatedImage._cache.putIfAbsent(
      url,
      () => controller.imageBytes(url)
        // A failed download should be retried next time, not cached.
        ..catchError((Object _) {
          AuthenticatedImage._cache.remove(url);
          return Uint8List(0);
        }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Future<Uint8List>? bytes = _bytes;
    if (bytes == null) return const _Placeholder(icon: Icons.eco_rounded);

    return FutureBuilder<Uint8List>(
      future: bytes,
      builder: (BuildContext context, AsyncSnapshot<Uint8List> snapshot) {
        if (snapshot.hasError) {
          return const _Placeholder(icon: Icons.broken_image_outlined);
        }
        if (!snapshot.hasData) {
          return const _Placeholder(loading: true);
        }
        return Image.memory(
          snapshot.data!,
          fit: widget.fit,
          gaplessPlayback: true,
          errorBuilder: (BuildContext context, Object error, StackTrace? stack) =>
              const _Placeholder(icon: Icons.broken_image_outlined),
        );
      },
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({this.icon, this.loading = false});

  final IconData? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final AppPalette p = context.palette;
    return Container(
      color: p.brand.withValues(alpha: 0.08),
      alignment: Alignment.center,
      child: loading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(icon, color: p.brand),
    );
  }
}
