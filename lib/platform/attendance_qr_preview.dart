import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../core/helpers/app_failure_notice.dart';
import '../core/helpers/app_success_notice.dart';
import 'tenant_scope.dart';

/// Same private QR, rendered locally; no shared/public image URL is created.
Future<Uint8List> attendanceQrPng(String code) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(Colors.white, BlendMode.src);
  canvas.translate(64, 64);
  QrPainter(data: code, version: QrVersions.auto)
      .paint(canvas, const Size(896, 896));
  final picture = recorder.endRecording();
  final image = await picture.toImage(1024, 1024);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return data!.buffer.asUint8List();
}

class AttendanceQrPreview extends StatefulWidget {
  const AttendanceQrPreview({super.key, required this.code});
  final String code;
  @override
  State<AttendanceQrPreview> createState() => _AttendanceQrPreviewState();
}

class _AttendanceQrPreviewState extends State<AttendanceQrPreview> {
  final lease = PlatformRuntime.lease;
  bool busy = false;
  bool get active => mounted && PlatformRuntime.valid(lease);

  Future<void> exportQr(bool print) async {
    if (!active || busy) return;
    setState(() => busy = true);
    try {
      final bytes = await attendanceQrPng(widget.code);
      if (!active) return;
      if (print) {
        final document = pw.Document()
          ..addPage(pw.Page(
              pageFormat: PdfPageFormat.a4,
              build: (_) => pw.Center(
                  child: pw.Image(pw.MemoryImage(bytes), width: 300))));
        await Printing.layoutPdf(onLayout: (_) => document.save());
      } else {
        final result = await ImageGallerySaverPlus.saveImage(bytes,
            name: 'employee_qr_${DateTime.now().millisecondsSinceEpoch}');
        if (result is Map && result['isSuccess'] == false) {
          throw StateError('qr_save_failed');
        }
        if (!mounted) return;
        if (active) {
          AppSuccessNotice.show(
              context: context,
              title: 'نجاح',
              message: 'تم حفظ الكود في المعرض');
        }
      }
    } catch (_) {
      if (active) {
        AppFailureNotice.show(
            title: 'خطأ', message: 'تعذر حفظ أو طباعة الكود.');
      }
    } finally {
      if (active) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          actions: [
            IconButton(
                tooltip: 'طباعة',
                onPressed: busy ? null : () => exportQr(true),
                icon: const Icon(Icons.print_outlined)),
            IconButton(
                tooltip: 'حفظ',
                onPressed: busy ? null : () => exportQr(false),
                icon: const Icon(Icons.download_outlined)),
          ]),
      body: Center(
          child: active
              ? InteractiveViewer(
                  child: Container(
                      color: Colors.white,
                      padding: const EdgeInsets.all(20),
                      child: QrImageView(
                          data: widget.code,
                          size: 280,
                          backgroundColor: Colors.white)))
              : const SizedBox.shrink()));
}
