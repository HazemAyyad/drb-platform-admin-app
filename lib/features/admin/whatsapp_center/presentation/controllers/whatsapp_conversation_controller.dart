import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:audio_waveforms/audio_waveforms.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:async';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter/services.dart';

import '../../data/whatsapp_api_service.dart';
import '../../data/whatsapp_models.dart';
import '../../../../../routes/app_routes.dart';
import '../../../../../core/helpers/app_success_notice.dart';
import '../../../../../core/media/media_upload_preparer.dart';
import '../../../../../core/media/prepared_upload.dart';
import '../../../../../core/services/foreground_poller.dart';
import '../../../../../core/services/coalesced_refresh.dart';

import '../../../../../core/helpers/app_failure_notice.dart';
import '../../../../../platform/tenant_scope.dart';
import '../../../../../platform/social_media_scope.dart';

class WhatsAppConversationController extends GetxController {
  static const _platformChannel = MethodChannel('dr_bike/platform_info');
  static final Map<String, Future<File>> _mediaFileRequests = {};
  static final Map<String, File> _resolvedMediaFiles = {};
  final WhatsAppApiService api;
  final TenantLease? _lease = PlatformRuntime.lease;
  WhatsAppConversationController(this.api);
  final conversation = Rxn<WhatsAppConversation>();
  final messages = <WhatsAppMessage>[].obs;
  final loading = false.obs;
  final sending = false.obs;
  final mediaLoading = false.obs;
  final preparingCommerceMessageId = RxnInt();
  final preparingCommerceTarget = RxnString();
  final Map<int, Uint8List> _mediaCache = {};
  final Map<String, Future<SocialLinkPreview?>> _previewRequests = {};
  final error = RxnString();
  final input = TextEditingController();
  final scrollController = ScrollController();
  final composing = false.obs;
  final showJumpToLatest = false.obs;
  final customerServiceWindowOpen = true.obs;
  final customerServiceWindowExpiresAt = Rxn<DateTime>();
  final replyingTo = Rxn<WhatsAppMessage>();
  final selectedMessageIds = <int>{}.obs;
  final assignees = <ConversationAssignee>[].obs;
  final availableTags = <ConversationTag>[].obs;
  final metaAppStatus = Rxn<MetaAppStatus>();
  final quickReplies = const [
    'أهلًا بك في دكتور بايك، كيف بنقدر نساعدك؟',
    'تمام، ممكن تبعت صورة أو فيديو للمشكلة؟',
    'ممكن رقم هاتفك للتواصل؟',
    'تم استلام طلبك وسيقوم أحد الموظفين بالمتابعة معك.',
    'هل ترغب أن نشاركك المنتجات المتوفرة؟',
  ];
  late final RecorderController recorder;
  final recording = false.obs;
  final recordingPaused = false.obs;
  final recordingLocked = false.obs;
  final recordingDuration = Duration.zero.obs;
  Timer? _recordingTimer;
  ForegroundPoller? _refreshTimer;
  final _conversationLoad = CoalescedRefresh();
  Timer? _typingDebounce;
  DateTime? _lastTypingSentAt;
  int _nextLocalMessageId = -1;
  String? _recordingPath;
  bool _recordingIsVoiceNote = false;
  bool _openedAtLatestMessage = false;
  late int id;
  late String channel;

  @override
  void onInit() {
    super.onInit();
    id = int.tryParse(Get.parameters['id'] ?? '') ?? 0;
    channel = Get.parameters['channel'] ?? 'whatsapp';
    recorder = RecorderController()
      ..androidEncoder = AndroidEncoder.aac
      ..androidOutputFormat = AndroidOutputFormat.mpeg4
      ..iosEncoder = IosEncoder.kAudioFormatMPEG4AAC
      ..sampleRate = 48000
      ..bitRate = 128000;
    input.addListener(_onTextChanged);
    scrollController.addListener(_syncJumpButton);
    load();
    _refreshTimer = ForegroundPoller(
      interval: const Duration(seconds: 5),
      task: () => load(silent: true, queueIfBusy: false),
      isVisible: () =>
          Uri.parse(Get.currentRoute).path ==
          AppRoutes.WHATSAPPCONVERSATION.replaceFirst(':id', '$id'),
    )..start();
  }

  Future<void> load({bool silent = false, bool queueIfBusy = true}) {
    return _conversationLoad.run(() => _load(silent: silent),
        queueIfBusy: queueIfBusy);
  }

  Future<void> _load({required bool silent}) async {
    if (isClosed) return;
    final wasNearBottom = !scrollController.hasClients ||
        scrollController.position.maxScrollExtent -
                scrollController.position.pixels <
            140;
    if (!silent) loading.value = true;
    error.value = null;
    try {
      final result =
          await api.getWhatsAppConversationDetails(id, channel: channel);
      if (result['conversation'] is Map) {
        conversation.value = WhatsAppConversation.fromJson(
            Map<String, dynamic>.from(result['conversation'] as Map));
      }
      final block = result['messages'];
      final serviceWindow = result['customer_service_window'];
      if (serviceWindow is Map) {
        customerServiceWindowOpen.value = serviceWindow['open'] == true;
        customerServiceWindowExpiresAt.value =
            DateTime.tryParse(serviceWindow['expires_at']?.toString() ?? '');
      }
      final assigneesBlock = result['assignees'];
      assignees.assignAll(assigneesBlock is List
          ? assigneesBlock.whereType<Map>().map((item) =>
              ConversationAssignee.fromJson(Map<String, dynamic>.from(item)))
          : const []);
      final tagsBlock = result['available_tags'];
      availableTags.assignAll(tagsBlock is List
          ? tagsBlock.whereType<Map>().map((item) =>
              ConversationTag.fromJson(Map<String, dynamic>.from(item)))
          : const []);
      metaAppStatus.value = result['meta_app_status'] is Map
          ? MetaAppStatus.fromJson(
              Map<String, dynamic>.from(result['meta_app_status'] as Map))
          : null;
      final data = block is Map && block['data'] is List
          ? block['data'] as List
          : const [];
      final parsedMessages = data
          .whereType<Map>()
          .map((e) => WhatsAppMessage.fromJson(Map<String, dynamic>.from(e)))
          .toList()
          .reversed
          .toList();
      final remoteClientIds = parsedMessages
          .map((message) => message.clientMessageId)
          .whereType<String>()
          .toSet();
      final localMessages = messages
          .where((message) =>
              message.id < 0 &&
              !remoteClientIds.contains(message.clientMessageId))
          .toList();
      messages.assignAll([...parsedMessages, ...localMessages]);
      _prefetchConversationMedia(parsedMessages);
      if (serviceWindow is! Map) {
        final inboundDates = messages
            .where((message) =>
                message.direction == 'inbound' && message.createdAt != null)
            .map((message) => message.createdAt!)
            .toList();
        inboundDates.sort();
        final lastInbound =
            inboundDates.isEmpty ? null : inboundDates.last.toLocal();
        customerServiceWindowExpiresAt.value =
            lastInbound?.add(const Duration(hours: 24));
        customerServiceWindowOpen.value =
            customerServiceWindowExpiresAt.value?.isAfter(DateTime.now()) ==
                true;
      }
      if (!_openedAtLatestMessage || wasNearBottom) {
        _openedAtLatestMessage = true;
        _scrollToLatest();
      }
    } catch (e) {
      error.value = e.toString();
    } finally {
      if (!silent) loading.value = false;
    }
  }

  void _scrollToLatest() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!scrollController.hasClients) return;
      scrollController.jumpTo(scrollController.position.maxScrollExtent);
    });
  }

  void jumpToLatest() {
    if (!scrollController.hasClients) return;
    scrollController.animateTo(
      scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
  }

  void _syncJumpButton() {
    if (!scrollController.hasClients) return;
    showJumpToLatest.value = scrollController.position.maxScrollExtent -
            scrollController.position.pixels >
        260;
  }

  void _onTextChanged() {
    composing.value = input.text.trim().isNotEmpty;
    if (!composing.value) return;
    if (channel != 'whatsapp') return;
    _typingDebounce?.cancel();
    _typingDebounce = Timer(const Duration(milliseconds: 350), () async {
      final now = DateTime.now();
      if (_lastTypingSentAt != null &&
          now.difference(_lastTypingSentAt!) < const Duration(seconds: 4)) {
        return;
      }
      _lastTypingSentAt = now;
      try {
        await api.sendTypingIndicator(id);
      } catch (_) {
        // Typing is best-effort and must never interrupt composing a message.
      }
    });
  }

  Future<void> send({String? retryClientMessageId}) async {
    final text = input.text.trim();
    if (text.isEmpty) return;
    final reply = replyingTo.value;
    final localId = _nextLocalMessageId--;
    final clientMessageId = retryClientMessageId ??
        '$channel-$id-${DateTime.now().microsecondsSinceEpoch}-${-localId}';
    final localMessage = WhatsAppMessage(
      id: localId,
      channel: channel,
      direction: 'outbound',
      type: 'text',
      body: text,
      status: 'pending',
      clientMessageId: clientMessageId,
      replyTo: reply,
      createdAt: DateTime.now(),
    );
    messages.add(localMessage);
    input.clear();
    replyingTo.value = null;
    _scrollToLatest();
    try {
      final result = await api.sendWhatsAppMessageToConversation(
        id,
        text,
        channel: channel,
        replyToMessageId: reply != null && reply.id > 0 ? reply.id : null,
        clientMessageId: clientMessageId,
      );
      final rawMessage = result['message'];
      if (rawMessage is Map) {
        _replaceMessage(
          localMessage.id,
          WhatsAppMessage.fromJson(Map<String, dynamic>.from(rawMessage)),
        );
      } else {
        await load(silent: true);
        messages.removeWhere((message) => message.id == localMessage.id);
      }
    } catch (e) {
      await load(silent: true);
      if (!messages.any((message) => message.id == localMessage.id)) return;
      _replaceMessage(
        localMessage.id,
        WhatsAppMessage(
          id: localMessage.id,
          channel: channel,
          direction: 'outbound',
          type: 'text',
          body: text,
          status: 'failed',
          errorMessage: PlatformRuntime.installed
              ? 'تعذر تأكيد الإرسال. حدّث المحادثة قبل إعادة المحاولة.'
              : 'تعذر الإرسال. اضغط مطولًا لإعادة المحاولة.',
          clientMessageId: clientMessageId,
          replyTo: reply,
          createdAt: localMessage.createdAt,
        ),
      );
    }
  }

  void _replaceMessage(int id, WhatsAppMessage replacement) {
    final index = messages.indexWhere((message) => message.id == id);
    if (index == -1) {
      messages.add(replacement);
    } else {
      messages[index] = replacement;
    }
    messages.refresh();
  }

  Future<void> resendMessage(WhatsAppMessage message) async {
    if (message.id < 0) {
      messages.removeWhere((item) => item.id == message.id);
      input.text = message.body ?? '';
      replyingTo.value = message.replyTo;
      await send(
          retryClientMessageId:
              PlatformRuntime.installed ? message.clientMessageId : null);
      return;
    }
    if (sending.value) return;
    sending.value = true;
    try {
      await api.resendMessage(id, message.id, channel: channel);
      await load(silent: true);
      AppSuccessNotice.show(
        title: 'تم',
        message: 'تمت إعادة إرسال الرسالة',
      );
    } catch (e) {
      AppFailureNotice.show(
        title: 'تعذر إعادة الإرسال',
        message: e.toString(),
      );
    } finally {
      sending.value = false;
    }
  }

  Future<void> assignTo(int? employeeId) async {
    try {
      final result = await api.assignConversation(id,
          channel: channel, employeeId: employeeId);
      if (result['conversation'] is Map) {
        conversation.value = WhatsAppConversation.fromJson(
            Map<String, dynamic>.from(result['conversation'] as Map));
      }
      AppSuccessNotice.show(
        title: 'تم',
        message: employeeId == null ? 'تم إلغاء التعيين' : 'تم تعيين المحادثة',
      );
    } catch (e) {
      AppFailureNotice.show(
        title: 'خطأ',
        message: e.toString(),
      );
    }
  }

  Future<void> updateTags(List<String> tags) async {
    try {
      final result =
          await api.updateConversationTags(id, channel: channel, tags: tags);
      if (result['conversation'] is Map) {
        conversation.value = WhatsAppConversation.fromJson(
            Map<String, dynamic>.from(result['conversation'] as Map));
      }
      final tagsBlock = result['available_tags'];
      if (tagsBlock is List) {
        availableTags.assignAll(tagsBlock.whereType<Map>().map((item) =>
            ConversationTag.fromJson(Map<String, dynamic>.from(item))));
      }
      AppSuccessNotice.show(
        title: 'تم',
        message: 'تم تحديث وسوم المحادثة',
      );
    } catch (e) {
      AppFailureNotice.show(
        title: 'خطأ',
        message: e.toString(),
      );
    }
  }

  void insertQuickReply(String text) {
    final current = input.text;
    input.text = current.trim().isEmpty ? text : '$current\n$text';
    input.selection = TextSelection.collapsed(offset: input.text.length);
    composing.value = input.text.trim().isNotEmpty;
  }

  Future<void> requestContinuation() async {
    if (sending.value) return;
    sending.value = true;
    try {
      await api.requestConversationContinuation(id);
      await load(silent: true);
      AppSuccessNotice.show(
        title: 'تم الإرسال',
        message: 'تم إرسال طلب الاستمرار إلى الزبون',
      );
    } catch (e) {
      AppFailureNotice.show(
        title: 'تعذر إرسال القالب',
        message: e.toString(),
      );
    } finally {
      sending.value = false;
    }
  }

  void replyTo(WhatsAppMessage message) {
    replyingTo.value = message;
  }

  void cancelReply() {
    replyingTo.value = null;
  }

  void toggleMessageSelection(WhatsAppMessage message) {
    if (selectedMessageIds.contains(message.id)) {
      selectedMessageIds.remove(message.id);
    } else {
      selectedMessageIds.add(message.id);
    }
  }

  void clearMessageSelection() => selectedMessageIds.clear();

  List<WhatsAppMessage> get selectedMessages => messages
      .where((message) => selectedMessageIds.contains(message.id))
      .toList();

  Future<void> messageAction(
    WhatsAppMessage message,
    String action, {
    String? reaction,
    String? reason,
  }) async {
    if (message.id < 0) return;
    try {
      await api.messageAction(
        id,
        message.id,
        channel: channel,
        action: action,
        reaction: reaction,
        reason: reason,
      );
      await load(silent: true);
    } catch (e) {
      AppFailureNotice.show(title: 'تعذر تنفيذ الإجراء', message: e.toString());
    }
  }

  Future<List<WhatsAppConversation>> loadForwardTargets() async {
    final result = await api.getWhatsAppConversations(
      channel: 'all',
      perPage: 50,
    );
    final block = result['conversations'];
    final data = block is Map && block['data'] is List
        ? block['data'] as List
        : const [];
    return data
        .whereType<Map>()
        .map((item) =>
            WhatsAppConversation.fromJson(Map<String, dynamic>.from(item)))
        .where((item) => item.id != id || item.channel != channel)
        .toList();
  }

  Future<bool> forwardMessages(
      List<WhatsAppMessage> source, WhatsAppConversation target) async {
    try {
      for (final message in source.where((message) => message.id > 0)) {
        await api.forwardMessage(
          id,
          message.id,
          channel: channel,
          targetChannel: target.channel,
          targetConversationId: target.id,
        );
      }
      clearMessageSelection();
      AppSuccessNotice.show(title: 'تم التحويل', message: 'تم تحويل الرسائل');
      return true;
    } catch (e) {
      AppFailureNotice.show(title: 'تعذر التحويل', message: e.toString());
      return false;
    }
  }

  Future<void> hideSelectedMessages() async {
    final selected = selectedMessages.toList();
    for (final message in selected) {
      await hideMessage(message);
    }
    clearMessageSelection();
  }

  Future<void> hideMessage(WhatsAppMessage message) async {
    if (message.id < 0) {
      messages.removeWhere((item) => item.id == message.id);
      if (replyingTo.value?.id == message.id) replyingTo.value = null;
      return;
    }
    try {
      await api.hideMessage(id, message.id);
      messages.removeWhere((item) => item.id == message.id);
      if (replyingTo.value?.id == message.id) replyingTo.value = null;
      AppSuccessNotice.show(
        title: 'تم',
        message: 'تم حذف الرسالة من عرضك فقط',
      );
    } catch (e) {
      AppFailureNotice.show(
        title: 'خطأ',
        message: e.toString(),
      );
    }
  }

  Future<void> openCommerceDraft(
    WhatsAppMessage message, {
    required String target,
  }) async {
    if (preparingCommerceMessageId.value != null) return;
    preparingCommerceMessageId.value = message.id;
    preparingCommerceTarget.value = target;
    try {
      final response = await api.prepareCommerceDraft(id, message.id, target);
      final rawDraft = response['draft'];
      if (rawDraft is! Map) {
        throw Exception('لم يتم تجهيز بيانات السلة.');
      }
      final draft = Map<String, dynamic>.from(rawDraft);
      await Get.toNamed(
        target == 'sales_order'
            ? AppRoutes.NEWSALESORDERSCREEN
            : AppRoutes.INSTANTSALEPRODUCTPICKER,
        arguments: {
          'whatsappCommerceDraft': draft,
          'salesOrderFlow': target == 'sales_order',
          'freshInstantSale': target == 'instant_sale',
        },
      );
      await load(silent: true);
    } catch (e) {
      AppFailureNotice.show(
        title: 'تعذر تجهيز السلة',
        message: e.toString(),
      );
    } finally {
      preparingCommerceMessageId.value = null;
      preparingCommerceTarget.value = null;
    }
  }

  Future<bool> sendSelectedProducts(
    List<String> productIds, {
    Map<String, int>? quantities,
    List<Map<String, dynamic>>? items,
  }) async {
    if (productIds.isEmpty || sending.value) {
      return false;
    }
    sending.value = true;
    try {
      await api.sendProducts(
        id,
        productIds,
        channel: channel,
        quantities: quantities,
        items: items,
      );
      await load(silent: true);
      return true;
    } catch (e) {
      AppFailureNotice.show(
        title: 'خطأ',
        message: e.toString(),
      );
      return false;
    } finally {
      sending.value = false;
    }
  }

  Future<void> pickAndSendAttachment() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: [
        'jpg',
        'jpeg',
        'png',
        'webp',
        'pdf',
        'doc',
        'docx',
        'xls',
        'xlsx',
        'mp3',
        'm4a',
        'ogg',
        'wav',
        'mp4'
      ],
    );
    final file = result?.files.single;
    if (file?.path == null) return;
    await _sendMediaPath(file!.path!, file.name);
  }

  Future<void> pickAndSendVideo({required bool fromCamera}) async {
    final picked = await ImagePicker().pickVideo(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      maxDuration: const Duration(minutes: 2),
    );
    if (picked == null) return;
    await _sendMediaPath(picked.path, picked.name, mediaKind: 'video');
  }

  Future<void> pickAndSendImage({required bool fromCamera}) async {
    final picked = await ImagePicker().pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      imageQuality: 92,
    );
    if (picked == null) return;
    await _sendMediaPath(picked.path, picked.name, mediaKind: 'image');
  }

  Future<void> sendCapturedMedia(String path, String mediaKind) async {
    final name = File(path).uri.pathSegments.last;
    await _sendMediaPath(path, name, mediaKind: mediaKind);
  }

  Future<void> startRecording() async {
    if (recording.value || sending.value) return;
    var permission = await Permission.microphone.status;
    if (!permission.isGranted) {
      permission = await Permission.microphone.request();
    }
    if (!permission.isGranted) {
      Get.snackbar(
          'صلاحية مطلوبة', 'يجب السماح باستخدام الميكروفون لتسجيل رسالة صوتية');
      return;
    }
    final useNativeVoiceNote = await _supportsNativeVoiceNote();
    recorder
      ..androidEncoder =
          useNativeVoiceNote ? AndroidEncoder.opus : AndroidEncoder.aac
      ..androidOutputFormat = useNativeVoiceNote
          ? AndroidOutputFormat.ogg
          : AndroidOutputFormat.mpeg4
      ..iosEncoder = IosEncoder.kAudioFormatMPEG4AAC
      ..sampleRate = 48000
      ..bitRate = useNativeVoiceNote ? 128000 : 192000
      ..updateFrequency = const Duration(milliseconds: 50);
    _recordingIsVoiceNote = useNativeVoiceNote;
    final directory = await getTemporaryDirectory();
    final extension = useNativeVoiceNote ? 'ogg' : 'm4a';
    _recordingPath =
        '${directory.path}/${channel}_voice_${DateTime.now().millisecondsSinceEpoch}.$extension';
    try {
      await recorder.record(path: _recordingPath!);
      recordingDuration.value = Duration.zero;
      recordingPaused.value = false;
      recordingLocked.value = false;
      recording.value = true;
      _recordingTimer?.cancel();
      _recordingTimer = Timer.periodic(
        const Duration(seconds: 1),
        (_) {
          if (!recordingPaused.value) {
            recordingDuration.value += const Duration(seconds: 1);
          }
        },
      );
    } catch (e) {
      _recordingIsVoiceNote = false;
      AppFailureNotice.show(
        title: 'خطأ',
        message: 'تعذر بدء التسجيل: $e',
      );
    }
  }

  Future<void> cancelRecording() async {
    if (!recording.value) return;
    _recordingTimer?.cancel();
    try {
      final path = await recorder.stop() ?? _recordingPath;
      if (path != null) {
        final file = File(path);
        if (await file.exists()) await file.delete();
      }
    } catch (_) {}
    recording.value = false;
    recordingPaused.value = false;
    recordingLocked.value = false;
    recordingDuration.value = Duration.zero;
    _recordingPath = null;
    _recordingIsVoiceNote = false;
  }

  void lockRecording() {
    if (recording.value) recordingLocked.value = true;
  }

  Future<void> toggleRecordingPause() async {
    if (!recording.value) return;
    try {
      if (recordingPaused.value) {
        await recorder.record();
        recordingPaused.value = false;
      } else {
        await recorder.pause();
        recordingPaused.value = true;
      }
    } catch (e) {
      AppFailureNotice.show(
        title: 'خطأ',
        message: 'تعذر إيقاف أو متابعة التسجيل: $e',
      );
    }
  }

  Future<void> stopAndSendRecording() async {
    if (!recording.value) return;
    _recordingTimer?.cancel();
    try {
      final path = await recorder.stop() ?? _recordingPath;
      recording.value = false;
      if (path == null || !await File(path).exists()) return;
      await _sendMediaPath(
        path,
        path.split(Platform.pathSeparator).last,
        mediaKind: 'audio',
        durationSeconds: recordingDuration.value.inSeconds,
        voiceNote: _recordingIsVoiceNote,
      );
    } catch (e) {
      recording.value = false;
      AppFailureNotice.show(
        title: 'خطأ',
        message: 'تعذر إرسال التسجيل: $e',
      );
    } finally {
      recordingDuration.value = Duration.zero;
      recordingPaused.value = false;
      recordingLocked.value = false;
      _recordingPath = null;
      _recordingIsVoiceNote = false;
    }
  }

  Future<void> _sendMediaPath(String path, String name,
      {String? mediaKind, int? durationSeconds, bool voiceNote = false}) async {
    if (sending.value) return;
    sending.value = true;
    try {
      final prepared = await _prepareMedia(path, name, mediaKind);
      await api.sendWhatsAppMedia(id, prepared.path, prepared.name,
          mediaKind: mediaKind,
          channel: channel,
          durationSeconds: durationSeconds,
          voiceNote: voiceNote);
      await load(silent: true);
      await prepared.upload?.deleteTemporaryCopy();
    } catch (e) {
      AppFailureNotice.show(
        title: 'خطأ',
        message: e.toString(),
      );
    } finally {
      sending.value = false;
    }
  }

  Future<_PreparedMedia> _prepareMedia(
      String path, String name, String? mediaKind) async {
    if (mediaKind == 'image') {
      final upload = await MediaUploadPreparer.prepareImageForUpload(
        XFile(path),
        profile: ImageUploadProfile.social,
      );
      return _PreparedMedia(upload.path, upload.filename, upload: upload);
    }
    if (mediaKind == 'video') {
      final upload = await MediaUploadPreparer.prepareVideoForUpload(
        XFile(path),
        maxBytes: 16 * 1024 * 1024,
        compressWhenOversize: true,
      );
      return _PreparedMedia(upload.path, upload.filename, upload: upload);
    }
    return _PreparedMedia(path, name);
  }

  Future<void> showMedia(WhatsAppMessage message) async {
    mediaLoading.value = true;
    try {
      final bytes = await getMediaBytes(message);
      if (message.type == 'image') {
        Get.dialog(
          Dialog(
            insetPadding: const EdgeInsets.all(12),
            backgroundColor: Colors.black,
            child: Stack(children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: .8,
                  maxScale: 5,
                  child:
                      Center(child: Image.memory(bytes, fit: BoxFit.contain)),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton.filled(
                  tooltip: 'إغلاق',
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.black54,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: Get.back,
                  icon: const Icon(Icons.close),
                ),
              ),
              Positioned(
                bottom: 12,
                left: 12,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF075E54),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => saveImage(message),
                  icon: const Icon(Icons.download),
                  label: const Text('تنزيل الصورة'),
                ),
              ),
            ]),
          ),
        );
      } else {
        final directory = await getTemporaryDirectory();
        final extension = message.type == 'video'
            ? 'mp4'
            : message.type == 'audio'
                ? 'ogg'
                : 'pdf';
        final file = File(
            '${directory.path}/${message.channel}-${message.id}.$extension');
        await file.writeAsBytes(bytes, flush: true);
        await OpenFilex.open(file.path);
      }
    } catch (e) {
      AppFailureNotice.show(
        title: 'خطأ',
        message: 'تعذر فتح المرفق: $e',
      );
    } finally {
      mediaLoading.value = false;
    }
  }

  Future<File> getMediaFile(WhatsAppMessage message) {
    final key = SocialMediaScope.cacheKey(_lease, message.channel, message.id);
    final resolved = _resolvedMediaFiles[key];
    if (resolved != null && resolved.existsSync()) {
      return Future<File>.value(resolved);
    }
    _resolvedMediaFiles.remove(key);
    return _mediaFileRequests.putIfAbsent(key, () async {
      try {
        final cached = await DefaultCacheManager().getFileFromCache(key);
        SocialMediaScope.assertCurrent(_lease);
        if (cached != null && await cached.file.exists()) {
          _resolvedMediaFiles[key] = cached.file;
          return cached.file;
        }

        final bytes = await _downloadMediaBytes(message);
        SocialMediaScope.assertCurrent(_lease);
        final file = await DefaultCacheManager().putFile(
          'https://media-cache.doctorbike.local/$key',
          bytes,
          key: key,
          fileExtension: _mediaExtension(message),
          maxAge: const Duration(days: 30),
        );
        try {
          SocialMediaScope.assertCurrent(_lease);
        } catch (_) {
          await DefaultCacheManager().removeFile(key);
          rethrow;
        }
        _resolvedMediaFiles[key] = file;
        return file;
      } finally {
        _mediaFileRequests.remove(key);
      }
    });
  }

  Future<Uint8List> getMediaBytes(WhatsAppMessage message) async {
    final cached = _mediaCache[message.id];
    if (cached != null) return cached;
    final file = await getMediaFile(message);
    final bytes = await file.readAsBytes();
    _mediaCache[message.id] = bytes;
    return bytes;
  }

  String _mediaExtension(WhatsAppMessage message) {
    final mime = message.media?.mimeType?.toLowerCase() ?? '';
    final filename = message.media?.filename?.toLowerCase() ?? '';
    if (mime.contains('ogg') ||
        mime.contains('opus') ||
        filename.endsWith('.ogg')) {
      return 'ogg';
    }
    if (mime.contains('mpeg') || filename.endsWith('.mp3')) return 'mp3';
    if (mime.contains('wav') || filename.endsWith('.wav')) return 'wav';
    if (mime.contains('mp4') || filename.endsWith('.m4a')) return 'm4a';
    if (message.type == 'image') {
      if (mime.contains('png')) return 'png';
      if (mime.contains('webp')) return 'webp';
      return 'jpg';
    }
    if (message.type == 'video') return 'mp4';
    return message.type == 'audio' ? 'm4a' : 'bin';
  }

  Future<bool> _supportsNativeVoiceNote() async {
    if (!Platform.isAndroid) return false;
    try {
      final sdk = await _platformChannel.invokeMethod<int>('androidSdkInt');
      return (sdk ?? 0) >= 29;
    } catch (_) {
      return false;
    }
  }

  Future<Uint8List> _downloadMediaBytes(WhatsAppMessage message) async {
    final remoteUrl = message.mediaUrl;
    return Uint8List.fromList(
      message.channel == 'whatsapp' || remoteUrl == null
          ? await api.getMedia(message.id)
          : await api.getRemoteMedia(remoteUrl),
    );
  }

  Future<void> _prefetchConversationMedia(
      List<WhatsAppMessage> conversationMessages) async {
    final pending = conversationMessages
        .where((message) =>
            message.mediaUrl != null &&
            ['image', 'audio', 'video'].contains(message.type))
        .toList()
        .reversed
        .toList();
    const batchSize = 3;
    for (var index = 0; index < pending.length; index += batchSize) {
      final candidateEnd = index + batchSize;
      final end = candidateEnd < pending.length ? candidateEnd : pending.length;
      await Future.wait(
        pending.sublist(index, end).map((message) async {
          try {
            await getMediaFile(message);
          } catch (_) {
            // Individual media stays retryable from its bubble.
          }
        }),
      );
    }
  }

  Future<SocialLinkPreview?> getLinkPreview(String url) =>
      _previewRequests.putIfAbsent(url, () async {
        try {
          final result = await api.getLinkPreview(url);
          final preview = result['preview'];
          if (preview is Map) {
            return SocialLinkPreview.fromJson(
                Map<String, dynamic>.from(preview));
          }
        } catch (_) {
          // The URL itself remains usable when its metadata cannot be loaded.
        }
        final uri = Uri.tryParse(url);
        return SocialLinkPreview(url: url, domain: uri?.host ?? url);
      });

  Future<void> openExternalLink(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      AppFailureNotice.show(
        title: 'تعذر فتح الرابط',
        message: url,
      );
    }
  }

  Future<void> saveImage(WhatsAppMessage message) async {
    try {
      final bytes = await getMediaBytes(message);
      await ImageGallerySaverPlus.saveImage(
        bytes,
        quality: 100,
        name:
            '${message.channel}_${message.id}_${DateTime.now().millisecondsSinceEpoch}',
      );
      AppSuccessNotice.show(
        title: 'تم',
        message: 'تم حفظ الصورة في معرض الصور',
      );
    } catch (e) {
      AppFailureNotice.show(
        title: 'خطأ',
        message: 'تعذر حفظ الصورة: $e',
      );
    }
  }

  Future<bool> addAsPerson(String type, String name) async {
    try {
      await api.linkPerson(id, type, name);
      await load();
      AppSuccessNotice.show(
        title: 'تم',
        message: type == 'customer' ? 'تمت إضافة الزبون' : 'تمت إضافة التاجر',
      );
      return true;
    } catch (e) {
      AppFailureNotice.show(
        title: 'خطأ',
        message: e.toString(),
      );
      return false;
    }
  }

  @override
  void onClose() {
    _refreshTimer?.dispose();
    _typingDebounce?.cancel();
    _recordingTimer?.cancel();
    input.removeListener(_onTextChanged);
    scrollController.removeListener(_syncJumpButton);
    recorder.dispose();
    scrollController.dispose();
    input.dispose();
    super.onClose();
  }
}

class _PreparedMedia {
  const _PreparedMedia(this.path, this.name, {this.upload});

  final String path;
  final String name;
  final PreparedUpload? upload;
}
