import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data' show ByteData;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../features/chat/utils/image_edit_renderer.dart';
import '../../icons/lucide_adapter.dart';
import '../../l10n/app_localizations.dart';
import '../../utils/app_directories.dart';
import 'ios_tactile.dart';
import 'snackbar.dart';

/// Returns a staged crop for the caller's existing avatar persistence flow.
Future<String?> cropAvatarPhoto(BuildContext context, String path) async {
  return _cropPhoto(context, path, directoryName: 'avatar_crops');
}

Future<String?> cropWallpaperPhoto(BuildContext context, String path) {
  final screen = MediaQuery.sizeOf(context);
  return _cropPhoto(
    context,
    path,
    directoryName: 'wallpaper_crops',
    frameAspectRatio: screen.aspectRatio,
  );
}

Future<String?> _cropPhoto(
  BuildContext context,
  String path, {
  required String directoryName,
  double? frameAspectRatio,
}) async {
  final bytes = await Navigator.of(context).push<ByteData>(
    MaterialPageRoute(
      builder: (_) =>
          _PhotoCropPage(path: path, frameAspectRatio: frameAspectRatio),
    ),
  );
  if (bytes == null) return null;
  final cache = await AppDirectories.getCacheDirectory();
  final directory = Directory(p.join(cache.path, directoryName));
  await directory.create(recursive: true);
  final output = File(p.join(directory.path, '${const Uuid().v4()}.png'));
  await output.writeAsBytes(
    bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
  );
  return output.path;
}

class _PhotoCropPage extends StatefulWidget {
  const _PhotoCropPage({required this.path, this.frameAspectRatio});

  final String path;
  final double? frameAspectRatio;

  @override
  State<_PhotoCropPage> createState() => _PhotoCropPageState();
}

class _PhotoCropPageState extends State<_PhotoCropPage> {
  ui.Image? _photo;
  bool _failed = false;
  bool _saving = false;
  double _zoom = 1;
  double _startZoom = 1;
  // Store the image offset relative to the crop width so rotation or a
  // screen-size change doesn't move the selected region of the photo.
  Offset _offset = Offset.zero;
  Offset _lastFocal = Offset.zero;
  double get _aspectRatio => widget.frameAspectRatio ?? 1;
  bool get _circle => widget.frameAspectRatio == null;

  @override
  void initState() {
    super.initState();
    unawaited(_loadPhoto());
  }

  Future<void> _loadPhoto() async {
    try {
      final photo = await ImageEditRenderer.decode(widget.path, maxEdge: 4096);
      if (!mounted) {
        photo.dispose();
        return;
      }
      setState(() => _photo = photo);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _photo?.dispose();
    super.dispose();
  }

  Size _sizeAt(double zoom) {
    final photo = _photo!;
    final scale =
        zoom * math.max(1 / photo.width, 1 / (_aspectRatio * photo.height));
    return Size(photo.width * scale, photo.height * scale);
  }

  void _movePhoto(ScaleUpdateDetails details, Rect crop) {
    final focal = (details.localFocalPoint - crop.center) / crop.width;
    final zoom = (_startZoom * details.scale).clamp(1.0, 8.0);
    final offset = focal + (_offset - _lastFocal) * (zoom / _zoom);
    _lastFocal = focal;
    final size = _sizeAt(zoom);
    final maxX = math.max(0.0, (size.width - 1) / 2);
    final maxY = math.max(0.0, (size.height - 1 / _aspectRatio) / 2);
    setState(() {
      _zoom = zoom;
      _offset = Offset(
        offset.dx.clamp(-maxX, maxX),
        offset.dy.clamp(-maxY, maxY),
      );
    });
  }

  Future<void> _save() async {
    final photo = _photo;
    if (_saving || photo == null) return;
    setState(() => _saving = true);
    final longEdge = _circle ? 512 : 1440;
    final width = (longEdge * math.min(1.0, _aspectRatio)).round();
    final height = (longEdge / math.max(1.0, _aspectRatio)).round();
    final frame = Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble());
    final size = _sizeAt(_zoom);
    final center = frame.center + _offset * frame.width;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    if (_circle) canvas.clipPath(Path()..addOval(frame));
    canvas.drawImageRect(
      photo,
      Rect.fromLTWH(0, 0, photo.width.toDouble(), photo.height.toDouble()),
      Rect.fromCenter(
        center: center,
        width: size.width * frame.width,
        height: size.height * frame.width,
      ),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    try {
      final cropped = await picture.toImage(width, height);
      final ByteData? bytes;
      try {
        bytes = await cropped.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        cropped.dispose();
      }
      if (bytes == null) {
        throw StateError('The cropped image could not be encoded');
      }
      if (mounted) Navigator.of(context).pop(bytes);
    } catch (_) {
      if (!mounted) return;
      showAppSnackBar(
        context,
        message: AppLocalizations.of(context)!.imageEditorProcessFailed,
        type: NotificationType.error,
      );
      setState(() => _saving = false);
    } finally {
      picture.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final photo = _photo;
    return Scaffold(
      backgroundColor: const Color(0xff141519),
      appBar: AppBar(
        backgroundColor: const Color(0xff141519),
        foregroundColor: Colors.white,
        centerTitle: true,
        title: Text(l10n.imageEditorToolCrop),
        leading: IosIconButton(
          icon: Lucide.AppBack,
          color: Colors.white,
          minSize: 44,
          tooltip: l10n.imageEditorCancel,
          onTap: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: photo == null
                  ? Center(
                      child: _failed
                          ? Text(
                              l10n.imageEditorProcessFailed,
                              style: const TextStyle(color: Colors.white),
                            )
                          : const CircularProgressIndicator(),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final viewport = constraints.biggest;
                        if (viewport.isEmpty) return const SizedBox.shrink();
                        final cropWidth =
                            math.min(
                              viewport.width,
                              viewport.height * _aspectRatio,
                            ) *
                            .8;
                        final crop = Rect.fromCenter(
                          center: viewport.center(Offset.zero),
                          width: cropWidth,
                          height: cropWidth / _aspectRatio,
                        );
                        final size = _sizeAt(_zoom);
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onScaleStart: (details) {
                            _startZoom = _zoom;
                            _lastFocal =
                                (details.localFocalPoint - crop.center) /
                                crop.width;
                          },
                          onScaleUpdate: (details) => _movePhoto(details, crop),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Positioned.fromRect(
                                rect: Rect.fromCenter(
                                  center: crop.center + _offset * cropWidth,
                                  width: size.width * cropWidth,
                                  height: size.height * cropWidth,
                                ),
                                child: RawImage(image: photo, fit: BoxFit.fill),
                              ),
                              IgnorePointer(
                                child: CustomPaint(
                                  painter: _PhotoCropMask(
                                    crop,
                                    circle: _circle,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: photo == null || _saving ? null : _save,
                  child: Text(l10n.imageEditorDone),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoCropMask extends CustomPainter {
  const _PhotoCropMask(this.frame, {required this.circle});

  final Rect frame;
  final bool circle;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = circle
        ? (Path()..addOval(frame))
        : (Path()..addRect(frame));
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(outline, Offset.zero);
    canvas.drawPath(path, Paint()..color = Colors.black54);
    canvas.drawPath(
      outline,
      Paint()
        ..color = Colors.white
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_PhotoCropMask oldDelegate) =>
      oldDelegate.frame != frame || oldDelegate.circle != circle;
}
