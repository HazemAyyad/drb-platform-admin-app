import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf/pdf.dart';
import '../platform/tenant_scope.dart';
import 'store_branding.dart';

/// Capture once BEFORE any asynchronous font/image loading. A later store
/// switch cannot rename or relogo an invoice being generated for the old store.
class InvoiceBranding {
  InvoiceBranding.capture() : branding = PlatformRuntime.branding;
  final StoreBranding? branding;
  PdfColor color(PdfColor fallback) => branding?.customized == true
      ? PdfColor.fromHex(StoreBranding.hex(branding!.primary))
      : fallback;
  String title(String fallback) => branding?.customized == true
      ? (branding!.invoiceLabel?.trim().isNotEmpty == true
          ? branding!.invoiceLabel!
          : branding!.name)
      : fallback;
  Future<pw.MemoryImage?> logo(String legacyAsset) async {
    if (branding?.customized == true) {
      return branding!.logo == null ? null : pw.MemoryImage(branding!.logo!);
    }
    try {
      final data = await rootBundle.load(legacyAsset);
      return pw.MemoryImage(data.buffer.asUint8List());
    } catch (_) {
      return null;
    }
  }
}
