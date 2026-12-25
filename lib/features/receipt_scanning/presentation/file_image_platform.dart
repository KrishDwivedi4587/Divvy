/// A file-backed [ImageProvider], on the platforms that have files.
///
/// Android reads a just-picked photo straight from its file, so it is never
/// loaded into memory twice. A browser has no files: its photos always carry
/// their bytes, so this is never called there, and says so if it is.
///
/// Keeping `dart:io` behind this seam is what stops widgets from calling
/// `Image.file`, which throws on the web.
library;

export 'file_image_native.dart'
    if (dart.library.js_interop) 'file_image_web.dart';
