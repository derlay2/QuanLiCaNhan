import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../utils/app_log.dart';
import '../utils/image_crop.dart';

/// Mở màn hình cắt ảnh. Trả về vùng đã chọn, hoặc `null` khi quay lại.
Future<CropArea?> showImageCrop(
  BuildContext context,
  String path, {
  CropArea initial = CropArea.whole,
}) => Navigator.of(context).push<CropArea>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => ImageCropScreen(path: path, initial: initial),
  ),
);

class ImageCropScreen extends StatefulWidget {
  const ImageCropScreen({
    super.key,
    required this.path,
    this.initial = CropArea.whole,
  });

  final String path;
  final CropArea initial;

  @override
  State<ImageCropScreen> createState() => _ImageCropScreenState();
}

class _ImageCropScreenState extends State<ImageCropScreen> {
  ui.Image? _image;
  bool _failed = false;
  late CropArea _area = widget.initial;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  Future<void> _decode() async {
    try {
      final image = await ImageCrop.decode(widget.path);
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() => _image = image);
    } catch (error, stackTrace) {
      AppLog.error('image_crop_screen', error, stackTrace);
      if (mounted) {
        setState(() => _failed = true);
      }
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return Theme(
      data: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Theme.of(context).colorScheme.primary,
          brightness: Brightness.dark,
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          title: const Text('Cắt ảnh'),
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: Text(
                  'Kéo góc hoặc cạnh khung để chỉ giữ phần cần đọc.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
              ),
              Expanded(
                child: _failed
                    ? const Center(
                        child: Text(
                          'Không mở được ảnh này.',
                          style: TextStyle(color: Colors.white),
                        ),
                      )
                    : image == null
                    ? const Center(child: CircularProgressIndicator())
                    : _CropFrame(
                        image: image,
                        area: _area,
                        onChanged: (area) => setState(() => _area = area),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Xoay ảnh',
                      onPressed: image == null
                          ? null
                          : () => setState(() => _area = _area.rotated()),
                      icon: const Icon(Icons.rotate_90_degrees_cw_outlined),
                    ),
                    TextButton(
                      onPressed: image == null || _area.isFullFrame
                          ? null
                          : () => setState(
                              () => _area = CropArea(turns: _area.turns),
                            ),
                      child: const Text('Cả ảnh'),
                    ),
                    const Spacer(),
                    FilledButton.icon(
                      onPressed: image == null
                          ? null
                          : () => Navigator.of(context).pop(_area),
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: const Text('Đọc ảnh'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ảnh với khung cắt kéo được: bốn góc, bốn cạnh, hoặc cả khung.
class _CropFrame extends StatefulWidget {
  const _CropFrame({
    required this.image,
    required this.area,
    required this.onChanged,
  });

  final ui.Image image;
  final CropArea area;
  final ValueChanged<CropArea> onChanged;

  @override
  State<_CropFrame> createState() => _CropFrameState();
}

class _CropFrameState extends State<_CropFrame> {
  /// Chạm cách góc hoặc cạnh chừng này vẫn tính là nắm trúng.
  static const _reach = 32.0;

  /// Khung không nhỏ hơn mức này, để bốn góc vẫn nắm được.
  static const _smallest = 64.0;

  /// Chừa lề để góc khung không nằm ở mép màn hình, nơi vuốt là quay lại.
  static const _margin = 28.0;

  late Rect _start;
  late Offset _from;
  bool _left = false, _top = false, _right = false, _bottom = false;

  Rect _toScreen(Rect photo) {
    final rect = widget.area.rect;
    return Rect.fromLTRB(
      photo.left + rect.left * photo.width,
      photo.top + rect.top * photo.height,
      photo.left + rect.right * photo.width,
      photo.top + rect.bottom * photo.height,
    );
  }

  void _grab(Offset at, Rect photo) {
    final frame = _start = _toScreen(photo);
    _from = at;
    _left = _top = _right = _bottom = false;
    if (!frame.inflate(_reach).contains(at)) {
      return;
    }
    final toLeft = (at.dx - frame.left).abs();
    final toRight = (at.dx - frame.right).abs();
    final toTop = (at.dy - frame.top).abs();
    final toBottom = (at.dy - frame.bottom).abs();
    // Khung nhỏ thì hai cạnh đều trong tầm: lấy cạnh gần hơn.
    _left = toLeft <= _reach && toLeft <= toRight;
    _right = toRight <= _reach && !_left;
    _top = toTop <= _reach && toTop <= toBottom;
    _bottom = toBottom <= _reach && !_top;
    if (!_left && !_right && !_top && !_bottom) {
      _left = _top = _right = _bottom = true; // giữa khung: dời cả khung
    }
  }

  void _drag(Offset at, Rect photo) {
    if (!_left && !_right && !_top && !_bottom) {
      return;
    }
    final delta = at - _from;
    Rect next;
    if (_left && _right) {
      next = _start.shift(
        Offset(
          delta.dx.clamp(photo.left - _start.left, photo.right - _start.right),
          delta.dy.clamp(photo.top - _start.top, photo.bottom - _start.bottom),
        ),
      );
    } else {
      final minWidth = math.min(_smallest, _start.width);
      final minHeight = math.min(_smallest, _start.height);
      next = Rect.fromLTRB(
        _left
            ? (_start.left + delta.dx).clamp(
                photo.left,
                _start.right - minWidth,
              )
            : _start.left,
        _top
            ? (_start.top + delta.dy).clamp(
                photo.top,
                _start.bottom - minHeight,
              )
            : _start.top,
        _right
            ? (_start.right + delta.dx).clamp(
                _start.left + minWidth,
                photo.right,
              )
            : _start.right,
        _bottom
            ? (_start.bottom + delta.dy).clamp(
                _start.top + minHeight,
                photo.bottom,
              )
            : _start.bottom,
      );
    }
    widget.onChanged(
      CropArea(
        turns: widget.area.turns,
        rect: Rect.fromLTRB(
          (next.left - photo.left) / photo.width,
          (next.top - photo.top) / photo.height,
          (next.right - photo.left) / photo.width,
          (next.bottom - photo.top) / photo.height,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final box = Offset.zero & constraints.biggest;
        final sideways = widget.area.turns.isOdd;
        final size = Size(
          (sideways ? widget.image.height : widget.image.width).toDouble(),
          (sideways ? widget.image.width : widget.image.height).toDouble(),
        );
        final shown = applyBoxFit(
          BoxFit.contain,
          size,
          box.deflate(_margin).size,
        ).destination;
        final photo = Alignment.center.inscribe(shown, box);
        return GestureDetector(
          key: const ValueKey('crop-frame'),
          behavior: HitTestBehavior.opaque,
          onPanDown: (details) => _grab(details.localPosition, photo),
          onPanUpdate: (details) => _drag(details.localPosition, photo),
          child: Stack(
            children: [
              Positioned.fromRect(
                rect: photo,
                child: RotatedBox(
                  quarterTurns: widget.area.turns,
                  child: RawImage(
                    image: widget.image,
                    fit: BoxFit.fill,
                    filterQuality: FilterQuality.medium,
                  ),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _FramePainter(photo, _toScreen(photo)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _FramePainter extends CustomPainter {
  const _FramePainter(this.photo, this.frame);

  final Rect photo;
  final Rect frame;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(photo)
        ..addRect(frame),
      Paint()..color = Colors.black.withValues(alpha: 0.6),
    );
    // Viền đen dưới viền trắng, để thấy khung cả trên ảnh giấy trắng.
    for (final (color, width) in [(Colors.black54, 4.0), (Colors.white, 2.0)]) {
      canvas.drawRect(
        frame,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = color,
      );
    }
    for (final corner in [
      frame.topLeft,
      frame.topRight,
      frame.bottomLeft,
      frame.bottomRight,
    ]) {
      canvas
        ..drawCircle(corner, 11, Paint()..color = Colors.black54)
        ..drawCircle(corner, 9, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.frame != frame || old.photo != photo;
}
