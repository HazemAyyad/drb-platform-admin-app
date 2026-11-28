import 'package:flutter/material.dart';
import '../core/helpers/admin_ui_colors.dart';
import '../core/helpers/outline_input_style.dart';
import 'store_branding.dart';

/// A visual selector; conversion to the API's hex format stays in the editor.
class BrandingColorField extends StatelessWidget {
  const BrandingColorField({
    super.key,
    required this.label,
    required this.value,
    required this.minimumContrast,
    required this.onChanged,
  });

  final String label;
  final Color value;
  final double minimumContrast;
  final ValueChanged<Color>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(OutlineInputStyle.radius),
        onTap: onChanged == null
            ? null
            : () async {
                final selected = await showDialog<Color>(
                  context: context,
                  builder: (_) => _ColorDialog(
                    label: label,
                    initial: value,
                    minimumContrast: minimumContrast,
                  ),
                );
                if (context.mounted && selected != null) {
                  onChanged?.call(selected);
                }
              },
        child: InputDecorator(
          decoration: OutlineInputStyle.merge(context, labelText: label)
              .copyWith(enabled: onChanged != null),
          child: Row(children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: value,
                shape: BoxShape.circle,
                border: Border.all(color: Theme.of(context).dividerColor),
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(child: Text('اضغط لاختيار اللون')),
            const Icon(Icons.palette_outlined),
          ]),
        ),
      ),
    );
  }
}

class _ColorDialog extends StatefulWidget {
  const _ColorDialog({
    required this.label,
    required this.initial,
    required this.minimumContrast,
  });
  final String label;
  final Color initial;
  final double minimumContrast;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late HSVColor hsv = HSVColor.fromColor(widget.initial);
  static const presets = <(String, Color)>[
    ('بنفسجي', StoreBranding.legacyPrimary),
    ('كحلي', StoreBranding.legacySecondary),
    ('أزرق', Color(0xff1565c0)),
    ('أخضر', Color(0xff2e7d32)),
    ('فيروزي', Color(0xff00796b)),
    ('أحمر', Color(0xffc62828)),
    ('وردي', Color(0xffad1457)),
    ('برتقالي', Color(0xffa64b00)),
    ('بني', Color(0xff6d4c41)),
    ('رمادي', Color(0xff455a64)),
  ];

  @override
  Widget build(BuildContext context) {
    final color = hsv.toColor();
    final valid =
        StoreBranding.contrast(color, Colors.white) >= widget.minimumContrast;
    return AlertDialog(
      backgroundColor: AdminUiColors.scaffoldBackground(context),
      surfaceTintColor: Colors.transparent,
      title: Text('اختيار ${widget.label}'),
      content: SizedBox(
        width: 320,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            // Physical axes remain left-to-right even inside the RTL dialog.
            Directionality(
              textDirection: TextDirection.ltr,
              child: LayoutBuilder(builder: (context, constraints) {
                final width = constraints.maxWidth;
                const height = 170.0;
                void choose(Offset point) => setState(() {
                      hsv = hsv
                          .withSaturation((point.dx / width).clamp(0.0, 1.0))
                          .withValue(1 - (point.dy / height).clamp(0.0, 1.0));
                    });
                return Semantics(
                  label: 'لوحة تدرج اللون، اسحب لاختيار التشبع والسطوع',
                  child: GestureDetector(
                    onTapDown: (event) => choose(event.localPosition),
                    onPanStart: (event) => choose(event.localPosition),
                    onPanUpdate: (event) => choose(event.localPosition),
                    child: SizedBox(
                      height: height,
                      width: width,
                      child: Stack(clipBehavior: Clip.none, children: [
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(colors: [
                                Colors.white,
                                HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
                              ]),
                            ),
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Colors.transparent, Colors.black],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: (hsv.saturation * width - 9)
                              .clamp(0.0, width - 18),
                          top: ((1 - hsv.value) * height - 9)
                              .clamp(0.0, height - 18),
                          child: IgnorePointer(
                            child: Container(
                              width: 18,
                              height: 18,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: Colors.white, width: 2),
                                boxShadow: const [BoxShadow(blurRadius: 2)],
                              ),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 12),
            const Text('درجة اللون'),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Slider(
                value: hsv.hue,
                max: 360,
                semanticFormatterCallback: (value) => '${value.round()} درجة',
                activeColor: HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
                onChanged: (value) => setState(() => hsv = hsv.withHue(value)),
              ),
            ),
            Wrap(spacing: 4, runSpacing: 4, children: [
              for (final preset in presets)
                IconButton(
                  tooltip: preset.$1,
                  onPressed: () =>
                      setState(() => hsv = HSVColor.fromColor(preset.$2)),
                  icon: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: preset.$2,
                      shape: BoxShape.circle,
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: color.toARGB32() == preset.$2.toARGB32()
                        ? Icon(Icons.check,
                            size: 20, color: StoreBranding.on(preset.$2))
                        : null,
                  ),
                ),
            ]),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('معاينة اللون',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: StoreBranding.on(color))),
            ),
            if (!valid)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text('اختر لونًا أغمق ليظهر بوضوح على الخلفية البيضاء',
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء')),
        TextButton(
            onPressed: valid ? () => Navigator.pop(context, color) : null,
            child: const Text('اختيار اللون')),
      ],
    );
  }
}
