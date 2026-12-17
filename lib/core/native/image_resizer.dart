import 'dart:ffi' as ffi;
import 'dart:io';
import 'package:ffi/ffi.dart';
import 'package:path/path.dart' as path;

typedef _WinResizePngNative =
    ffi.Int32 Function(
      ffi.Pointer<Utf8> src,
      ffi.Pointer<Utf8> dst,
      ffi.Int32 width,
      ffi.Int32 height,
    );
typedef _WinResizePngDart =
    int Function(
      ffi.Pointer<Utf8> src,
      ffi.Pointer<Utf8> dst,
      int width,
      int height,
    );

typedef _GdkPixbufNewFromFileNative =
    ffi.Pointer<ffi.Void> Function(
      ffi.Pointer<Utf8> filename,
      ffi.Pointer<ffi.Pointer<ffi.Void>> error,
    );
typedef _GdkPixbufNewFromFileDart =
    ffi.Pointer<ffi.Void> Function(
      ffi.Pointer<Utf8> filename,
      ffi.Pointer<ffi.Pointer<ffi.Void>> error,
    );

typedef _GdkPixbufScaleSimpleNative =
    ffi.Pointer<ffi.Void> Function(
      ffi.Pointer<ffi.Void> src,
      ffi.Int32 destWidth,
      ffi.Int32 destHeight,
      ffi.Int32 interpType,
    );
typedef _GdkPixbufScaleSimpleDart =
    ffi.Pointer<ffi.Void> Function(
      ffi.Pointer<ffi.Void> src,
      int destWidth,
      int destHeight,
      int interpType,
    );

typedef _GdkPixbufSavevNative =
    ffi.Int32 Function(
      ffi.Pointer<ffi.Void> pixbuf,
      ffi.Pointer<Utf8> filename,
      ffi.Pointer<Utf8> type,
      ffi.Pointer<ffi.Pointer<Utf8>> optionKeys,
      ffi.Pointer<ffi.Pointer<Utf8>> optionValues,
      ffi.Pointer<ffi.Pointer<ffi.Void>> error,
    );
typedef _GdkPixbufSavevDart =
    int Function(
      ffi.Pointer<ffi.Void> pixbuf,
      ffi.Pointer<Utf8> filename,
      ffi.Pointer<Utf8> type,
      ffi.Pointer<ffi.Pointer<Utf8>> optionKeys,
      ffi.Pointer<ffi.Pointer<Utf8>> optionValues,
      ffi.Pointer<ffi.Pointer<ffi.Void>> error,
    );

typedef _GObjectUnrefNative = ffi.Void Function(ffi.Pointer<ffi.Void> object);
typedef _GObjectUnrefDart = void Function(ffi.Pointer<ffi.Void> object);

class NativeImageResizer {
  NativeImageResizer._();

  static bool _winTried = false;
  static _WinResizePngDart? _winResize;

  static bool _linuxTried = false;
  static _GdkPixbufNewFromFileDart? _gdkNewFromFile;
  static _GdkPixbufScaleSimpleDart? _gdkScaleSimple;
  static _GdkPixbufSavevDart? _gdkSavev;
  static _GObjectUnrefDart? _gUnref;

  static void _initWin() {
    if (_winTried) return;
    _winTried = true;
    final exeDir = path.dirname(Platform.resolvedExecutable);
    final candidates = [
      path.join(exeDir, 'gallevr_core.dll'),
      'gallevr_core.dll',
    ];
    for (final c in candidates) {
      if (File(c).existsSync() || c == 'gallevr_core.dll') {
        try {
          final lib = ffi.DynamicLibrary.open(c);
          _winResize =
              lib
                  .lookup<ffi.NativeFunction<_WinResizePngNative>>(
                    'gallevr_resize_png',
                  )
                  .asFunction();
          return;
        } catch (_) {}
      }
    }
  }

  static void _initLinux() {
    if (_linuxTried) return;
    _linuxTried = true;
    try {
      final pixbufLib = ffi.DynamicLibrary.open('libgdk_pixbuf-2.0.so.0');
      final gobjLib = ffi.DynamicLibrary.open('libgobject-2.0.so.0');
      _gdkNewFromFile =
          pixbufLib
              .lookup<ffi.NativeFunction<_GdkPixbufNewFromFileNative>>(
                'gdk_pixbuf_new_from_file',
              )
              .asFunction();
      _gdkScaleSimple =
          pixbufLib
              .lookup<ffi.NativeFunction<_GdkPixbufScaleSimpleNative>>(
                'gdk_pixbuf_scale_simple',
              )
              .asFunction();
      _gdkSavev =
          pixbufLib
              .lookup<ffi.NativeFunction<_GdkPixbufSavevNative>>(
                'gdk_pixbuf_savev',
              )
              .asFunction();
      _gUnref =
          gobjLib
              .lookup<ffi.NativeFunction<_GObjectUnrefNative>>('g_object_unref')
              .asFunction();
    } catch (_) {}
  }

  static bool resizeToPngSync(
    String srcPath,
    String dstPath,
    int width,
    int height,
  ) {
    if (Platform.isWindows) {
      _initWin();
      final fn = _winResize;
      if (fn == null) return false;
      final srcPtr = srcPath.toNativeUtf8();
      final dstPtr = dstPath.toNativeUtf8();
      try {
        return fn(srcPtr, dstPtr, width, height) == 1;
      } finally {
        calloc.free(srcPtr);
        calloc.free(dstPtr);
      }
    } else if (Platform.isLinux) {
      _initLinux();
      final newFromFile = _gdkNewFromFile;
      final scaleSimple = _gdkScaleSimple;
      final savev = _gdkSavev;
      final unref = _gUnref;
      if (newFromFile == null ||
          scaleSimple == null ||
          savev == null ||
          unref == null) {
        return false;
      }

      final srcPtr = srcPath.toNativeUtf8();
      final dstPtr = dstPath.toNativeUtf8();
      final typePtr = 'png'.toNativeUtf8();
      final keyPtr = 'compression'.toNativeUtf8();
      final valPtr = '1'.toNativeUtf8();
      final keys = calloc<ffi.Pointer<Utf8>>(2);
      final vals = calloc<ffi.Pointer<Utf8>>(2);
      keys[0] = keyPtr;
      keys[1] = ffi.nullptr;
      vals[0] = valPtr;
      vals[1] = ffi.nullptr;
      try {
        final orig = newFromFile(srcPtr, ffi.nullptr);
        if (orig == ffi.nullptr) return false;
        final scaled = scaleSimple(orig, width, height, 3);
        unref(orig);
        if (scaled == ffi.nullptr) return false;
        try {
          return savev(scaled, dstPtr, typePtr, keys, vals, ffi.nullptr) != 0;
        } finally {
          unref(scaled);
        }
      } finally {
        calloc.free(keys);
        calloc.free(vals);
        calloc.free(keyPtr);
        calloc.free(valPtr);
        calloc.free(srcPtr);
        calloc.free(dstPtr);
        calloc.free(typePtr);
      }
    }
    return false;
  }
}
