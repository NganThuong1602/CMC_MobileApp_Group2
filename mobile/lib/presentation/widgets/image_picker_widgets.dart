import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/di/injection_container.dart';
import '../../core/theme/app_theme.dart';
import '../../data/datasources/remote/remote_api_datasource.dart';

String _extractUploadError(Object error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['message'] != null) {
      final msg = data['message'];
      return msg is List ? msg.join(', ') : msg.toString();
    }
    return 'Không thể kết nối Backend để tải ảnh lên Cloudinary (${error.type.name})';
  }
  return error.toString();
}

/// Hộp thoại Căn chỉnh ảnh (Crop & Pan/Zoom) chuẩn Mobile App:
/// - Nếu là Avatar (`isSquareAvatar: true`): Khung cắt hình Ô Vuông (1:1).
/// - Nếu là Background / Ảnh bìa (`isSquareAvatar: false`): Khung cắt Hình chữ nhật (16:9).
/// - Hỗ trợ kéo thả trực tiếp (trái, phải, lên, xuống), phóng to / thu nhỏ (1.0x - 4.0x)
///   kèm thanh trượt Zoom và các nút điều hướng tinh chỉnh.
class _ImageCropAdjustDialog extends StatefulWidget {
  final Uint8List imageBytes;
  final bool isSquareAvatar;
  final double? aspectRatio;
  final String title;

  const _ImageCropAdjustDialog({
    required this.imageBytes,
    required this.isSquareAvatar,
    this.aspectRatio,
    required this.title,
  });

  @override
  State<_ImageCropAdjustDialog> createState() => _ImageCropAdjustDialogState();
}

class _ImageCropAdjustDialogState extends State<_ImageCropAdjustDialog> {
  final GlobalKey _cropBoundaryKey = GlobalKey();
  double _scale = 1.0;
  double _baseScale = 1.0;
  Offset _offset = Offset.zero;
  bool _exporting = false;
  double? _imageAspectRatio;

  @override
  void initState() {
    super.initState();
    _readImageAspectRatio();
  }

  Future<void> _readImageAspectRatio() async {
    ui.Codec? codec;
    try {
      codec = await ui.instantiateImageCodec(widget.imageBytes);
      final frame = await codec.getNextFrame();
      final ratio = frame.image.width / frame.image.height;
      frame.image.dispose();
      codec.dispose();
      codec = null;
      if (mounted && ratio.isFinite && ratio > 0) {
        setState(() => _imageAspectRatio = ratio);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _imageAspectRatio = widget.isSquareAvatar
              ? 1.0
              : (widget.aspectRatio ?? (16.0 / 9.0));
        });
      }
    } finally {
      codec?.dispose();
    }
  }

  void _resetTransform() {
    setState(() {
      _scale = 1.0;
      _baseScale = 1.0;
      _offset = Offset.zero;
    });
  }

  Future<void> _confirmCrop() async {
    if (!mounted || _exporting) return;
    setState(() => _exporting = true);
    try {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      if (!mounted) return;
      final boundary = _cropBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        Navigator.of(context).pop(null);
        return;
      }
      final ui.Image image = await boundary.toImage(pixelRatio: 2.2);
      final ByteData? byteData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (!mounted) return;
      if (byteData == null) {
        Navigator.of(context).pop(null);
        return;
      }
      Navigator.of(context).pop(byteData.buffer.asUint8List());
    } catch (_) {
      if (mounted) Navigator.of(context).pop(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final tt = context.appTextStyles;
    final media = MediaQuery.of(context);
    final maxCanvasWidth = math.min(media.size.width - 64, 300.0);
    final maxCanvasHeight = math.min(media.size.height * 0.46, 400.0);
    final targetAspectRatio =
        widget.isSquareAvatar ? 1.0 : (widget.aspectRatio ?? (16.0 / 9.0));
    final imageAspectRatio = _imageAspectRatio;

    if (imageAspectRatio == null) {
      return AlertDialog(
        title: Text('Căn chỉnh ảnh', style: tt.dialogTitle),
        content: const SizedBox(
          height: 180,
          child: Center(child: CircularProgressIndicator()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(null),
            child: const Text('Huỷ'),
          ),
        ],
      );
    }

    final canvasWidth = math.min(
      maxCanvasWidth,
      maxCanvasHeight * imageAspectRatio,
    );
    final canvasHeight = canvasWidth / imageAspectRatio;
    final cropWidth = math.min(canvasWidth, canvasHeight * targetAspectRatio);
    final cropHeight = cropWidth / targetAspectRatio;
    final cropRect = Rect.fromCenter(
      center: Offset(canvasWidth / 2, canvasHeight / 2),
      width: cropWidth,
      height: cropHeight,
    );

    Offset clampOffset(Offset nextOffset, double scale) {
      final maxX = math.max(0.0, (canvasWidth * scale - cropWidth) / 2);
      final maxY = math.max(0.0, (canvasHeight * scale - cropHeight) / 2);
      return Offset(
        nextOffset.dx.clamp(-maxX, maxX).toDouble(),
        nextOffset.dy.clamp(-maxY, maxY).toDouble(),
      );
    }

    Widget imageAtCanvasSize() => Image.memory(
          widget.imageBytes,
          width: canvasWidth,
          height: canvasHeight,
          fit: BoxFit.fill,
        );

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      title: Text('Căn chỉnh ảnh', style: tt.dialogTitle),
      content: SizedBox(
        width: maxCanvasWidth + 16,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onScaleStart: (_) {
                    _baseScale = _scale;
                  },
                  onScaleUpdate: (details) {
                    final nextScale = (details.scale - 1.0).abs() > 0.01
                        ? (_baseScale * details.scale)
                            .clamp(1.0, 4.0)
                            .toDouble()
                        : _scale;
                    final nextOffset = Offset(
                      _offset.dx + details.focalPointDelta.dx,
                      _offset.dy + details.focalPointDelta.dy,
                    );
                    setState(() {
                      _scale = nextScale;
                      _offset = clampOffset(nextOffset, nextScale);
                    });
                  },
                  child: SizedBox(
                    width: canvasWidth,
                    height: canvasHeight,
                    child: Stack(
                      clipBehavior: Clip.hardEdge,
                      children: [
                        Positioned(
                          left: _offset.dx,
                          top: _offset.dy,
                          width: canvasWidth,
                          height: canvasHeight,
                          child: Transform.scale(
                            scale: _scale,
                            alignment: Alignment.center,
                            child: imageAtCanvasSize(),
                          ),
                        ),
                        Positioned(
                          left: cropRect.left,
                          top: cropRect.top,
                          width: cropWidth,
                          height: cropHeight,
                          child: ClipRect(
                            child: RepaintBoundary(
                              key: _cropBoundaryKey,
                              child: Stack(
                                clipBehavior: Clip.hardEdge,
                                children: [
                                  Positioned(
                                    left: _offset.dx - cropRect.left,
                                    top: _offset.dy - cropRect.top,
                                    width: canvasWidth,
                                    height: canvasHeight,
                                    child: Transform.scale(
                                      scale: _scale,
                                      alignment: Alignment.center,
                                      child: imageAtCanvasSize(),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: IgnorePointer(
                            child: CustomPaint(
                              painter: _CropMaskPainter(
                                cropRect: cropRect,
                                maskColor: cs.scrim.withValues(alpha: 0.58),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: cropRect.left,
                          top: cropRect.top,
                          width: cropWidth,
                          height: cropHeight,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                border: Border.all(color: cs.primary, width: 2),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: CustomPaint(
                                painter: _CropGridOverlayPainter(
                                  lineColor:
                                      cs.onPrimary.withValues(alpha: 0.55),
                                  showCircleGuide: widget.isSquareAvatar,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Ảnh gốc được giữ nguyên. Di chuyển hoặc phóng to để chọn phần nằm trong khung.',
                textAlign: TextAlign.center,
                style: tt.captionMuted,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Thu nhỏ',
                    onPressed: () {
                      setState(() {
                        _scale = (_scale - 0.15).clamp(1.0, 4.0).toDouble();
                        _offset = clampOffset(_offset, _scale);
                      });
                    },
                    icon: Icon(Icons.remove_circle_outline, color: cs.primary),
                  ),
                  Expanded(
                    child: Slider(
                      value: _scale.clamp(1.0, 4.0).toDouble(),
                      min: 1.0,
                      max: 4.0,
                      onChanged: (value) {
                        setState(() {
                          _scale = value;
                          _offset = clampOffset(_offset, _scale);
                        });
                      },
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Phóng to',
                    onPressed: () {
                      setState(() {
                        _scale = (_scale + 0.15).clamp(1.0, 4.0).toDouble();
                        _offset = clampOffset(_offset, _scale);
                      });
                    },
                    icon: Icon(Icons.add_circle_outline, color: cs.primary),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Đặt lại',
                    onPressed: _resetTransform,
                    icon: Icon(Icons.refresh_rounded, color: cs.primary),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _exporting ? null : () => Navigator.of(context).pop(null),
          child: const Text('Huỷ'),
        ),
        ElevatedButton(
          onPressed: _exporting ? null : _confirmCrop,
          child: Text(_exporting ? 'Đang xử lý...' : 'Xác nhận'),
        ),
      ],
    );
  }
}

class _CropMaskPainter extends CustomPainter {
  final Rect cropRect;
  final Color maskColor;

  const _CropMaskPainter({required this.cropRect, required this.maskColor});

  @override
  void paint(Canvas canvas, Size size) {
    final fullPath = Path()..addRect(Offset.zero & size);
    final cropPath = Path()..addRect(cropRect);
    final outsidePath = Path.combine(
      PathOperation.difference,
      fullPath,
      cropPath,
    );
    canvas.drawPath(outsidePath, Paint()..color = maskColor);
  }

  @override
  bool shouldRepaint(covariant _CropMaskPainter oldDelegate) =>
      oldDelegate.cropRect != cropRect || oldDelegate.maskColor != maskColor;
}

class _CropGridOverlayPainter extends CustomPainter {
  final Color lineColor;
  final bool showCircleGuide;

  const _CropGridOverlayPainter({
    required this.lineColor,
    required this.showCircleGuide,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 1.0
      ..style = PaintingStyle.stroke;

    // Lưới 3x3
    final thirdW = size.width / 3;
    final thirdH = size.height / 3;
    for (int i = 1; i <= 2; i++) {
      canvas.drawLine(
        Offset(thirdW * i, 0),
        Offset(thirdW * i, size.height),
        paint,
      );
      canvas.drawLine(
        Offset(0, thirdH * i),
        Offset(size.width, thirdH * i),
        paint,
      );
    }

    if (showCircleGuide) {
      canvas.drawCircle(
        Offset(size.width / 2, size.height / 2),
        (math.min(size.width, size.height) / 2) - 4,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CropGridOverlayPainter oldDelegate) {
    return oldDelegate.lineColor != lineColor ||
        oldDelegate.showCircleGuide != showCircleGuide;
  }
}

/// Widget chọn 1 ảnh duy nhất (dùng cho Avatar, Ảnh bìa Profile, Ảnh bìa Quán):
/// Hỗ trợ song song 2 lựa chọn:
/// 1. Tải ảnh từ Thiết bị (Thư viện / Camera) -> Mở bước Căn chỉnh ảnh (Ô vuông cho Avatar, Hình chữ nhật cho Background) -> Cloudinary -> trả về HTTPS URL.
/// 2. Nhập trực tiếp URL ảnh (https://...).
class SingleImagePickerField extends StatefulWidget {
  final String label;
  final String? initialUrl;
  final ValueChanged<String> onChanged;
  final bool isCircularPreview;
  final double? aspectRatio;
  final String? hintText;

  const SingleImagePickerField({
    super.key,
    required this.label,
    required this.onChanged,
    this.initialUrl,
    this.isCircularPreview = false,
    this.aspectRatio,
    this.hintText,
  });

  @override
  State<SingleImagePickerField> createState() => _SingleImagePickerFieldState();
}

class _SingleImagePickerFieldState extends State<SingleImagePickerField> {
  final ImagePicker _picker = ImagePicker();
  late final TextEditingController _urlCtrl;
  bool _uploading = false;
  String _currentUrl = '';

  @override
  void initState() {
    super.initState();
    _currentUrl = (widget.initialUrl ?? '').trim();
    _urlCtrl = TextEditingController(text: _currentUrl);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAndUpload(ImageSource source) async {
    try {
      final XFile? picked = await _picker.pickImage(
        source: source,
        imageQuality: 90,
        maxWidth: 1800,
      );
      if (picked == null || !mounted) return;

      final rawBytes = await picked.readAsBytes();
      if (!mounted) return;

      // Bước căn chỉnh ảnh (Ô vuông cho Avatar, Hình chữ nhật cho Background)
      final Uint8List? croppedBytes = await showDialog<Uint8List>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ImageCropAdjustDialog(
          imageBytes: rawBytes,
          isSquareAvatar: widget.isCircularPreview,
          aspectRatio: widget.aspectRatio,
          title: widget.label,
        ),
      );
      if (croppedBytes == null || !mounted) return;

      setState(() => _uploading = true);
      final uploadedUrl = await sl<RemoteApiDataSource>().uploadImageBytes(
        croppedBytes,
        filename: 'barbersmart_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      if (!mounted) return;

      if (uploadedUrl != null && uploadedUrl.isNotEmpty) {
        setState(() {
          _currentUrl = uploadedUrl;
          _urlCtrl.text = uploadedUrl;
          _uploading = false;
        });
        widget.onChanged(uploadedUrl);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: context.colorScheme.primary,
            content: const Text('Đã căn chỉnh và tải ảnh lên thành công!'),
          ),
        );
      } else {
        setState(() => _uploading = false);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: context.colorScheme.error,
          content: Text(_extractUploadError(e)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final ts = context.appTextStyles;
    final hasPreview = _currentUrl.startsWith('http');

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.label,
            style: ts.bodySmallStrong,
          ),
          const SizedBox(height: 10),
          Center(
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (widget.isCircularPreview)
                  CircleAvatar(
                    radius: 36,
                    backgroundColor: cs.primaryContainer,
                    backgroundImage:
                        hasPreview ? NetworkImage(_currentUrl) : null,
                    onBackgroundImageError: hasPreview ? (_, __) {} : null,
                    child: !hasPreview
                        ? Icon(
                            Icons.person_outline_rounded,
                            size: 34,
                            color: cs.primary,
                          )
                        : null,
                  )
                else
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: AspectRatio(
                      aspectRatio: widget.aspectRatio ?? (16.0 / 9.0),
                      child: Container(
                        width: double.infinity,
                        color: cs.primaryContainer,
                        child: hasPreview
                            ? Image.network(
                                _currentUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Center(
                                  child: Icon(
                                    Icons.broken_image_outlined,
                                    color: cs.onSurfaceVariant,
                                    size: 32,
                                  ),
                                ),
                              )
                            : Center(
                                child: Icon(
                                  Icons.image_outlined,
                                  color: cs.primary,
                                  size: 34,
                                ),
                              ),
                      ),
                    ),
                  ),
                if (_uploading)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cs.scrim,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: cs.onPrimary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _uploading
                      ? null
                      : () => _pickAndUpload(ImageSource.gallery),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                  icon: const Icon(Icons.photo_library_outlined, size: 17),
                  label: Text(
                    'Thư viện',
                    style: ts.badgePrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _uploading
                      ? null
                      : () => _pickAndUpload(ImageSource.camera),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                  icon: const Icon(Icons.camera_alt_outlined, size: 17),
                  label: Text(
                    'Camera',
                    style: ts.badgePrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _urlCtrl,
            onChanged: (val) {
              final trimmed = val.trim();
              setState(() => _currentUrl = trimmed);
              widget.onChanged(trimmed);
            },
            style: ts.bodySmallStrong,
            decoration: InputDecoration(
              fillColor: cs.surface,
              isDense: true,
              hintText:
                  widget.hintText ?? 'Hoặc dán URL ảnh trực tiếp (https://...)',
              prefixIcon: const Icon(Icons.link_rounded, size: 18),
              suffixIcon: _currentUrl.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 16),
                      onPressed: () {
                        _urlCtrl.clear();
                        setState(() => _currentUrl = '');
                        widget.onChanged('');
                      },
                    )
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// Widget chọn nhiều ảnh (dùng cho Đăng bài viết mới tối đa 5 ảnh & Bộ sưu tập ảnh Quán):
/// Hỗ trợ song song 2 lựa chọn:
/// 1. Chọn nhiều ảnh từ Thư viện / Chụp Camera -> Upload lên Cloudinary qua NestJS.
/// 2. Nhập trực tiếp URL ảnh rồi bấm "Thêm".
class MultiImagePickerField extends StatefulWidget {
  final String label;
  final List<String> initialUrls;
  final int maxImages;
  final ValueChanged<List<String>> onChanged;

  const MultiImagePickerField({
    super.key,
    required this.label,
    required this.onChanged,
    this.initialUrls = const [],
    this.maxImages = 5,
  });

  @override
  State<MultiImagePickerField> createState() => _MultiImagePickerFieldState();
}

class _MultiImagePickerFieldState extends State<MultiImagePickerField> {
  final ImagePicker _picker = ImagePicker();
  final TextEditingController _directUrlCtrl = TextEditingController();
  late List<String> _urls;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _urls = List<String>.from(widget.initialUrls);
  }

  @override
  void dispose() {
    _directUrlCtrl.dispose();
    super.dispose();
  }

  int get _remaining => math.max(0, widget.maxImages - _urls.length);

  Future<void> _pickGalleryMulti() async {
    if (_remaining <= 0) return;
    try {
      final pickedList = await _picker.pickMultiImage(
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (pickedList.isEmpty || !mounted) return;

      final allowedCount = math.min(_remaining, 5);
      final batch = pickedList.take(allowedCount).toList();

      setState(() => _uploading = true);
      final uploadedUrls = await sl<RemoteApiDataSource>().uploadImages(batch);
      if (!mounted) return;

      setState(() {
        _urls = [..._urls, ...uploadedUrls].take(widget.maxImages).toList();
        _uploading = false;
      });
      widget.onChanged(List<String>.unmodifiable(_urls));
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: context.colorScheme.error,
          content: Text(_extractUploadError(e)),
        ),
      );
    }
  }

  Future<void> _pickCameraSingle() async {
    if (_remaining <= 0) return;
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (picked == null || !mounted) return;

      setState(() => _uploading = true);
      final uploadedUrls =
          await sl<RemoteApiDataSource>().uploadImages([picked]);
      if (!mounted) return;

      setState(() {
        _urls = [..._urls, ...uploadedUrls].take(widget.maxImages).toList();
        _uploading = false;
      });
      widget.onChanged(List<String>.unmodifiable(_urls));
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: context.colorScheme.error,
          content: Text(_extractUploadError(e)),
        ),
      );
    }
  }

  void _addDirectUrl() {
    final raw = _directUrlCtrl.text.trim();
    if (raw.isEmpty) return;
    if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: context.colorScheme.error,
          content:
              const Text('URL ảnh phải bắt đầu bằng http:// hoặc https://'),
        ),
      );
      return;
    }
    if (_urls.length >= widget.maxImages) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: context.colorScheme.error,
          content: Text('Chỉ được đính kèm tối đa ${widget.maxImages} ảnh'),
        ),
      );
      return;
    }
    setState(() {
      _urls = [..._urls, raw];
      _directUrlCtrl.clear();
    });
    widget.onChanged(List<String>.unmodifiable(_urls));
  }

  void _removeAt(int index) {
    setState(() {
      _urls = List<String>.from(_urls)..removeAt(index);
    });
    widget.onChanged(List<String>.unmodifiable(_urls));
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final ts = context.appTextStyles;
    final canAddMore = _urls.length < widget.maxImages && !_uploading;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${widget.label} (${_urls.length}/${widget.maxImages})',
                  style: ts.bodySmallStrong,
                ),
              ),
              if (_uploading)
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: cs.primary,
                  ),
                ),
            ],
          ),
          if (_urls.isNotEmpty) ...[
            const SizedBox(height: 10),
            SizedBox(
              height: 78,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _urls.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (_, idx) => Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.network(
                        _urls[idx],
                        width: 76,
                        height: 76,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          width: 76,
                          height: 76,
                          color: cs.surfaceContainerHighest,
                          child: const Icon(Icons.broken_image_outlined),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 3,
                      right: 3,
                      child: GestureDetector(
                        onTap: () => _removeAt(idx),
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: cs.scrim,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: cs.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: canAddMore ? _pickGalleryMulti : null,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                  icon: const Icon(Icons.photo_library_outlined, size: 17),
                  label: Text(
                    'Từ Thiết bị',
                    style: ts.badgePrimary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: canAddMore ? _pickCameraSingle : null,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                  ),
                  icon: const Icon(Icons.camera_alt_outlined, size: 17),
                  label: Text(
                    'Chụp Camera',
                    style: ts.badgePrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _directUrlCtrl,
                  enabled: canAddMore,
                  onSubmitted: (_) => _addDirectUrl(),
                  style: ts.bodySmallStrong,
                  decoration: InputDecoration(
                    fillColor: cs.surface,
                    isDense: true,
                    hintText: 'Hoặc nhập URL ảnh trực tiếp (https://...)',
                    prefixIcon: const Icon(Icons.link_rounded, size: 18),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: canAddMore ? _addDirectUrl : null,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(64, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: Text('Thêm', style: ts.bodySmallOnPrimary),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
