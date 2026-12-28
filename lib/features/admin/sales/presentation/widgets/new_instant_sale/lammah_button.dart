import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../../../../core/services/admin_section_permissions.dart';
import '../../../../../../core/helpers/product_priority_image.dart';
import '../../../../../../platform/tenant_scope.dart';
import '../../../../../../routes/app_routes.dart';
import '../../../data/datasources/sales_datasources.dart';
import '../../../data/models/product_model.dart';
import '../../controllers/sales_controller.dart';
import '../../utils/sales_amount_format.dart';
import '../../../../payment_method/presentation/controllers/payment_controller.dart';

String normalizeLammahSpeech(String value) {
  const arabic = '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹';
  for (var i = 0; i < arabic.length; i++) {
    value = value.replaceAll(arabic[i], '${i % 10}');
  }
  return value
      .replaceAll(RegExp(r'[\u064b-\u065f\u0670]'), '')
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll(RegExp(r'[؟!،,.؛]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

bool isLammahConfirmation(String value) =>
    normalizeLammahSpeech(value) == 'اكد البيع';

List<String> splitLammahCommands(String speech) => speech
    .split(RegExp(
      r'(?:[،؛,;]+\s*|\s+و\s*)(?=(?:اختار\s+)?(?:الزبون|زبون|الدفع|دفع|[اإ]تمام الفاتورة|اعرض الملخص|شيل|احذف|خل[ّ]?ي)\s|(?:[اإ]تمام الفاتورة|اعرض الملخص)[.!؟]?$)',
    ))
    .map((part) => part.trim())
    .where((part) => part.isNotEmpty)
    .toList();

final _lammahWake = RegExp(r'^يا\s+لماح(?=\s|$)');
final _lammahButtons = <_LammahButtonState>{};
final _lammahPanelOpen = ValueNotifier(false);
final _speech = SpeechToText();
const _traceLammah = bool.fromEnvironment('LAMMAH_TRACE');

void _trace(String message) {
  if (_traceLammah) debugPrint('[Lammah] $message');
}

ValueChanged<String>? _speechStatus;
ValueChanged<String>? _speechError;

Future<bool> _initializeSpeech() => _speech.initialize(
      onStatus: (status) => _speechStatus?.call(status),
      onError: (error) => _speechError?.call(error.errorMsg),
    );

Future<bool> initializeSaleSpeech({
  required ValueChanged<String> onStatus,
  required VoidCallback onError,
}) {
  _speechStatus = onStatus;
  _speechError = (_) => onError();
  return _initializeSpeech();
}

Future<T> withSaleSpeechFocus<T>(Future<T> Function() action) async {
  _lammahPanelOpen.value = true;
  try {
    await _speech.cancel();
    return await action();
  } finally {
    _lammahPanelOpen.value = false;
  }
}

class LammahWakeHost extends StatefulWidget {
  const LammahWakeHost(
      {super.key, required this.child, required this.employeeName});
  final Widget child;
  final String employeeName;

  @override
  State<LammahWakeHost> createState() => _LammahWakeHostState();
}

class _LammahWakeHostState extends State<LammahWakeHost>
    with WidgetsBindingObserver {
  Timer? _retry;
  bool _foreground = true;
  bool _opening = false;
  bool _enabled = true;
  bool _wakeUnavailable = false;
  bool _wakeOnDevice = true;
  int _wakeFailures = 0;
  String? _locale;
  bool _greeted = false;
  bool _summoning = false;
  static const _entranceTime = Duration(milliseconds: 720);

  bool get _available =>
      !kIsWeb &&
      Platform.isAndroid &&
      AdminSectionPermissions.allowsRoute(AppRoutes.INSTANTSALEPRODUCTPICKER);
  bool get _canListen =>
      mounted &&
      _available &&
      _foreground &&
      _enabled &&
      !_opening &&
      !_lammahPanelOpen.value;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _lammahPanelOpen.addListener(_panelChanged);
    _schedule();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lammahPanelOpen.removeListener(_panelChanged);
    _retry?.cancel();
    if (!_lammahPanelOpen.value) unawaited(_speech.cancel());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _retry?.cancel();
    if (_foreground) {
      _schedule();
    } else if (!_lammahPanelOpen.value) {
      unawaited(_speech.cancel());
    }
  }

  void _panelChanged() {
    _retry?.cancel();
    if (!_lammahPanelOpen.value) _schedule();
  }

  void _schedule([Duration delay = const Duration(milliseconds: 400)]) {
    _retry?.cancel();
    if (_canListen) _retry = Timer(delay, _listenForWake);
  }

  void _disableWake() {
    _retry?.cancel();
    setState(() {
      _enabled = false;
      _wakeUnavailable = true;
    });
  }

  Future<void> _listenForWake() async {
    if (!_canListen || _speech.isListening) return;
    _speechStatus = (status) {
      if (status == SpeechToText.doneStatus) _schedule();
    };
    _speechError = (error) {
      if (!_canListen) return;
      _trace('wake error: $error (onDevice=$_wakeOnDevice)');
      final languageUnavailable = const {
        'error_language_not_supported',
        'error_language_unavailable',
      }.contains(error);
      if (languageUnavailable && _wakeOnDevice) {
        // Use the same Android recognition mode as the sales panel.
        _wakeOnDevice = false;
        _trace('wake: switching to Android speech service');
        _schedule(const Duration(seconds: 1));
      } else if (languageUnavailable || error == 'error_permission') {
        _disableWake();
      } else if (error == 'error_no_match' || error == 'error_speech_timeout') {
        _wakeFailures = 0;
        _schedule();
      } else if (++_wakeFailures >= 3) {
        _disableWake();
      } else {
        _schedule(Duration(seconds: 2 * _wakeFailures));
      }
    };
    try {
      final ready = await _initializeSpeech();
      if (!_canListen) return;
      if (!ready) {
        _disableWake();
        return;
      }
      if (_locale == null) {
        final arabic = (await _speech.locales())
            .where((locale) => locale.localeId.toLowerCase().startsWith('ar'));
        _locale = arabic.isEmpty
            ? 'ar-JO'
            : arabic
                .firstWhere(
                  (locale) => {'ar-ps', 'ar-jo'}.contains(
                    locale.localeId.toLowerCase().replaceAll('_', '-'),
                  ),
                  orElse: () => arabic.first,
                )
                .localeId;
      }
      if (!_canListen) return;
      await _speech.listen(
        listenOptions: SpeechListenOptions(
          localeId: _locale!,
          onDevice: _wakeOnDevice,
          partialResults: true,
        ),
        onResult: (result) {
          _wakeFailures = 0;
          if (_canListen &&
              _lammahWake
                  .hasMatch(normalizeLammahSpeech(result.recognizedWords))) {
            unawaited(_open(byVoice: true));
            _trace('wake phrase matched');
          }
        },
      );
    } catch (_) {
      if (!_canListen) return;
      if (++_wakeFailures >= 3) {
        _disableWake();
      } else {
        _schedule(const Duration(seconds: 5));
      }
    }
  }

  Future<void> _open({bool byVoice = false}) async {
    if (!_available || _opening || _lammahPanelOpen.value) return;
    _opening = true;
    _retry?.cancel();
    try {
      await _speech.cancel();
      if (!mounted) return;
      final greeting = byVoice && !_greeted ? _greet() : null;
      if (byVoice) {
        setState(() => _summoning = true);
        await Future<void>.delayed(_entranceTime);
        if (!mounted) return;
        setState(() => _summoning = false);
        if (!_foreground) return;
      }
      for (final button in _lammahButtons.toList().reversed) {
        if (button.mounted &&
            ModalRoute.of(button.context)?.isCurrent == true) {
          await button._open(awake: true, greeting: greeting);
          return;
        }
      }
      final context = Get.overlayContext;
      if (context == null || !context.mounted) return;
      final enter = await showModalBottomSheet<bool>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const _RobotBadge(size: 86),
              const Text('لمّاح'),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('افتح البيع الفوري'),
              ),
            ],
          ),
        ),
      );
      if (enter == true && mounted && _available) {
        unawaited(Get.toNamed<void>(AppRoutes.INSTANTSALEPRODUCTPICKER,
            arguments: {'lammahWake': true}));
      }
    } finally {
      _opening = false;
      _schedule();
    }
  }

  Future<void> _greet() async {
    _greeted = true;
    final name = widget.employeeName.trim();
    final greeting =
        'شبيك لبيك، لمّاح بين إيديك${name.isEmpty ? '' : ' يا $name'}';
    try {
      await const MethodChannel('drb/lammah_voice')
          .invokeMethod<bool>('speak', greeting)
          .timeout(const Duration(seconds: 8));
    } on PlatformException {
      return;
    } on MissingPluginException {
      return;
    } on TimeoutException {
      return;
    }
  }

  @override
  Widget build(BuildContext context) => !_available
      ? widget.child
      : ValueListenableBuilder<bool>(
          valueListenable: _lammahPanelOpen,
          builder: (context, panelOpen, child) => Stack(
            fit: StackFit.expand,
            children: [
              child!,
              if (!panelOpen)
                PositionedDirectional(
                  start: 12,
                  bottom: MediaQuery.paddingOf(context).bottom + 72,
                  child: Semantics(
                    button: true,
                    label: _wakeUnavailable
                        ? 'لمّاح، النداء الصوتي غير متاح'
                        : _enabled
                            ? 'لمّاح'
                            : 'لمّاح، النداء متوقف',
                    child: GestureDetector(
                      onTap: () => unawaited(_open()),
                      onLongPress: () {
                        setState(() {
                          _enabled = !_enabled;
                          _wakeUnavailable = false;
                          _wakeFailures = 0;
                        });
                        if (_enabled) {
                          _schedule();
                        } else if (!_opening && !_lammahPanelOpen.value) {
                          _retry?.cancel();
                          unawaited(_speech.cancel());
                        }
                      },
                      child: _RobotBadge(size: 64, listening: _enabled),
                    ),
                  ),
                ),
              if (_summoning)
                Positioned.fill(
                  child: IgnorePointer(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: 1),
                      duration: _entranceTime,
                      builder: (context, t, robot) => Center(
                        child: SizedBox(
                          width: 200,
                          height: 210,
                          child: Stack(
                            alignment: Alignment.bottomCenter,
                            children: [
                              const Text('🪔', style: TextStyle(fontSize: 48)),
                              for (var i = 0; i < 7; i++)
                                Transform.translate(
                                  offset: Offset(
                                    math.cos(t * 9 + i) * (15 + t * 55),
                                    -30 - t * (45 + i * 11),
                                  ),
                                  child: Icon(
                                    Icons.auto_awesome,
                                    size: 12 + i.toDouble(),
                                    color: const Color(0xff37bfff).withValues(
                                        alpha: math.sin(t * math.pi)),
                                  ),
                                ),
                              Transform.translate(
                                offset: Offset(
                                  math.sin(t * 2 * math.pi) * 35 * (1 - t),
                                  -25 - 85 * Curves.easeOut.transform(t),
                                ),
                                child: Transform.rotate(
                                  angle: t * math.pi * 2,
                                  child: Transform.scale(
                                    scale: .15 + .85 * t,
                                    child: robot,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      child: const _RobotBadge(size: 95, listening: true),
                    ),
                  ),
                ),
            ],
          ),
          child: widget.child,
        );
}

({String query, int? quantity})? parseLammahCartEdit(String value) {
  final command = normalizeLammahSpeech(value);
  final remove = RegExp(r'^(?:شيل|احذف|ازيل|زيل) (.+?)(?: من السلة)?$')
      .firstMatch(command);
  if (remove != null) return (query: remove.group(1)!, quantity: null);
  final change = RegExp(
    r'^(?:خلي|خلّي|غير كمية|عدل كمية) (.+?)(?: (?:اللي|الي) في السلة)? (?:لعدد |عدد |لـ ?)?([0-9]+|قطعة وحدة|قطعة واحدة|واحد|وحدة|واحدة|قطعتين|اثنين|اتنين)(?: قطع| قطعة)?$',
  ).firstMatch(command);
  if (change == null) return null;
  final amount = change.group(2)!;
  final quantity = int.tryParse(amount) ??
      (const {'قطعتين', 'اثنين', 'اتنين'}.contains(amount) ? 2 : 1);
  if (quantity < 1 || quantity > 999999) return null;
  return (query: change.group(1)!, quantity: quantity);
}

bool lammahChoiceMatches(String query, String label) {
  Iterable<String> tokens(String value) => normalizeLammahSpeech(value)
      .toLowerCase()
      .split(RegExp(r'[\s·#]+'))
      .where((word) => word.isNotEmpty)
      .map((word) =>
          word.startsWith('ال') && word.length > 3 ? word.substring(2) : word);
  final wanted = tokens(query).toList();
  final available = tokens(label).toSet();
  return wanted.isNotEmpty && wanted.every(available.contains);
}

class LammahButton extends StatefulWidget {
  const LammahButton({
    super.key,
    required this.sales,
    this.payment,
    this.autoOpen = false,
    this.awake = false,
  });

  final SalesController sales;
  final PaymentController? payment;
  final bool autoOpen;
  final bool awake;

  @override
  State<LammahButton> createState() => _LammahButtonState();
}

class _LammahButtonState extends State<LammahButton> {
  @override
  void initState() {
    super.initState();
    _lammahButtons.add(this);
    if (widget.autoOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_open(awake: widget.awake));
      });
    }
  }

  @override
  void dispose() {
    _lammahButtons.remove(this);
    super.dispose();
  }

  Future<void> _open({bool awake = false, Future<void>? greeting}) async {
    if (_lammahPanelOpen.value) return;
    _lammahPanelOpen.value = true;
    try {
      await _speech.cancel();
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _LammahPanel(
          sales: widget.sales,
          hostContext: context,
          payment: widget.payment,
          reviewOnOpen: widget.autoOpen && !widget.awake,
          awake: awake,
          greeting: greeting,
        ),
      );
    } finally {
      _lammahPanelOpen.value = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb ||
        (Platform.isAndroid && PlatformRuntime.installed) ||
        !(Platform.isAndroid || Platform.isIOS)) {
      return const SizedBox.shrink();
    }
    return Semantics(
      button: true,
      label: 'لمّاح',
      child: GestureDetector(
        onTap: () => unawaited(_open()),
        child: const _RobotBadge(size: 86),
      ),
    );
  }
}

class _RobotBadge extends StatefulWidget {
  const _RobotBadge({this.size = 53, this.listening = false});
  final double size;
  final bool listening;

  @override
  State<_RobotBadge> createState() => _RobotBadgeState();
}

class _RobotBadgeState extends State<_RobotBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1550),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _motion,
          child: Stack(alignment: Alignment.center, children: [
            Image.asset('assets/images/lammah-robot.png', fit: BoxFit.contain),
            Align(
              alignment: const Alignment(0.02, 0.34),
              child: DecoratedBox(
                decoration: const BoxDecoration(
                    color: Colors.white, shape: BoxShape.circle),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Image.asset('assets/images/logo_no_name_dark.png',
                      width: widget.size * .16, height: widget.size * .16),
                ),
              ),
            ),
          ]),
          builder: (context, child) {
            final value = Curves.easeInOut.transform(_motion.value);
            return Stack(alignment: Alignment.center, children: [
              if (widget.listening)
                Container(
                  width: widget.size * (.74 + value * .2),
                  height: widget.size * (.74 + value * .2),
                  decoration: BoxDecoration(
                    color: const Color(0xff39bdff)
                        .withValues(alpha: .20 - value * .08),
                    shape: BoxShape.circle,
                  ),
                ),
              Transform.translate(
                offset: Offset(0, -3 - value * 5),
                child:
                    Transform.rotate(angle: (value - .5) * .095, child: child),
              ),
            ]);
          },
        ),
      );
}

typedef _Choice = ({
  String label,
  ProductModel? product,
  Future<void> Function() select,
});

class _LammahPanel extends StatefulWidget {
  const _LammahPanel({
    required this.sales,
    required this.hostContext,
    required this.reviewOnOpen,
    required this.awake,
    this.greeting,
    this.payment,
  });
  final SalesController sales;
  final BuildContext hostContext;
  final bool reviewOnOpen;
  final bool awake;
  final Future<void>? greeting;
  final PaymentController? payment;

  @override
  State<_LammahPanel> createState() => _LammahPanelState();
}

class _LammahPanelState extends State<_LammahPanel> {
  final _lease = PlatformRuntime.lease;
  final _levels = List<double>.filled(24, 0);
  final _work = <Future<void> Function()>[];
  List<_Choice> _choices = [];
  bool _listening = false;
  bool _busy = false;
  bool _wakeReceived = false;
  bool _handledFinal = false;
  bool _handsFree = false;
  bool _canRecoverTranscript = false;
  String _utterance = '';
  Timer? _restart;
  String? _localeId;
  double? _floor;
  String _transcript = '';
  String _message = 'اضغط الميكروفون وناديني «يا لمّاح».';
  ProductModel? _recentProduct;
  Object? _review;

  static final _customer = RegExp(r'^(?:اختار\s+)?(?:ال)?زبون\s+(.+)$');
  static final _cash = RegExp(r'^(?:ال)?دفع\s+(?:كاش|نقدي)(?:\s+([0-9]+))?$');
  static final _credit = RegExp(r'^(?:ال)?دفع\s+(?:اجل|على الحساب)$');
  static final _reviewWords =
      RegExp(r'^(?:اتمام الفاتورة|اتم الفاتورة|اعرض الملخص|ملخص الفاتورة)$');

  bool get _active =>
      mounted &&
      widget.hostContext.mounted &&
      (!PlatformRuntime.installed || PlatformRuntime.valid(_lease));

  @override
  void initState() {
    super.initState();
    _wakeReceived = widget.awake;
    _busy = widget.greeting != null;
    if (widget.awake) _message = 'سامعك. احكي الأمر.';
    if (widget.reviewOnOpen) {
      _message = 'الفاتورة جاهزة للمراجعة. قل «يا لمّاح، اعرض الملخص».';
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await widget.greeting;
      if (_active) {
        setState(() => _busy = false);
        unawaited(_listen());
      }
    });
  }

  @override
  void dispose() {
    _restart?.cancel();
    unawaited(_speech.cancel());
    super.dispose();
  }

  void _say(String message) {
    _trace('response: $message');
    if (_active) setState(() => _message = message);
  }

  Future<void> _listen() async {
    if (!_active || _busy) return;
    if (_listening) {
      _handsFree = false;
      _restart?.cancel();
      await _speech.stop();
      return;
    }
    _handsFree = true;
    setState(() => _busy = true);
    try {
      _speechStatus = (status) {
        if (_active && status == SpeechToText.doneStatus) {
          setState(() {
            _listening = false;
            if (!_handledFinal && _utterance.trim().isNotEmpty) {
              _canRecoverTranscript = true;
            }
          });
        }
      };
      _speechError = (error) {
        _trace('command speech error: $error');
        if (_active && !_handledFinal) {
          setState(() {
            _listening = false;
            _busy = false;
            _canRecoverTranscript = _utterance.trim().isNotEmpty;
          });
          if (_choices.isEmpty) {
            _say(_canRecoverTranscript
                ? 'وقف التفريغ. راجع النص أو جرّب تحكي مرة ثانية.'
                : 'ما التقطت الأمر. جرّب تحكي مرة ثانية.');
          }
        }
      };
      if (!await _initializeSpeech() || !_active) {
        _say('خدمة التعرّف على الكلام غير متاحة.');
        return;
      }
      if (_localeId == null) {
        final supported = (await _speech.locales())
            .where((item) => item.localeId.toLowerCase().startsWith('ar'))
            .toList();
        if (!_active) return;
        _localeId = supported.isEmpty
            ? 'ar-JO'
            : supported
                .firstWhere(
                  (item) => [
                    'ar_ps',
                    'ar_jo'
                  ].contains(item.localeId.toLowerCase().replaceAll('-', '_')),
                  orElse: () => supported.first,
                )
                .localeId;
      }
      setState(() {
        _listening = true;
        _handledFinal = false;
        _canRecoverTranscript = false;
        _utterance = '';
        _floor = null;
        _levels.fillRange(0, _levels.length, 0);
      });
      await _speech.listen(
        listenOptions: SpeechListenOptions(
            localeId: _localeId!,
            listenFor: const Duration(seconds: 25),
            pauseFor: Duration(milliseconds: _choices.isEmpty ? 3000 : 1000),
            partialResults: true,
            listenMode: ListenMode.dictation),
        onSoundLevelChange: (level) {
          if (!_active || !_listening || !level.isFinite) return;
          _floor = _floor == null || level < _floor! ? level : _floor;
          setState(() {
            _levels.setRange(0, _levels.length - 1, _levels, 1);
            _levels[_levels.length - 1] =
                ((level - _floor!) / 12).clamp(0.0, 1.0);
          });
        },
        onResult: (result) {
          if (!_active || _handledFinal) return;
          final words = result.recognizedWords;
          _trace('${result.finalResult ? 'final' : 'partial'}: $words');
          setState(() => _transcript = _utterance = words);
          final trigger =
              RegExp(r'\s+رش[ّ]?ح\s+المنتجات[.!؟،]*$').firstMatch(words);
          if (trigger != null) {
            final input = words.substring(0, trigger.start).trim();
            if (_wakeReceived ||
                _lammahWake.hasMatch(normalizeLammahSpeech(input))) {
              _handledFinal = true;
              unawaited(_processTranscript(input, resume: true));
              return;
            }
          }
          if (result.finalResult) {
            _handledFinal = true;
            setState(() => _listening = false);
            if (_handsFree)
              unawaited(_handleAndResume(result.recognizedWords));
            else
              setState(() => _busy = false);
          }
        },
      );
    } catch (_) {
      if (_active) {
        setState(() => _listening = false);
        _say('تعذّر بدء الاستماع.');
      }
    } finally {
      if (_active && !_handledFinal) setState(() => _busy = false);
    }
  }

  Future<void> _handleAndResume(String words) async {
    await _handle(words);
    _resumeAfterCommand();
  }

  void _resumeAfterCommand() {
    if (!_active || !_handsFree || _canRecoverTranscript) return;
    _restart?.cancel();
    _restart = Timer(const Duration(milliseconds: 300), () {
      if (_active && _handsFree && !_listening && !_speech.isListening) {
        unawaited(_listen());
      }
    });
  }

  Future<void> _processTranscript(String input, {bool resume = false}) async {
    if (!_active) return;
    _handledFinal = true;
    setState(() {
      _busy = true;
      _listening = false;
      _canRecoverTranscript = false;
      _transcript = input;
    });
    await _speech.cancel();
    await _handle(input, allowConfirmation: false);
    if (resume) _resumeAfterCommand();
  }

  Future<void> _editTranscript() async {
    var input = _transcript;
    final edited = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('راجع النص'),
        content: TextFormField(
          initialValue: input,
          maxLines: 4,
          onChanged: (value) => input = value,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(input.trim()),
            child: const Text('نفّذ الأمر'),
          ),
        ],
      ),
    );
    if (_active && edited != null && edited.isNotEmpty) {
      await _processTranscript(edited);
    }
  }

  Future<void> _handle(String raw, {bool allowConfirmation = true}) async {
    if (!_active) return;
    var command = normalizeLammahSpeech(raw);
    final wake = _lammahWake.firstMatch(command);
    if (wake != null) {
      _wakeReceived = true;
      command = command.substring(wake.end).trim();
    }
    if (!_wakeReceived || command.isEmpty) {
      _say(_wakeReceived ? 'سامعك. احكي الأمر.' : 'ناديني «يا لمّاح» أول.');
      if (_active) setState(() => _busy = false);
      return;
    }

    setState(() => _busy = true);
    try {
      if (isLammahConfirmation(command)) {
        if (allowConfirmation) {
          await _confirm();
        } else {
          _say('بعد مراجعة الملخص قل «أكّد البيع» بأمر صوتي منفصل.');
        }
        return;
      }
      if (_choices.isNotEmpty) {
        if (const {'تخطى', 'تخط', 'تجاوز الصنف'}.contains(command)) {
          await _skipChoice();
          return;
        }
        final choice = RegExp(
                r'^(?:(?:اختار|اختر)\s+)?(?:(?:الخيار|رقم)\s+)?([0-9]+|الاول|الثاني|الثالث|الرابع|الخامس|واحد|اثنين|اتنين|ثلاثة|اربعة|خمسة)$')
            .firstMatch(command);
        final numeral = choice?.group(1);
        const ordinals = {
          'الاول': 1,
          'الثاني': 2,
          'الثالث': 3,
          'الرابع': 4,
          'الخامس': 5,
          'واحد': 1,
          'اثنين': 2,
          'اتنين': 2,
          'ثلاثة': 3,
          'اربعة': 4,
          'خمسة': 5,
        };
        var index = (int.tryParse(numeral ?? '') ?? ordinals[numeral] ?? 0) - 1;
        if (numeral == null) {
          final name = command.replaceFirst(RegExp(r'^(?:اختار|اختر)\s+'), '');
          final matches = [
            for (var i = 0; i < _choices.length; i++)
              if (lammahChoiceMatches(
                name,
                _choices[i]
                    .label
                    .split(RegExp(r' · (?:المتوفر|الكمية) '))
                    .first,
              ))
                i,
          ];
          if (matches.length == 1) index = matches.single;
        }
        if (index >= 0 && index < _choices.length) {
          await _choose(index);
        } else {
          _say('قل رقم الخيار أو اسمه الكامل، أو اضغط عليه.');
        }
        return;
      }

      _review = null;
      final clauses = splitLammahCommands(raw);
      if (clauses.isNotEmpty)
        clauses[0] = clauses[0]
            .replaceFirst(RegExp(r'^يا\s+لم[ّ]?اح(?:[،,]\s*|\s*)'), '')
            .trim();
      final nonEmpty = clauses.where((part) => part.isNotEmpty);
      final ordered = [
        ...nonEmpty
            .where((part) => _customer.hasMatch(normalizeLammahSpeech(part))),
        ...nonEmpty
            .where((part) => !_customer.hasMatch(normalizeLammahSpeech(part))),
      ];
      for (final part in ordered) {
        _work.add(() => _applyCommand(part));
      }
      await _drain();
    } catch (error) {
      _work.clear();
      if (_active && _transcript.isNotEmpty) {
        setState(() => _canRecoverTranscript = true);
      }
      _say(error.toString());
    } finally {
      if (_active) setState(() => _busy = false);
    }
  }

  Future<void> _drain() async {
    while (_active && _choices.isEmpty && _work.isNotEmpty) {
      await _work.removeAt(0)();
    }
  }

  Future<void> _choose(int index) async {
    final selected = _choices[index];
    setState(() => _choices = []);
    await selected.select();
    await _drain();
  }

  Future<void> _skipChoice() async {
    setState(() => _choices = []);
    _say('تخطّيت الخيار. كمّل الأصناف لما تكون جاهز.');
    await _drain();
  }

  Future<void> _chooseByTap(int? index) async {
    if (!_active || _busy) return;
    _handledFinal = true;
    _restart?.cancel();
    setState(() {
      _listening = false;
      _busy = true;
    });
    try {
      await _speech.cancel();
      if (!_active) return;
      if (index == null) {
        await _skipChoice();
      } else {
        await _choose(index);
      }
    } catch (error) {
      _work.clear();
      _say(error.toString());
    } finally {
      if (_active) {
        setState(() => _busy = false);
        _resumeAfterCommand();
      }
    }
  }

  Future<void> _applyCommand(String input) async {
    final command = normalizeLammahSpeech(input);
    if (parseLammahCartEdit(command) case final edit?) {
      await _editCart(edit.query, edit.quantity);
    } else if (RegExp(r'^(?:شيل|احذف|ازيل|زيل|خلي|غير كمية|عدل كمية)(?:\s|$)')
        .hasMatch(command)) {
      _say('قل «شيل اسم الصنف» أو «خلّي اسم الصنف قطعة وحدة».');
    } else if (_customer.firstMatch(command) case final match?) {
      await _customerChoices(match.group(1)!);
    } else if (_cash.firstMatch(command) case final match?) {
      _applyPayment(
          match.group(1) == null ? null : double.parse(match.group(1)!));
    } else if (_credit.hasMatch(command)) {
      _applyPayment(0);
    } else if (_reviewWords.hasMatch(command)) {
      _showReview();
    } else if (RegExp(r'^(?:ال)?دفع\b').hasMatch(command)) {
      _say(
          'قل «الدفع كاش»، أو «الدفع كاش 100»، أو «الدفع آجل». لطرق الدفع الثانية استخدم شاشة الدفع.');
    } else if (isLammahConfirmation(command)) {
      _say('قل «أكّد البيع» بأمر منفصل بعد مشاهدة الملخص.');
    } else {
      final search =
          input.replaceFirst(RegExp(r'^(?:اختار|اختر|ضيف|أضف|حط)\s+'), '');
      _say('عم برشّح الأصناف…');
      final List<ProductPasteLineSuggestion> lines;
      try {
        lines = await widget.sales
            .suggestSaleSentence(search)
            .timeout(const Duration(seconds: 15));
      } on TimeoutException {
        if (_active) {
          _work.clear();
          setState(() => _canRecoverTranscript = true);
          _say('ترشيح الأصناف تأخر. راجع النص وأعد المحاولة.');
        }
        return;
      }
      if (!_active) return;
      if (lines.isEmpty) {
        _say('ما لقيت أصناف واضحة بهالأمر.');
        return;
      }
      _work.insertAll(0, [
        for (final line in lines)
          () async {
            final candidates =
                line.suggestions.take(5).map((item) => item.product).toList();
            if (candidates.isEmpty) {
              _say('ما لقيت «${line.searchText}». جرّب الاسم أو الكود.');
              return;
            }
            Future<void> add(ProductModel item) async {
              if (!await widget.sales
                  .addProductFromSaleSentence(context, item, line.quantity)) {
                _say('ما انضاف ${item.nameAr} للسلة.');
                return;
              }
              if (_active) setState(() => _recentProduct = item);
              _say('انضاف ${item.nameAr} × ${line.quantity} للمسودة.');
            }

            final query = normalizeLammahSpeech(search).toLowerCase();
            final exact = candidates.where((item) =>
                normalizeLammahSpeech(item.nameAr).toLowerCase() == query ||
                item.displayProductCode.toLowerCase() == query);
            if (lines.length == 1 &&
                exact.length == 1 &&
                line.suggestions.length <= 5) {
              await add(exact.single);
              return;
            }

            _offer('أي صنف تقصد بـ «${line.searchText}»؟', [
              for (final item in candidates)
                (
                  label:
                      '${item.nameAr} · ${item.displayProductCode} · المتوفر ${item.stock}',
                  product: item,
                  select: () => add(item)
                ),
            ]);
          },
      ]);
    }
  }

  Future<void> _editCart(String query, int? quantity) async {
    final sales = widget.sales;
    final options = <_Choice>[];
    for (final line in sales.cartLines) {
      if (!lammahChoiceMatches(query, line.displayName)) continue;
      options.add((
        label: '${line.displayName} · الكمية ${line.quantityText}',
        product: null,
        select: () async {
          if (!_active) return;
          final index = sales.cartLines.indexOf(line);
          if (index < 0) {
            _say('الصنف تغيّر في السلة. احكي الأمر مرة ثانية.');
            return;
          }
          _review = null;
          if (quantity == null) {
            sales.removeCartLine(index);
            _say('شلت ${line.displayName} من السلة.');
          } else {
            final current = int.tryParse(line.quantityText) ?? 1;
            if (quantity < current) {
              sales.setCartLineQuantity(index, quantity);
            } else if (quantity > current) {
              await sales.adjustCartLineQuantity(index, quantity - current);
            }
            if (_active && sales.cartLines.contains(line)) {
              _say('كمية ${line.displayName} الآن ${line.quantityText}.');
            }
          }
        },
      ));
    }
    if (options.isEmpty) {
      _say('ما لقيت «$query» في السلة.');
    } else if (options.length == 1) {
      await options.single.select();
    } else {
      _offer('أي سطر في السلة تقصد؟', options);
    }
  }

  void _offer(String question, List<_Choice> options) {
    _trace(
        'choices: $question ${options.map((option) => option.label).join(' | ')}');
    if (_active)
      setState(() {
        _message = question;
        _choices = options;
      });
  }

  Future<void> _customerChoices(String name) async {
    await widget.sales.ensurePickerPartnersLoaded();
    if (!_active) return;
    final candidates = widget.sales.pickerCustomersList
        .where(
            (customer) => normalizeLammahSpeech(customer.name).contains(name))
        .take(5)
        .toList();
    if (candidates.isEmpty) {
      _say('ما لقيت زبون باسم «$name». احكي الاسم الكامل.');
      return;
    }
    _offer('أي زبون تقصد؟', [
      for (final customer in candidates)
        (
          label: '${customer.name} · #${customer.id}',
          product: null,
          select: () async {
            widget.sales.pickerPartnerIsCustomer.value = true;
            await widget.sales.onPickerPartnerSelected(customer);
            if (!_active) return;
            if (widget.payment case final payment?) {
              await payment.getAllCustomersAndSellers();
              if (_active)
                widget.sales.applySuspendedPaymentToController(payment);
            }
            _say('تم اختيار الزبون ${customer.name}.');
          }
        ),
    ]);
  }

  void _applyPayment(double? cash) {
    final payment = widget.payment;
    if (payment == null) {
      if (cash != null &&
          cash > widget.sales.totalCost.value &&
          widget.sales.canContinueFromPicker) {
        _say('المبلغ المدفوع أكبر من إجمالي الفاتورة.');
        return;
      }
      widget.sales.lammahCash = cash ?? -1;
      _say('حددت الدفع للمراجعة. قل «إتمام الفاتورة» للمتابعة.');
      return;
    }
    final total = widget.sales.totalCost.value;
    final paid = cash ?? total;
    if (paid < 0 || paid > total) {
      _say('المبلغ المدفوع أكبر من إجمالي الفاتورة.');
      return;
    }
    widget.sales.lammahCash = null;
    payment.cashValueController.text = SalesAmountFormat.display(paid);
    widget.sales.markInstantSalePaymentAmountTouched();
    _say('المدفوع كاش ${SalesAmountFormat.display(paid)} شيكل.');
  }

  Object _snapshot() {
    final payment = widget.payment!;
    return (
      widget.sales.cartRevision.value,
      widget.sales.pickerPersonId,
      widget.sales.totalCost.value,
      payment.cashValueController.text,
      payment.partnerIdController.text,
      payment.boxIdController.text,
    );
  }

  void _showReview() {
    if (_choices.isNotEmpty || !widget.sales.canContinueFromPicker) {
      _say('اختار الأصناف أول قبل مراجعة الفاتورة.');
      return;
    }
    if (widget.payment == null) {
      Navigator.of(context).pop();
      widget.sales.openInstantSaleCheckout(lammahReview: true);
      return;
    }
    final payment = widget.payment!;
    final total = widget.sales.totalCost.value;
    final paid = SalesAmountFormat.parse(payment.cashValueController.text);
    if (widget.sales.lammahCash != null || paid > total) {
      _say(
          'المبلغ المدفوع أعلى من إجمالي الفاتورة. حدّد المبلغ الصحيح ثم اعرض الملخص.');
      return;
    }
    if (paid < total && payment.partnerIdController.text.trim().isEmpty) {
      _say('اختار الزبون قبل تأكيد فاتورة عليها مبلغ متبقّي.');
      return;
    }
    _review = _snapshot();
    _say([
      for (final line in widget.sales.cartLines)
        '${line.displayName} × ${line.quantityText}',
      if (widget.sales.selectedOfferPackage case final package?) package.name,
      'الزبون: ${widget.sales.pickerSelectedPartner.value?.name ?? 'بيع مباشر'}',
      'الإجمالي: ${SalesAmountFormat.display(total)} شيكل',
      'المدفوع: ${SalesAmountFormat.display(paid)} شيكل',
      'المتبقي: ${SalesAmountFormat.display(total - paid)} شيكل',
      'إذا الملخص صحيح، قل «أكّد البيع» بأمر منفصل.',
    ].join('\n'));
  }

  Future<void> _confirm() async {
    if (widget.payment == null ||
        _review == null ||
        _choices.isNotEmpty ||
        _work.isNotEmpty ||
        _review != _snapshot()) {
      _review = null;
      _say('اعرض الملخص الحالي أول، وبعدها قل «أكّد البيع».');
      return;
    }
    _review = null;
    final host = widget.hostContext;
    final sale = widget.sales;
    Navigator.of(context).pop();
    if (host.mounted) await sale.submitInstantSaleWithPayment(host);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: ConstrainedBox(
          constraints:
              BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(20),
            children: [
              ListTile(
                  leading: _RobotBadge(listening: _listening),
                  title: const Text('لمّاح')),
              if (_transcript.isNotEmpty) SelectableText(_transcript),
              if (_listening)
                SizedBox(
                    height: 45,
                    child: Row(children: [
                      for (final level in _levels)
                        Expanded(
                            child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          height: 2 + level * 40,
                          color: Theme.of(context).colorScheme.primary,
                        )),
                    ])),
              if (_busy && !_listening) const LinearProgressIndicator(),
              Text(_message),
              if (widget.sales.cartDistinctCount > 0)
                Text('الأصناف في المسودة: ${widget.sales.cartDistinctCount}'),
              if (_choices.isEmpty)
                if (_recentProduct case final product?)
                  ListTile(
                    leading: SaleSuggestionThumbnail(product: product),
                    title: Text(product.nameAr),
                  ),
              if (_choices.isEmpty && !_busy && !widget.reviewOnOpen)
                const Text(
                    'للفاتورة الطويلة، احكِ الأصناف على دفعات. كل دفعة بتنضاف لنفس المسودة.'),
              if (_canRecoverTranscript && !_busy && !_listening)
                TextButton(
                  onPressed: _editTranscript,
                  child: const Text('راجع النص وأعد المحاولة'),
                ),
              if (_choices.isNotEmpty)
                TextButton(
                  onPressed: _busy ? null : () => _chooseByTap(null),
                  child: const Text('تخطّى هذا الخيار'),
                ),
              for (var i = 0; i < _choices.length; i++)
                ListTile(
                  title: Text('${i + 1}. ${_choices[i].label}'),
                  leading: _choices[i].product == null
                      ? null
                      : SaleSuggestionThumbnail(product: _choices[i].product!),
                  onTap: _busy ? null : () => _chooseByTap(i),
                ),
              FilledButton.icon(
                onPressed: _busy ? null : _listen,
                icon: Icon(_listening ? Icons.stop : Icons.mic_none),
                label: Text(_listening ? 'وقف الاستماع' : 'ابدأ الاستماع'),
              ),
            ],
          ),
        ),
      );
}

class SaleSuggestionThumbnail extends StatelessWidget {
  const SaleSuggestionThumbnail({super.key, required this.product});
  final ProductModel product;

  @override
  Widget build(BuildContext context) => ProductPriorityImage(
        key: ValueKey(product.id),
        imageUrls: product.allImageUrlsInPriority,
        width: 50,
        height: 50,
        borderRadius: BorderRadius.circular(8),
        missingPlaceholder: const Icon(Icons.inventory_2_outlined),
      );
}
