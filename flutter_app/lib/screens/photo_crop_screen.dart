/// Square crop for a profile photo, before it goes to the server.
///
/// The server squares whatever it receives with a centre `cover` crop, which
/// decapitates a lot of portraits. This lets the user say which square they
/// meant. Deliberately written against InteractiveViewer + dart:ui rather than
/// pulling in image_cropper: that package brings uCrop and TOCropViewController
/// with it, and this project has already lost time to CocoaPods/SPM conflicts
/// on iOS. Nothing here needs a platform channel.
library;

import '../theme/type_scale.dart';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../theme/cartoon.dart';
import '../widgets/game_chrome.dart' show gameButton, gamePillDecoration;
import '../l10n/app_localizations.dart';

/// Scale that makes [image] cover a [viewport]-sized square. `cover`, not
/// `contain`: it is what keeps the square full at every pan position, so the
/// export can never come back with blank corners.
double coverScaleFor(Size image, double viewport) {
  final byWidth = viewport / image.width;
  final byHeight = viewport / image.height;
  return byWidth > byHeight ? byWidth : byHeight;
}

/// Transform that centres a cover-scaled image in the square.
Matrix4 centredCoverTransform(Size scaledChild, double viewport) {
  return Matrix4.identity()..translateByDouble(
    (viewport - scaledChild.width) / 2,
    (viewport - scaledChild.height) / 2,
    0,
    1,
  );
}

/// Which part of the SOURCE image the viewport square is showing.
///
/// Split out of the widget and exported because this is the part that is easy
/// to get subtly wrong — off by the cover scale, or by the centring
/// translation — and impossible to eyeball from the rendered result.
Rect visibleSourceRect({
  required Matrix4 transform,
  required double viewport,
  required double coverScale,
  required Size imageSize,
}) {
  final inverse = Matrix4.tryInvert(transform);
  if (inverse == null) return Rect.zero;
  // Viewport square -> child coordinates...
  final visible = MatrixUtils.transformRect(
    inverse,
    Rect.fromLTWH(0, 0, viewport, viewport),
  );
  // ...then child -> source pixels. Clamped because a fractional rounding out
  // of bounds makes drawImageRect sample garbage along the edge.
  return Rect.fromLTRB(
    (visible.left / coverScale).clamp(0, imageSize.width),
    (visible.top / coverScale).clamp(0, imageSize.height),
    (visible.right / coverScale).clamp(0, imageSize.width),
    (visible.bottom / coverScale).clamp(0, imageSize.height),
  );
}

/// Redraw [src] of [image] as a [size]² JPEG.
///
/// JPEG, not the PNG dart:ui would hand back: a 512² PNG of an actual photo
/// runs ~700KB — bigger than the original the picker gave us — while the same
/// frame as JPEG is ~55KB, and the server re-encodes to JPEG regardless. The
/// PNG was pure upload cost, paid on the user's mobile connection.
Future<Uint8List?> renderSquare(
  ui.Image image,
  Rect src, {
  double size = 512,
  int quality = 85,
}) async {
  if (src.width <= 0 || src.height <= 0) return null;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawImageRect(
    image,
    src,
    Rect.fromLTWH(0, 0, size, size),
    Paint()..filterQuality = FilterQuality.high,
  );
  final picture = recorder.endRecording();
  ui.Image? out;
  try {
    final edge = size.toInt();
    out = await picture.toImage(edge, edge);
    // Raw pixels rather than PNG: encoding to PNG only to decode it again
    // would cost time and buy nothing.
    final data = await out.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return null;
    final frame = img.Image.fromBytes(
      width: edge,
      height: edge,
      bytes: data.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    return img.encodeJpg(frame, quality: quality);
  } finally {
    out?.dispose();
    picture.dispose();
  }
}

/// Pops [Uint8List] JPEG bytes of the chosen square, or null on cancel.
class PhotoCropScreen extends StatefulWidget {
  final Uint8List bytes;
  const PhotoCropScreen({super.key, required this.bytes});

  @override
  State<PhotoCropScreen> createState() => _PhotoCropScreenState();
}

class _PhotoCropScreenState extends State<PhotoCropScreen> {
  /// Edge of the exported square. Matches the server's own resize, so the
  /// round trip neither upscales nor throws away detail the user framed.
  static const double _outputSize = 512;

  final TransformationController _controller = TransformationController();
  ui.Image? _image;
  bool _failed = false;
  bool _busy = false;

  // Viewport edge and the scale that makes the image cover it. Recomputed on
  // layout so a rotation doesn't leave the transform describing a stale box.
  double _viewport = 0;
  double _coverScale = 1;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void dispose() {
    _controller.dispose();
    _image?.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    try {
      final image = await decodeImageFromList(widget.bytes);
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() => _image = image);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// Fit the image over the viewport and centre it.
  void _layout(double viewport) {
    final image = _image;
    if (image == null || viewport <= 0) return;
    final size = Size(image.width.toDouble(), image.height.toDouble());
    final cover = coverScaleFor(size, viewport);
    if (_viewport == viewport && _coverScale == cover) return;
    _viewport = viewport;
    _coverScale = cover;
    _controller.value = centredCoverTransform(
      Size(size.width * cover, size.height * cover),
      viewport,
    );
  }

  Future<Uint8List?> _export() async {
    final image = _image;
    if (image == null || _viewport <= 0) return null;
    final src = visibleSourceRect(
      transform: _controller.value,
      viewport: _viewport,
      coverScale: _coverScale,
      imageSize: Size(image.width.toDouble(), image.height.toDouble()),
    );
    return renderSquare(image, src, size: _outputSize);
  }

  Future<void> _confirm() async {
    if (_busy) return;
    setState(() => _busy = true);
    final bytes = await _export();
    if (!mounted) return;
    if (bytes == null) {
      setState(() => _busy = false);
      return;
    }
    Navigator.pop(context, bytes);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context);
    final canConfirm = _image != null && !_busy;
    return Scaffold(
      body: CartoonBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Row(
                  children: [
                    CartoonPressable(
                      scale: 0.88,
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Cartoon.paper,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Cartoon.ink, width: 2),
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          color: Cartoon.ink,
                          size: 26,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        l10n.profilePhotoCropTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Cartoon.text(size: TypeScale.headline),
                      ),
                    ),
                    gameButton(
                      l10n.commonConfirm,
                      canConfirm ? _confirm : null,
                      color: Cartoon.green,
                      height: 44,
                      size: TypeScale.title,
                      hPad: 18,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(child: _buildStage()),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: gamePillDecoration(radius: 16),
                  child: Text(
                    l10n.profilePhotoCropHint,
                    textAlign: TextAlign.center,
                    style: Cartoon.userText(
                      size: TypeScale.body,
                      weight: FontWeight.w600,
                      color: Cartoon.ink.withValues(alpha: 0.78),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStage() {
    if (_failed) {
      return Text(
        L10n.of(context).profilePhotoUploadFailed,
        style: Cartoon.userText(size: TypeScale.bodyLarge, color: Cartoon.red),
      );
    }
    final image = _image;
    if (image == null) {
      return const CartoonLoader();
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = constraints.maxWidth < constraints.maxHeight
            ? constraints.maxWidth
            : constraints.maxHeight;
        // During layout, not after: the first frame must already be centred or
        // the user sees the image jump.
        _layout(side);
        final childW = image.width * _coverScale;
        final childH = image.height * _coverScale;
        return SizedBox(
          width: side,
          height: side,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Cartoon.ink, width: 2.5),
              boxShadow: [BoxShadow(color: Cartoon.ink, offset: Offset(0, 3))],
            ),
            clipBehavior: Clip.antiAlias,
            child: InteractiveViewer(
              transformationController: _controller,
              // Zero margin is what forbids panning past the edges, so the
              // square stays covered and the export has no blank corners.
              boundaryMargin: EdgeInsets.zero,
              constrained: false,
              minScale: 1,
              maxScale: 5,
              child: SizedBox(
                width: childW,
                height: childH,
                child: RawImage(image: image, fit: BoxFit.fill),
              ),
            ),
          ),
        );
      },
    );
  }
}
