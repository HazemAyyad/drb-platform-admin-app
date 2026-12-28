import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../../../../platform/tenant_scope.dart';
import '../../../data/datasources/sales_datasources.dart';
import '../../../data/models/product_model.dart';
import '../../controllers/sales_controller.dart';
import '../../utils/sales_amount_format.dart';
import 'lammah_button.dart';

typedef SaleSentenceSelection = ({
  ProductModel product,
  int quantity,
  String? alias,
});

Future<List<SaleSentenceSelection>?> showSaleSentenceDialog(
  BuildContext context,
  SalesController sales,
) =>
    withSaleSpeechFocus(() {
      if (!context.mounted) return Future.value(null);
      return showDialog<List<SaleSentenceSelection>>(
        context: context,
        builder: (_) => _SaleSentenceDialog(sales: sales),
      );
    });

class _SaleSentenceDialog extends StatefulWidget {
  const _SaleSentenceDialog({required this.sales});

  final SalesController sales;

  @override
  State<_SaleSentenceDialog> createState() => _SaleSentenceDialogState();
}

class _SaleSentenceDialogState extends State<_SaleSentenceDialog> {
  final _text = TextEditingController();
  final _lease = PlatformRuntime.lease;
  final _selected = <int, ProductModel>{};
  final _remember = <int>{};
  List<ProductPasteLineSuggestion> _lines = [];
  bool _loading = false;
  bool _recording = false;
  bool _micBusy = false;
  SpeechToText? _speech;
  final _levels = List<double>.filled(24, 0);
  double? _quietLevel;
  bool _voiceSubmitting = false;
  static final _suggestCommand = RegExp(
    r'(?:^|\s)(?:و\s*)?رش[ّ]?ح\s+(?:ال)?منتجات[.!،؟]*\s*$',
  );
  bool get _supportsVoice => !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  String? _error;

  bool get _active =>
      mounted && (!PlatformRuntime.installed || PlatformRuntime.valid(_lease));

  @override
  void dispose() {
    if (_speech case final speech?) unawaited(speech.cancel());
    _text.dispose();
    super.dispose();
  }

  Future<void> _stopVoice({bool suggest = false}) async {
    if (!_active || _voiceSubmitting) return;
    _voiceSubmitting = true;
    try {
      await _speech?.stop();
      if (!_active) return;
      setState(() => _recording = false);
      if (suggest) await _suggest();
    } finally {
      _voiceSubmitting = false;
    }
  }

  Future<void> _toggleMic() async {
    if (!_active || _loading || _micBusy) return;
    if (_recording) {
      await _stopVoice();
      return;
    }
    setState(() {
      _micBusy = true;
      _error = null;
    });
    try {
      final speech = _speech ??= SpeechToText();
      final ready = await initializeSaleSpeech(
        onStatus: (status) {
          if (_active &&
              _recording &&
              (status == SpeechToText.doneStatus ||
                  status == SpeechToText.notListeningStatus)) {
            setState(() => _recording = false);
          }
        },
        onError: () {
          if (_active && !_voiceSubmitting) {
            setState(() {
              _recording = false;
              _error = 'saleVoiceUnavailable'.tr;
            });
          }
        },
      );
      if (!_active) return;
      if (!ready) throw StateError('saleVoiceUnavailable'.tr);

      final locales = (await speech.locales())
          .where((locale) => locale.localeId.toLowerCase().startsWith('ar'))
          .toList();
      if (!_active) return;
      if (locales.isEmpty) throw StateError('saleVoiceUnavailable'.tr);
      final locale = locales.firstWhere(
        (item) => ['ar_ps', 'ar_jo']
            .contains(item.localeId.toLowerCase().replaceAll('-', '_')),
        orElse: () => locales.first,
      );
      _quietLevel = null;
      _levels.fillRange(0, _levels.length, 0);
      setState(() {
        _recording = true;
        _lines = [];
        _selected.clear();
        _remember.clear();
      });
      await speech.listen(
        localeId: locale.localeId,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 4),
        listenOptions: SpeechListenOptions(
          partialResults: true,
          listenMode: ListenMode.dictation,
        ),
        onSoundLevelChange: (level) {
          if (!_active || !_recording || !level.isFinite) return;
          final floor = _quietLevel;
          _quietLevel = floor == null || level < floor ? level : floor;
          final scaled = ((level - _quietLevel!) / 12).clamp(0.0, 1.0);
          setState(() {
            _levels.setRange(0, _levels.length - 1, _levels, 1);
            _levels[_levels.length - 1] = scaled;
          });
        },
        onResult: (result) {
          if (!_active || _voiceSubmitting) return;
          final words = result.recognizedWords;
          final command = _suggestCommand.firstMatch(words);
          final value =
              command == null ? words : words.substring(0, command.start);
          final updated = value.trim();
          final text =
              updated.length > 2000 ? updated.substring(0, 2000) : updated;
          _text.value = TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          );
          if (command != null && text.isNotEmpty) {
            unawaited(_stopVoice(suggest: true));
          }
        },
      );
      if (!_active) await speech.cancel();
    } catch (error) {
      if (_active)
        setState(() {
          _recording = false;
          _error = error.toString();
        });
    } finally {
      if (_active) setState(() => _micBusy = false);
    }
  }

  Future<void> _suggest() async {
    if (_loading || !_active) return;
    final input = _text.text.trim();
    if (input.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _lines = [];
      _selected.clear();
      _remember.clear();
      _error = null;
    });
    try {
      final lines = await widget.sales.suggestSaleSentence(input);
      if (_active) {
        setState(() {
          _lines = lines;
          if (lines.isEmpty) _error = 'instantSalePasteListEmpty'.tr;
        });
      }
    } catch (error) {
      if (_active) setState(() => _error = error.toString());
    } finally {
      if (_active) setState(() => _loading = false);
    }
  }

  void _apply() {
    if (!_active || _loading || _selected.isEmpty) return;
    Navigator.pop(context, [
      for (final line in _lines)
        if (_selected[line.index] case final product?)
          (
            product: product,
            quantity: line.quantity,
            alias: _remember.contains(line.index) ? line.searchText : null,
          ),
    ]);
  }

  String _productDetails(ProductModel product, int quantity) {
    final stock = '${'saleSentenceStock'.tr}: ${product.stock}';
    if (product.hasVariants) {
      return '${product.displayProductCode} · $stock · ${'selectSizeColor'.tr}';
    }
    final price =
        widget.sales.catalogUnitPriceForProduct(product, quantity: quantity);
    return [
      product.displayProductCode,
      stock,
      if (price > 0) SalesAmountFormat.displayShekel(price),
    ].join(' · ');
  }

  Widget _line(ProductPasteLineSuggestion line) {
    final selected = _selected[line.index];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${line.searchText} × ${line.quantity}',
                style: Theme.of(context).textTheme.titleSmall),
            if (line.suggestions.isEmpty)
              Text('saleSentenceNoMatch'.tr)
            else
              for (final suggestion in line.suggestions)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: SaleSuggestionThumbnail(product: suggestion.product),
                  trailing: Icon(selected?.id == suggestion.product.id
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked),
                  title: Text(suggestion.product.nameAr),
                  subtitle:
                      Text(_productDetails(suggestion.product, line.quantity)),
                  onTap: () => setState(() {
                    if (selected?.id == suggestion.product.id) {
                      _selected.remove(line.index);
                    } else {
                      _selected[line.index] = suggestion.product;
                    }
                    _remember.remove(line.index);
                  }),
                ),
            if (selected != null && line.searchText.length <= 255)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('saleSentenceRememberAlias'.tr),
                value: _remember.contains(line.index),
                onChanged: (value) => setState(() {
                  if (value == true) {
                    _remember.add(line.index);
                  } else {
                    _remember.remove(line.index);
                  }
                }),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text('saleSentenceTitle'.tr),
        content: SizedBox(
          width: 500,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _text,
                  enabled: !_loading && !_recording && !_micBusy,
                  minLines: 2,
                  maxLines: 4,
                  maxLength: 2000,
                  decoration: InputDecoration(
                    hintText: 'saleSentenceHint'.tr,
                    helperText: 'saleSentenceAiPrivacy'.tr,
                    helperMaxLines: 2,
                    counterText: '',
                  ),
                  onChanged: (_) => setState(() {
                    _lines = [];
                    _selected.clear();
                    _remember.clear();
                    _error = null;
                  }),
                ),
                const SizedBox(height: 8),
                if (_supportsVoice)
                  OutlinedButton.icon(
                    onPressed: _loading || _micBusy ? null : _toggleMic,
                    icon: Icon(_recording
                        ? Icons.stop_circle_outlined
                        : Icons.mic_none),
                    label: Text(
                        (_recording ? 'saleVoiceStop' : 'saleVoiceStart').tr),
                  ),
                if (_recording)
                  SizedBox(
                    height: 52,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        for (final level in _levels)
                          Expanded(
                            child: Container(
                              margin: const EdgeInsets.symmetric(horizontal: 1),
                              height: 2 + level * 43,
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primary,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                OutlinedButton.icon(
                  onPressed: _loading || _micBusy
                      ? null
                      : _recording
                          ? () => _stopVoice(suggest: true)
                          : _suggest,
                  icon: const Icon(Icons.search),
                  label: Text('instantSaleSuggestProducts'.tr),
                ),
                if (_loading || _micBusy) const LinearProgressIndicator(),
                if (_error case final error?)
                  Text(error,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                if (_lines.isNotEmpty) Text('saleSentenceChoose'.tr),
                for (final line in _lines) _line(line),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('cancel'.tr),
          ),
          FilledButton(
            onPressed: _selected.isEmpty || _loading || _recording || _micBusy
                ? null
                : _apply,
            child: Text(
                'saleSentenceAdd'.trParams({'count': '${_selected.length}'})),
          ),
        ],
      );
}
