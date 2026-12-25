import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/constants/spacing.dart';
import '../../../shared/providers/app_providers.dart';
import '../../bills/application/bill_draft_notifier.dart';
import '../../bills/domain/receipt_storage.dart';
import 'file_image_platform.dart';

/// A stored receipt as an [ImageProvider], on every platform.
///
/// It reads the photo's bytes from [ReceiptStorage] (a file on Android,
/// IndexedDB in a browser) and decodes them, so the widgets that show a stored
/// receipt never need to know which. It is keyed by the storage and the
/// receipt's path, which is what lets Flutter's image cache keep the decoded
/// image across rebuilds and scrolling: a list that scrolls back to a row does
/// not read or decode its photo again.
///
/// Wrap it in [ResizeImage] to decode at a smaller size (a thumbnail), so a
/// 2000-pixel photo is never held in memory just to fill a 44-pixel box.
class StoredReceiptProvider extends ImageProvider<StoredReceiptProvider> {
  const StoredReceiptProvider(this.storage, this.relativePath);

  final ReceiptStorage storage;
  final String relativePath;

  @override
  Future<StoredReceiptProvider> obtainKey(ImageConfiguration configuration) =>
      Future.value(this);

  @override
  ImageStreamCompleter loadImage(
    StoredReceiptProvider key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _decode(decode),
      scale: 1,
      debugLabel: relativePath,
    );
  }

  Future<ui.Codec> _decode(ImageDecoderCallback decode) async {
    final bytes = await storage.read(relativePath);
    if (bytes == null || bytes.isEmpty) {
      // The image stream turns this into the widget's error state.
      throw StateError('Receipt photo not found: $relativePath');
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    return decode(buffer);
  }

  @override
  bool operator ==(Object other) =>
      other is StoredReceiptProvider &&
      identical(other.storage, storage) &&
      other.relativePath == relativePath;

  @override
  int get hashCode => Object.hash(identityHashCode(storage), relativePath);
}

/// A photo that has just been picked and is not saved yet, as an
/// [ImageProvider]: from its bytes in a browser, from its file on Android.
ImageProvider draftPhotoProvider({required String path, Uint8List? bytes}) =>
    bytes != null ? MemoryImage(bytes) : fileImage(path);

/// Shows an image with a loading state, and a calm "couldn't show this photo"
/// instead of an exception if it is missing, corrupted or not an image.
///
/// [cacheWidth] decodes the image no wider than that many pixels, which is what
/// keeps memory low for thumbnails and previews.
class ReceiptImage extends StatelessWidget {
  const ReceiptImage({
    required this.image,
    this.fit = BoxFit.contain,
    this.cacheWidth,
    this.compact = false,
    super.key,
  });

  final ImageProvider image;
  final BoxFit fit;

  /// Decode at this width to keep memory down for large photos.
  final int? cacheWidth;

  /// For thumbnails too small to hold the full "couldn't show this photo"
  /// message: a failure shows just an icon.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Image(
      image: ResizeImage.resizeIfNeeded(cacheWidth, null, image),
      fit: fit,
      gaplessPlayback: true,
      frameBuilder: (context, child, frame, loadedSync) {
        if (loadedSync || frame != null) return child;
        return const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      },
      errorBuilder: (context, error, stack) => compact
          ? Center(
              child: Icon(
                Icons.broken_image_outlined,
                size: 20,
                color: context.colors.textTertiary,
                semanticLabel: "Couldn't show this photo",
              ),
            )
          : const ReceiptUnavailable(),
    );
  }
}

/// The photo on the bill being built (not saved yet).
class DraftReceiptImage extends ConsumerWidget {
  const DraftReceiptImage({
    this.fit = BoxFit.contain,
    this.cacheWidth,
    this.compact = false,
    super.key,
  });

  final BoxFit fit;
  final int? cacheWidth;
  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = ref.watch(billDraftProvider.select((d) => d.imagePath));
    final bytes = ref.watch(billDraftProvider.select((d) => d.imageBytes));
    if (path == null) return const ReceiptUnavailable();
    return ReceiptImage(
      image: draftPhotoProvider(path: path, bytes: bytes),
      fit: fit,
      cacheWidth: cacheWidth,
      compact: compact,
    );
  }
}

class ReceiptUnavailable extends StatelessWidget {
  const ReceiptUnavailable({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.broken_image_outlined, color: c.textTertiary, size: 32),
            const SizedBox(height: Space.sm),
            Text(
              "Couldn't show this photo",
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// A saved bill's receipt, by its relative path.
class StoredReceiptImage extends ConsumerWidget {
  const StoredReceiptImage({
    required this.relativePath,
    this.fit = BoxFit.contain,
    this.cacheWidth,
    super.key,
  });

  final String relativePath;
  final BoxFit fit;
  final int? cacheWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ReceiptImage(
      image: StoredReceiptProvider(
        ref.watch(receiptStorageProvider),
        relativePath,
      ),
      fit: fit,
      cacheWidth: cacheWidth,
    );
  }
}

/// A small receipt preview for list rows. A bill without a photo (or whose
/// photo is missing) gets a quiet placeholder of the same size, so every row
/// lines up and nothing ever shows an error box at this size.
///
/// The photo is decoded at thumbnail size (three times the box, for dense
/// screens), never at full size.
class ReceiptThumb extends ConsumerWidget {
  const ReceiptThumb({this.relativePath, this.width = 44, super.key});

  final String? relativePath;
  final double width;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final placeholder = Icon(
      Icons.receipt_long_outlined,
      size: 20,
      color: c.textTertiary,
    );
    final path = relativePath;
    final Widget child = path == null
        ? placeholder
        : Image(
            image: ResizeImage.resizeIfNeeded(
              (width * 3).round(),
              null,
              StoredReceiptProvider(ref.watch(receiptStorageProvider), path),
            ),
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) => placeholder,
          );
    return ExcludeSemantics(
      child: Container(
        width: width,
        height: width * 1.25,
        decoration: BoxDecoration(
          color: c.surfaceMuted,
          borderRadius: BorderRadius.circular(Corners.sm),
          border: Border.all(color: c.border),
        ),
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.center,
        child: child,
      ),
    );
  }
}

/// Full-screen, pinch to zoom, on black.
class ReceiptViewer extends StatelessWidget {
  const ReceiptViewer({required this.image, super.key});

  final Widget image;

  static Future<void> show(BuildContext context, Widget image) {
    return Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ReceiptViewer(image: image),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: Center(child: image),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(Space.sm),
                child: IconButton.filled(
                  tooltip: 'Close',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white24,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
