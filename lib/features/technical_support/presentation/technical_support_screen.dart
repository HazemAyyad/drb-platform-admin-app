import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:audio_waveforms/audio_waveforms.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';
import 'package:video_player/video_player.dart';

import '../../../core/services/support_realtime_service.dart';
import '../../../core/services/foreground_poller.dart';
import '../../../core/services/coalesced_refresh.dart';
import '../../../core/utils/app_colors.dart';
import '../../../core/widgets/person_avatar_image.dart';
import '../../admin/whatsapp_center/presentation/views/whatsapp_camera_screen.dart';
import '../../bottom_nav_bar/controllers/bottom_nav_bar_controller.dart';
import '../../bottom_nav_bar/widgets/custom_bottom_nav_bar.dart';
import '../../../routes/app_routes.dart';
import '../data/support_service.dart';
import '../../../platform/tenant_scope.dart';

import '../../../core/helpers/app_failure_notice.dart';

class TechnicalSupportScreen extends StatefulWidget {
  final int? conversationId;
  final String supportSource;

  const TechnicalSupportScreen({
    Key? key,
    this.conversationId,
    this.supportSource = 'employee',
  }) : super(key: key);

  @override
  State<TechnicalSupportScreen> createState() => _TechnicalSupportScreenState();
}

class _TechnicalSupportScreenState extends State<TechnicalSupportScreen> {
  late final service = SupportService(source: widget.supportSource);
  final searchController = TextEditingController();
  final searchFocusNode = FocusNode();
  final subjectController = TextEditingController();
  final messageController = TextEditingController();
  final messagesScrollController = ScrollController();
  final dateFormat = DateFormat('yyyy-MM-dd HH:mm');
  final uuid = const Uuid();
  late final RecorderController recorder;

  bool loading = true;
  bool sending = false;
  bool canManageSupport = false;
  bool recording = false;
  bool recordingPaused = false;
  Duration recordingDuration = Duration.zero;
  String status = 'all';
  late String source;
  String assignment = 'all';
  bool needsReply = false;
  bool searchVisible = false;
  String? recordingPath;
  bool openedAtLatestMessage = false;
  List<SupportConversation> conversations = [];
  SupportConversation? conversation;
  List<SupportMessage> messages = [];
  ForegroundPoller? poller;
  final _listLoad = CoalescedRefresh();
  final _conversationLoad = CoalescedRefresh();
  Timer? recordingTimer;
  late final SupportRealtimeService realtime;
  SupportRealtimeState realtimeState = SupportRealtimeState.disconnected;
  bool requesterIsTyping = false;
  String typingActorName = '';
  Timer? typingIdleTimer;
  Timer? remoteTypingTimer;
  Timer? presenceRefreshTimer;
  ForegroundPoller? supportPresenceTimer;
  DateTime? lastTypingSignal;
  bool typingSent = false;

  static const pageColor = AppColors.operationalSurface;
  static const cardColor = Colors.white;
  static const borderColor = AppColors.operationalCardBorder;
  static const actionColor = AppColors.operationalPurple;
  static const mutedColor = Color(0xff6b7280);
  static const bubbleMine = Color(0xffeeeaff);
  static const composerColor = Color(0xfff8f7fc);

  bool get inConversation => widget.conversationId != null;
  bool get isStoreSupport => widget.supportSource == 'online_store';
  bool get customerImagesOnly => false;
  String get listRoute =>
      isStoreSupport ? '/StoreSupport' : '/TechnicalSupport';
  String get sectionTitle => isStoreSupport ? 'دعم المتجر' : 'دعم الموظفين';

  @override
  void initState() {
    super.initState();
    source = widget.supportSource;
    recorder = RecorderController()
      ..androidEncoder = AndroidEncoder.aac
      ..androidOutputFormat = AndroidOutputFormat.mpeg4
      ..iosEncoder = IosEncoder.kAudioFormatMPEG4AAC
      ..sampleRate = 48000
      ..bitRate = 128000;
    realtime = SupportRealtimeService(
      onPayload: _onRealtimePayload,
      onState: (value) {
        if (!mounted) return;
        setState(() => realtimeState = value);
        _configureFallbackPoller();
      },
      onReconnect: () => inConversation
          ? _loadConversation(silent: true)
          : _loadList(silent: true),
    );
    inConversation ? _loadConversation() : _loadList();
    inConversation
        ? realtime.watchConversation(widget.conversationId!)
        : realtime.watchInbox();
    _configureFallbackPoller();
    if (inConversation && isStoreSupport) {
      presenceRefreshTimer = Timer.periodic(
        const Duration(seconds: 30),
        (_) {
          if (mounted) setState(() {});
        },
      );
    }
  }

  @override
  void dispose() {
    poller?.dispose();
    typingIdleTimer?.cancel();
    remoteTypingTimer?.cancel();
    presenceRefreshTimer?.cancel();
    supportPresenceTimer?.dispose();
    _stopTyping();
    realtime.dispose();
    recordingTimer?.cancel();
    recorder.dispose();
    messagesScrollController.dispose();
    searchController.dispose();
    searchFocusNode.dispose();
    subjectController.dispose();
    messageController.dispose();
    super.dispose();
  }

  Future<void> _loadList({bool silent = false, bool queueIfBusy = true}) {
    return _listLoad.run(() => _fetchList(silent: silent),
        queueIfBusy: queueIfBusy);
  }

  Future<void> _fetchList({required bool silent}) async {
    if (!mounted) return;
    if (!silent) setState(() => loading = true);
    try {
      final result = await service.getConversations(
        status: status,
        search: searchController.text,
        source: source,
        needsReply: needsReply,
        assignment: assignment,
      );
      canManageSupport = result.canManage;
      conversations = result.items;
    } catch (e) {
      _message(e.toString());
    } finally {
      if (mounted) {
        setState(() {
          if (!silent) loading = false;
        });
      }
    }
  }

  void _configureFallbackPoller() {
    if (realtimeState == SupportRealtimeState.connected) {
      poller?.dispose();
      poller = null;
      return;
    }
    // Reconnect state changes must not keep postponing the fallback refresh.
    if (poller != null) return;
    poller = ForegroundPoller(
      interval: const Duration(seconds: 20),
      isVisible: () => mounted && ModalRoute.of(context)?.isCurrent == true,
      task: () async {
        if (sending || recording) return;
        await (inConversation
            ? _loadConversation(silent: true, queueIfBusy: false)
            : _loadList(silent: true, queueIfBusy: false));
      },
    )..start();
  }

  void _onRealtimePayload(Map<String, dynamic> payload) {
    if (!mounted) return;
    if (inConversation &&
        payload.containsKey('is_typing') &&
        _isRemoteTypingActor(payload['actor_type']?.toString() ?? '')) {
      _setRemoteTyping(
        payload['is_typing'] == true,
        payload['actor_name']?.toString() ?? '',
      );
      return;
    }
    if (!inConversation) {
      _loadList(silent: true);
      return;
    }
    final rawConversation = payload['conversation'];
    final rawMessage = payload['message'];
    if (rawConversation is Map) {
      final updated = SupportConversation.fromJson(
        Map<String, dynamic>.from(rawConversation),
      );
      if (updated.id == widget.conversationId) conversation = updated;
    }
    if (rawMessage is Map) {
      final message = SupportMessage.fromJson(
        Map<String, dynamic>.from(rawMessage),
      );
      if (message.conversationId == widget.conversationId) {
        final index = messages.indexWhere(
          (row) =>
              row.id == message.id ||
              (message.clientMessageId.isNotEmpty &&
                  row.clientMessageId == message.clientMessageId),
        );
        messages = [...messages];
        if (index >= 0) {
          messages[index] = message;
        } else {
          messages.add(message);
        }
        messages.sort(_messageOrder);
        if (!_isMine(message)) _clearRemoteTyping();
        service.markRead(widget.conversationId!);
        _scrollToLatest();
      }
    }
    setState(() {});
  }

  Future<void> _loadConversation(
      {bool silent = false, bool queueIfBusy = true}) {
    return _conversationLoad.run(() => _fetchConversation(silent: silent),
        queueIfBusy: queueIfBusy);
  }

  Future<void> _fetchConversation({required bool silent}) async {
    if (!mounted) return;
    final wasNearBottom = !messagesScrollController.hasClients ||
        messagesScrollController.position.maxScrollExtent -
                messagesScrollController.position.pixels <
            140;
    if (!silent) setState(() => loading = true);
    try {
      final result = await service.getConversation(widget.conversationId!);
      if (!mounted) return;
      canManageSupport = result.canManage;
      conversation = result.conversation;
      if (PlatformRuntime.installed && !isStoreSupport) {
        _setRemoteTyping(
          result.typing['is_typing'] == true &&
              _isRemoteTypingActor(
                  result.typing['actor_type']?.toString() ?? ''),
          result.typing['actor_name']?.toString() ?? '',
        );
      }
      _startSupportPresenceHeartbeat();
      final pending = messages
          .where((row) => row.delivery != SupportMessageDelivery.sent)
          .where(
            (row) => !result.messages.any(
              (server) =>
                  server.clientMessageId.isNotEmpty &&
                  server.clientMessageId == row.clientMessageId,
            ),
          );
      messages = [...result.messages, ...pending]..sort(_messageOrder);
      await service.markRead(widget.conversationId!);
      if (!openedAtLatestMessage || wasNearBottom) {
        openedAtLatestMessage = true;
        _scrollToLatest();
      }
    } catch (e) {
      if (!silent) _message(e.toString());
    } finally {
      if (mounted && !silent) setState(() => loading = false);
      if (mounted && silent) setState(() {});
    }
  }

  void _startSupportPresenceHeartbeat() {
    if (!inConversation || !isStoreSupport || !canManageSupport) return;
    final id = widget.conversationId;
    if (id == null || supportPresenceTimer != null) return;

    service.updatePresence(id).catchError((_) {});
    supportPresenceTimer = ForegroundPoller(
      interval: const Duration(seconds: 30),
      isVisible: () => mounted && ModalRoute.of(context)?.isCurrent == true,
      task: () => service.updatePresence(id),
    )..start();
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!messagesScrollController.hasClients) return;
      messagesScrollController.animateTo(
        messagesScrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _createConversation() async {
    final subject = subjectController.text.trim();
    final message = messageController.text.trim();
    if (message.isEmpty) {
      _message('اكتب تفاصيل طلب الدعم');
      return;
    }

    setState(() => sending = true);
    try {
      final created = await service.createConversation(
        subject: subject,
        message: message,
      );
      subjectController.clear();
      messageController.clear();
      if (mounted) Navigator.pop(context);
      Get.toNamed('$listRoute/${created.id}');
    } catch (e) {
      _message(e.toString());
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> _sendMessage({
    List<String> files = const [],
    SupportMessage? retry,
  }) async {
    final text = retry?.body ?? messageController.text.trim();
    final localFiles = retry?.localFilePaths ?? files;
    if (text.isEmpty && localFiles.isEmpty) return;

    final clientMessageId = retry?.clientMessageId ?? uuid.v4();
    final optimistic = SupportMessage(
      id: retry?.id ?? -DateTime.now().microsecondsSinceEpoch,
      conversationId: widget.conversationId!,
      senderUserId: 0,
      senderEmployeeId: 0,
      senderName: '',
      senderType: canManageSupport ? 'support' : 'employee',
      messageType: localFiles.isEmpty ? 'text' : 'document',
      body: text,
      attachments: const [],
      reactions: const [],
      myReaction: '',
      createdAt: retry?.createdAt ?? DateTime.now(),
      clientMessageId: clientMessageId,
      delivery: SupportMessageDelivery.sending,
      localFilePaths: localFiles,
    );
    setState(() {
      messages = [
        ...messages.where(
          (row) => row.clientMessageId != clientMessageId,
        ),
        optimistic,
      ]..sort(_messageOrder);
      if (retry == null) messageController.clear();
    });
    _stopTyping();
    _scrollToLatest();
    try {
      final sent = await service.sendMessage(
        conversationId: widget.conversationId!,
        message: text,
        clientMessageId: clientMessageId,
        files: localFiles,
      );
      if (!mounted) return;
      setState(() {
        messages = [
          ...messages.where(
            (row) => row.clientMessageId != clientMessageId,
          ),
          sent,
        ]..sort(_messageOrder);
      });
      _scrollToLatest();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        messages = messages
            .map(
              (row) => row.clientMessageId == clientMessageId
                  ? row.copyWith(delivery: SupportMessageDelivery.failed)
                  : row,
            )
            .toList();
      });
    }
  }

  static int _messageOrder(SupportMessage a, SupportMessage b) {
    final time = (a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0))
        .compareTo(b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0));
    return time != 0 ? time : a.id.compareTo(b.id);
  }

  void _composerChanged(String value) {
    setState(() {});
    if (value.trim().isEmpty || conversation?.status == 'closed') {
      _stopTyping();
      return;
    }
    final now = DateTime.now();
    if (!typingSent ||
        lastTypingSignal == null ||
        now.difference(lastTypingSignal!) >= const Duration(seconds: 2)) {
      typingSent = true;
      lastTypingSignal = now;
      _sendTyping(widget.conversationId!, true);
    }
    typingIdleTimer?.cancel();
    typingIdleTimer = Timer(const Duration(seconds: 3), _stopTyping);
  }

  void _stopTyping() {
    typingIdleTimer?.cancel();
    final id = widget.conversationId;
    if (!typingSent || id == null) return;
    typingSent = false;
    lastTypingSignal = null;
    _sendTyping(id, false);
  }

  Future<void> _sendTyping(int id, bool value) async {
    try {
      await service.setTyping(id, value);
    } catch (_) {}
  }

  bool _isRemoteTypingActor(String actorType) {
    return canManageSupport ? actorType != 'support' : actorType == 'support';
  }

  void _setRemoteTyping(bool value, String actorName) {
    remoteTypingTimer?.cancel();
    setState(() {
      requesterIsTyping = value;
      if (actorName.isNotEmpty) typingActorName = actorName;
    });
    if (value) {
      remoteTypingTimer = Timer(
        const Duration(seconds: 6),
        _clearRemoteTyping,
      );
    }
  }

  void _clearRemoteTyping() {
    remoteTypingTimer?.cancel();
    if (!mounted || !requesterIsTyping) return;
    setState(() => requesterIsTyping = false);
  }

  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: !(PlatformRuntime.installed && isStoreSupport),
      type: FileType.custom,
      allowedExtensions: const [
        'jpg',
        'jpeg',
        'png',
        'webp',
        'pdf',
        'doc',
        'docx',
        'xls',
        'xlsx',
        'txt',
        'mp3',
        'm4a',
        'ogg',
        'wav',
        'mp4',
        'mov',
        'webm',
      ],
    );
    final paths = result?.files
            .map((file) => file.path)
            .whereType<String>()
            .where((path) => path.isNotEmpty)
            .toList() ??
        const [];
    if (paths.isNotEmpty) await _sendMessage(files: paths);
  }

  Future<void> _pickMediaFromGallery() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: !(PlatformRuntime.installed && isStoreSupport),
      type: FileType.custom,
      allowedExtensions: customerImagesOnly
          ? const ['jpg', 'jpeg', 'png', 'webp', 'heic', 'heif']
          : const [
              'jpg',
              'jpeg',
              'png',
              'webp',
              'heic',
              'heif',
              'mp4',
              'mov',
              'webm',
              '3gp',
              'm4v',
              'avi',
            ],
    );
    final paths = result?.files
            .map((file) => file.path)
            .whereType<String>()
            .where((path) => path.isNotEmpty)
            .toList() ??
        const [];
    if (paths.isNotEmpty) await _sendMessage(files: paths);
  }

  Future<void> _openCameraCapture() async {
    if (customerImagesOnly) {
      final image = await ImagePicker().pickImage(source: ImageSource.camera);
      if (image != null && mounted) await _sendMessage(files: [image.path]);
      return;
    }
    final capture =
        await Get.to<WhatsAppCapture>(() => const WhatsAppCameraScreen());
    if (capture != null && capture.path.isNotEmpty) {
      await _sendMessage(files: [capture.path]);
    }
  }

  Future<void> _startRecording() async {
    if (recording || sending || conversation?.status == 'closed') return;
    var permission = await Permission.microphone.status;
    if (!permission.isGranted) {
      permission = await Permission.microphone.request();
    }
    if (!permission.isGranted) {
      _message('يجب السماح باستخدام الميكروفون لتسجيل رسالة صوتية');
      return;
    }

    final directory = await getTemporaryDirectory();
    recordingPath =
        '${directory.path}/support_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    try {
      await recorder.record(path: recordingPath!);
      recordingTimer?.cancel();
      setState(() {
        recording = true;
        recordingPaused = false;
        recordingDuration = Duration.zero;
      });
      recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && !recordingPaused) {
          setState(() => recordingDuration += const Duration(seconds: 1));
        }
      });
    } catch (e) {
      _message('تعذر بدء التسجيل: $e');
    }
  }

  Future<void> _toggleRecordingPause() async {
    if (!recording) return;
    try {
      if (recordingPaused) {
        await recorder.record();
      } else {
        await recorder.pause();
      }
      if (mounted) setState(() => recordingPaused = !recordingPaused);
    } catch (e) {
      _message('تعذر إيقاف أو متابعة التسجيل: $e');
    }
  }

  Future<void> _cancelRecording() async {
    if (!recording) return;
    recordingTimer?.cancel();
    try {
      final path = await recorder.stop() ?? recordingPath;
      if (path != null) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      recording = false;
      recordingPaused = false;
      recordingDuration = Duration.zero;
      recordingPath = null;
    });
  }

  Future<void> _stopAndSendRecording() async {
    if (!recording) return;
    recordingTimer?.cancel();
    try {
      final path = await recorder.stop() ?? recordingPath;
      if (mounted) {
        setState(() {
          recording = false;
          recordingPaused = false;
          recordingDuration = Duration.zero;
          recordingPath = null;
        });
      }
      if (path == null || !await File(path).exists()) return;
      await _sendMessage(files: [path]);
    } catch (e) {
      if (mounted) {
        setState(() {
          recording = false;
          recordingPaused = false;
          recordingDuration = Duration.zero;
          recordingPath = null;
        });
      }
      _message('تعذر إرسال التسجيل: $e');
    }
  }

  Future<void> _changeStatus(String value) async {
    if (conversation == null) return;
    try {
      await service.updateStatus(conversation!.id, value);
      await _loadConversation();
    } catch (e) {
      _message(e.toString());
    }
  }

  Future<void> _assignToMe() async {
    if (conversation == null) return;
    try {
      await service.updateStatus(
        conversation!.id,
        conversation!.status,
        assignToMe: true,
      );
      await _loadConversation();
    } catch (e) {
      _message(e.toString());
    }
  }

  Future<void> _reactToMessage(SupportMessage message, String reaction) async {
    try {
      final updated = await service.reactToMessage(
        conversationId: message.conversationId,
        messageId: message.id,
        reaction: message.myReaction == reaction ? null : reaction,
      );
      final index = messages.indexWhere((item) => item.id == updated.id);
      if (index >= 0 && mounted) {
        setState(() => messages[index] = updated);
      }
    } catch (e) {
      _message(e.toString());
    }
  }

  void _message(String text) {
    if (!mounted) return;
    AppFailureNotice.show(
      context: context,
      title: 'خطأ',
      message: text,
    );
  }

  void _toggleSearch() {
    final show = !searchVisible;
    setState(() => searchVisible = show);
    if (show) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => searchFocusNode.requestFocus(),
      );
      return;
    }
    searchFocusNode.unfocus();
    if (searchController.text.isNotEmpty) {
      searchController.clear();
      _loadList();
    }
  }

  Future<void> _openListFilters() async {
    var nextStatus = status;
    var nextAssignment = assignment;
    var nextNeedsReply = needsReply;
    final apply = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Container(
            margin: EdgeInsets.all(12.w),
            padding: EdgeInsets.all(16.w),
            decoration: BoxDecoration(
              color: const Color(0xfff7f7f9),
              borderRadius: BorderRadius.circular(18.r),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'فلترة المحادثات',
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xff202124),
                  ),
                ),
                SizedBox(height: 12.h),
                Text('الحالة', style: TextStyle(fontSize: 12.sp)),
                SizedBox(height: 5.h),
                Wrap(
                  spacing: 6.w,
                  children: const {
                    'all': 'الكل',
                    'open': 'مفتوحة',
                    'pending': 'متابعة',
                    'closed': 'مغلقة',
                  }.entries.map((entry) {
                    return ChoiceChip(
                      label: Text(entry.value),
                      selected: nextStatus == entry.key,
                      onSelected: (_) =>
                          setSheetState(() => nextStatus = entry.key),
                    );
                  }).toList(),
                ),
                if (canManageSupport) ...[
                  SizedBox(height: 10.h),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    activeThumbColor: actionColor,
                    title: const Text('بحاجة لرد'),
                    value: nextNeedsReply,
                    onChanged: (value) =>
                        setSheetState(() => nextNeedsReply = value),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: nextAssignment,
                    decoration: _sheetInputDecoration('التعيين'),
                    items: const [
                      DropdownMenuItem(
                        value: 'all',
                        child: Text('كل التعيينات'),
                      ),
                      DropdownMenuItem(
                        value: 'mine',
                        child: Text('المعيّنة لي'),
                      ),
                      DropdownMenuItem(
                        value: 'unassigned',
                        child: Text('غير معيّنة'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setSheetState(() => nextAssignment = value);
                      }
                    },
                  ),
                ],
                SizedBox(height: 14.h),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: actionColor,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('تطبيق'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (apply != true || !mounted) return;
    setState(() {
      status = nextStatus;
      assignment = nextAssignment;
      needsReply = nextNeedsReply;
    });
    await _loadList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: pageColor,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              inConversation ? sectionTitle : 'محادثات $sectionTitle',
              style: const TextStyle(
                color: Color(0xff202124),
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              realtimeState == SupportRealtimeState.connected
                  ? 'متصل مباشرة'
                  : 'إعادة الاتصال · تحديث احتياطي فعّال',
              style: TextStyle(
                fontSize: 10,
                color: realtimeState == SupportRealtimeState.connected
                    ? Colors.green.shade700
                    : mutedColor,
              ),
            ),
          ],
        ),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xff202124),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        actions: [
          if (!inConversation) ...[
            IconButton(
              tooltip: searchVisible ? 'إغلاق البحث' : 'بحث',
              onPressed: _toggleSearch,
              icon: Icon(searchVisible ? Icons.close : Icons.search),
            ),
            IconButton(
              tooltip: 'فلترة المحادثات',
              onPressed: _openListFilters,
              icon: const Icon(Icons.tune_rounded),
            ),
          ],
        ],
      ),
      floatingActionButton: inConversation || canManageSupport
          ? null
          : FloatingActionButton(
              backgroundColor: actionColor,
              onPressed: _openCreateSheet,
              child: const Icon(Icons.add_comment, color: Colors.white),
            ),
      body: loading
          ? const Center(child: CircularProgressIndicator(color: actionColor))
          : inConversation
              ? _conversationBody()
              : _listBody(),
      bottomNavigationBar:
          !inConversation && Get.isRegistered<BottomNavBarController>()
              ? Listener(
                  onPointerUp: (_) {
                    Future<void>.delayed(Duration.zero, () {
                      Get.offAllNamed(AppRoutes.BOTTOMNAVBARSCREEN);
                    });
                  },
                  child: const CustomBottomNavigationBar(),
                )
              : null,
    );
  }

  Widget _listBody() {
    return Column(
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          alignment: Alignment.topCenter,
          child: searchVisible
              ? Container(
                  color: Colors.white,
                  padding: EdgeInsets.fromLTRB(10.w, 4.h, 10.w, 8.h),
                  child: TextField(
                    key: const Key('support-inbox-search'),
                    controller: searchController,
                    focusNode: searchFocusNode,
                    textInputAction: TextInputAction.search,
                    decoration: _sheetInputDecoration(
                      'ابحث بالاسم أو الرسالة',
                    ).copyWith(
                      prefixIcon: const Icon(Icons.search, color: actionColor),
                      suffixIcon: searchController.text.isEmpty
                          ? null
                          : IconButton(
                              onPressed: () {
                                searchController.clear();
                                setState(() {});
                                _loadList();
                              },
                              icon: const Icon(Icons.close),
                            ),
                    ),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _loadList(),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        Expanded(
          child: conversations.isEmpty
              ? const Center(child: Text('لا توجد محادثات دعم'))
              : RefreshIndicator(
                  color: actionColor,
                  onRefresh: _loadList,
                  child: ListView.separated(
                    padding: EdgeInsets.fromLTRB(8.w, 6.h, 8.w, 10.h),
                    itemCount: conversations.length,
                    separatorBuilder: (_, __) => SizedBox(height: 5.h),
                    itemBuilder: (context, index) =>
                        _conversationCard(conversations[index]),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _conversationCard(SupportConversation item) {
    final unread =
        canManageSupport ? item.supportUnreadCount : item.employeeUnreadCount;
    final requester =
        item.requesterName.isNotEmpty ? item.requesterName : item.employeeName;
    final productName =
        item.productContext?['name_ar']?.toString().trim() ?? '';
    final isProduct =
        item.contextType == 'product' || item.productContext != null;
    final contextLabel = isProduct
        ? productName.isEmpty
            ? 'محادثة منتج'
            : 'منتج · $productName'
        : 'محادثة عامة';
    return InkWell(
      borderRadius: BorderRadius.circular(12.r),
      onTap: () => Get.toNamed('$listRoute/${item.id}'),
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 8.h),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(color: borderColor),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 5,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 42.w,
                  height: 42.w,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: borderColor),
                  ),
                  child: PersonAvatarImage(
                    imageUrl: item.requesterImageUrl,
                    width: 42.w,
                    height: 42.w,
                    circular: true,
                  ),
                ),
                if (isStoreSupport)
                  PositionedDirectional(
                    end: -1,
                    bottom: 0,
                    child: Container(
                      width: 10.w,
                      height: 10.w,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: item.requesterIsOnline
                            ? Colors.green.shade600
                            : Colors.grey.shade400,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                    ),
                  ),
              ],
            ),
            SizedBox(width: 9.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          requester.isEmpty ? 'مستخدم المتجر' : requester,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5.sp,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xff202124),
                          ),
                        ),
                      ),
                      if (item.lastMessageAt != null)
                        Text(
                          _compactDate(item.lastMessageAt!),
                          style: TextStyle(
                            color: mutedColor,
                            fontSize: 9.5.sp,
                          ),
                        ),
                    ],
                  ),
                  SizedBox(height: 3.h),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.lastMessage.isEmpty
                              ? 'لم تُرسل رسائل بعد'
                              : item.lastMessage,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: item.lastMessage.isEmpty
                                ? mutedColor
                                : const Color(0xff4b5563),
                            fontSize: 11.5.sp,
                            fontWeight:
                                unread > 0 ? FontWeight.w700 : FontWeight.w400,
                          ),
                        ),
                      ),
                      if (unread > 0) ...[
                        SizedBox(width: 6.w),
                        Container(
                          constraints: BoxConstraints(minWidth: 20.w),
                          padding: EdgeInsets.symmetric(
                            horizontal: 5.w,
                            vertical: 2.h,
                          ),
                          decoration: const BoxDecoration(
                            color: actionColor,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            unread > 99 ? '99+' : '$unread',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9.sp,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: 4.h),
                  Row(
                    children: [
                      Icon(
                        isProduct
                            ? Icons.inventory_2_outlined
                            : Icons.chat_bubble_outline_rounded,
                        size: 11.sp,
                        color: mutedColor,
                      ),
                      SizedBox(width: 3.w),
                      Flexible(
                        child: Text(
                          contextLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: mutedColor, fontSize: 9.5.sp),
                        ),
                      ),
                      if (item.createdAt != null) ...[
                        Text(
                          '  ·  بدأت ${_compactDate(item.createdAt!)}',
                          style: TextStyle(color: mutedColor, fontSize: 9.5.sp),
                        ),
                      ],
                      const Spacer(),
                      _statusChip(item.status),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _compactDate(DateTime value) {
    final local = value.toLocal();
    final now = DateTime.now();
    if (local.year == now.year &&
        local.month == now.month &&
        local.day == now.day) {
      return DateFormat('HH:mm').format(local);
    }
    if (local.year == now.year) return DateFormat('dd/MM').format(local);
    return DateFormat('dd/MM/yy').format(local);
  }

  Widget _conversationBody() {
    final item = conversation;
    return Column(
      children: [
        if (item != null)
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 9.h),
            color: Colors.white,
            child: Row(
              children: [
                _requesterAvatar(item, 36.r),
                SizedBox(width: 9.w),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.subject.isEmpty ? 'طلب دعم فني' : item.subject,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (canManageSupport && item.requesterName.isNotEmpty)
                        Text(
                          '${item.requesterName}${item.requesterPhone.isEmpty ? '' : ' · ${item.requesterPhone}'}',
                          style: TextStyle(fontSize: 11.sp, color: mutedColor),
                        ),
                      Text(
                        isStoreSupport
                            ? _requesterPresenceLabel(item)
                            : _statusLabel(item.status),
                        style: TextStyle(
                          fontSize: 10.sp,
                          color: item.requesterIsOnline
                              ? Colors.green.shade700
                              : mutedColor,
                          fontWeight: item.requesterIsOnline
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                if (canManageSupport)
                  _supportStatusActions(item)
                else
                  _statusChip(item.status),
              ],
            ),
          ),
        if (item?.productContext != null) _productContextCard(item!),
        Expanded(
          child: messages.isEmpty
              ? const Center(child: Text('لا توجد رسائل بعد'))
              : ListView.builder(
                  controller: messagesScrollController,
                  padding: EdgeInsets.all(10.w),
                  itemCount: messages.length,
                  itemBuilder: (context, index) => _messageBubble(
                    messages[index],
                    _isMine(messages[index]),
                  ),
                ),
        ),
        if (requesterIsTyping)
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: EdgeInsets.fromLTRB(14.w, 5.h, 14.w, 2.h),
            child: Text(
              '${typingActorName.isEmpty ? (isStoreSupport ? 'الزبون' : 'الموظف') : typingActorName} يكتب الآن...',
              style: TextStyle(
                color: actionColor,
                fontSize: 11.sp,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        _composer(),
      ],
    );
  }

  Widget _supportStatusActions(SupportConversation item) {
    final closed = item.status == 'closed';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (item.assignedToUserId == 0)
          IconButton(
            tooltip: 'تعيين المحادثة لي',
            onPressed: sending ? null : _assignToMe,
            icon: const Icon(Icons.person_add_alt_1_outlined),
          )
        else if (item.assignedToName.isNotEmpty)
          Tooltip(
            message: 'مُعيّنة إلى ${item.assignedToName}',
            child: const Icon(Icons.person_outline, color: actionColor),
          ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: pageColor,
            borderRadius: BorderRadius.circular(8.r),
            border: Border.all(color: borderColor),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 8.w),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: item.status,
                items: const [
                  DropdownMenuItem(value: 'open', child: Text('مفتوحة')),
                  DropdownMenuItem(value: 'pending', child: Text('متابعة')),
                  DropdownMenuItem(value: 'closed', child: Text('مغلقة')),
                ],
                onChanged: (value) {
                  if (value != null) _changeStatus(value);
                },
              ),
            ),
          ),
        ),
        SizedBox(width: 6.w),
        IconButton.filledTonal(
          tooltip: closed ? 'إعادة فتح المحادثة' : 'إغلاق المحادثة',
          style: IconButton.styleFrom(
            backgroundColor:
                closed ? Colors.orange.shade50 : Colors.green.shade50,
            foregroundColor:
                closed ? Colors.orange.shade800 : Colors.green.shade800,
          ),
          onPressed:
              sending ? null : () => _changeStatus(closed ? 'open' : 'closed'),
          icon: Icon(closed ? Icons.lock_open : Icons.check_circle_outline),
        ),
      ],
    );
  }

  bool _isMine(SupportMessage message) {
    return canManageSupport
        ? message.senderType == 'support'
        : message.senderType == 'employee';
  }

  Widget _productContextCard(SupportConversation item) {
    final product = item.productContext!;
    final name = (product['name_ar'] ??
            product['name_en'] ??
            product['name_he'] ??
            'منتج المتجر')
        .toString();
    final image = product['primary_image']?.toString() ?? '';
    return Container(
      width: double.infinity,
      margin: EdgeInsets.fromLTRB(10.w, 8.h, 10.w, 0),
      padding: EdgeInsets.all(9.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          if (image.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(6.r),
              child: Image.network(
                image,
                width: 46.w,
                height: 46.w,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const Icon(Icons.two_wheeler),
              ),
            )
          else
            const Icon(Icons.two_wheeler, color: actionColor),
          SizedBox(width: 9.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'استفسار عن منتج',
                  style: TextStyle(fontSize: 10.sp, color: mutedColor),
                ),
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _requesterPresenceLabel(SupportConversation item) {
    if (item.requesterIsOnline) return 'متصل الآن';
    final lastSeen = item.requesterLastSeenAt;
    if (lastSeen == null) return 'آخر اتصال غير متوفر';
    return 'آخر اتصال: ${dateFormat.format(lastSeen)}';
  }

  Widget _requesterAvatar(SupportConversation item, double size) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: size,
          height: size,
          padding: EdgeInsets.all(1.5.w),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(color: borderColor),
          ),
          child: PersonAvatarImage(
            imageUrl: item.requesterImageUrl,
            width: size - 3.w,
            height: size - 3.w,
            circular: true,
          ),
        ),
        if (isStoreSupport)
          PositionedDirectional(
            end: -1.w,
            bottom: -1.h,
            child: Container(
              width: 11.w,
              height: 11.w,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: item.requesterIsOnline
                    ? Colors.green.shade500
                    : Colors.grey.shade400,
                border: Border.all(color: Colors.white, width: 2),
              ),
            ),
          ),
      ],
    );
  }

  Widget _messageAvatar(SupportMessage message) {
    const size = 34.0;
    if (message.senderType == 'support') {
      return Container(
        width: size.w,
        height: size.w,
        padding: EdgeInsets.all(5.w),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          border: Border.all(color: borderColor),
        ),
        child: Image.asset(
          'assets/images/logo_no_name_white.png',
          fit: BoxFit.contain,
        ),
      );
    }

    final imageUrl = message.senderImageUrl.isNotEmpty
        ? message.senderImageUrl
        : message.senderType == 'store_customer'
            ? conversation?.requesterImageUrl ?? ''
            : '';
    return Container(
      width: size.w,
      height: size.w,
      padding: EdgeInsets.all(1.5.w),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: Border.all(color: borderColor),
      ),
      child: PersonAvatarImage(
        imageUrl: imageUrl,
        width: size.w - 3.w,
        height: size.w - 3.w,
        circular: true,
      ),
    );
  }

  Widget _messageBubble(SupportMessage message, bool mine) {
    final bubble = GestureDetector(
      onLongPress:
              message.id > 0 &&
              message.delivery == SupportMessageDelivery.sent
          ? () => _showReactionPicker(message)
          : null,
      child: Container(
        constraints: BoxConstraints(maxWidth: Get.width * 0.68),
        padding: EdgeInsets.all(10.w),
        decoration: BoxDecoration(
          color: mine ? bubbleMine : Colors.white,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(10.r),
            topRight: Radius.circular(10.r),
            bottomLeft: Radius.circular(mine ? 10.r : 2.r),
            bottomRight: Radius.circular(mine ? 2.r : 10.r),
          ),
          border: Border.all(color: mine ? bubbleMine : borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.senderName.isNotEmpty)
              Text(
                message.senderName,
                style: TextStyle(
                  fontSize: 11.sp,
                  color: mine ? actionColor : mutedColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            if (message.body.isNotEmpty) ...[
              SizedBox(height: 3.h),
              Text(message.body, style: TextStyle(fontSize: 14.sp)),
            ],
            if (message.attachments.isNotEmpty) ...[
              SizedBox(height: 8.h),
              ...message.attachments.map(_attachmentTile),
            ],
            if (message.localFilePaths.isNotEmpty &&
                message.attachments.isEmpty) ...[
              SizedBox(height: 8.h),
              ...message.localFilePaths.map(_localAttachmentTile),
            ],
            if (message.reactions.isNotEmpty) ...[
              SizedBox(height: 7.h),
              _reactionSummary(message),
            ],
            SizedBox(height: 5.h),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                message.createdAt == null
                    ? ''
                    : dateFormat.format(message.createdAt!),
                style: TextStyle(fontSize: 10.sp, color: mutedColor),
              ),
            ),
            if (message.delivery == SupportMessageDelivery.sending)
              Text(
                'جاري الإرسال...',
                style: TextStyle(fontSize: 10.sp, color: mutedColor),
              )
            else if (message.delivery == SupportMessageDelivery.failed)
              TextButton.icon(
                onPressed: () => _sendMessage(retry: message),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  foregroundColor: Colors.red.shade700,
                ),
                icon: const Icon(Icons.refresh, size: 16),
                label: const Text('تعذر الإرسال · إعادة المحاولة'),
              ),
          ],
        ),
      ),
    );
    final avatar = _messageAvatar(message);

    return Padding(
      padding: EdgeInsets.only(bottom: 8.h),
      child: Row(
        textDirection: ui.TextDirection.ltr,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: mine
            ? [
                const Spacer(),
                Flexible(child: bubble),
                SizedBox(width: 7.w),
                avatar,
              ]
            : [
                avatar,
                SizedBox(width: 7.w),
                Flexible(child: bubble),
                const Spacer(),
              ],
      ),
    );
  }

  Widget _reactionSummary(SupportMessage message) {
    return Wrap(
      spacing: 4.w,
      runSpacing: 4.h,
      children: message.reactions
          .map(
            (reaction) => Container(
              padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
              decoration: BoxDecoration(
                color: reaction.reacted ? bubbleMine : pageColor,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: reaction.reacted ? actionColor : borderColor,
                ),
              ),
              child: Text(
                '${reaction.reaction} ${reaction.count}',
                textDirection: ui.TextDirection.ltr,
                style: TextStyle(fontSize: 10.sp, color: mutedColor),
              ),
            ),
          )
          .toList(),
    );
  }

  void _showReactionPicker(SupportMessage message) {
    const reactions = ['👍', '😂', '✅', '❌', '👎', '❤️', '😮'];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => SafeArea(
        child: Container(
          margin: EdgeInsets.all(12.w),
          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 12.h),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18.r),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.14),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: reactions
                .map(
                  (reaction) => InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () {
                      Navigator.pop(context);
                      _reactToMessage(message, reaction);
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      padding: EdgeInsets.all(8.w),
                      decoration: BoxDecoration(
                        color: message.myReaction == reaction
                            ? bubbleMine
                            : Colors.transparent,
                        shape: BoxShape.circle,
                        border: message.myReaction == reaction
                            ? Border.all(color: actionColor)
                            : null,
                      ),
                      child: Text(
                        reaction,
                        style: TextStyle(fontSize: 26.sp),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ),
    );
  }

  Widget _attachmentTile(SupportAttachment attachment) {
    if (attachment.type == 'audio' && attachment.url.isNotEmpty) {
      return SupportAudioBubble(attachment: attachment);
    }
    if (attachment.type == 'video' && attachment.url.isNotEmpty) {
      return SupportVideoBubble(attachment: attachment);
    }

    final isImage = attachment.type == 'image' && attachment.url.isNotEmpty;
    return InkWell(
      borderRadius: BorderRadius.circular(8.r),
      onTap: () => _openAttachment(attachment),
      child: Container(
        margin: EdgeInsets.only(top: 4.h),
        constraints: BoxConstraints(maxWidth: Get.width * 0.66),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.72),
          borderRadius: BorderRadius.circular(8.r),
          border: Border.all(color: borderColor),
        ),
        child: isImage
            ? ClipRRect(
                borderRadius: BorderRadius.circular(8.r),
                child: Image.network(
                  attachment.url,
                  width: Get.width * 0.58,
                  height: 150.h,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _attachmentInfoRow(attachment),
                ),
              )
            : _attachmentInfoRow(attachment),
      ),
    );
  }

  Widget _attachmentInfoRow(SupportAttachment attachment) {
    return Padding(
      padding: EdgeInsets.all(8.w),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 34.w,
            height: 34.w,
            decoration: BoxDecoration(
              color: bubbleMine,
              borderRadius: BorderRadius.circular(8.r),
            ),
            child: Icon(
              _attachmentIcon(attachment.type),
              size: 19.sp,
              color: actionColor,
            ),
          ),
          SizedBox(width: 7.w),
          Flexible(
            child: Text(
              attachment.originalName.isEmpty
                  ? _attachmentLabel(attachment.type)
                  : attachment.originalName,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _localAttachmentTile(String path) {
    final name = File(path).uri.pathSegments.last;
    return Container(
      margin: EdgeInsets.only(top: 4.h),
      padding: EdgeInsets.all(8.w),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.attach_file, size: 18, color: actionColor),
          SizedBox(width: 6.w),
          Flexible(
            child: Text(
              name.isEmpty ? 'ملف مرفق' : name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openAttachment(SupportAttachment attachment) async {
    if (attachment.type == 'image' && attachment.url.isNotEmpty) {
      await showDialog(
        context: context,
        builder: (_) => Dialog(
          insetPadding: EdgeInsets.all(12.w),
          backgroundColor: Colors.black,
          child: Stack(
            children: [
              InteractiveViewer(
                minScale: 0.8,
                maxScale: 5,
                child: Image.network(attachment.url, fit: BoxFit.contain),
              ),
              PositionedDirectional(
                top: 6.h,
                end: 6.w,
                child: IconButton.filled(
                  style: IconButton.styleFrom(backgroundColor: Colors.black54),
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      );
      return;
    }
    final uri = Uri.tryParse(attachment.url);
    if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  Widget _composer() {
    final disabled = conversation?.status == 'closed';
    return SafeArea(
      top: false,
      child: Container(
        padding: EdgeInsets.fromLTRB(8.w, 7.h, 8.w, 8.h),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: borderColor)),
        ),
        child: recording
            ? _recordingBar()
            : Row(
                children: [
                  IconButton(
                    tooltip: 'مرفقات',
                    onPressed: disabled || sending ? null : _openAttachSheet,
                    icon: const Icon(Icons.add_circle_outline,
                        color: actionColor),
                  ),
                  Expanded(
                    child: TextField(
                      controller: messageController,
                      enabled: !disabled && !sending,
                      minLines: 1,
                      maxLines: 4,
                      onChanged: _composerChanged,
                      decoration: InputDecoration(
                        hintText: disabled ? 'المحادثة مغلقة' : 'اكتب رسالة',
                        filled: true,
                        fillColor: composerColor,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20.r),
                          borderSide: const BorderSide(color: borderColor),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20.r),
                          borderSide: const BorderSide(color: borderColor),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20.r),
                          borderSide: const BorderSide(color: actionColor),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(width: 6.w),
                  _sendOrRecordButton(disabled),
                ],
              ),
      ),
    );
  }

  Widget _sendOrRecordButton(bool disabled) {
    final hasText = messageController.text.trim().isNotEmpty;
    final textOnly = customerImagesOnly;
    return IconButton.filled(
      style: IconButton.styleFrom(backgroundColor: actionColor),
      onPressed: disabled || sending || textOnly && !hasText
          ? null
          : hasText
              ? () => _sendMessage()
              : _startRecording,
      icon: sending
          ? SizedBox(
              width: 18.w,
              height: 18.w,
              child: const CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Icon(hasText || textOnly ? Icons.send : Icons.mic,
              color: Colors.white),
    );
  }

  Widget _recordingBar() {
    return Row(
      children: [
        IconButton(
          tooltip: 'إلغاء التسجيل',
          onPressed: _cancelRecording,
          icon: const Icon(Icons.delete_outline, color: Colors.red),
        ),
        Expanded(
          child: Container(
            height: 44.h,
            padding: EdgeInsets.symmetric(horizontal: 10.w),
            decoration: BoxDecoration(
              color: composerColor,
              borderRadius: BorderRadius.circular(20.r),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                Icon(Icons.fiber_manual_record,
                    size: 13.sp, color: Colors.red.shade700),
                SizedBox(width: 7.w),
                Text(
                  _duration(recordingDuration),
                  style: const TextStyle(
                    color: actionColor,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(width: 8.w),
                Expanded(
                  child: AudioWaveforms(
                    size: Size(double.infinity, 30.h),
                    recorderController: recorder,
                    waveStyle: WaveStyle(
                      waveColor: actionColor.withValues(alpha: 0.75),
                      extendWaveform: true,
                      showMiddleLine: false,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: recordingPaused ? 'متابعة' : 'إيقاف مؤقت',
                  onPressed: _toggleRecordingPause,
                  icon: Icon(recordingPaused ? Icons.play_arrow : Icons.pause),
                  color: actionColor,
                ),
              ],
            ),
          ),
        ),
        SizedBox(width: 6.w),
        IconButton.filled(
          style: IconButton.styleFrom(backgroundColor: actionColor),
          onPressed: sending ? null : _stopAndSendRecording,
          icon: const Icon(Icons.send, color: Colors.white),
        ),
      ],
    );
  }

  void _openAttachSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: EdgeInsets.fromLTRB(14.w, 12.h, 14.w, 18.h),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16.r)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 42.w,
              height: 4.h,
              decoration: BoxDecoration(
                color: borderColor,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            SizedBox(height: 12.h),
            Row(
              children: [
                Expanded(
                  child: _attachAction(
                    icon: Icons.photo_library_outlined,
                    label: 'الاستديو',
                    onTap: () => _closeSheetAndRun(_pickMediaFromGallery),
                  ),
                ),
                Expanded(
                  child: _attachAction(
                    icon: Icons.photo_camera_outlined,
                    label: 'الكاميرا',
                    onTap: () => _closeSheetAndRun(_openCameraCapture),
                  ),
                ),
              ],
            ),
            if (!customerImagesOnly) ...[
              SizedBox(height: 10.h),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: actionColor,
                    side: const BorderSide(color: borderColor),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                  ),
                  onPressed: () => _closeSheetAndRun(_pickFiles),
                  icon: const Icon(Icons.attach_file),
                  label: const Text('ملف أو مستند'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _attachAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(8.r),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 8.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44.w,
              height: 44.w,
              decoration: BoxDecoration(
                color: bubbleMine,
                borderRadius: BorderRadius.circular(8.r),
              ),
              child: Icon(icon, color: actionColor),
            ),
            SizedBox(height: 6.h),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.sp, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }

  void _closeSheetAndRun(Future<void> Function() action) {
    Navigator.pop(context);
    action();
  }

  void _openCreateSheet() {
    subjectController.clear();
    messageController.clear();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          padding: EdgeInsets.all(14.w),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(16.r)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'فتح محادثة دعم',
                style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.w800),
              ),
              SizedBox(height: 12.h),
              TextField(
                controller: subjectController,
                decoration: _sheetInputDecoration('عنوان اختياري'),
              ),
              SizedBox(height: 10.h),
              TextField(
                controller: messageController,
                minLines: 4,
                maxLines: 8,
                decoration: _sheetInputDecoration('تفاصيل طلب الدعم'),
              ),
              SizedBox(height: 12.h),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: actionColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8.r),
                    ),
                  ),
                  onPressed: sending ? null : _createConversation,
                  icon: const Icon(Icons.add_comment),
                  label: Text(sending ? 'جارٍ الإرسال...' : 'فتح محادثة'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _sheetInputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: pageColor,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8.r)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8.r),
        borderSide: const BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8.r),
        borderSide: const BorderSide(color: actionColor),
      ),
    );
  }

  Widget _statusChip(String value) {
    final isClosed = value == 'closed';
    final isPending = value == 'pending';
    final color = isClosed
        ? Colors.red.shade700
        : isPending
            ? Colors.orange.shade800
            : actionColor;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 7.w, vertical: 3.h),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        _statusLabel(value),
        style: TextStyle(
          color: color,
          fontSize: 10.sp,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  String _duration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String _statusLabel(String value) {
    switch (value) {
      case 'closed':
        return 'مغلقة';
      case 'pending':
        return 'متابعة';
      default:
        return 'مفتوحة';
    }
  }

  IconData _attachmentIcon(String type) {
    switch (type) {
      case 'image':
        return Icons.image;
      case 'video':
        return Icons.videocam;
      case 'audio':
        return Icons.mic;
      default:
        return Icons.insert_drive_file;
    }
  }

  String _attachmentLabel(String type) {
    switch (type) {
      case 'image':
        return 'صورة';
      case 'video':
        return 'فيديو';
      case 'audio':
        return 'تسجيل صوتي';
      default:
        return 'ملف';
    }
  }
}

class SupportAudioBubble extends StatefulWidget {
  const SupportAudioBubble({Key? key, required this.attachment})
      : super(key: key);

  final SupportAttachment attachment;

  @override
  State<SupportAudioBubble> createState() => _SupportAudioBubbleState();
}

class _SupportAudioBubbleState extends State<SupportAudioBubble> {
  final ja.AudioPlayer player = ja.AudioPlayer();
  bool loading = true;
  Object? error;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      await player.setUrl(widget.attachment.url);
    } catch (e) {
      error = e;
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  void dispose() {
    player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return Container(
        width: 240.w,
        height: 54.h,
        margin: EdgeInsets.only(top: 4.h),
        alignment: Alignment.center,
        child:
            const LinearProgressIndicator(color: AppColors.operationalPurple),
      );
    }
    if (error != null) {
      return _mediaError('تعذر تحميل التسجيل الصوتي');
    }

    return Container(
      width: 270.w,
      margin: EdgeInsets.only(top: 4.h),
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 7.h),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(8.r),
        border: Border.all(color: AppColors.operationalCardBorder),
      ),
      child: Row(
        children: [
          StreamBuilder<ja.PlayerState>(
            stream: player.playerStateStream,
            builder: (_, snapshot) {
              final state = snapshot.data;
              final playing = state?.playing == true;
              final completed =
                  state?.processingState == ja.ProcessingState.completed;
              return IconButton.filled(
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.operationalPurple,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  if (completed) await player.seek(Duration.zero);
                  playing ? await player.pause() : await player.play();
                },
                icon: Icon(playing ? Icons.pause : Icons.play_arrow),
              );
            },
          ),
          SizedBox(width: 6.w),
          Expanded(
            child: StreamBuilder<Duration>(
              stream: player.positionStream,
              builder: (_, snapshot) {
                final duration = player.duration ?? Duration.zero;
                final position = snapshot.data ?? Duration.zero;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3.h,
                        thumbShape:
                            const RoundSliderThumbShape(enabledThumbRadius: 5),
                        overlayShape:
                            const RoundSliderOverlayShape(overlayRadius: 10),
                        activeTrackColor: AppColors.operationalPurple,
                        inactiveTrackColor: AppColors.operationalCardBorder,
                        thumbColor: AppColors.operationalPurple,
                      ),
                      child: Slider(
                        min: 0,
                        max: duration.inMilliseconds
                            .clamp(1, 1 << 31)
                            .toDouble(),
                        value: position.inMilliseconds
                            .clamp(0, duration.inMilliseconds)
                            .toDouble(),
                        onChanged: (value) => player.seek(
                          Duration(milliseconds: value.round()),
                        ),
                      ),
                    ),
                    Text(
                      '${_supportDuration(position)} / ${_supportDuration(duration)}',
                      textDirection: ui.TextDirection.ltr,
                      style: TextStyle(
                        fontSize: 10.sp,
                        color: const Color(0xff6b7280),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const Icon(Icons.mic, color: AppColors.operationalPurple),
        ],
      ),
    );
  }
}

class SupportVideoBubble extends StatefulWidget {
  const SupportVideoBubble({Key? key, required this.attachment})
      : super(key: key);

  final SupportAttachment attachment;

  @override
  State<SupportVideoBubble> createState() => _SupportVideoBubbleState();
}

class _SupportVideoBubbleState extends State<SupportVideoBubble> {
  VideoPlayerController? video;
  Object? error;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  Future<void> _prepare() async {
    try {
      final controller =
          VideoPlayerController.networkUrl(Uri.parse(widget.attachment.url));
      await controller.initialize();
      controller.addListener(_refresh);
      video = controller;
    } catch (e) {
      error = e;
    }
    if (mounted) setState(() {});
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    video?.removeListener(_refresh);
    video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (error != null) return _mediaError('تعذر تحميل الفيديو');
    final controller = video;
    if (controller == null || !controller.value.isInitialized) {
      return Container(
        width: 240.w,
        height: 140.h,
        margin: EdgeInsets.only(top: 4.h),
        alignment: Alignment.center,
        child: const CircularProgressIndicator(
          color: AppColors.operationalPurple,
        ),
      );
    }

    return GestureDetector(
      onTap: () =>
          controller.value.isPlaying ? controller.pause() : controller.play(),
      child: Container(
        width: 250.w,
        margin: EdgeInsets.only(top: 4.h),
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(8.r),
          border: Border.all(color: AppColors.operationalCardBorder),
        ),
        clipBehavior: Clip.antiAlias,
        child: AspectRatio(
          aspectRatio: controller.value.aspectRatio,
          child: Stack(
            alignment: Alignment.center,
            children: [
              VideoPlayer(controller),
              if (!controller.value.isPlaying)
                const CircleAvatar(
                  radius: 25,
                  backgroundColor: Colors.black54,
                  child: Icon(Icons.play_arrow, color: Colors.white, size: 34),
                ),
              PositionedDirectional(
                start: 0,
                end: 0,
                bottom: 0,
                child: VideoProgressIndicator(
                  controller,
                  allowScrubbing: true,
                  colors: const VideoProgressColors(
                    playedColor: AppColors.operationalPurple,
                    bufferedColor: Colors.white38,
                    backgroundColor: Colors.black38,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _mediaError(String text) {
  return Container(
    width: 230.w,
    margin: EdgeInsets.only(top: 4.h),
    padding: EdgeInsets.all(10.w),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.72),
      borderRadius: BorderRadius.circular(8.r),
      border: Border.all(color: AppColors.operationalCardBorder),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.error_outline, color: Colors.red),
        SizedBox(width: 6.w),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

String _supportDuration(Duration value) {
  final minutes = value.inMinutes.toString().padLeft(2, '0');
  final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}
