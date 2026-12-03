import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hive/hive.dart';
import 'package:schat/core/storage/storage_service.dart';
import 'package:schat/features/chat_screen/src/domain/models/message_model.dart';
import 'package:schat/features/chat_screen/src/domain/models/screen_permission_model.dart';
import 'package:schat/features/chat_screen/src/domain/models/theme_color_model.dart';
import 'package:schat/features/chat_screen/src/domain/repositories/chat_repository.dart';
import 'package:schat/features/chat_socket_screen/src/domain/chat_socket_repository.dart';
import 'package:schat/features/profile_screen/src/domain/repositories/profile_repository.dart';
import 'package:schat/injection.dart';
import 'package:schat/core/notifications/in_app_notification_service.dart';
import 'package:collection/collection.dart';
import 'package:schat/core/storage/chat_message_cache_helper.dart';
import 'package:schat/features/dashboard_screen/src/presentation/bloc/chats_bloc.dart';
import 'package:schat/features/dashboard_screen/src/presentation/bloc/chats_event.dart';
import 'package:schat/features/dashboard_screen/src/presentation/bloc/chats_state.dart';
import 'package:schat/core/services/live_location_service.dart';
import 'package:schat/core/security/secure_attachment_service.dart';
import 'package:schat/features/call_screen/src/presentation/bloc/call_webrtc_bloc.dart';
import 'chat_event.dart';
import 'chat_state.dart';

// Fixed ChatBloc to clear errors
class ChatBloc extends Bloc<ChatEvent, ChatState> {
  final ChatRepository _chatRepository;
  final StorageService _storageService;
  final ChatSocketRepository _socketRepository;
  StreamSubscription? _socketSubscription;
  Timer? _typingTimer;
  Timer? _expiryTimer;

  String? _conversationId;
  String? _recipientId;
  bool _currentIsOnline = false;
  bool _currentIsTyping = false;

  int _messagesSkip = 0;
  bool _hasReachedMax = false;
  bool _isFetchingMore = false;
  final List<Map<String, dynamic>> _pendingIncomingMessages = [];
  final Map<String, int> _lastSeenPermissionVersions = {};

  ChatBloc({
    ChatRepository? chatRepository,
    StorageService? storageService,
    ChatSocketRepository? socketRepository,
  })  : _chatRepository = chatRepository ?? getIt<ChatRepository>(),
        _storageService = storageService ?? getIt<StorageService>(),
        _socketRepository = socketRepository ?? getIt<ChatSocketRepository>(),
        super(const ChatInitial()) {
    on<LoadMessagesEvent>(_onLoadMessages);
    on<ReloadChatMessagesEvent>(_onReloadChatMessages);
    on<SendMessageEvent>(_onSendMessage);
    on<UpdateLiveLocationEvent>(_onUpdateLiveLocation);
    on<StopLiveLocationEvent>(_onStopLiveLocation);
    on<ReceiveMessageEvent>(_onReceiveMessage);
    on<ToggleMuteEvent>(_onToggleMute);
    on<ToggleLockEvent>(_onToggleLock);
    on<UpdateUserStatusEvent>(_onUpdateUserStatus);
    on<UpdateTypingIndicatorEvent>(_onUpdateTypingIndicator);
    on<MarkMessageReadEvent>(_onMarkMessageRead);
    on<MarkMessageDeliveredEvent>(_onMarkMessageDelivered);
    on<DeleteMessagesEvent>(_onDeleteMessages);
    on<EditMessageEvent>(_onEditMessage);
    on<PinMessageEvent>(_onPinMessage);
    on<ReceivePinMessageEvent>(_onReceivePinMessage);
    on<ReceiveUnpinMessageEvent>(_onReceiveUnpinMessage);
    on<ReceiveDeleteMessageEvent>(_onReceiveDeleteMessage);
    on<ReceiveEditMessageEvent>(_onReceiveEditMessage);
    on<ChangeBackgroundColorEvent>(_onChangeBackgroundColor);
    on<UpdateMessageMediaUrlEvent>(_onUpdateMessageMediaUrl);
    on<UpdateAttachmentPermissionsEvent>(_onUpdateAttachmentPermissions);
    on<ReceiveMediaPermissionsUpdatedEvent>(_onReceiveMediaPermissionsUpdated);
    on<MarkMessageFailedEvent>(_onMarkMessageFailed);
    on<ToggleFavoriteEvent>(_onToggleFavorite);
    on<SetDisappearingTimerEvent>(_onSetDisappearingTimer);
    on<UpdateGroupInfoEvent>(_onUpdateGroupInfo);
    on<AddGroupParticipantsEvent>(_onAddGroupParticipants);
    on<RemoveGroupParticipantEvent>(_onRemoveGroupParticipant);
    on<ReceiveCallLogUpdateEvent>(_onReceiveCallLogUpdate);
    on<CloseChatEvent>((event, emit) => emit(const ChatDeleted()));
    on<ShowNotificationEvent>((event, emit) async {
      final currentState = state;
      if (currentState is ChatLoaded) {
        emit(currentState.copyWith(notificationMessage: event.message));
        // Reset notification message after emission so it doesn't show again on next build
        await Future.delayed(Duration.zero);
        final latestState = state;
        if (latestState is ChatLoaded) {
          emit(latestState.copyWith(notificationMessage: null));
        }
      }
    });
    on<ClearChatEvent>(_onClearChat);
    on<LoadThemesEvent>(_onLoadThemes);
    on<UpdateThemeEvent>(_onUpdateTheme);
    on<ResetThemeEvent>(_onResetTheme);
    on<LoadMoreMessagesEvent>(_onLoadMoreMessages);
    on<UpdateMessageSecurityEvent>(_onUpdateMessageSecurity);
    on<FetchMessageSharesEvent>(_onFetchMessageShares);
    on<ReceiveGroupUpdatedEvent>(_onReceiveGroupUpdated);
    on<ReceiveGroupAdminUpdatedEvent>(_onReceiveGroupAdminUpdated);
    on<PromoteGroupAdminEvent>(_onPromoteGroupAdmin);
    on<DemoteGroupAdminEvent>(_onDemoteGroupAdmin);
    on<ReceiveFileActionEvent>(_onReceiveFileAction);
    on<ScheduleMessageEvent>(_onScheduleMessage);
    on<CheckExpiredMessagesEvent>(_onCheckExpiredMessages);
    on<ReceiveDisappearingTimerUpdatedEvent>(_onReceiveDisappearingTimerUpdated);
    on<ReceiveScreenPermissionRequestEvent>(_onReceiveScreenPermissionRequest);
    on<ReceiveScreenPermissionResponseEvent>(_onReceiveScreenPermissionResponse);
    on<UpdateActiveScreenPermissionEvent>(_onUpdateActiveScreenPermission);
    on<ConsumeScreenPermissionEvent>(_onConsumeScreenPermission);
    on<DismissIncomingScreenPermissionRequestEvent>(_onDismissIncomingScreenPermissionRequest);
    on<RespondScreenPermissionEvent>(_onRespondScreenPermission);
    on<UpdateChatPrivacyEvent>(_onUpdateChatPrivacy);
    on<ToggleMessageReactionEvent>(_onToggleMessageReaction);
    on<ReceiveMessageReactionEvent>(_onReceiveMessageReaction);
    on<UpdateBlockStatusEvent>((event, emit) {
      if (state is ChatLoaded) {
        final currentState = state as ChatLoaded;
        emit(currentState.copyWith(
          isBlocked: event.isBlocked,
          isBlockedByMe: event.isBlockedByMe,
          isBlockedByOther: event.isBlockedByOther,
          isRecipientOnline: event.isBlocked ? false : currentState.isRecipientOnline,
          isRecipientTyping: event.isBlocked ? false : currentState.isRecipientTyping,
          lastSeen: event.isBlocked ? null : currentState.lastSeen,
        ));
      }
    });

    _listenToSocket();
    _startExpiryTimer();
  }

  void _startExpiryTimer() {
    _expiryTimer?.cancel();
    _expiryTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      add(const CheckExpiredMessagesEvent());
    });
  }

  void _onCheckExpiredMessages(CheckExpiredMessagesEvent event, Emitter<ChatState> emit) {
    if (state is ChatLoaded) {
      final currentState = state as ChatLoaded;
      final timer = currentState.disappearingTimer;
      if (timer == null || timer == 0) {
        return;
      }
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      bool hasExpired = false;
      final filteredMessages = currentState.messages.where((msg) {
        if (msg.expiry != null && msg.expiry! > 0) {
          if (now >= msg.expiry!) {
            if (timer > 0) {
              final dt = _parseTimestamp(msg.createdAt);
              if (dt.millisecondsSinceEpoch > 0) {
                final ageSeconds = DateTime.now().difference(dt).inSeconds;
                if (ageSeconds < timer) {
                  return true; // Still within timer window, do not expire
                }
              }
            }
            hasExpired = true;
            return false;
          }
        }
        return true;
      }).toList();

      if (hasExpired) {
        emit(currentState.copyWith(messages: filteredMessages));
        if (_conversationId != null) {
          _saveToCache(_conversationId!, filteredMessages);
        }
      }
    }
  }

  int? _resolveEffectiveTimer(int? chatTimer) {
    if (chatTimer != null && chatTimer != 0) {
      return chatTimer;
    }
    final defaultTimer = getIt<StorageService>().getDefaultDisappearingTimer();
    return (defaultTimer != null && defaultTimer != 0) ? defaultTimer : null;
  }

  DateTime _parseTimestamp(String? createdAt) {
    if (createdAt == null || createdAt.isEmpty) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }
    final parsedInt = int.tryParse(createdAt);
    if (parsedInt != null) {
      if (createdAt.length <= 10) {
        return DateTime.fromMillisecondsSinceEpoch(parsedInt * 1000);
      } else {
        return DateTime.fromMillisecondsSinceEpoch(parsedInt);
      }
    }
    return DateTime.tryParse(createdAt) ?? DateTime.fromMillisecondsSinceEpoch(0);
  }

  List<MessageModel> _filterExpiredMessages(List<MessageModel> messages, [int? activeTimer]) {
    final timer = activeTimer ?? (state is ChatLoaded ? (state as ChatLoaded).disappearingTimer : null);
    
    // Deduplicate consecutive/clustered call messages from same call session
    var filtered = _deduplicateCallMessages(messages);

    if (timer == null || timer == 0) {
      return filtered;
    }
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return filtered.where((msg) {
      if (msg.expiry != null && msg.expiry! > 0) {
        if (now >= msg.expiry!) {
          // Double check with creation date so freshly sent messages (within timer) never prematurely disappear
          if (timer > 0) {
            final dt = _parseTimestamp(msg.createdAt);
            if (dt.millisecondsSinceEpoch > 0) {
              final ageSeconds = DateTime.now().difference(dt).inSeconds;
              if (ageSeconds < timer) {
                return true;
              }
            }
          }
          return false;
        }
      }
      return true;
    }).toList();
  }

  /// Collapses duplicate call records generated during the same call session (e.g. repeated "Call Again" taps)
  List<MessageModel> _deduplicateCallMessages(List<MessageModel> messages) {
    if (messages.length <= 1) return messages;

    final result = <MessageModel>[];
    for (int i = 0; i < messages.length; i++) {
      final current = messages[i];
      if (current.messageType != 'call' && current.mediaType != 'call') {
        result.add(current);
        continue;
      }

      if (CallWebRtcBloc.suppressedCallMessageIds.contains(current.id)) {
        continue;
      }

      // Check if previous message is from the same conversation, same sender, and within 3 minutes
      if (result.isNotEmpty) {
        final prev = result.last;
        final bool prevIsCall = prev.messageType == 'call' || prev.mediaType == 'call';
        if (prevIsCall && prev.senderId == current.senderId) {
          final prevDate = _parseTimestamp(prev.createdAt);
          final currDate = _parseTimestamp(current.createdAt);
          final diffSec = currDate.difference(prevDate).inSeconds.abs();

          // If within 180s (3 minutes), they belong to the same call attempt/reinvite session!
          if (diffSec < 180) {
            // Keep the more informative record (completed > rejected > missed)
            final prevStatus = prev.callMeta?.status.toLowerCase() ?? '';
            final currStatus = current.callMeta?.status.toLowerCase() ?? '';
            final bool currIsCompleted = currStatus == 'completed';
            final bool prevIsCompleted = prevStatus == 'completed';

            if (currIsCompleted && !prevIsCompleted) {
              result.removeLast();
              result.add(current);
            }
            continue; // Collapsed duplicate!
          }
        }
      }

      result.add(current);
    }
    return result;
  }

  List<MessageModel> _applyPersistentViewOnceStates(List<MessageModel> messages, [List<MessageModel>? existingMessages]) {
    try {
      Box? openedVoBox;
      if (Hive.isBoxOpen('opened_view_once_messages')) {
        openedVoBox = Hive.box('opened_view_once_messages');
      }
      final Map<String, MessageModel> existingMap = {};
      if (existingMessages != null) {
        for (final m in existingMessages) {
          existingMap[m.id] = m;
        }
      }

      return messages.map((msg) {
        if (!msg.isViewOnce) return msg;
        final bool isRecordedOpened = (openedVoBox != null && openedVoBox.get(msg.id) == true) ||
            (existingMap[msg.id]?.isViewOnceOpened == true) ||
            (existingMap[msg.id]?.isFileViewed == true) ||
            msg.isViewOnceOpened ||
            msg.isFileViewed;

        if (isRecordedOpened) {
          if (openedVoBox != null && openedVoBox.get(msg.id) != true) {
            try {
              openedVoBox.put(msg.id, true);
            } catch (_) {}
          }
          return msg.copyWith(
            isViewOnceOpened: true,
            isFileViewed: true,
          );
        }
        return msg;
      }).toList();
    } catch (_) {
      return messages;
    }
  }

  bool _isSameConversation(dynamic id1, dynamic id2) {
    if (id1 == null || id2 == null) return false;
    final s1 = id1.toString().replaceAll('-', '').toLowerCase().trim();
    final s2 = id2.toString().replaceAll('-', '').toLowerCase().trim();
    return s1 == s2;
  }

  bool _isSenderMessage(MessageModel m, String myId, [String? userView]) {
    final uv = (userView ?? m.userView)?.toLowerCase();
    if (uv == 'send') return true;
    if (uv == 'receive') return false;
    final cleanMyId = myId.trim().toLowerCase();
    final cleanSenderId = m.senderId.trim().toLowerCase();
    if (cleanMyId.isNotEmpty && cleanSenderId.isNotEmpty && cleanMyId == cleanSenderId) {
      return true;
    }
    return false;
  }

  MessageModel _resolveSenderPermissions(MessageModel m, String myId, [String? userView]) {
    if (!_isSenderMessage(m, myId, userView)) return m;
    final isFwdMsg = m.isForwarded || (m.forwardedFromMessageId != null && m.forwardedFromMessageId!.isNotEmpty);
    if (isFwdMsg) {
      final view = m.allowView;
      final download = m.allowDownload;
      final share = m.allowShare;
      _storageService.saveSenderMediaPermissions(
        m.id,
        allowView: view,
        allowDownload: download,
        allowShare: share,
      );
      return m.copyWith(
        userView: 'send',
        allowView: view,
        allowDownload: download,
        allowShare: share,
      );
    }
    if (m.content == '[View Restricted]' || (!m.allowView && !m.allowDownload && !m.allowShare)) {
      _storageService.saveSenderMediaPermissions(
        m.id,
        allowView: false,
        allowDownload: false,
        allowShare: false,
      );
      return m.copyWith(
        userView: 'send',
        allowView: false,
        allowDownload: false,
        allowShare: false,
      );
    }
    final cleanUrl = (m.mediaUrl != null && m.mediaUrl!.isNotEmpty) ? m.mediaUrl!.split('?').first : null;
    final mediaId = SecureAttachmentService.findMediaId(m.mediaUrl);
    final saved = _storageService.getSenderMediaPermissions(m.id) ??
        (mediaId != null ? _storageService.getSenderMediaPermissions(mediaId) : null) ??
        (m.mediaUrl != null ? _storageService.getSenderMediaPermissions(m.mediaUrl!) : null) ??
        (cleanUrl != null ? _storageService.getSenderMediaPermissions(cleanUrl) : null);
    if (saved != null) {
      final view = saved['allowView'] ?? m.allowView;
      final download = saved['allowDownload'] ?? m.allowDownload;
      final share = saved['allowShare'] ?? m.allowShare;
      if (download != m.allowDownload || share != m.allowShare || view != m.allowView) {
        _storageService.saveSenderMediaPermissions(
          m.id,
          allowView: view,
          allowDownload: download,
          allowShare: share,
        );
        if (!m.id.startsWith('temp_')) {
          Future.microtask(() async {
            try {
              await _chatRepository.updateMessageSecurity(
                m.id,
                allowShare: share,
                allowDownload: download,
                allowView: view,
              );
            } catch (_) {}
            _socketRepository.editMessage(
              messageId: m.id,
              conversationId: m.conversationId,
              security: {
                'isLocked': false,
                'accessUsers': [],
                'allowShare': share,
                'allowDownload': download,
                'allowView': view,
              },
            );
          });
        }
      }
      return m.copyWith(
        userView: 'send',
        allowView: view,
        allowDownload: download,
        allowShare: share,
      );
    }
    return m;
  }

  void _syncNonOwnedMediaPermissions(String myId) {
    Future.microtask(() async {
      final currentState = state;
      if (currentState is! ChatLoaded) return;
      final checkedMediaIds = <String>{};
      final recentMedia = currentState.messages.reversed
          .where((m) => !m.isDeleted && m.mediaUrl != null && m.mediaUrl!.isNotEmpty)
          .take(15)
          .toList();

      for (final m in recentMedia) {
        final mediaUrl = m.mediaUrl!;
        String? urlUploaderId;
        final s3Match = RegExp(
          r'(?:chat-media|documents|voice-notes)/([0-9a-fA-F-]{36})/',
        ).firstMatch(mediaUrl);
        if (s3Match != null) {
          urlUploaderId = s3Match.group(1);
        }
        final isMine = _isSenderMessage(m, myId);
        final isOwnedByMe = !m.isForwarded &&
            (m.forwardedFromMessageId == null || m.forwardedFromMessageId!.isEmpty) &&
            isMine &&
            (urlUploaderId == null || urlUploaderId == myId);
        if (isOwnedByMe) continue;

        final mediaId = SecureAttachmentService.findMediaId(mediaUrl) ??
            SecureAttachmentService.findMediaId(m.attachmentName);
        if (mediaId == null || mediaId.isEmpty || !checkedMediaIds.add(mediaId)) {
          continue;
        }
        try {
          final perms = await _chatRepository.getMediaPermissions(mediaId);
          if (!perms.isOwner) {
            final pView = perms.permissions.canView;
            final pDownload = pView ? perms.permissions.canDownload : false;
            final pShare = pView ? perms.permissions.canShare : false;
            final shouldSync = isMine
                ? ((!pView && m.allowView) || (!pDownload && m.allowDownload) || (!pShare && m.allowShare))
                : (pView != m.allowView || pDownload != m.allowDownload || pShare != m.allowShare);
            if (shouldSync) {
              add(ReceiveMediaPermissionsUpdatedEvent(
                mediaId: mediaId,
                fileKey: mediaUrl,
                fileName: m.attachmentName,
                allowView: pView,
                allowDownload: pDownload,
                allowShare: pShare,
                isRevoked: !pView,
              ));
            }
          }
        } catch (_) {}
      }
    });
  }

  String? _resolveBestMediaUrl({
    required MessageModel serverMsg,
    MessageModel? cachedMsg,
    required bool hasAnyAccess,
  }) {
    if (!hasAnyAccess) return null;

    // 1. Check if serverMsg has a valid mediaUrl
    if (serverMsg.mediaUrl != null && serverMsg.mediaUrl!.isNotEmpty) {
      final isLocal = serverMsg.mediaUrl!.startsWith('/') || serverMsg.mediaUrl!.startsWith('file://');
      if (!isLocal || (!kIsWeb && File(serverMsg.mediaUrl!.replaceAll('file://', '')).existsSync())) {
        return serverMsg.mediaUrl;
      }
    }

    // 2. Check if content JSON contains a fileKey/url
    if (serverMsg.content.isNotEmpty) {
      try {
        final decoded = jsonDecode(serverMsg.content);
        if (decoded is Map) {
          final key = (decoded['fileKey'] ?? decoded['file_key'] ?? decoded['url'] ?? decoded['mediaUrl'] ?? decoded['media_url'])?.toString();
          if (key != null && key.isNotEmpty && !key.startsWith('/')) {
            return key;
          }
        }
      } catch (_) {}
    }

    // 3. Check if cached message has a non-dead mediaUrl
    if (cachedMsg != null && cachedMsg.mediaUrl != null && cachedMsg.mediaUrl!.isNotEmpty) {
      final isLocal = cachedMsg.mediaUrl!.startsWith('/') || cachedMsg.mediaUrl!.startsWith('file://');
      if (!isLocal || (!kIsWeb && File(cachedMsg.mediaUrl!.replaceAll('file://', '')).existsSync())) {
        return cachedMsg.mediaUrl;
      }
    }

    return serverMsg.mediaUrl ?? cachedMsg?.mediaUrl;
  }

  Map<String, dynamic> _cleanMap(Map<dynamic, dynamic> map) {
    final Map<String, dynamic> result = {};
    map.forEach((key, val) {
      final k = key.toString();
      if (val is Map) {
        result[k] = _cleanMap(val);
      } else if (val is List) {
        result[k] = val.map((item) => item is Map ? _cleanMap(item) : item).toList();
      } else {
        result[k] = val;
      }
    });
    return result;
  }

  void _listenToSocket() {
    _socketSubscription = _socketRepository.onMessage.listen((data) {
      debugPrint('DEBUG: ChatBloc RECEIVED DATA: $data');
      
      if (data is Map) {
        final cleanData = _cleanMap(data);
        final type = (cleanData['type'] ?? cleanData['action'] ?? cleanData['event'])?.toString().toLowerCase();
        
        if (type == 'new_message' || type == 'message') {
          final message = cleanData['message'] ?? (cleanData.containsKey('id') ? cleanData : null);
          if (message is Map) {
            final msgData = Map<String, dynamic>.from(message);
            final msgConvId = (msgData['conversationId'] ?? msgData['conversation_id'] ?? msgData['conversation'])?.toString();
            
            debugPrint('DEBUG: Received message check. msgConvId=$msgConvId, activeConvId=$_conversationId');
            
            if (_isSameConversation(msgConvId, _conversationId)) {
              add(ReceiveMessageEvent(messageData: msgData));
            } else {
              debugPrint('DEBUG: Conversation ID mismatch. Ignored.');
            }
          }
        } else if (type == 'user_typing' || type == 'typing') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          final isTypingField = cleanData['is_typing'] ?? cleanData['isTyping'];
          final isTyping = isTypingField is bool ? isTypingField : true;
          
          if (_isSameConversation(convId, _conversationId)) {
            add(UpdateTypingIndicatorEvent(
              conversationId: convId ?? '',
              isTyping: isTyping,
            ));
          }
        } else if (type == 'message_read' || type == 'read_receipt' || type == 'message_opened') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          final msgId = (cleanData['messageId'] ?? cleanData['message_id'] ?? cleanData['id'])?.toString();
          final msgIdsList = cleanData['messageIds'] ?? cleanData['message_ids'];
          final readerUserId = (cleanData['userId'] ?? cleanData['user_id'] ?? cleanData['readerId'] ?? cleanData['reader_id'] ?? cleanData['senderId'] ?? cleanData['sender_id'] ?? cleanData['monitored_user_id'])?.toString();
          if (_isSameConversation(convId, _conversationId)) {
            if (msgIdsList is List && msgIdsList.isNotEmpty) {
              for (final id in msgIdsList) {
                if (id != null) {
                  add(MarkMessageReadEvent(messageId: id.toString(), conversationId: convId!, readerId: readerUserId));
                }
              }
            } else if (msgId != null) {
              add(MarkMessageReadEvent(messageId: msgId, conversationId: convId!, readerId: readerUserId));
            }
          }
        } else if (type == 'delivery_receipt' || type == 'message_delivered') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          final msgId = (cleanData['messageId'] ?? cleanData['message_id'] ?? cleanData['id'])?.toString();
          final msgIdsList = cleanData['messageIds'] ?? cleanData['message_ids'];
          final deliveryUserId = (cleanData['userId'] ?? cleanData['user_id'] ?? cleanData['recipientId'] ?? cleanData['recipient_id'] ?? cleanData['senderId'] ?? cleanData['sender_id'])?.toString();
          if (_isSameConversation(convId, _conversationId)) {
            if (msgIdsList is List && msgIdsList.isNotEmpty) {
              for (final id in msgIdsList) {
                if (id != null) {
                  add(MarkMessageDeliveredEvent(messageId: id.toString(), conversationId: convId!, recipientId: deliveryUserId));
                }
              }
            } else if (msgId != null) {
              add(MarkMessageDeliveredEvent(messageId: msgId, conversationId: convId!, recipientId: deliveryUserId));
            }
          }
        } else if (type == 'live_location_update' || type == 'location_update') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          final msgId = (cleanData['messageId'] ?? cleanData['message_id'] ?? cleanData['id'])?.toString();
          final lat = double.tryParse((cleanData['latitude'] ?? cleanData['lat'])?.toString() ?? '');
          final lng = double.tryParse((cleanData['longitude'] ?? cleanData['lng'])?.toString() ?? '');
          final addr = cleanData['address']?.toString();
          if (_isSameConversation(convId, _conversationId) && lat != null && lng != null) {
            final effectiveMsgId = msgId ?? '';
            LiveLocationService.instance.onRemoteLocationUpdate(
              conversationId: convId!,
              messageId: effectiveMsgId,
              latitude: lat,
              longitude: lng,
              address: addr,
            );
            add(UpdateLiveLocationEvent(
              messageId: effectiveMsgId,
              conversationId: convId,
              latitude: lat,
              longitude: lng,
              address: addr,
            ));
          }
        } else if (type == 'live_location_stop' || type == 'stop_live_location') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          final msgId = (cleanData['messageId'] ?? cleanData['message_id'] ?? cleanData['id'])?.toString();
          if (_isSameConversation(convId, _conversationId)) {
            final effectiveMsgId = msgId ?? '';
            LiveLocationService.instance.onRemoteLocationStop(convId!, effectiveMsgId);
            add(StopLiveLocationEvent(
              messageId: effectiveMsgId,
              conversationId: convId,
            ));
          }
        } else if (type == 'chat_cleared' || type == 'clear_chat') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          if (_isSameConversation(convId, _conversationId)) {
            add(ClearChatEvent(conversationId: convId!, clearType: 'everyone', isRemote: true));
          }
        } else if (type == 'message_deleted_for_everyone' || type == 'delete_message') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          final msgId = (cleanData['messageId'] ?? cleanData['message_id'] ?? cleanData['id'])?.toString();
          if (_isSameConversation(convId, _conversationId) && msgId != null) {
            add(ReceiveDeleteMessageEvent(messageId: msgId, conversationId: convId!));
          }
        } else if (type == 'message_deleted_for_me') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          final msgId = (cleanData['messageId'] ?? cleanData['message_id'] ?? cleanData['id'])?.toString();
          if (_isSameConversation(convId, _conversationId) && msgId != null) {
            add(DeleteMessagesEvent(messageIds: [msgId], conversationId: convId!, deleteType: 'me'));
          }
        } else if (type == 'message_edited' || type == 'edit_message') {
          final message = cleanData['message'];
          String? convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          
          final Map<String, dynamic> msgMap = (message is Map) 
              ? Map<String, dynamic>.from(message) 
              : Map<String, dynamic>.from(cleanData);

          convId ??= (msgMap['conversationId'] ?? msgMap['conversation_id'] ?? msgMap['conversation'])?.toString();
          final msgId = (msgMap['id'] ?? msgMap['messageId'] ?? msgMap['message_id'])?.toString();
          
          final contentMap = msgMap['content'];
          final newContent = contentMap is Map ? contentMap['text']?.toString() : msgMap['content']?.toString();
          final newMediaUrl = contentMap is Map
              ? (contentMap['fileKey'] ?? contentMap['file_key'] ?? contentMap['url'] ?? contentMap['mediaUrl'] ?? contentMap['media_url'])?.toString()
              : (msgMap['mediaUrl'] ?? msgMap['media_url'] ?? msgMap['fileKey'] ?? msgMap['file_key'])?.toString();
          final updatedAt = (msgMap['updatedAt'] ?? msgMap['updated_at'])?.toString();
          final editedAt = int.tryParse((msgMap['editedAt'] ?? msgMap['edited_at'])?.toString() ?? '');

          final securityMap = msgMap['security'] ?? cleanData['security'];
          final viewControlMap = msgMap['viewControl'] ?? msgMap['view_control'] ?? cleanData['viewControl'] ?? cleanData['view_control'];
          final permsMap = msgMap['permissions'] ?? cleanData['permissions'];

          bool? allowShare;
          bool? allowDownload;
          bool? allowView;
          bool? isLocked;

          if (securityMap is Map) {
            if (securityMap['allowShare'] != null) allowShare = securityMap['allowShare'] as bool;
            else if (securityMap['allow_share'] != null) allowShare = securityMap['allow_share'] as bool;
            else if (securityMap['canShare'] != null) allowShare = securityMap['canShare'] as bool;
            else if (securityMap['can_share'] != null) allowShare = securityMap['can_share'] as bool;

            if (securityMap['allowDownload'] != null) allowDownload = securityMap['allowDownload'] as bool;
            else if (securityMap['allow_download'] != null) allowDownload = securityMap['allow_download'] as bool;
            else if (securityMap['canDownload'] != null) allowDownload = securityMap['canDownload'] as bool;
            else if (securityMap['can_download'] != null) allowDownload = securityMap['can_download'] as bool;

            if (securityMap['allowView'] != null) allowView = securityMap['allowView'] as bool;
            else if (securityMap['allow_view'] != null) allowView = securityMap['allow_view'] as bool;
            else if (securityMap['canView'] != null) allowView = securityMap['canView'] as bool;
            else if (securityMap['can_view'] != null) allowView = securityMap['can_view'] as bool;

            if (securityMap['isLocked'] != null) isLocked = securityMap['isLocked'] as bool;
            else if (securityMap['is_locked'] != null) isLocked = securityMap['is_locked'] as bool;
          }

          if (viewControlMap is Map) {
            if (allowShare == null) {
              if (viewControlMap['allowShare'] != null) allowShare = viewControlMap['allowShare'] as bool;
              else if (viewControlMap['allow_share'] != null) allowShare = viewControlMap['allow_share'] as bool;
              else if (viewControlMap['canShare'] != null) allowShare = viewControlMap['canShare'] as bool;
              else if (viewControlMap['can_share'] != null) allowShare = viewControlMap['can_share'] as bool;
            }
            if (allowDownload == null) {
              if (viewControlMap['allowDownload'] != null) allowDownload = viewControlMap['allowDownload'] as bool;
              else if (viewControlMap['allow_download'] != null) allowDownload = viewControlMap['allow_download'] as bool;
              else if (viewControlMap['canDownload'] != null) allowDownload = viewControlMap['canDownload'] as bool;
              else if (viewControlMap['can_download'] != null) allowDownload = viewControlMap['can_download'] as bool;
            }
            if (allowView == null) {
              if (viewControlMap['allowView'] != null) allowView = viewControlMap['allowView'] as bool;
              else if (viewControlMap['allow_view'] != null) allowView = viewControlMap['allow_view'] as bool;
              else if (viewControlMap['canView'] != null) allowView = viewControlMap['canView'] as bool;
              else if (viewControlMap['can_view'] != null) allowView = viewControlMap['can_view'] as bool;
            }
          }

          if (permsMap is Map) {
            if (allowShare == null) {
              if (permsMap['allowShare'] != null) allowShare = permsMap['allowShare'] as bool;
              else if (permsMap['allow_share'] != null) allowShare = permsMap['allow_share'] as bool;
              else if (permsMap['canShare'] != null) allowShare = permsMap['canShare'] as bool;
              else if (permsMap['can_share'] != null) allowShare = permsMap['can_share'] as bool;
            }
            if (allowDownload == null) {
              if (permsMap['allowDownload'] != null) allowDownload = permsMap['allowDownload'] as bool;
              else if (permsMap['allow_download'] != null) allowDownload = permsMap['allow_download'] as bool;
              else if (permsMap['canDownload'] != null) allowDownload = permsMap['canDownload'] as bool;
              else if (permsMap['can_download'] != null) allowDownload = permsMap['can_download'] as bool;
            }
            if (allowView == null) {
              if (permsMap['allowView'] != null) allowView = permsMap['allowView'] as bool;
              else if (permsMap['allow_view'] != null) allowView = permsMap['allow_view'] as bool;
              else if (permsMap['canView'] != null) allowView = permsMap['canView'] as bool;
              else if (permsMap['can_view'] != null) allowView = permsMap['can_view'] as bool;
            }
          }

          if (msgMap['allowShare'] != null) allowShare = msgMap['allowShare'] as bool;
          else if (msgMap['allow_share'] != null) allowShare = msgMap['allow_share'] as bool;
          else if (msgMap['canShare'] != null) allowShare = msgMap['canShare'] as bool;
          else if (msgMap['can_share'] != null) allowShare = msgMap['can_share'] as bool;

          if (msgMap['allowDownload'] != null) allowDownload = msgMap['allowDownload'] as bool;
          else if (msgMap['allow_download'] != null) allowDownload = msgMap['allow_download'] as bool;
          else if (msgMap['canDownload'] != null) allowDownload = msgMap['canDownload'] as bool;
          else if (msgMap['can_download'] != null) allowDownload = msgMap['can_download'] as bool;

          if (msgMap['allowView'] != null) allowView = msgMap['allowView'] as bool;
          else if (msgMap['allow_view'] != null) allowView = msgMap['allow_view'] as bool;
          else if (msgMap['canView'] != null) allowView = msgMap['canView'] as bool;
          else if (msgMap['can_view'] != null) allowView = msgMap['can_view'] as bool;


          if (_isSameConversation(convId, _conversationId) && msgId != null) {
            add(ReceiveEditMessageEvent(
              messageId: msgId,
              conversationId: convId ?? _conversationId!,
              newContent: newContent,
              newMediaUrl: newMediaUrl,
              updatedAt: updatedAt,
              editedAt: editedAt,
              allowShare: allowShare,
              allowDownload: allowDownload,
              allowView: (isLocked == true) ? false : allowView,
              isLocked: isLocked,
            ));
          } else if (convId != null && msgId != null) {
            // Update only this specific message in its cached conversation (never broadcast across all messages sharing mediaId)
            final effectiveView = (isLocked == true) ? false : allowView;
            try {
              if (effectiveView != null || allowDownload != null || allowShare != null) {
                final existingSaved = _storageService.getSenderMediaPermissions(msgId);
                final v = effectiveView ?? existingSaved?['allowView'] ?? true;
                final d = allowDownload ?? existingSaved?['allowDownload'] ?? false;
                final s = allowShare ?? existingSaved?['allowShare'] ?? false;
                _storageService.saveSenderMediaPermissions(
                  msgId,
                  allowView: v,
                  allowDownload: d,
                  allowShare: s,
                );
              }
              Future.microtask(() async {
                final box = await Hive.openBox('cached_messages');
                final List<dynamic>? cachedList = box.get(convId);
                if (cachedList == null) return;
                bool changed = false;
                final updatedList = cachedList.map((item) {
                  if (item is! Map) return item;
                  final map = Map<String, dynamic>.from(item);
                  if ((map['id'] ?? '').toString() == msgId) {
                    changed = true;
                    final nextView = effectiveView ?? (map['allowView'] as bool? ?? true);
                    final nextDownload = allowDownload ?? (map['allowDownload'] as bool? ?? false);
                    final nextShare = allowShare ?? (map['allowShare'] as bool? ?? false);
                    map['allowView'] = nextView;
                    map['allowDownload'] = nextDownload;
                    map['allowShare'] = nextShare;
                  }
                  return map;
                }).toList();
                if (changed) {
                  await box.put(convId, updatedList);
                }
              });
            } catch (_) {}
          }
        } else if (type == 'message_pinned' || type == 'pin_message') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          if (_isSameConversation(convId, _conversationId)) {
            add(ReceivePinMessageEvent(messageData: cleanData));
          }
        } else if (type == 'message_unpinned' || type == 'unpin_message') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          if (_isSameConversation(convId, _conversationId)) {
            add(ReceiveUnpinMessageEvent(messageData: cleanData));
          }
        } else if (type == 'file_viewed' || type == 'file_downloaded' || type == 'file_shared') {
          final userId = (cleanData['user_id'] ?? cleanData['userId'])?.toString();
          final msgId = (cleanData['messageId'] ?? cleanData['message_id'] ?? cleanData['id'])?.toString();
          if (userId != null && userId != _storageService.getUserId()) {
             final action = type!.split('_').last;
             add(ShowNotificationEvent(message: 'Other participant $action your file'));
             if (msgId != null) {
               add(ReceiveFileActionEvent(messageId: msgId, actionType: type));
             }
          }
        } else if (type == 'conversation_deleted') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          if (_isSameConversation(convId, _conversationId)) {
             add(const CloseChatEvent());
          }
        } else if (type == 'group_updated') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          if (_isSameConversation(convId, _conversationId)) {
            add(ReceiveGroupUpdatedEvent(data: cleanData));
          }
        } else if (type == 'group_admin_updated') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          if (_isSameConversation(convId, _conversationId)) {
            add(ReceiveGroupAdminUpdatedEvent(data: cleanData));
          }
        } else if (type == 'user_status' || type == 'user_online' || type == 'user_offline') {
          final userId = (cleanData['userId'] ?? cleanData['user_id'] ?? cleanData['id'] ?? cleanData['sender_id'])?.toString();
          final status = cleanData['status']?.toString();
          final isOnline = type == 'user_online' || (type == 'user_status' && status == 'online');
          final lastSeen = (cleanData['last_seen'] ?? cleanData['lastSeen'])?.toString();
          debugPrint('DEBUG: Status Match Check - Event User: $userId, Current Recipient: $_recipientId, Type: $type, isOnline: $isOnline, lastSeen: $lastSeen');
          if (_isSameConversation(userId, _recipientId)) {
            add(UpdateUserStatusEvent(
              userId: userId ?? '',
              isOnline: isOnline,
              lastSeen: lastSeen,
            ));
          }
        } else if (type == 'change_background_color') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          final contentMap = cleanData['content'];
          final colorStr = contentMap is Map ? contentMap['text']?.toString() : cleanData['content']?.toString();
          if (_isSameConversation(convId, _conversationId) && colorStr != null) {
            final colorVal = int.tryParse(colorStr);
            if (colorVal != null) {
              add(ChangeBackgroundColorEvent(
                color: Color(colorVal),
                conversationId: convId!,
              ));
            }
          }
        } else if (type == 'update_attachment_permissions') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          
          final viewControlMap = cleanData['viewControl'] ?? cleanData['view_control'];
          final securityMap = cleanData['security'];
          final contentMap = cleanData['content'];

          var msgId = (cleanData['messageId'] ?? cleanData['message_id'] ?? cleanData['id'])?.toString();
          if (msgId == null && securityMap is Map) {
            msgId = (securityMap['messageId'] ?? securityMap['message_id'])?.toString();
          }
          if (msgId == null && viewControlMap is Map) {
            msgId = (viewControlMap['messageId'] ?? viewControlMap['message_id'])?.toString();
          }
          if (msgId == null && contentMap is Map) {
            msgId = contentMap['text']?.toString();
          }
          
          bool? allowShare;
          bool? allowDownload;
          bool? allowView;

          final permsMap = cleanData['permissions'] ?? cleanData['perms'];

          if (securityMap is Map) {
            if (securityMap['allowShare'] != null) allowShare = securityMap['allowShare'] as bool;
            else if (securityMap['allow_share'] != null) allowShare = securityMap['allow_share'] as bool;
            else if (securityMap['canShare'] != null) allowShare = securityMap['canShare'] as bool;
            else if (securityMap['can_share'] != null) allowShare = securityMap['can_share'] as bool;

            if (securityMap['allowDownload'] != null) allowDownload = securityMap['allowDownload'] as bool;
            else if (securityMap['allow_download'] != null) allowDownload = securityMap['allow_download'] as bool;
            else if (securityMap['canDownload'] != null) allowDownload = securityMap['canDownload'] as bool;
            else if (securityMap['can_download'] != null) allowDownload = securityMap['can_download'] as bool;

            if (securityMap['allowView'] != null) allowView = securityMap['allowView'] as bool;
            else if (securityMap['allow_view'] != null) allowView = securityMap['allow_view'] as bool;
            else if (securityMap['canView'] != null) allowView = securityMap['canView'] as bool;
            else if (securityMap['can_view'] != null) allowView = securityMap['can_view'] as bool;
          }

          if (viewControlMap is Map) {
            if (allowShare == null) {
              if (viewControlMap['allowShare'] != null) allowShare = viewControlMap['allowShare'] as bool;
              else if (viewControlMap['allow_share'] != null) allowShare = viewControlMap['allow_share'] as bool;
              else if (viewControlMap['canShare'] != null) allowShare = viewControlMap['canShare'] as bool;
              else if (viewControlMap['can_share'] != null) allowShare = viewControlMap['can_share'] as bool;
            }
            if (allowDownload == null) {
              if (viewControlMap['allowDownload'] != null) allowDownload = viewControlMap['allowDownload'] as bool;
              else if (viewControlMap['allow_download'] != null) allowDownload = viewControlMap['allow_download'] as bool;
              else if (viewControlMap['canDownload'] != null) allowDownload = viewControlMap['canDownload'] as bool;
              else if (viewControlMap['can_download'] != null) allowDownload = viewControlMap['can_download'] as bool;
            }
            if (allowView == null) {
              if (viewControlMap['allowView'] != null) allowView = viewControlMap['allowView'] as bool;
              else if (viewControlMap['allow_view'] != null) allowView = viewControlMap['allow_view'] as bool;
              else if (viewControlMap['canView'] != null) allowView = viewControlMap['canView'] as bool;
              else if (viewControlMap['can_view'] != null) allowView = viewControlMap['can_view'] as bool;
            }
          }

          if (permsMap is Map) {
            if (allowShare == null) {
              if (permsMap['allowShare'] != null) allowShare = permsMap['allowShare'] as bool;
              else if (permsMap['allow_share'] != null) allowShare = permsMap['allow_share'] as bool;
              else if (permsMap['canShare'] != null) allowShare = permsMap['canShare'] as bool;
              else if (permsMap['can_share'] != null) allowShare = permsMap['can_share'] as bool;
            }
            if (allowDownload == null) {
              if (permsMap['allowDownload'] != null) allowDownload = permsMap['allowDownload'] as bool;
              else if (permsMap['allow_download'] != null) allowDownload = permsMap['allow_download'] as bool;
              else if (permsMap['canDownload'] != null) allowDownload = permsMap['canDownload'] as bool;
              else if (permsMap['can_download'] != null) allowDownload = permsMap['can_download'] as bool;
            }
            if (allowView == null) {
              if (permsMap['allowView'] != null) allowView = permsMap['allowView'] as bool;
              else if (permsMap['allow_view'] != null) allowView = permsMap['allow_view'] as bool;
              else if (permsMap['canView'] != null) allowView = permsMap['canView'] as bool;
              else if (permsMap['can_view'] != null) allowView = permsMap['can_view'] as bool;
            }
          }

          if (cleanData['allowShare'] != null) allowShare = cleanData['allowShare'] as bool;
          else if (cleanData['allow_share'] != null) allowShare = cleanData['allow_share'] as bool;
          else if (cleanData['canShare'] != null) allowShare = cleanData['canShare'] as bool;
          else if (cleanData['can_share'] != null) allowShare = cleanData['can_share'] as bool;

          if (cleanData['allowDownload'] != null) allowDownload = cleanData['allowDownload'] as bool;
          else if (cleanData['allow_download'] != null) allowDownload = cleanData['allow_download'] as bool;
          else if (cleanData['canDownload'] != null) allowDownload = cleanData['canDownload'] as bool;
          else if (cleanData['can_download'] != null) allowDownload = cleanData['can_download'] as bool;

          if (cleanData['allowView'] != null) allowView = cleanData['allowView'] as bool;
          else if (cleanData['allow_view'] != null) allowView = cleanData['allow_view'] as bool;
          else if (cleanData['canView'] != null) allowView = cleanData['canView'] as bool;
          else if (cleanData['can_view'] != null) allowView = cleanData['can_view'] as bool;

          if (_isSameConversation(convId, _conversationId) && msgId != null) {
            add(UpdateAttachmentPermissionsEvent(
              messageId: msgId,
              conversationId: convId!,
              allowShare: allowShare ?? true,
              allowDownload: allowDownload ?? true,
              allowView: allowView ?? true,
            ));
          }
        } else if (type == 'call_log_updated' ||
            type == 'call_log' ||
            type == 'call_hangup' ||
            type == 'call_disconnected' ||
            type == 'call_disconnect' ||
            type == 'call_ended' ||
            type == 'call_end' ||
            type == 'call_canceled' ||
            type == 'call_cancelled' ||
            type == 'call_rejected' ||
            type == 'call_reject' ||
            type == 'call_missed' ||
            type == 'missed_call') {
          final convId = (cleanData['conversation_id'] ?? cleanData['conversationId'])?.toString();
          if (_isSameConversation(convId, _conversationId)) {
            add(ReceiveCallLogUpdateEvent(callLogData: cleanData));
          }
        } else if (type == 'screen_permission_request') {
          final req = cleanData['request'] ?? cleanData;
          if (req is Map) {
            final convId = (req['conversationId'] ?? req['conversation_id'])?.toString();
            if (_isSameConversation(convId, _conversationId)) {
              add(ReceiveScreenPermissionRequestEvent(requestData: Map<String, dynamic>.from(req)));
            }
          }
        } else if (type == 'screen_permission_response') {
          final req = cleanData['request'] ?? cleanData;
          final action = cleanData['action']?.toString() ?? cleanData['status']?.toString() ?? 'rejected';
          if (req is Map) {
            final convId = (req['conversationId'] ?? req['conversation_id'])?.toString();
            if (_isSameConversation(convId, _conversationId)) {
              add(ReceiveScreenPermissionResponseEvent(requestData: Map<String, dynamic>.from(req), action: action));
            }
          }
        } else if (type == 'screen_permission_revoked') {
          final permId = (cleanData['permissionId'] ?? cleanData['permission_id'] ?? cleanData['requestId'] ?? cleanData['request_id'])?.toString();
          if (permId != null && permId.isNotEmpty) {
            add(ConsumeScreenPermissionEvent(requestId: permId));
          }
        } else if (type == 'message_reaction' || type == 'reaction' || type == 'message_reacted' || type == 'reaction_added' || type == 'reaction_removed') {

          final payload = (cleanData['data'] is Map)
              ? Map<String, dynamic>.from(cleanData['data'] as Map)
              : ((cleanData['payload'] is Map)
                  ? Map<String, dynamic>.from(cleanData['payload'] as Map)
                  : cleanData);
          final convId = (payload['conversationId'] ?? payload['conversation_id'] ?? cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          final msgId = (payload['messageId'] ?? payload['message_id'] ?? payload['id'] ?? cleanData['messageId'] ?? cleanData['message_id'] ?? cleanData['id'])?.toString();
          final emoji = (payload['emoji'] ?? payload['reaction'] ?? cleanData['emoji'] ?? cleanData['reaction'] ?? '').toString();
          final userId = (payload['userId'] ?? payload['user_id'] ?? payload['senderId'] ?? payload['sender_id'] ?? cleanData['userId'] ?? cleanData['user_id'] ?? cleanData['senderId'] ?? cleanData['sender_id'] ?? '').toString();
          final userName = (payload['userName'] ?? payload['user_name'] ?? payload['username'] ?? payload['senderName'] ?? cleanData['userName'] ?? cleanData['user_name'] ?? cleanData['username'] ?? cleanData['senderName'])?.toString();
          if (_isSameConversation(convId, _conversationId) && msgId != null) {
            add(ReceiveMessageReactionEvent(
              messageId: msgId,
              conversationId: convId ?? _conversationId!,
              emoji: emoji,
              userId: userId,
              userName: userName,
            ));
          }
        } else if (type == 'conversation_settings_updated' || type == 'disappearing_timer_updated') {
          final convId = (cleanData['conversationId'] ?? cleanData['conversation_id'])?.toString();
          if (_isSameConversation(convId, _conversationId)) {
            final dynamic rawTimer = cleanData['disappearing_timer'] ?? cleanData['disappearingTimer'] ?? cleanData['timer'];
            final int? timerSec = rawTimer != null ? int.tryParse(rawTimer.toString()) : null;
            add(ReceiveDisappearingTimerUpdatedEvent(seconds: timerSec));
          }
        } else if (type == 'media_permissions_updated' || type == 'media_access_revoked' || type == 'file_permission_revoked' || type == 'file_permission_updated') {
          final mediaId = (cleanData['media_id'] ?? cleanData['mediaId'] ?? cleanData['file_id'] ?? cleanData['fileId'])?.toString();
          final fileKey = (cleanData['file_key'] ?? cleanData['fileKey'])?.toString();
          final fileName = (cleanData['file_name'] ?? cleanData['fileName'])?.toString();
          final perms = cleanData['permissions'] ?? cleanData['security'] ?? cleanData['viewControl'] ?? cleanData['view_control'] ?? cleanData;
          final isRevoked = type == 'media_access_revoked' || type == 'file_permission_revoked' || cleanData['is_all_revoked'] == true;

          // Monotonic version verification (Section 7.1 & 7.3)
          final dynamic rawVersion = cleanData['permission_version'] ?? cleanData['permissionVersion'];
          final int? incomingVersion = rawVersion != null ? int.tryParse(rawVersion.toString()) : null;
          if (mediaId != null && incomingVersion != null) {
            final lastVersion = _lastSeenPermissionVersions[mediaId];
            if (lastVersion != null && incomingVersion < lastVersion) {
              debugPrint('DEBUG: Ignoring stale file_permission event with version $incomingVersion (current: $lastVersion)');
              return;
            }
            _lastSeenPermissionVersions[mediaId] = incomingVersion;
          }

          // Check if current user is affected
          final affectedUsers = cleanData['affected_user_ids'] ?? cleanData['affectedUserIds'];
          final myId = _storageService.getUserId();
          if (affectedUsers is List && affectedUsers.isNotEmpty && myId != null && myId.isNotEmpty) {
            final isAffected = affectedUsers.any((u) => u.toString() == myId);
            if (!isAffected && !isRevoked) {
              return;
            }
          }
          
          bool? allowShare;
          bool? allowDownload;
          bool? allowView;

          if (isRevoked) {
            allowShare = false;
            allowDownload = false;
            allowView = false;
          } else if (perms is Map) {
            if (perms['can_share'] != null) allowShare = perms['can_share'] == true;
            else if (perms['canShare'] != null) allowShare = perms['canShare'] == true;
            else if (perms['allow_share'] != null) allowShare = perms['allow_share'] == true;
            else if (perms['allowShare'] != null) allowShare = perms['allowShare'] == true;

            if (perms['can_download'] != null) allowDownload = perms['can_download'] == true;
            else if (perms['canDownload'] != null) allowDownload = perms['canDownload'] == true;
            else if (perms['allow_download'] != null) allowDownload = perms['allow_download'] == true;
            else if (perms['allowDownload'] != null) allowDownload = perms['allowDownload'] == true;

            if (perms['can_view'] != null) allowView = perms['can_view'] == true;
            else if (perms['canView'] != null) allowView = perms['canView'] == true;
            else if (perms['allow_view'] != null) allowView = perms['allow_view'] == true;
            else if (perms['allowView'] != null) allowView = perms['allowView'] == true;
          }

          if ((mediaId != null && mediaId.isNotEmpty) || (fileKey != null && fileKey.isNotEmpty) || (fileName != null && fileName.isNotEmpty)) {
            add(ReceiveMediaPermissionsUpdatedEvent(
              mediaId: mediaId ?? '',
              fileKey: fileKey,
              fileName: fileName,
              allowShare: allowShare,
              allowDownload: allowDownload,
              allowView: allowView,
              isRevoked: isRevoked,
            ));
          }
        } else if (type == 'error') {
          final errorMsg = cleanData['message']?.toString() ?? 'An error occurred';
          add(ShowNotificationEvent(message: errorMsg));
          final currentState = state;
          if (currentState is ChatLoaded) {
            final lastTempIndex = currentState.messages.lastIndexWhere(
              (msg) => msg.senderId == currentState.myId && (msg.id.startsWith('temp_') || msg.isUploading),
            );
            if (lastTempIndex != -1) {
              final failedMsgId = currentState.messages[lastTempIndex].id;
              add(MarkMessageFailedEvent(messageId: failedMsgId, conversationId: _conversationId!));
            }
          }
        } else if (type == 'pong') {
          debugPrint('DEBUG: ChatBloc received Heartbeat PONG');
        } else {
          debugPrint('DEBUG: ChatBloc ignored event type: $type');
        }
      } else {
        debugPrint('DEBUG: ChatBloc received non-map data: ${data.runtimeType} -> $data');
      }
    }, onError: (e) {
      debugPrint('DEBUG: ChatBloc Socket Stream Error: $e');
    });
  }

  Future<void> _onLoadMessages(LoadMessagesEvent event, Emitter<ChatState> emit) async {
    _conversationId = event.conversationId;
    _recipientId = event.recipientId;
    _currentIsOnline = event.initialIsOnline ?? false;

    _messagesSkip = 0;
    _hasReachedMax = false;
    _isFetchingMore = false;

    final myId = _storageService.getUserId() ?? '';
    Color? savedColor;
    bool isMuted = false;
    String? savedWallpaper = event.initialCustomWallpaperUrl;
    ThemeColorModel? savedThemeColor = event.initialThemeColor;
    
    // 1. Try loading from cache first
    List<MessageModel> cachedMessages = [];
    try {
      cachedMessages = await ChatMessageCacheHelper.loadMessages(event.conversationId);

      // Also incorporate latest message from ChatsBloc if not already in cache
      if (getIt.isRegistered<ChatsBloc>()) {
        final chatsState = getIt<ChatsBloc>().state;
        if (chatsState is ChatsLoaded) {
          final matchedChat = chatsState.chats.firstWhereOrNull((c) =>
              _isSameConversation(c.id, event.conversationId) ||
              (event.recipientId != null && event.recipientId!.isNotEmpty && _isSameConversation(c.recipient.id, event.recipientId)));
          if ((_recipientId == null || _recipientId!.isEmpty) && matchedChat != null && !matchedChat.isGroup && matchedChat.recipient.id.isNotEmpty) {
            _recipientId = matchedChat.recipient.id;
          }
          if (cachedMessages.isEmpty && matchedChat != null && matchedChat.id.isNotEmpty && matchedChat.id != event.conversationId) {
            cachedMessages = await ChatMessageCacheHelper.loadMessages(matchedChat.id);
          }
          if (matchedChat != null && matchedChat.lastMessage != null && matchedChat.lastMessage!.id.isNotEmpty) {
            final lm = matchedChat.lastMessage!;
            final existsInCache = cachedMessages.any((m) => m.id == lm.id);
            if (!existsInCache) {
              String synthesizedContent = lm.content;
              String? synthesizedAttName;
              final isFile = lm.mediaType == 'file' || lm.mediaType == 'document' || lm.mediaType == 'image' || lm.mediaType == 'video' || lm.mediaType == 'audio';
              if (isFile && lm.content.isNotEmpty) {
                if (lm.content.contains(' · ')) {
                  final parts = lm.content.split(' · ');
                  synthesizedAttName = parts.first.trim();
                  synthesizedContent = parts.length > 1 ? parts.sublist(1).join(' · ').trim() : '';
                } else if (lm.content.contains('.')) {
                  synthesizedAttName = lm.content.trim();
                }
              }
              final savedPerms = _storageService.getSenderMediaPermissions(lm.id) ??
                  (lm.mediaUrl != null ? _storageService.getSenderMediaPermissions(lm.mediaUrl!) : null) ??
                  (lm.mediaUrl != null ? _storageService.getSenderMediaPermissions(lm.mediaUrl!.split('?').first) : null);
              final synthesized = MessageModel(
                id: lm.id,
                conversationId: event.conversationId,
                senderId: lm.senderId,
                content: synthesizedContent,
                attachmentName: synthesizedAttName,
                mediaUrl: lm.mediaUrl,
                mediaType: lm.mediaType == 'document' ? 'file' : lm.mediaType,
                messageType: (lm.mediaType == 'document' || lm.mediaType == 'file') ? 'file' : (lm.mediaType ?? 'text'),
                isDeleted: lm.isDeleted,
                isRead: lm.isRead,
                isDelivered: lm.isDelivered,
                allowView: savedPerms?['allowView'] ?? true,
                allowDownload: savedPerms?['allowDownload'] ?? false,
                allowShare: savedPerms?['allowShare'] ?? false,
                createdAt: lm.createdAt,
                updatedAt: lm.updatedAt,
              );
              cachedMessages.add(synthesized);
              cachedMessages.sort((a, b) {
                final dtA = _parseTimestamp(a.createdAt);
                final dtB = _parseTimestamp(b.createdAt);
                final cmp = dtA.compareTo(dtB);
                if (cmp != 0) return cmp;
                return a.id.compareTo(b.id);
              });
            }
          }
        }
      }

      final bgBox = await Hive.openBox('chat_backgrounds');
      final cachedColorVal = bgBox.get(event.conversationId);
      if (cachedColorVal != null) {
        savedColor = Color(cachedColorVal);
      }

      final wallpaperBox = await Hive.openBox('chat_wallpapers');
      savedWallpaper ??= wallpaperBox.get(event.conversationId) as String?;
      savedWallpaper ??= wallpaperBox.get('default_wallpaper') as String?;

      if (savedThemeColor == null) {
        final themeBox = await Hive.openBox('chat_themes');
        final dynamic rawTheme = themeBox.get(event.conversationId) ?? themeBox.get('default_theme');
        if (rawTheme != null && rawTheme is Map) {
          savedThemeColor = ThemeColorModel.fromJson(Map<String, dynamic>.from(rawTheme));
        }
      }

      final muteBox = await Hive.openBox('muted_chats_box');
      final List<dynamic>? mutedList = muteBox.get('muted_list');
      if (mutedList != null) {
        isMuted = mutedList.contains(event.conversationId);
      }
    } catch (e) {
      debugPrint('Error loading cached messages or theme: $e');
    }

    int? chatSpecificTimer = event.initialDisappearingTimer;
    try {
      final timerBox = await Hive.openBox('disappearing_timers_box');
      if (chatSpecificTimer != null) {
        if (chatSpecificTimer == 0) {
          await timerBox.delete(event.conversationId);
          chatSpecificTimer = null;
        } else {
          await timerBox.put(event.conversationId, chatSpecificTimer);
        }
      } else {
        final dynamic cachedTimer = timerBox.get(event.conversationId);
        if (cachedTimer is int && cachedTimer != 0) {
          chatSpecificTimer = cachedTimer;
        }
      }
    } catch (e) {
      debugPrint('Error loading cached disappearing timer: $e');
    }

    final int? disappearingTimer = _resolveEffectiveTimer(chatSpecificTimer);

    final bool isBlocked = event.initialIsBlocked ?? false;
    final bool isBlockedByMe = event.initialIsBlockedByMe ?? false;
    final bool isBlockedByOther = event.initialIsBlockedByOther ?? false;
    bool initialLock = event.initialIsLocked ?? false;
    try {
      if (!initialLock && event.conversationId.isNotEmpty) {
        initialLock = getIt<StorageService>().isChatLocked(event.conversationId);
      }
    } catch (_) {}

    final localClearedAtStr = _storageService.getConversationClearedAt(event.conversationId);
    final DateTime? localClearedAt = localClearedAtStr != null ? DateTime.tryParse(localClearedAtStr) : null;

    if (localClearedAt != null && cachedMessages.isNotEmpty) {
      cachedMessages = cachedMessages.where((m) {
        final mDate = _parseTimestamp(m.createdAt);
        return mDate.isAfter(localClearedAt);
      }).toList();
    }

    if (cachedMessages.isNotEmpty) {
      var filteredCached = _filterExpiredMessages(cachedMessages, disappearingTimer);
      if (disappearingTimer == null || disappearingTimer == 0) {
        filteredCached = filteredCached.map((m) => m.copyWith(expiry: 0)).toList();
      }
      emit(ChatLoaded(
        messages: filteredCached,
        myId: myId,
        isMuted: isMuted,
        isRecipientOnline: isBlocked ? false : _currentIsOnline,
        isRecipientTyping: isBlocked ? false : _currentIsTyping,
        lastSeen: event.initialLastSeen,
        customBgColor: savedColor,
        customWallpaperUrl: savedWallpaper,
        themeColor: savedThemeColor,
        disappearingTimer: disappearingTimer,
        isBlocked: isBlocked,
        isBlockedByMe: isBlockedByMe,
        isBlockedByOther: isBlockedByOther,
        isLocked: initialLock,
        readReceiptsEnabled: event.initialReadReceiptsEnabled,
        typingIndicatorsEnabled: event.initialTypingIndicatorsEnabled,
        lastSeenEnabled: event.initialLastSeenEnabled,
      ));
    } else {
      emit(const ChatLoading());
    }

    // Check server locked chats in background to ensure sync
    if (event.conversationId.isNotEmpty && !event.isReadOnly) {
      _chatRepository.getLockedChats().then((lockedList) {
        final isServerLocked = lockedList.any((item) {
          final cid = (item is Map) ? (item['id'] ?? item['_id'])?.toString() : null;
          return cid == event.conversationId;
        });
        if (isServerLocked) {
          getIt<StorageService>().saveChatLocked(event.conversationId, true);
          final curr = state;
          if (curr is ChatLoaded && !curr.isLocked) {
            add(const ToggleLockEvent(isLocked: true));
          }
        }
      }).catchError((_) {});
    }

    // 2. Fetch fresh messages from API in background
    try {
      final rawApiMessages = await _chatRepository.getMessages(event.conversationId, limit: 100, skip: 0);
      final List<MessageModel> filteredApiMessages;
      if (localClearedAt != null) {
        filteredApiMessages = rawApiMessages.where((m) {
          final mDate = _parseTimestamp(m.createdAt);
          return mDate.isAfter(localClearedAt);
        }).toList();
      } else {
        filteredApiMessages = rawApiMessages;
      }
      _messagesSkip = filteredApiMessages.length;
      _hasReachedMax = rawApiMessages.length < 100;

      final currentLoadedMessages = (state is ChatLoaded)
          ? (state as ChatLoaded).messages
          : cachedMessages;
      var messages = _applyPersistentViewOnceStates(filteredApiMessages, currentLoadedMessages);

      final cachedMap = <String, MessageModel>{};
      for (final m in currentLoadedMessages) {
        if (m.id.isNotEmpty) cachedMap[m.id] = m;
      }

      final freshMap = <String, MessageModel>{};
      for (var m in messages) {
        if (m.id.isNotEmpty) {
          final isMine = _isSenderMessage(m, myId);
          final cached = cachedMap[m.id];
          if (cached != null) {
            final keepRead = m.isRead || cached.isRead || m.status == 'read' || cached.status == 'read';
            final keepDelivered = keepRead || m.isDelivered || cached.isDelivered || m.status == 'delivered' || cached.status == 'delivered';
            final mergedReadBy = <String>{...m.readBy, ...cached.readBy}.toList();
            final mergedDeliveredTo = <String>{...m.deliveredTo, ...cached.deliveredTo}.toList();
            final isDeleted = m.isDeleted || cached.isDeleted;
            final isDeletedForMe = m.isDeletedForMe || cached.isDeletedForMe;
            
            bool allowView = m.allowView;
            bool allowShare = m.allowShare;
            bool allowDownload = m.allowDownload;

            if (isMine) {
              final isFwdMsg = m.isForwarded || (m.forwardedFromMessageId != null && m.forwardedFromMessageId!.isNotEmpty);
              if (isFwdMsg) {
                allowView = m.allowView;
                allowDownload = m.allowDownload;
                allowShare = m.allowShare;
                _storageService.saveSenderMediaPermissions(
                  m.id,
                  allowView: allowView,
                  allowDownload: allowDownload,
                  allowShare: allowShare,
                );
              } else if (m.content == '[View Restricted]' || (!m.allowView && !m.allowDownload && !m.allowShare)) {
                allowView = false;
                allowDownload = false;
                allowShare = false;
                _storageService.saveSenderMediaPermissions(
                  m.id,
                  allowView: false,
                  allowDownload: false,
                  allowShare: false,
                );
              } else {
                final cleanUrl = (m.mediaUrl != null && m.mediaUrl!.isNotEmpty) ? m.mediaUrl!.split('?').first : null;
                final saved = _storageService.getSenderMediaPermissions(m.id) ??
                    (m.mediaUrl != null ? _storageService.getSenderMediaPermissions(m.mediaUrl!) : null) ??
                    (cleanUrl != null ? _storageService.getSenderMediaPermissions(cleanUrl) : null);
                if (saved != null) {
                  allowView = saved['allowView'] ?? m.allowView;
                  allowDownload = saved['allowDownload'] ?? m.allowDownload;
                  allowShare = saved['allowShare'] ?? m.allowShare;
                } else {
                  allowView = m.allowView && cached.allowView;
                  allowDownload = cached.allowDownload && m.allowDownload;
                  allowShare = cached.allowShare && m.allowShare;
                }
              }
            } else {
              // Recipient message (!isMine): always trust server revocation when access is restricted
              if (m.content == '[View Restricted]' || (!m.allowView && !m.allowDownload && !m.allowShare)) {
                allowView = false;
                allowDownload = false;
                allowShare = false;
              }
            }

            final hasAnyAccess = isMine || allowView || allowDownload || allowShare;
            final effectiveMediaUrl = _resolveBestMediaUrl(
              serverMsg: m,
              cachedMsg: cached,
              hasAnyAccess: hasAnyAccess,
            );
            final effectiveContent = (hasAnyAccess && m.content != '[View Restricted]')
                ? m.content
                : (m.content == '[View Restricted]' ? (hasAnyAccess ? '' : '[View Restricted]') : m.content);

            m = m.copyWith(
              userView: isMine ? 'send' : m.userView,
              isDeleted: isDeleted,
              isDeletedForMe: isDeletedForMe,
              isRead: keepRead,
              isDelivered: keepDelivered,
              readBy: mergedReadBy,
              deliveredTo: mergedDeliveredTo,
              content: isDeleted ? 'This message was deleted' : effectiveContent,
              mediaUrl: effectiveMediaUrl,
              allowShare: allowShare,
              allowDownload: allowDownload,
              allowView: allowView,
            );
          } else if (isMine) {
            m = _resolveSenderPermissions(m, myId);
          }
          freshMap[m.id] = m;
        }
      }
      // Preserve any messages already loaded or arrived via socket while API was in-flight
      for (final m in currentLoadedMessages) {
        if (m.id.isNotEmpty && !freshMap.containsKey(m.id)) {
          if (m.id.startsWith('temp_')) {
            final hasConfirmed = freshMap.values.any((fresh) => ChatMessageCacheHelper.isDuplicateTempMessage(m, fresh));
            if (hasConfirmed) continue;
            final dt = _parseTimestamp(m.createdAt);
            if (DateTime.now().difference(dt).inMinutes > 5) continue;
          }
          freshMap[m.id] = m;
        }
      }

      // Merge any messages that arrived via socket during load
      if (_pendingIncomingMessages.isNotEmpty) {
        for (final raw in _pendingIncomingMessages) {
          try {
            final m = MessageModel.fromJson(raw);
            if (localClearedAt != null && !_parseTimestamp(m.createdAt).isAfter(localClearedAt)) {
              continue;
            }
            if (m.id.isNotEmpty && !freshMap.containsKey(m.id)) {
              freshMap[m.id] = m;
            }
          } catch (_) {}
        }
        _pendingIncomingMessages.clear();
      }

      messages = freshMap.values.toList()
        ..sort((a, b) {
          final dtA = _parseTimestamp(a.createdAt);
          final dtB = _parseTimestamp(b.createdAt);
          final cmp = dtA.compareTo(dtB);
          if (cmp != 0) return cmp;
          return a.id.compareTo(b.id);
        });
      messages = _filterExpiredMessages(messages, disappearingTimer);
      if (disappearingTimer == null || disappearingTimer == 0) {
        messages = messages.map((m) => m.copyWith(expiry: 0)).toList();
      }

      // Mark unread messages from recipient as read (send read receipt to server and clear own unread count)
      final globalReadReceipts = getIt<StorageService>().getReadReceiptsEnabled();
      final effectiveReadReceipts = event.initialReadReceiptsEnabled ?? globalReadReceipts;

      if (!event.isReadOnly) {
        // ONLY send read receipt over socket if read receipts are enabled (or group chat)
        final isDirectChat = (event.recipientId != null && event.recipientId!.isNotEmpty) ||
            (_recipientId != null && _recipientId!.isNotEmpty);
        final canSendReadReceipt = !isDirectChat || effectiveReadReceipts;
        for (var i = 0; i < messages.length; i++) {
          final msg = messages[i];
          if (msg.senderId != myId && (!msg.isRead || msg.status != 'read')) {
            if (canSendReadReceipt) {
              _socketRepository.sendReadReceipt(msg.conversationId, msg.id);
            }
            messages[i] = msg.copyWith(
              isRead: true,
              isDelivered: true,
            );
          }
        }
        // Fallback REST call to guarantee unread count is cleared on server
        _chatRepository.markConversationAsRead(event.conversationId);
      }

      if (getIt.isRegistered<ChatsBloc>()) {
        getIt<ChatsBloc>().add(MarkConversationAsRead(conversationId: event.conversationId));
      }

      // ── Enforce privacy: do not infer read status from recipient replies when read receipts are disabled ──
      if (event.recipientId != null && event.recipientId!.isNotEmpty && !event.isReadOnly) {
        messages = messages.map((msg) {
          if (msg.senderId != myId) return msg;
          if (msg.isFailed) return msg;
          bool inferredRead = msg.isRead || msg.status == 'read';
          bool inferredDelivered = msg.isDelivered || inferredRead || msg.status == 'delivered';

          if (!effectiveReadReceipts) {
            inferredRead = false;
          }
          if (inferredRead == msg.isRead && inferredDelivered == msg.isDelivered) return msg;
          return msg.copyWith(
            isRead: inferredRead,
            isDelivered: inferredDelivered,
          );
        }).toList();
      }

      // Save fresh resolved messages to cache
      _saveToCache(event.conversationId, messages);

      // ── CRITICAL FIX: Emit fresh messages immediately so the user sees latest messages without any delay ──
      final instantState = state;
      if (instantState is ChatLoaded) {
        emit(instantState.copyWith(
          messages: messages,
        ));
      } else {
        emit(ChatLoaded(
          messages: messages,
          myId: myId,
          isMuted: isMuted,
          isRecipientOnline: isBlocked ? false : _currentIsOnline,
          isRecipientTyping: isBlocked ? false : _currentIsTyping,
          lastSeen: event.initialLastSeen,
          customBgColor: savedColor,
          customWallpaperUrl: savedWallpaper,
          themeColor: savedThemeColor,
          disappearingTimer: disappearingTimer,
          isBlocked: isBlocked,
          isBlockedByMe: isBlockedByMe,
          isBlockedByOther: isBlockedByOther,
          isLocked: initialLock,
          readReceiptsEnabled: event.initialReadReceiptsEnabled,
          typingIndicatorsEnabled: event.initialTypingIndicatorsEnabled,
          lastSeenEnabled: event.initialLastSeenEnabled,
        ));
      }

      // Fetch pinned messages and screen permissions in parallel in background
      List<MessageModel> pinnedMessages = [];
      List<ScreenPermissionModel> activeScreenPermissions = [];
      ScreenPermissionModel? incomingScreenPermissionRequest;

      try {
        final results = await Future.wait([
          _chatRepository.getPinnedMessages(event.conversationId).catchError((e) {
            debugPrint('Warning: Could not fetch pinned messages: $e');
            return <MessageModel>[];
          }),
          (!event.isReadOnly)
              ? _chatRepository.getActiveScreenPermissions(event.conversationId).catchError((_) => <ScreenPermissionModel>[])
              : Future.value(<ScreenPermissionModel>[]),
          (!event.isReadOnly)
              ? _chatRepository.getPendingScreenPermissions().catchError((_) => <ScreenPermissionModel>[])
              : Future.value(<ScreenPermissionModel>[]),
        ]);
        pinnedMessages = results[0] as List<MessageModel>;
        activeScreenPermissions = results[1] as List<ScreenPermissionModel>;
        final pendingList = results[2] as List<ScreenPermissionModel>;
        final myCurrentId = (_storageService.getUserId() ?? '').trim();
        for (final req in pendingList) {
          if (req.isPending && (req.conversationId == event.conversationId || req.senderId == event.recipientId)) {
            if (req.receiverId == myCurrentId || (myCurrentId.isNotEmpty && req.senderId != myCurrentId)) {
              incomingScreenPermissionRequest = req;
              break;
            }
          }
        }
      } catch (_) {}

      final currentState = state;
      if (currentState is ChatLoaded) {
        // Ensure any newly arrived messages in currentState (e.g. from socket during async permission checks) are retained
        final latestMap = <String, MessageModel>{};
        for (final m in messages) {
          if (m.id.isNotEmpty) latestMap[m.id] = m;
        }
        for (final m in currentState.messages) {
          if (m.id.isNotEmpty && !latestMap.containsKey(m.id)) {
            latestMap[m.id] = m;
          }
        }
        final finalMessages = latestMap.values.toList()
          ..sort((a, b) {
            final dtA = _parseTimestamp(a.createdAt);
            final dtB = _parseTimestamp(b.createdAt);
            final cmp = dtA.compareTo(dtB);
            if (cmp != 0) return cmp;
            return a.id.compareTo(b.id);
          });
        _saveToCache(event.conversationId, finalMessages);

        emit(currentState.copyWith(
          messages: finalMessages,
          pinnedMessages: pinnedMessages,
          themeColor: savedThemeColor ?? currentState.themeColor,
          customWallpaperUrl: savedWallpaper ?? currentState.customWallpaperUrl,
          activeScreenPermissions: activeScreenPermissions,
          clearActiveScreenPermissions: activeScreenPermissions.isEmpty,
          incomingScreenPermissionRequest: incomingScreenPermissionRequest,
          clearIncomingScreenPermissionRequest: incomingScreenPermissionRequest == null,
          readReceiptsEnabled: event.initialReadReceiptsEnabled ?? currentState.readReceiptsEnabled,
          typingIndicatorsEnabled: event.initialTypingIndicatorsEnabled ?? currentState.typingIndicatorsEnabled,
          isBlocked: isBlocked || currentState.isBlocked,
          isBlockedByMe: isBlockedByMe || currentState.isBlockedByMe,
          isBlockedByOther: isBlockedByOther || currentState.isBlockedByOther,
          lastSeen: event.initialLastSeen ?? currentState.lastSeen,
        ));
      } else {
        emit(ChatLoaded(
          messages: messages,
          pinnedMessages: pinnedMessages,
          myId: myId,
          isMuted: isMuted,
          isRecipientOnline: isBlocked ? false : _currentIsOnline,
          isRecipientTyping: isBlocked ? false : _currentIsTyping,
          lastSeen: event.initialLastSeen,
          customBgColor: savedColor,
          customWallpaperUrl: savedWallpaper,
          themeColor: savedThemeColor,
          disappearingTimer: disappearingTimer,
          activeScreenPermissions: activeScreenPermissions,
          incomingScreenPermissionRequest: incomingScreenPermissionRequest,
          readReceiptsEnabled: event.initialReadReceiptsEnabled,
          typingIndicatorsEnabled: event.initialTypingIndicatorsEnabled,
          lastSeenEnabled: event.initialLastSeenEnabled,
          isBlocked: isBlocked,
          isBlockedByMe: isBlockedByMe,
          isBlockedByOther: isBlockedByOther,
          isLocked: initialLock,
        ));
      }
      _syncNonOwnedMediaPermissions(myId);
    } catch (e) {
      if (state is! ChatLoaded) {
        emit(ChatError(errorMessage: e.toString()));
      } else {
        debugPrint('Error reloading messages from API: $e');
      }
    }

    // Fetch recipient profile for initial lastSeen and block status in background
    final rId = (_recipientId != null && _recipientId!.isNotEmpty) ? _recipientId : event.recipientId;
    if (rId != null && rId.isNotEmpty) {
      try {
        final result = await getIt<ProfileRepository>().getUserById(rId);
        result.when(
          success: (user) {
            final currentState = state;
            if (currentState is ChatLoaded && !emit.isDone) {
              emit(currentState.copyWith(
                lastSeenEnabled: user.lastSeenEnabled,
              ));
              add(UpdateBlockStatusEvent(
                isBlocked: user.isBlocked,
                isBlockedByMe: user.isBlockedByMe,
                isBlockedByOther: user.isBlockedByOther,
              ));
              if (!user.isBlocked) {
                add(UpdateUserStatusEvent(
                  userId: rId,
                  isOnline: user.isOnline,
                  lastSeen: user.lastSeen,
                ));
              }
            }
          },
          failure: (_, _) {},
        );
      } catch (e) {
        debugPrint('Error fetching recipient profile: $e');
      }
    }
  }

  Future<void> _onReloadChatMessages(ReloadChatMessagesEvent event, Emitter<ChatState> emit) async {
    final currentState = state;
    if (currentState is! ChatLoaded) {
      add(LoadMessagesEvent(conversationId: event.conversationId, isReadOnly: event.isReadOnly));
      return;
    }

    try {
      var rawApiMessages = event.freshMessages ??
          await _chatRepository.getMessages(event.conversationId, limit: 100, skip: 0);

      final localClearedAtStr = _storageService.getConversationClearedAt(event.conversationId);
      final DateTime? localClearedAt = localClearedAtStr != null ? DateTime.tryParse(localClearedAtStr) : null;
      if (localClearedAt != null) {
        rawApiMessages = rawApiMessages.where((m) => _parseTimestamp(m.createdAt).isAfter(localClearedAt)).toList();
      }

      _messagesSkip = rawApiMessages.length;
      _hasReachedMax = rawApiMessages.length < 100;
      var messages = _applyPersistentViewOnceStates(rawApiMessages, currentState.messages);

      final existingMap = <String, MessageModel>{};
      for (final m in currentState.messages) {
        if (m.id.isNotEmpty) existingMap[m.id] = m;
      }

      final freshMap = <String, MessageModel>{};
      for (var m in messages) {
        if (m.id.isNotEmpty) {
          final isMine = _isSenderMessage(m, currentState.myId);
          final existing = existingMap[m.id];
          if (existing != null) {
            final keepRead = m.isRead || existing.isRead || m.status == 'read' || existing.status == 'read';
            final keepDelivered = keepRead || m.isDelivered || existing.isDelivered || m.status == 'delivered' || existing.status == 'delivered';
            final mergedReadBy = <String>{...m.readBy, ...existing.readBy}.toList();
            final mergedDeliveredTo = <String>{...m.deliveredTo, ...existing.deliveredTo}.toList();
            
            bool allowView = m.allowView;
            bool allowShare = m.allowShare;
            bool allowDownload = m.allowDownload;

            if (isMine) {
              final isFwdMsg = m.isForwarded || (m.forwardedFromMessageId != null && m.forwardedFromMessageId!.isNotEmpty);
              if (isFwdMsg) {
                allowView = m.allowView;
                allowDownload = m.allowDownload;
                allowShare = m.allowShare;
                _storageService.saveSenderMediaPermissions(
                  m.id,
                  allowView: allowView,
                  allowDownload: allowDownload,
                  allowShare: allowShare,
                );
              } else if (m.content == '[View Restricted]' || (!m.allowView && !m.allowDownload && !m.allowShare)) {
                allowView = false;
                allowDownload = false;
                allowShare = false;
                _storageService.saveSenderMediaPermissions(
                  m.id,
                  allowView: false,
                  allowDownload: false,
                  allowShare: false,
                );
              } else {
                final cleanUrl = (m.mediaUrl != null && m.mediaUrl!.isNotEmpty) ? m.mediaUrl!.split('?').first : null;
                final saved = _storageService.getSenderMediaPermissions(m.id) ??
                    (m.mediaUrl != null ? _storageService.getSenderMediaPermissions(m.mediaUrl!) : null) ??
                    (cleanUrl != null ? _storageService.getSenderMediaPermissions(cleanUrl) : null);
                if (saved != null) {
                  allowView = saved['allowView'] ?? m.allowView;
                  allowDownload = saved['allowDownload'] ?? m.allowDownload;
                  allowShare = saved['allowShare'] ?? m.allowShare;
                } else {
                  allowView = m.allowView && existing.allowView;
                  allowDownload = existing.allowDownload && m.allowDownload;
                  allowShare = existing.allowShare && m.allowShare;
                }
              }
            }

            m = m.copyWith(
              userView: isMine ? 'send' : m.userView,
              isRead: keepRead,
              isDelivered: keepDelivered,
              readBy: mergedReadBy,
              deliveredTo: mergedDeliveredTo,
              allowShare: allowShare,
              allowDownload: allowDownload,
              allowView: allowView,
            );
          } else if (isMine) {
            m = _resolveSenderPermissions(m, currentState.myId);
          }
          freshMap[m.id] = m;
        }
      }

      // Preserve any messages already loaded or arrived via socket while API was in-flight
      for (final m in currentState.messages) {
        if (m.id.isNotEmpty && !freshMap.containsKey(m.id)) {
          if (m.id.startsWith('temp_')) {
            final hasConfirmed = freshMap.values.any((fresh) => ChatMessageCacheHelper.isDuplicateTempMessage(m, fresh));
            if (hasConfirmed) continue;
            final dt = _parseTimestamp(m.createdAt);
            if (DateTime.now().difference(dt).inMinutes > 5) continue;
          }
          freshMap[m.id] = m;
        }
      }

      messages = freshMap.values.toList()
        ..sort((a, b) {
          final dtA = _parseTimestamp(a.createdAt);
          final dtB = _parseTimestamp(b.createdAt);
          final cmp = dtA.compareTo(dtB);
          if (cmp != 0) return cmp;
          return a.id.compareTo(b.id);
        });

      if (currentState.disappearingTimer == null || currentState.disappearingTimer == 0) {
        messages = messages.map((m) => m.copyWith(expiry: 0)).toList();
      }

      List<MessageModel> pinnedMessages = currentState.pinnedMessages;
      try {
        pinnedMessages = await _chatRepository.getPinnedMessages(event.conversationId);
      } catch (_) {}

      final latestState = state;
      final emitTarget = (latestState is ChatLoaded) ? latestState : currentState;
      final finalMap = <String, MessageModel>{};
      for (final m in messages) {
        if (m.id.isNotEmpty) finalMap[m.id] = m;
      }
      if (latestState is ChatLoaded) {
        for (final m in latestState.messages) {
          if (m.id.isNotEmpty && !finalMap.containsKey(m.id)) {
            if (m.id.startsWith('temp_')) {
              final hasConfirmed = finalMap.values.any((fresh) => ChatMessageCacheHelper.isDuplicateTempMessage(m, fresh));
              if (hasConfirmed) continue;
              final dt = _parseTimestamp(m.createdAt);
              if (DateTime.now().difference(dt).inMinutes > 5) continue;
            }
            finalMap[m.id] = m;
          }
        }
      }
      var finalMessages = finalMap.values.toList()
        ..sort((a, b) {
          final dtA = _parseTimestamp(a.createdAt);
          final dtB = _parseTimestamp(b.createdAt);
          final cmp = dtA.compareTo(dtB);
          if (cmp != 0) return cmp;
          return a.id.compareTo(b.id);
        });

      finalMessages = _filterExpiredMessages(finalMessages, emitTarget.disappearingTimer);
      if (emitTarget.disappearingTimer == null || emitTarget.disappearingTimer == 0) {
        finalMessages = finalMessages.map((m) => m.copyWith(expiry: 0)).toList();
      }

      _saveToCache(event.conversationId, finalMessages);

      emit(emitTarget.copyWith(
        messages: finalMessages,
        pinnedMessages: pinnedMessages,
      ));
    } catch (e) {
      debugPrint('Error reloading chat messages: $e');
    }
  }

  Future<void> _onLoadMoreMessages(LoadMoreMessagesEvent event, Emitter<ChatState> emit) async {
    final currentState = state;
    if (currentState is! ChatLoaded || _hasReachedMax || _isFetchingMore) {
      return;
    }

    _isFetchingMore = true;

    try {
      final moreMessages = await _chatRepository.getMessages(
        event.conversationId,
        limit: 100,
        skip: _messagesSkip,
      );

      final localClearedAtStr = _storageService.getConversationClearedAt(event.conversationId);
      final DateTime? localClearedAt = localClearedAtStr != null ? DateTime.tryParse(localClearedAtStr) : null;

      final List<MessageModel> validMore;
      if (localClearedAt != null) {
        validMore = moreMessages.where((m) => _parseTimestamp(m.createdAt).isAfter(localClearedAt)).toList();
        if (validMore.length < moreMessages.length) {
          _hasReachedMax = true;
        }
      } else {
        validMore = moreMessages;
      }

      if (validMore.isEmpty) {
        _hasReachedMax = true;
        _isFetchingMore = false;
        return;
      }

      _messagesSkip += validMore.length;
      if (moreMessages.length < 100) {
        _hasReachedMax = true;
      }

      var filteredMore = _filterExpiredMessages(validMore);
      filteredMore = _applyPersistentViewOnceStates(filteredMore, currentState.messages);

      final messageMap = <String, MessageModel>{};
      for (final m in currentState.messages) {
        messageMap[m.id] = m;
      }
      for (final m in filteredMore) {
        if (m.id.isNotEmpty) {
          final isMine = _isSenderMessage(m, currentState.myId);
          final cached = messageMap[m.id];
          bool allowView = m.allowView;
          bool allowDownload = m.allowDownload;
          bool allowShare = m.allowShare;

          if (isMine) {
            final isFwdMsg = m.isForwarded || (m.forwardedFromMessageId != null && m.forwardedFromMessageId!.isNotEmpty);
            if (isFwdMsg) {
              allowView = m.allowView;
              allowDownload = m.allowDownload;
              allowShare = m.allowShare;
              _storageService.saveSenderMediaPermissions(
                m.id,
                allowView: allowView,
                allowDownload: allowDownload,
                allowShare: allowShare,
              );
            } else {
              final cleanUrl = (m.mediaUrl != null && m.mediaUrl!.isNotEmpty) ? m.mediaUrl!.split('?').first : null;
              final saved = _storageService.getSenderMediaPermissions(m.id) ??
                  (m.mediaUrl != null ? _storageService.getSenderMediaPermissions(m.mediaUrl!) : null) ??
                  (cleanUrl != null ? _storageService.getSenderMediaPermissions(cleanUrl) : null);
              if (saved != null) {
                allowView = saved['allowView'] ?? m.allowView;
                allowDownload = saved['allowDownload'] ?? m.allowDownload;
                allowShare = saved['allowShare'] ?? m.allowShare;
              } else if (cached != null) {
                allowView = m.allowView && cached.allowView;
                allowDownload = cached.allowDownload && m.allowDownload;
                allowShare = cached.allowShare && m.allowShare;
              }
            }
          } else if (cached != null) {
            if (cached.allowView && (cached.mediaUrl != null && cached.mediaUrl!.isNotEmpty)) {
              if (!m.allowView && m.content == '[View Restricted]' && cached.content != '[View Restricted]') {
                allowView = true;
              }
            }
          }

          if (cached != null) {
            final keepRead = m.isRead || cached.isRead || m.status == 'read' || cached.status == 'read';
            final keepDelivered = keepRead || m.isDelivered || cached.isDelivered || m.status == 'delivered' || cached.status == 'delivered';
            final hasAnyAccess = isMine || allowView || allowDownload || allowShare;
            final effectiveMediaUrl = _resolveBestMediaUrl(
              serverMsg: m,
              cachedMsg: cached,
              hasAnyAccess: hasAnyAccess,
            );
            final effectiveContent = (hasAnyAccess && m.content != '[View Restricted]')
                ? m.content
                : (m.content == '[View Restricted]' ? (hasAnyAccess ? '' : '[View Restricted]') : m.content);

            messageMap[m.id] = m.copyWith(
              userView: isMine ? 'send' : m.userView,
              isRead: keepRead,
              isDelivered: keepDelivered,
              content: effectiveContent,
              mediaUrl: effectiveMediaUrl,
              allowShare: allowShare,
              allowDownload: allowDownload,
              allowView: allowView,
            );
          } else {
            messageMap[m.id] = isMine
                ? _resolveSenderPermissions(m, currentState.myId)
                : m;
          }
        }
      }

      final updatedMessages = messageMap.values.toList()
        ..sort((a, b) {
          final dtA = _parseTimestamp(a.createdAt);
          final dtB = _parseTimestamp(b.createdAt);
          final cmp = dtA.compareTo(dtB);
          if (cmp != 0) return cmp;
          return a.id.compareTo(b.id);
        });

      emit(currentState.copyWith(messages: updatedMessages));
      _isFetchingMore = false;
      _saveToCache(event.conversationId, updatedMessages);
    } catch (e) {
      debugPrint('Error loading more messages: $e');
      _isFetchingMore = false;
    }
  }

  Future<void> _onSendMessage(SendMessageEvent event, Emitter<ChatState> emit) async {
    final currentState = state;
    if (currentState is ChatLoaded) {
      final String now = DateTime.now().toIso8601String();
      int? expiryTimestamp;
      if (currentState.disappearingTimer != null && currentState.disappearingTimer != 0) {
        final timer = currentState.disappearingTimer!;
        if (timer > 0) {
          expiryTimestamp = (DateTime.now().millisecondsSinceEpoch ~/ 1000) + timer;
        } else if (timer < 0) {
          final secondsFromMidnight = (-timer) - 1;
          final targetHour = secondsFromMidnight ~/ 3600;
          final targetMinute = (secondsFromMidnight % 3600) ~/ 60;
          final nowDt = DateTime.now();
          DateTime nextCutoff = DateTime(nowDt.year, nowDt.month, nowDt.day, targetHour, targetMinute);
          if (!nextCutoff.isAfter(nowDt)) {
            nextCutoff = nextCutoff.add(const Duration(days: 1));
          }
          expiryTimestamp = nextCutoff.millisecondsSinceEpoch ~/ 1000;
        }
      }

      final newMessage = MessageModel(
        id: event.messageId ?? 'temp_${DateTime.now().millisecondsSinceEpoch}',
        conversationId: event.conversationId,
        senderId: currentState.myId,
        userView: 'send',
        content: event.text,
        mediaUrl: event.attachmentPath,
        mediaType: event.type,
        latitude: event.latitude,
        longitude: event.longitude,
        address: event.address,
        locationTitle: event.title,
        isLive: event.isLive || event.type == 'live_location',
        isLiveActive: event.isLiveActive,
        liveDurationSeconds: event.liveDurationSeconds,
        liveExpiresAt: event.liveExpiresAt,
        liveComment: event.liveComment,
        isDeleted: false,
        createdAt: now,
        updatedAt: now,
        isReply: event.replyMessageId != null,
        replyMessageId: event.replyMessageId,
        replyMessageBody: event.replyMessageBody,
        attachmentBytes: event.attachmentBytes,
        attachmentName: event.attachmentName,
        isUploading: event.type != 'text' && event.type != 'location' && event.type != 'live_location' && event.type != 'contact',
        allowShare: event.allowShare,
        allowDownload: event.allowDownload,
        allowView: event.allowView,
        isViewOnce: event.isViewOnce,
        maxViews: event.maxViews,
        isViewOnceOpened: false,
        fileSize: event.fileSize,
        expiry: expiryTimestamp,
      );

      if (event.type != 'text' && event.type != 'system') {
        _storageService.saveSenderMediaPermissions(
          newMessage.id,
          allowView: event.allowView,
          allowDownload: event.allowDownload,
          allowShare: event.allowShare,
        );
        if (event.attachmentPath != null && event.attachmentPath!.isNotEmpty) {
          _storageService.saveSenderMediaPermissions(
            event.attachmentPath!,
            allowView: event.allowView,
            allowDownload: event.allowDownload,
            allowShare: event.allowShare,
          );
        }
      }

      final updatedMessages = _filterExpiredMessages(List<MessageModel>.from(currentState.messages)..add(newMessage));
      emit(currentState.copyWith(messages: updatedMessages));
      _saveToCache(event.conversationId, updatedMessages);
    }
  }

  void _onUpdateLiveLocation(UpdateLiveLocationEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      final updatedMessages = List<MessageModel>.from(currentState.messages);
      int idx = updatedMessages.indexWhere((m) => m.id == event.messageId);
      if (idx == -1) {
        idx = updatedMessages.lastIndexWhere((m) => m.isLive && m.isLiveActive);
      }
      if (idx != -1) {
        final existing = updatedMessages[idx];
        updatedMessages[idx] = existing.copyWith(
          latitude: event.latitude,
          longitude: event.longitude,
          address: event.address ?? existing.address,
        );
        emit(currentState.copyWith(messages: updatedMessages));
        _saveToCache(event.conversationId, updatedMessages);
      }
    }
  }

  void _onStopLiveLocation(StopLiveLocationEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      final updatedMessages = List<MessageModel>.from(currentState.messages);
      int idx = updatedMessages.indexWhere((m) => m.id == event.messageId);
      if (idx == -1) {
        idx = updatedMessages.lastIndexWhere((m) => m.isLive && m.isLiveActive);
      }
      if (idx != -1) {
        final existing = updatedMessages[idx];
        updatedMessages[idx] = existing.copyWith(
          isLiveActive: false,
        );
        emit(currentState.copyWith(messages: updatedMessages));
        _saveToCache(event.conversationId, updatedMessages);
      }
    }
  }

  void _onReceiveMessage(ReceiveMessageEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    debugPrint('DEBUG: _onReceiveMessage called. state is ${currentState.runtimeType}');
    if (currentState is ChatLoaded) {
      try {
        final rawMessage = MessageModel.fromJson(event.messageData);

        // Check if message is older than local cleared_at timestamp
        final localClearedAtStr = _storageService.getConversationClearedAt(_conversationId ?? '');
        if (localClearedAtStr != null) {
          final localClearedAt = DateTime.tryParse(localClearedAtStr);
          if (localClearedAt != null && !_parseTimestamp(rawMessage.createdAt).isAfter(localClearedAt)) {
            debugPrint('ChatBloc: Ignored incoming message older than conversation cleared_at');
            return;
          }
        }

        final newMessage = _applyPersistentViewOnceStates([rawMessage], currentState.messages).first;
        debugPrint('DEBUG: Decoded new message. ID=${newMessage.id}, sender=${newMessage.senderId}, myId=${currentState.myId}');
        
        // Determine if this is our own echoed message:
        // backend sends userView="send" for the sender's copy
        final userView = (event.messageData['userView'] ?? event.messageData['user_view'])?.toString().toLowerCase();
        final isMine = _isSenderMessage(newMessage, currentState.myId, userView);

        if (isMine) {
          debugPrint('DEBUG: Message is from me (userView=$userView), updating temp message with real ID');
          final updatedMessages = List<MessageModel>.from(currentState.messages);

          int index = updatedMessages.indexWhere((msg) =>
              msg.id.startsWith('temp_') &&
              (ChatMessageCacheHelper.isDuplicateTempMessage(msg, newMessage) ||
               (msg.content.isNotEmpty && msg.content == newMessage.content) ||
               (msg.mediaUrl != null && newMessage.mediaUrl != null && msg.mediaUrl == newMessage.mediaUrl) ||
               (msg.attachmentName != null && newMessage.attachmentName != null && msg.attachmentName == newMessage.attachmentName)));
          if (index == -1) {
            index = updatedMessages.indexWhere((msg) => msg.id.startsWith('temp_'));
          }

          final oldTemp = (index != -1) ? updatedMessages[index] : null;
          final cleanUrl = (newMessage.mediaUrl != null && newMessage.mediaUrl!.isNotEmpty)
              ? newMessage.mediaUrl!.split('?').first
              : null;
          final mediaId = SecureAttachmentService.findMediaId(newMessage.mediaUrl);

          final isFwdMsg = newMessage.isForwarded ||
              (newMessage.forwardedFromMessageId != null && newMessage.forwardedFromMessageId!.isNotEmpty);

          final savedPerms = (oldTemp != null ? _storageService.getSenderMediaPermissions(oldTemp.id) : null) ??
              _storageService.getSenderMediaPermissions(newMessage.id) ??
              (isFwdMsg
                  ? null
                  : ((mediaId != null ? _storageService.getSenderMediaPermissions(mediaId) : null) ??
                      (newMessage.mediaUrl != null ? _storageService.getSenderMediaPermissions(newMessage.mediaUrl!) : null) ??
                      (cleanUrl != null ? _storageService.getSenderMediaPermissions(cleanUrl) : null) ??
                      (oldTemp?.mediaUrl != null ? _storageService.getSenderMediaPermissions(oldTemp!.mediaUrl!) : null)));

          final allowView = savedPerms?['allowView'] ?? (oldTemp != null ? oldTemp.allowView : newMessage.allowView);
          final allowDownload = savedPerms?['allowDownload'] ?? (oldTemp != null ? oldTemp.allowDownload : newMessage.allowDownload);
          final allowShare = savedPerms?['allowShare'] ?? (oldTemp != null ? oldTemp.allowShare : newMessage.allowShare);

          if (savedPerms != null &&
              !newMessage.id.startsWith('temp_') &&
              (allowDownload != newMessage.allowDownload ||
                  allowShare != newMessage.allowShare ||
                  allowView != newMessage.allowView)) {
            Future.microtask(() async {
              try {
                await _chatRepository.updateMessageSecurity(
                  newMessage.id,
                  allowShare: allowShare,
                  allowDownload: allowDownload,
                  allowView: allowView,
                );
              } catch (_) {}
              _socketRepository.editMessage(
                messageId: newMessage.id,
                conversationId: newMessage.conversationId,
                security: {
                  'isLocked': false,
                  'accessUsers': [],
                  'allowShare': allowShare,
                  'allowDownload': allowDownload,
                  'allowView': allowView,
                },
              );
            });
          }

          if (!isFwdMsg) {
            try {
              _storageService.markMediaAsOwnedByMe(newMessage.id);
            } catch (_) {}
          }

          _storageService.saveSenderMediaPermissions(
            newMessage.id,
            allowView: allowView,
            allowDownload: allowDownload,
            allowShare: allowShare,
          );
          if (newMessage.mediaUrl != null && newMessage.mediaUrl!.isNotEmpty) {
            final resolvedMediaId = SecureAttachmentService.findMediaId(newMessage.mediaUrl);
            if (resolvedMediaId != null && resolvedMediaId.isNotEmpty) {
              SecureAttachmentService.cacheMediaMapping(
                key: newMessage.id,
                mediaId: resolvedMediaId,
              );
              if (!isFwdMsg) {
                _storageService.saveSenderMediaPermissions(
                  resolvedMediaId,
                  allowView: allowView,
                  allowDownload: allowDownload,
                  allowShare: allowShare,
                );
                try {
                  _storageService.markMediaAsOwnedByMe(resolvedMediaId);
                } catch (_) {}
              }
            }
            if (!isFwdMsg) {
              _storageService.saveSenderMediaPermissions(
                newMessage.mediaUrl!,
                allowView: allowView,
                allowDownload: allowDownload,
                allowShare: allowShare,
              );
              if (cleanUrl != null && cleanUrl.isNotEmpty) {
                _storageService.saveSenderMediaPermissions(
                  cleanUrl,
                  allowView: allowView,
                  allowDownload: allowDownload,
                  allowShare: allowShare,
                );
              }
            }
          }

          final confirmedMessage = newMessage.copyWith(
            userView: 'send',
            attachmentBytes: oldTemp?.attachmentBytes ?? newMessage.attachmentBytes,
            attachmentName: newMessage.attachmentName ?? oldTemp?.attachmentName,
            mediaUrl: (newMessage.mediaUrl != null && newMessage.mediaUrl!.isNotEmpty)
                ? newMessage.mediaUrl
                : oldTemp?.mediaUrl,
            mediaType: (newMessage.mediaType != null && newMessage.mediaType != 'text') ? newMessage.mediaType : oldTemp?.mediaType,
            messageType: (newMessage.messageType != 'text' ? newMessage.messageType : oldTemp?.messageType),
            allowView: allowView,
            allowDownload: allowDownload,
            allowShare: allowShare,
            isRead: (oldTemp != null && oldTemp.isRead) || newMessage.isRead,
            isDelivered: (oldTemp != null && oldTemp.isDelivered) || newMessage.isDelivered,
            readBy: (oldTemp != null && oldTemp.readBy.isNotEmpty) ? oldTemp.readBy : newMessage.readBy,
            deliveredTo: (oldTemp != null && oldTemp.deliveredTo.isNotEmpty) ? oldTemp.deliveredTo : newMessage.deliveredTo,
            isUploading: false,
          );

          final existingIndex = updatedMessages.indexWhere((msg) => msg.id == newMessage.id);
          if (existingIndex != -1) {
            final existing = updatedMessages[existingIndex];
            updatedMessages[existingIndex] = confirmedMessage.copyWith(
              reactions: newMessage.reactions.isNotEmpty ? newMessage.reactions : existing.reactions,
              isEdited: newMessage.isEdited || existing.isEdited,
              editedAt: newMessage.editedAt ?? existing.editedAt,
              isRead: confirmedMessage.isRead || existing.isRead,
              isDelivered: confirmedMessage.isDelivered || existing.isDelivered,
              readBy: confirmedMessage.readBy.isNotEmpty ? confirmedMessage.readBy : existing.readBy,
              deliveredTo: confirmedMessage.deliveredTo.isNotEmpty ? confirmedMessage.deliveredTo : existing.deliveredTo,
            );
            if (index != -1 && index != existingIndex) {
              updatedMessages.removeAt(index);
            }
          } else if (index != -1) {
            updatedMessages[index] = confirmedMessage;
          } else {
            updatedMessages.add(confirmedMessage);
          }

          // Ensure no duplicate IDs in list
          final seenIds = <String>{};
          updatedMessages.retainWhere((m) => seenIds.add(m.id));

          if (oldTemp != null && _conversationId != null) {
            ChatMessageCacheHelper.deleteMessage(_conversationId!, oldTemp.id);
          }

          final filtered = _filterExpiredMessages(updatedMessages);
          emit(currentState.copyWith(messages: filtered));
          _saveToCache(_conversationId!, filtered);
          return;
        }

        final existingIdx = currentState.messages.indexWhere((m) => m.id == newMessage.id);
        List<MessageModel> updatedMessages;
        if (existingIdx != -1) {
          updatedMessages = List<MessageModel>.from(currentState.messages);
          updatedMessages[existingIdx] = newMessage;
        } else {
          updatedMessages = List<MessageModel>.from(currentState.messages)..add(newMessage);
        }
        updatedMessages = _filterExpiredMessages(updatedMessages)
          ..sort((a, b) {
            final dtA = _parseTimestamp(a.createdAt);
            final dtB = _parseTimestamp(b.createdAt);
            final cmp = dtA.compareTo(dtB);
            if (cmp != 0) return cmp;
            return a.id.compareTo(b.id);
          });
        _currentIsTyping = false;
        
        // Send read receipt via socket ONLY if read receipts are enabled (or group chat)
        final myId = _storageService.getUserId() ?? '';
        final globalReadReceipts = getIt<StorageService>().getReadReceiptsEnabled();
        final effectiveReadReceipts = currentState.readReceiptsEnabled ?? globalReadReceipts;
        final isDirectChat = (_recipientId != null && _recipientId!.isNotEmpty) &&
            (currentState.groupName == null || currentState.groupName!.isEmpty);
        final canSendReadReceipt = !isDirectChat || effectiveReadReceipts;
        if (newMessage.senderId != myId && canSendReadReceipt) {
          _socketRepository.sendReadReceipt(newMessage.conversationId, newMessage.id);
        }

        if (getIt.isRegistered<ChatsBloc>()) {
          getIt<ChatsBloc>().add(MarkConversationAsRead(conversationId: newMessage.conversationId));
        }

        emit(currentState.copyWith(
          messages: updatedMessages,
          isRecipientTyping: false,
        ));
        _saveToCache(_conversationId!, updatedMessages);
        if (newMessage.mediaUrl != null && newMessage.mediaUrl!.isNotEmpty) {
          _syncNonOwnedMediaPermissions(myId);
        }
        _typingTimer?.cancel();
      } catch (e) {
        debugPrint('Error parsing incoming message: $e');
      }
    } else {
      debugPrint('DEBUG: Message received but state is not ChatLoaded. Current state: ${currentState.runtimeType}');
      _pendingIncomingMessages.add(event.messageData);
      if (_conversationId != null) {
        ChatMessageCacheHelper.appendRawMessage(_conversationId!, event.messageData);
      }
    }
  }

  Future<void> _onToggleMute(ToggleMuteEvent event, Emitter<ChatState> emit) async {
    final currentState = state;
    if (currentState is ChatLoaded && _conversationId != null) {
      _chatRepository.toggleMute(conversationId: _conversationId!, isMuted: event.isMuted);
      emit(currentState.copyWith(isMuted: event.isMuted));
      await _storageService.saveChatMuted(_conversationId!, event.isMuted);
      
      try {
        final box = await Hive.openBox('muted_chats_box');
        final List<dynamic> list = List.from(box.get('muted_list') ?? []);
        if (event.isMuted) {
          if (!list.contains(_conversationId)) {
            list.add(_conversationId);
          }
        } else {
          list.remove(_conversationId);
        }
        await box.put('muted_list', list);
      } catch (e) {
        debugPrint('Error saving muted status: $e');
      }
    }
  }

  void _onToggleFavorite(ToggleFavoriteEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded && _conversationId != null) {
      _chatRepository.toggleFavorite(conversationId: _conversationId!, isFavorite: event.isFavorite);
      emit(currentState.copyWith(isFavorite: event.isFavorite));
    }
  }

  void _onSetDisappearingTimer(SetDisappearingTimerEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded && _conversationId != null) {
      final convId = _conversationId!;
      final seconds = event.seconds;
      Hive.openBox('disappearing_timers_box').then((timerBox) {
        if (seconds == null || seconds == 0) {
          timerBox.delete(convId);
        } else {
          timerBox.put(convId, seconds);
        }
      }).catchError((_) {});

      _chatRepository.setDisappearingTimer(conversationId: convId, seconds: seconds);
      final effectiveTimer = _resolveEffectiveTimer(seconds);
      emit(currentState.copyWith(
        disappearingTimer: effectiveTimer,
        clearDisappearingTimer: effectiveTimer == null,
      ));
    }
  }

  void _onReceiveDisappearingTimerUpdated(ReceiveDisappearingTimerUpdatedEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      final seconds = event.seconds;
      if (_conversationId != null) {
        final convId = _conversationId!;
        Hive.openBox('disappearing_timers_box').then((timerBox) {
          if (seconds == null || seconds == 0) {
            timerBox.delete(convId);
          } else {
            timerBox.put(convId, seconds);
          }
        }).catchError((_) {});
      }

      final effectiveTimer = _resolveEffectiveTimer(seconds);
      emit(currentState.copyWith(
        disappearingTimer: effectiveTimer,
        clearDisappearingTimer: effectiveTimer == null,
      ));
    }
  }

  Future<void> _onUpdateGroupInfo(UpdateGroupInfoEvent event, Emitter<ChatState> emit) async {
    try {
      await _chatRepository.updateGroupInfo(
        groupId: event.groupId,
        name: event.name,
        description: event.description,
        iconUrl: event.iconUrl,
        onlyAdminsSendMessages: event.onlyAdminsSendMessages,
      );
      add(const ShowNotificationEvent(message: 'Group updated successfully'));
    } catch (e) {
      add(ShowNotificationEvent(message: 'Failed to update group: $e', isError: true));
    }
  }

  Future<void> _onAddGroupParticipants(AddGroupParticipantsEvent event, Emitter<ChatState> emit) async {
    try {
      await _chatRepository.addGroupParticipants(
        groupId: event.groupId,
        userIds: event.userIds,
      );
      add(const ShowNotificationEvent(message: 'Participants added'));
    } catch (e) {
      add(ShowNotificationEvent(message: 'Failed to add participants: $e', isError: true));
    }
  }

  Future<void> _onRemoveGroupParticipant(RemoveGroupParticipantEvent event, Emitter<ChatState> emit) async {
    try {
      await _chatRepository.removeGroupParticipant(
        groupId: event.groupId,
        userId: event.userId,
      );
      add(const ShowNotificationEvent(message: 'Participant removed'));
    } catch (e) {
      add(ShowNotificationEvent(message: 'Failed to remove participant: $e', isError: true));
    }
  }

  void _onToggleLock(ToggleLockEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      try {
        if (_conversationId != null) {
          getIt<StorageService>().saveChatLocked(_conversationId!, event.isLocked);
        }
      } catch (_) {}
      emit(currentState.copyWith(isLocked: event.isLocked));
    }
  }

  void _onUpdateUserStatus(UpdateUserStatusEvent event, Emitter<ChatState> emit) {
    _currentIsOnline = event.isOnline;
    final currentState = state;
    if (currentState is ChatLoaded) {
      if (currentState.isBlocked) {
        emit(currentState.copyWith(
          isRecipientOnline: false,
          lastSeen: null,
        ));
        return;
      }
      final myLastSeen = _storageService.getLastSeenEnabled();
      final canSeeStatus = myLastSeen && currentState.lastSeenEnabled;
      if (!canSeeStatus) {
        emit(currentState.copyWith(
          isRecipientOnline: false,
          lastSeen: null,
        ));
        return;
      }
      final cleanLastSeen = (event.lastSeen != null &&
              event.lastSeen!.trim().isNotEmpty &&
              event.lastSeen != 'null' &&
              event.lastSeen != '0')
          ? event.lastSeen
          : null;
      final effectiveLastSeen = event.isOnline
          ? currentState.lastSeen
          : (currentState.lastSeenEnabled ? cleanLastSeen : null);
      emit(currentState.copyWith(
        isRecipientOnline: _currentIsOnline,
        lastSeen: effectiveLastSeen,
      ));
    }
  }

  void _onUpdateTypingIndicator(UpdateTypingIndicatorEvent event, Emitter<ChatState> emit) {
    _currentIsTyping = event.isTyping;
    final currentState = state;
    if (currentState is ChatLoaded) {
      if (currentState.isBlocked) {
        emit(currentState.copyWith(isRecipientTyping: false));
        return;
      }
      final globalTyping = getIt<StorageService>().getTypingIndicatorsEnabled();
      final effectiveTyping = currentState.typingIndicatorsEnabled ?? globalTyping;
      if (!effectiveTyping) {
        emit(currentState.copyWith(isRecipientTyping: false));
        return;
      }
      if (event.isTyping) {
        emit(currentState.copyWith(isRecipientTyping: true));
        _typingTimer?.cancel();
        _typingTimer = Timer(const Duration(seconds: 4), () {
          add(UpdateTypingIndicatorEvent(conversationId: event.conversationId, isTyping: false));
        });
      } else {
        emit(currentState.copyWith(isRecipientTyping: false));
      }
    }
  }

  void _onMarkMessageRead(MarkMessageReadEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      final globalRead = getIt<StorageService>().getReadReceiptsEnabled();
      final effectiveRead = currentState.readReceiptsEnabled ?? globalRead;
      if (!effectiveRead) {
        return;
      }
      int targetIndex = currentState.messages.indexWhere((m) =>
          _isSameConversation(m.id, event.messageId) || m.id == event.messageId);
      if (targetIndex == -1 && event.messageId.isNotEmpty) {
        // If not found by server UUID (e.g. still an optimistic temp message), target the latest outgoing message
        targetIndex = currentState.messages.lastIndexWhere((m) =>
            _isSenderMessage(m, currentState.myId));
      }
      final msgs = currentState.messages;
      final updated = <MessageModel>[];
      for (int i = 0; i < msgs.length; i++) {
        final msg = msgs[i];
        final isTarget = (targetIndex != -1)
            ? (i <= targetIndex)
            : (event.messageId.isEmpty || _isSameConversation(msg.id, event.messageId) || msg.id == event.messageId);
        if (_isSenderMessage(msg, currentState.myId) && isTarget) {
          final newReadBy = List<String>.from(msg.readBy);
          final newDeliveredTo = List<String>.from(msg.deliveredTo);
          if (event.readerId != null && event.readerId!.isNotEmpty) {
            if (!newReadBy.contains(event.readerId!)) newReadBy.add(event.readerId!);
            if (!newDeliveredTo.contains(event.readerId!)) newDeliveredTo.add(event.readerId!);
          }
          updated.add(msg.copyWith(
            isRead: true,
            isDelivered: true,
            readBy: newReadBy,
            deliveredTo: newDeliveredTo,
          ));
        } else {
          updated.add(msg);
        }
      }
      debugPrint('DEBUG: MarkMessageReadEvent applied for messageId=${event.messageId}. TargetIndex=$targetIndex, read messages count=${updated.where((m) => m.isRead).length}');
      emit(currentState.copyWith(messages: updated));
      _saveToCache(event.conversationId, updated);
    }
  }

  void _onMarkMessageDelivered(MarkMessageDeliveredEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      int targetIndex = currentState.messages.indexWhere((m) =>
          _isSameConversation(m.id, event.messageId) || m.id == event.messageId);
      if (targetIndex == -1 && event.messageId.isNotEmpty) {
        targetIndex = currentState.messages.lastIndexWhere((m) =>
            _isSenderMessage(m, currentState.myId));
      }
      final msgs = currentState.messages;
      final updated = <MessageModel>[];
      for (int i = 0; i < msgs.length; i++) {
        final msg = msgs[i];
        final isTarget = (targetIndex != -1)
            ? (i <= targetIndex)
            : (event.messageId.isEmpty || _isSameConversation(msg.id, event.messageId) || msg.id == event.messageId);
        if (_isSenderMessage(msg, currentState.myId) && isTarget) {
          final newDeliveredTo = List<String>.from(msg.deliveredTo);
          if (event.recipientId != null && event.recipientId!.isNotEmpty) {
            if (!newDeliveredTo.contains(event.recipientId!)) newDeliveredTo.add(event.recipientId!);
          }
          updated.add(msg.copyWith(
            isDelivered: true,
            deliveredTo: newDeliveredTo,
          ));
        } else {
          updated.add(msg);
        }
      }
      debugPrint('DEBUG: MarkMessageDeliveredEvent applied for messageId=${event.messageId}. TargetIndex=$targetIndex, delivered count=${updated.where((m) => m.isDelivered).length}');
      emit(currentState.copyWith(messages: updated));
      _saveToCache(event.conversationId, updated);
    }
  }

  void _onDeleteMessages(DeleteMessagesEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      final updatedMessages = currentState.messages.map((msg) {
        if (event.messageIds.contains(msg.id)) {
          if (event.deleteType == 'me') {
            return msg.copyWith(isDeletedForMe: true);
          } else {
            return msg.copyWith(isDeleted: true, content: 'This message was deleted');
          }
        }
        return msg;
      }).toList();

      // 1. Emit real-time WebSocket deletes for immediate event propagation
      for (var id in event.messageIds) {
        _socketRepository.deleteMessage(
          conversationId: event.conversationId,
          messageId: id,
          deleteType: event.deleteType,
        );
      }

      // 2. Persist deletion in PostgreSQL via REST API (handles both batch and fallback)
      _chatRepository.deleteMessages(
        messageIds: event.messageIds,
        conversationId: event.conversationId,
        deleteType: event.deleteType,
      ).catchError((e) {
        debugPrint('Fallback delete API error: $e');
        return false;
      });

      // 3. Mark in persistent local Hive cache immediately
      ChatMessageCacheHelper.markMessagesDeleted(
        event.conversationId,
        event.messageIds,
        deleteType: event.deleteType,
      );

      final updatedPinned = currentState.pinnedMessages
          .where((m) => !event.messageIds.contains(m.id))
          .toList();

      emit(currentState.copyWith(
        messages: updatedMessages,
        pinnedMessages: updatedPinned,
      ));
      _saveToCache(event.conversationId, updatedMessages);
    }
  }

  void _onEditMessage(EditMessageEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      final now = DateTime.now().toIso8601String();
      final updatedMessages = currentState.messages.map((msg) {
        if (msg.id == event.messageId) {
          return msg.copyWith(content: event.newContent, isEdited: true, updatedAt: now);
        }
        return msg;
      }).toList();

      _socketRepository.editMessage(
        messageId: event.messageId,
        text: event.newContent,
      );

      emit(currentState.copyWith(messages: updatedMessages));
      _saveToCache(event.conversationId, updatedMessages);
    }
  }

  void _onPinMessage(PinMessageEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      if (event.isPinned) {
        if (currentState.pinnedMessages.length >= 5) {
          emit(currentState.copyWith(notificationMessage: 'Maximum 5 pinned messages allowed'));
          return;
        }
        _socketRepository.pinMessage(messageId: event.messageId);
        _chatRepository.pinMessage(event.messageId).catchError((e) {
          debugPrint('Error pinning message via API: $e');
        });
      } else {
        _socketRepository.unpinMessage(messageId: event.messageId);
        _chatRepository.unpinMessage(event.messageId).catchError((e) {
          debugPrint('Error unpinning message via API: $e');
        });
      }

      final updatedMessages = currentState.messages.map((msg) {
        if (msg.id == event.messageId) {
          return msg.copyWith(
            isPinned: event.isPinned,
            pinnedAt: event.isPinned ? (msg.pinnedAt ?? DateTime.now().millisecondsSinceEpoch ~/ 1000) : null,
          );
        }
        return msg;
      }).toList();

      final List<MessageModel> updatedPinned;
      if (event.isPinned) {
        final existingIndex = currentState.pinnedMessages.indexWhere((m) => m.id == event.messageId);
        if (existingIndex != -1) {
          updatedPinned = currentState.pinnedMessages;
        } else {
          final targetMsg = currentState.messages.where((m) => m.id == event.messageId).firstOrNull;
          if (targetMsg != null) {
            updatedPinned = List<MessageModel>.from(currentState.pinnedMessages)
              ..add(targetMsg.copyWith(
                isPinned: true,
                pinnedAt: DateTime.now().millisecondsSinceEpoch ~/ 1000,
              ));
          } else {
            updatedPinned = currentState.pinnedMessages;
          }
        }
      } else {
        updatedPinned = currentState.pinnedMessages.where((m) => m.id != event.messageId).toList();
      }

      emit(currentState.copyWith(
        messages: updatedMessages,
        pinnedMessages: updatedPinned,
      ));
      _saveToCache(event.conversationId, updatedMessages);
    }
  }

  void _onReceivePinMessage(ReceivePinMessageEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      final messageData = event.messageData['message'];
      if (messageData is Map) {
        final pinnedMsg = MessageModel.fromJson(Map<String, dynamic>.from(messageData));
        
        final updatedMessages = currentState.messages.map((msg) {
          if (msg.id == pinnedMsg.id) {
            return pinnedMsg;
          }
          return msg;
        }).toList();

        final updatedPinned = List<MessageModel>.from(currentState.pinnedMessages);
        final index = updatedPinned.indexWhere((m) => m.id == pinnedMsg.id);
        if (index != -1) {
          updatedPinned[index] = pinnedMsg;
        } else {
          updatedPinned.add(pinnedMsg);
        }
        // Sort by pinnedAt descending (latest first)
        updatedPinned.sort((a, b) => (b.pinnedAt ?? 0).compareTo(a.pinnedAt ?? 0));
        
        emit(currentState.copyWith(
          messages: updatedMessages,
          pinnedMessages: updatedPinned,
        ));
        _saveToCache(_conversationId!, updatedMessages);
      }
    }
  }

  void _onReceiveUnpinMessage(ReceiveUnpinMessageEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      final msgId = (event.messageData['message_id'] ?? event.messageData['messageId'])?.toString();
      if (msgId != null) {
        final updatedMessages = currentState.messages.map((msg) {
          if (msg.id == msgId) {
            return msg.copyWith(isPinned: false, pinnedAt: null);
          }
          return msg;
        }).toList();

        final updatedPinned = currentState.pinnedMessages.where((m) => m.id != msgId).toList();
        
        emit(currentState.copyWith(
          messages: updatedMessages,
          pinnedMessages: updatedPinned,
        ));
        _saveToCache(_conversationId!, updatedMessages);
      }
    }
  }

  void _onReceiveDeleteMessage(ReceiveDeleteMessageEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      final updatedMessages = currentState.messages.map((msg) {
        if (msg.id == event.messageId) {
          return msg.copyWith(isDeleted: true, content: 'This message was deleted');
        }
        return msg;
      }).toList();
      final updatedPinned = currentState.pinnedMessages
          .where((m) => m.id != event.messageId)
          .toList();
      emit(currentState.copyWith(
        messages: updatedMessages,
        pinnedMessages: updatedPinned,
      ));
      _saveToCache(event.conversationId, updatedMessages);
    }
  }

  void _onReceiveEditMessage(ReceiveEditMessageEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      final editedAtStr = event.updatedAt ?? DateTime.now().toIso8601String();
      final updatedMessages = currentState.messages.map((msg) {
        if (msg.id == event.messageId) {
          String? updatedMediaUrl = (event.newMediaUrl != null && event.newMediaUrl!.isNotEmpty)
              ? event.newMediaUrl
              : msg.mediaUrl;
          if (event.allowView == true && (updatedMediaUrl == null || updatedMediaUrl.isEmpty)) {
            updatedMediaUrl = SecureAttachmentService.findCachedLocalPath(msg.attachmentName) ??
                SecureAttachmentService.findCachedLocalPath(msg.id);
          }
          final nextShare = event.allowShare ?? msg.allowShare;
          final nextDownload = event.allowDownload ?? msg.allowDownload;
          final nextView = event.allowView ?? msg.allowView;
          try {
            _storageService.saveSenderMediaPermissions(
              msg.id,
              allowView: nextView,
              allowDownload: nextDownload,
              allowShare: nextShare,
            );
            final isOriginalMine = _isSenderMessage(msg, currentState.myId) &&
                !msg.isForwarded &&
                (msg.forwardedFromMessageId == null || msg.forwardedFromMessageId!.isEmpty);
            if (isOriginalMine && updatedMediaUrl != null && updatedMediaUrl.isNotEmpty) {
              final cleanUrl = updatedMediaUrl.split('?').first;
              _storageService.saveSenderMediaPermissions(
                cleanUrl,
                allowView: nextView,
                allowDownload: nextDownload,
                allowShare: nextShare,
              );
            }
          } catch (_) {}
          return msg.copyWith(
            content: (event.newContent != null && event.newContent!.isNotEmpty && event.newContent != '[View Restricted]')
                ? event.newContent
                : (msg.content == '[View Restricted]' ? '' : msg.content),
            mediaUrl: updatedMediaUrl,
            isEdited: true,
            updatedAt: editedAtStr,
            editedAt: event.editedAt,
            allowShare: nextShare,
            allowDownload: nextDownload,
            allowView: nextView,
          );
        }
        return msg;
      }).toList();
      emit(currentState.copyWith(messages: updatedMessages));
      _saveToCache(event.conversationId, updatedMessages);
    }
  }

  Future<void> _onChangeBackgroundColor(ChangeBackgroundColorEvent event, Emitter<ChatState> emit) async {
    final currentState = state;
    if (currentState is ChatLoaded) {
      try {
        final bgBox = await Hive.openBox('chat_backgrounds');
        await bgBox.put(event.conversationId, event.color.toARGB32());
      } catch (e) {
        debugPrint('Error saving background color: $e');
      }
      emit(currentState.copyWith(customBgColor: event.color));
    }
  }

  Future<void> _onUpdateMessageMediaUrl(
    UpdateMessageMediaUrlEvent event,
    Emitter<ChatState> emit,
  ) async {
    final currentState = state;
    if (currentState is! ChatLoaded) return;

    final resolvedMediaId = SecureAttachmentService.findMediaId(event.mediaUrl);
    if (event.mediaUrl.isNotEmpty) {
      SecureAttachmentService.cacheMediaMapping(
        key: event.mediaUrl,
        localPath: event.persistentLocalPath,
        mediaId: resolvedMediaId,
      );
    }
    if (event.messageId.isNotEmpty) {
      SecureAttachmentService.cacheMediaMapping(
        key: event.messageId,
        localPath: event.persistentLocalPath,
        mediaId: resolvedMediaId,
      );
    }

    final updated = currentState.messages.map((m) {
      if (m.id == event.messageId ||
          m.id == 'temp_${event.messageId}' ||
          'temp_${m.id}' == event.messageId) {
        final effectiveUrl = event.mediaUrl.isNotEmpty
            ? event.mediaUrl
            : ((event.persistentLocalPath != null &&
                    !kIsWeb &&
                    File(event.persistentLocalPath!).existsSync())
                ? event.persistentLocalPath!
                : m.mediaUrl ?? '');
        return m.copyWith(
          mediaUrl: effectiveUrl,
          attachmentName: (event.attachmentName != null && event.attachmentName!.isNotEmpty)
              ? event.attachmentName
              : m.attachmentName,
          mediaType: (event.mediaType != null && event.mediaType!.isNotEmpty)
              ? event.mediaType
              : m.mediaType,
          fileSize: (event.fileSize != null && event.fileSize! > 0)
              ? event.fileSize
              : m.fileSize,
          isUploading: false,
        );
      }
      return m;
    }).toList();

    emit(currentState.copyWith(messages: updated));
    ChatMessageCacheHelper.saveMessages(event.conversationId, updated);

    try {
      MessageModel? matched;
      for (final m in currentState.messages) {
        if (m.id == event.messageId ||
            m.id == 'temp_${event.messageId}' ||
            'temp_${m.id}' == event.messageId) {
          matched = m;
          break;
        }
      }
      final savedPerms = _storageService.getSenderMediaPermissions(event.messageId) ??
          (matched != null ? _storageService.getSenderMediaPermissions(matched.id) : null);
      final effView = savedPerms?['allowView'] ?? matched?.allowView ?? true;
      final effDown = savedPerms?['allowDownload'] ?? matched?.allowDownload ?? false;
      final effShare = savedPerms?['allowShare'] ?? matched?.allowShare ?? false;

      if (resolvedMediaId != null && resolvedMediaId.isNotEmpty) {
        _storageService.saveSenderMediaPermissions(
          resolvedMediaId,
          allowView: effView,
          allowDownload: effDown,
          allowShare: effShare,
        );
        _storageService.markMediaAsOwnedByMe(resolvedMediaId);
      }
      _storageService.saveSenderMediaPermissions(
        event.mediaUrl,
        allowView: effView,
        allowDownload: effDown,
        allowShare: effShare,
      );
      if (event.persistentLocalPath != null) {
        _storageService.saveSenderMediaPermissions(
          event.persistentLocalPath!,
          allowView: effView,
          allowDownload: effDown,
          allowShare: effShare,
        );
      }
      final cleanUrl = event.mediaUrl.split('?').first;
      _storageService.saveSenderMediaPermissions(
        cleanUrl,
        allowView: effView,
        allowDownload: effDown,
        allowShare: effShare,
      );
    } catch (_) {}
  }

  void _onUpdateAttachmentPermissions(UpdateAttachmentPermissionsEvent event, Emitter<ChatState> emit) {
    _storageService.saveSenderMediaPermissions(
      event.messageId,
      allowView: event.allowView,
      allowDownload: event.allowDownload,
      allowShare: event.allowShare,
    );
    final currentState = state;
    if (currentState is ChatLoaded) {
      final updatedMessages = currentState.messages.map((msg) {
        if (msg.id == event.messageId) {
          final isOriginalMine = _isSenderMessage(msg, currentState.myId) &&
              !msg.isForwarded &&
              (msg.forwardedFromMessageId == null || msg.forwardedFromMessageId!.isEmpty);
          if (isOriginalMine && msg.mediaUrl != null && msg.mediaUrl!.isNotEmpty) {
            _storageService.saveSenderMediaPermissions(
              msg.mediaUrl!,
              allowView: event.allowView,
              allowDownload: event.allowDownload,
              allowShare: event.allowShare,
            );
            final cleanUrl = msg.mediaUrl!.split('?').first;
            _storageService.saveSenderMediaPermissions(
              cleanUrl,
              allowView: event.allowView,
              allowDownload: event.allowDownload,
              allowShare: event.allowShare,
            );
          }
          return msg.copyWith(
            allowShare: event.allowShare,
            allowDownload: event.allowDownload,
            allowView: event.allowView,
          );
        }
        return msg;
      }).toList();
      emit(currentState.copyWith(messages: updatedMessages));
      _saveToCache(event.conversationId, updatedMessages);
    }
  }

  void _onReceiveMediaPermissionsUpdated(ReceiveMediaPermissionsUpdatedEvent event, Emitter<ChatState> emit) {
    String extractExactFilename(String? s) {
      if (s == null) return '';
      final trimmed = s.trim();
      if (trimmed.isEmpty) return '';
      final noQuery = trimmed.split('?').first;
      final name = noQuery.split('/').last.trim().toLowerCase();
      if (name.length < 5 || name == 'image' || name == 'file' || name == 'video') return '';
      return name;
    }

    final targetFile = extractExactFilename(event.fileKey);
    final targetName = extractExactFilename(event.fileName);

    bool checkMatch(String mediaKey, String attachmentName, String msgId, String fwdFromId) {
      if (event.mediaId.isNotEmpty) {
        if (msgId == event.mediaId || fwdFromId == event.mediaId) {
          return true;
        }
        if (mediaKey.isNotEmpty && mediaKey.contains(event.mediaId)) {
          return true;
        }
        // When mediaId is provided, do NOT match other messages simply by filename!
        return false;
      }

      if (event.fileKey != null && event.fileKey!.isNotEmpty && mediaKey.isNotEmpty) {
        if (mediaKey == event.fileKey || mediaKey.contains(event.fileKey!)) {
          return true;
        }
        final targetExact = event.fileKey!.split('?').first.trim();
        final msgExact = mediaKey.split('?').first.trim();
        if (targetExact.length >= 10 && msgExact.endsWith(targetExact)) {
          return true;
        }
      }

      final msgFile = extractExactFilename(mediaKey);
      final msgAtt = extractExactFilename(attachmentName);

      if (targetFile.isNotEmpty &&
          targetFile.length >= 8 &&
          !targetFile.startsWith('video') &&
          !targetFile.startsWith('image') &&
          !targetFile.startsWith('file') &&
          !targetFile.startsWith('audio') &&
          !targetFile.startsWith('recording')) {
        if (msgFile.isNotEmpty && msgFile == targetFile) return true;
        if (msgAtt.isNotEmpty && msgAtt == targetFile) return true;
      }

      if (targetName.isNotEmpty &&
          targetName.length >= 8 &&
          !targetName.startsWith('video') &&
          !targetName.startsWith('image') &&
          !targetName.startsWith('file') &&
          !targetName.startsWith('audio') &&
          !targetName.startsWith('recording')) {
        if (msgFile.isNotEmpty && msgFile == targetName) return true;
        if (msgAtt.isNotEmpty && msgAtt == targetName) return true;
      }

      return false;
    }

    final currentState = state;
    final myId = (currentState is ChatLoaded && currentState.myId.isNotEmpty)
        ? currentState.myId
        : (_storageService.getUserId() ?? '');
    if (currentState is ChatLoaded) {
      final updatedMessages = currentState.messages.map((msg) {
        final mediaKey = msg.mediaUrl ?? msg.content;
        final attachmentName = msg.attachmentName ?? '';
        final fwdFromId = msg.forwardedFromMessageId ?? '';

        if (checkMatch(mediaKey, attachmentName, msg.id, fwdFromId)) {
          final isMine = _isSenderMessage(msg, myId);
          final isBroadcastByMediaId = event.mediaId != msg.id;

          final rawView = event.allowView ?? (event.isRevoked ? false : msg.allowView);
          final rawDownload = event.allowDownload ?? (event.isRevoked ? false : msg.allowDownload);
          final rawShare = event.allowShare ?? (event.isRevoked ? false : msg.allowShare);

          // For a message I sent to someone else, a media-level permission event reflects MY upstream grant,
          // NOT what I granted to my recipient. Only cap (intersect) permissions; never upgrade false -> true!
          final updatedView = (isMine && isBroadcastByMediaId) ? (msg.allowView && rawView) : rawView;
          final effectiveDownload = (isMine && isBroadcastByMediaId) ? (msg.allowDownload && rawDownload) : rawDownload;
          final effectiveShare = (isMine && isBroadcastByMediaId) ? (msg.allowShare && rawShare) : rawShare;

          try {
            _storageService.saveSenderMediaPermissions(
              msg.id,
              allowView: updatedView,
              allowDownload: effectiveDownload,
              allowShare: effectiveShare,
            );
          } catch (_) {}

          final hasAnyAccess = updatedView || effectiveDownload || effectiveShare;
          final shouldClearRestricted = hasAnyAccess && msg.content == '[View Restricted]';
          String? newMediaUrl = msg.mediaUrl;
          if (hasAnyAccess && (newMediaUrl == null || newMediaUrl.isEmpty)) {
            if (event.fileKey != null && event.fileKey!.isNotEmpty) {
              if (event.fileKey!.startsWith('http')) {
                newMediaUrl = event.fileKey;
              } else {
                newMediaUrl = SecureAttachmentService.findCachedLocalPath(event.fileKey) ??
                    SecureAttachmentService.findCachedLocalPath(msg.attachmentName) ??
                    SecureAttachmentService.resolveFullUrl(event.fileKey!);
              }
            } else if (msg.attachmentName != null && msg.attachmentName!.isNotEmpty) {
              newMediaUrl = SecureAttachmentService.findCachedLocalPath(msg.attachmentName);
            }
          }

          return msg.copyWith(
            content: shouldClearRestricted ? '' : msg.content,
            mediaUrl: newMediaUrl,
            allowShare: effectiveShare,
            allowDownload: effectiveDownload,
            allowView: updatedView,
          );
        }
        return msg;
      }).toList();
      emit(currentState.copyWith(messages: updatedMessages));
      if (_conversationId != null) {
        _saveToCache(_conversationId!, updatedMessages);
      }
    }

    // Also update all OTHER cached conversations in Hive
    try {
      Future.microtask(() async {
        final box = await Hive.openBox('cached_messages');
        for (final key in box.keys) {
          final convKey = key.toString();
          if (convKey == _conversationId) continue;
          final List<dynamic>? cachedList = box.get(convKey);
          if (cachedList == null) continue;
          bool changed = false;
          final updatedList = cachedList.map((item) {
            if (item is! Map) return item;
            final map = Map<String, dynamic>.from(item);
            final mediaKey = (map['mediaUrl'] ?? map['content'] ?? map['fileKey'])?.toString() ?? '';
            final attName = (map['attachmentName'] ?? '')?.toString() ?? '';
            final msgId = (map['id'] ?? '')?.toString() ?? '';
            final fwdFromId = (map['forwardedFromMessageId'] ?? '')?.toString() ?? '';

            if (checkMatch(mediaKey, attName, msgId, fwdFromId)) {
              final senderId = (map['senderId'] ?? map['sender_id'] ?? '')?.toString() ?? '';
              final userView = (map['userView'] ?? map['user_view'] ?? '')?.toString().toLowerCase() ?? '';
              final isMine = userView == 'send' || (myId.isNotEmpty && senderId == myId);
              final isBroadcastByMediaId = event.mediaId != msgId;

              final oldView = map['allowView'] as bool? ?? true;
              final oldDownload = map['allowDownload'] as bool? ?? false;
              final oldShare = map['allowShare'] as bool? ?? false;
              final rawView = event.allowView ?? (event.isRevoked ? false : oldView);
              final rawDownload = event.allowDownload ?? (event.isRevoked ? false : oldDownload);
              final rawShare = event.allowShare ?? (event.isRevoked ? false : oldShare);

              final updatedView = (isMine && isBroadcastByMediaId) ? (oldView && rawView) : rawView;
              final effectiveShare = (isMine && isBroadcastByMediaId) ? (oldShare && rawShare) : rawShare;
              final effectiveDownload = (isMine && isBroadcastByMediaId) ? (oldDownload && rawDownload) : rawDownload;

              if (oldShare != effectiveShare || oldDownload != effectiveDownload || oldView != updatedView) {
                changed = true;
                map['allowView'] = updatedView;
                map['allowDownload'] = effectiveDownload;
                map['allowShare'] = effectiveShare;
              }
            }
            return map;
          }).toList();
          if (changed) {
            await box.put(convKey, updatedList);
          }
        }
      });
    } catch (e) {
      debugPrint('Error updating cached messages for other conversations: $e');
    }
  }

  void _onReceiveFileAction(ReceiveFileActionEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      final updatedMessages = currentState.messages.map((msg) {
        if (msg.id == event.messageId) {
          if (event.actionType == 'file_viewed' && msg.isViewOnce) {
            try {
              if (Hive.isBoxOpen('opened_view_once_messages')) {
                Hive.box('opened_view_once_messages').put(event.messageId, true);
              } else {
                Hive.openBox('opened_view_once_messages').then((box) {
                  box.put(event.messageId, true);
                });
              }
            } catch (_) {}
          }
          return msg.copyWith(
            isFileViewed: event.actionType == 'file_viewed' ? true : msg.isFileViewed,
            isFileDownloaded: event.actionType == 'file_downloaded' ? true : msg.isFileDownloaded,
            isFileShared: event.actionType == 'file_shared' ? true : msg.isFileShared,
            isViewOnceOpened: (event.actionType == 'file_viewed' && msg.isViewOnce) ? true : msg.isViewOnceOpened,
          );
        }
        return msg;
      }).toList();
      emit(currentState.copyWith(messages: updatedMessages));
      if (updatedMessages.isNotEmpty && _conversationId != null) {
        _saveToCache(_conversationId!, updatedMessages);
      }
    }
  }

  void _onMarkMessageFailed(MarkMessageFailedEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      final updatedMessages = currentState.messages.map((msg) {
        if (msg.id == event.messageId) {
          return msg.copyWith(isFailed: true, isUploading: false);
        }
        return msg;
      }).toList();
      emit(currentState.copyWith(messages: updatedMessages));
      _saveToCache(event.conversationId, updatedMessages);
    }
  }

  Future<void> _onReceiveCallLogUpdate(ReceiveCallLogUpdateEvent event, Emitter<ChatState> emit) async {
    final currentState = state;
    if (currentState is! ChatLoaded || _conversationId == null) return;

    final callMetaMap = event.callLogData['call_meta'] ?? event.callLogData['callMeta'];
    var msgId = (event.callLogData['message_id'] ?? event.callLogData['messageId'] ?? event.callLogData['id'])?.toString();
    if (msgId == null && callMetaMap is Map) {
      msgId = (callMetaMap['message_id'] ?? callMetaMap['messageId'])?.toString();
    }

    if (msgId != null && msgId.isNotEmpty && CallWebRtcBloc.suppressedCallMessageIds.contains(msgId)) {
      debugPrint('ChatBloc: Ignoring suppressed reinvite call log update for message $msgId');
      return;
    }

    final callMeta = callMetaMap is Map ? CallMeta.fromJson(Map<String, dynamic>.from(callMetaMap)) : null;

    final existingIndex = (msgId != null && msgId.isNotEmpty)
        ? currentState.messages.indexWhere((m) => m.id == msgId)
        : -1;
    List<MessageModel> updatedMessages;

    if (existingIndex != -1) {
      updatedMessages = currentState.messages.map((msg) {
        if (msg.id == msgId) {
          return msg.copyWith(
            callMeta: callMeta ?? msg.callMeta,
            mediaType: 'call',
            messageType: 'call',
          );
        }
        return msg;
      }).toList();
      final filteredMessages = _filterExpiredMessages(updatedMessages);
      emit(currentState.copyWith(messages: filteredMessages));
      _saveToCache(_conversationId!, filteredMessages);
    } else if (msgId != null && msgId.isNotEmpty && callMeta != null) {
      final senderId = (event.callLogData['sender_id'] ?? event.callLogData['senderId'] ?? event.callLogData['caller_id'] ?? event.callLogData['from'])?.toString() ?? currentState.myId;
      final newCallMsg = MessageModel(
        id: msgId,
        conversationId: _conversationId!,
        senderId: senderId,
        content: '',
        messageType: 'call',
        mediaType: 'call',
        callMeta: callMeta,
        isDeleted: false,
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
      );
      updatedMessages = [...currentState.messages, newCallMsg];
      final filteredMessages = _filterExpiredMessages(updatedMessages);
      emit(currentState.copyWith(messages: filteredMessages));
      _saveToCache(_conversationId!, filteredMessages);
    }

    // Always fetch latest messages in background to ensure all call log messages from server are accurately synchronized into the active chat
    try {
      final freshMsgs = await _chatRepository.getMessages(_conversationId!, limit: 20, skip: 0);
      if (freshMsgs.isNotEmpty && state is ChatLoaded) {
        final latestState = state as ChatLoaded;
        final Map<String, MessageModel> merged = {};
        for (final m in latestState.messages) {
          merged[m.id] = m;
        }
        for (final m in freshMsgs) {
          merged[m.id] = m;
        }
        final mergedList = merged.values.toList()
          ..sort((a, b) {
            final aDate = _parseTimestamp(a.createdAt);
            final bDate = _parseTimestamp(b.createdAt);
            return aDate.compareTo(bDate);
          });
        final finalFiltered = _filterExpiredMessages(mergedList);
        emit(latestState.copyWith(messages: finalFiltered));
        _saveToCache(_conversationId!, finalFiltered);
      }
    } catch (e) {
      debugPrint('ChatBloc: Error syncing fresh call log messages: $e');
    }
  }

  Future<void> _onClearChat(ClearChatEvent event, Emitter<ChatState> emit) async {
    final currentState = state;
    if (currentState is! ChatLoaded) return;

    final nowIso = DateTime.now().toUtc().toIso8601String();

    // 1. Instantly record cleared_at in StorageService
    await _storageService.saveConversationClearedAt(event.conversationId, nowIso);

    // 2. Instantly purge all cache in Hive across exact & normalized keys
    await ChatMessageCacheHelper.clearConversation(event.conversationId);

    _messagesSkip = 0;
    _hasReachedMax = true;

    // 3. Instantly emit empty message list on the UI!
    emit(currentState.copyWith(
      messages: [],
      pinnedMessages: [],
      notificationMessage: null,
    ));

    // 4. Instantly notify ChatsBloc so dashboard updates immediately
    if (getIt.isRegistered<ChatsBloc>()) {
      getIt<ChatsBloc>().add(ClearConversationMessages(conversationId: event.conversationId));
    }

    // 5. If this was initiated locally, call backend API in background
    if (!event.isRemote) {
      try {
        final serverClearedAt = await _chatRepository.clearChat(
          event.conversationId,
          clearType: event.clearType,
        );
        if (serverClearedAt != null && serverClearedAt.isNotEmpty) {
          await _storageService.saveConversationClearedAt(event.conversationId, serverClearedAt);
        }
      } catch (e) {
        debugPrint('Error clearing chat on server: $e');
      }
    }
  }

  Future<void> _onLoadThemes(LoadThemesEvent event, Emitter<ChatState> emit) async {
    final currentState = state;
    if (currentState is! ChatLoaded) return;
    try {
      final themes = await _chatRepository.getThemes();
      emit(currentState.copyWith(availableThemes: themes));
    } catch (e) {
      debugPrint('Error loading themes: $e');
    }
  }

  Future<void> _onUpdateTheme(UpdateThemeEvent event, Emitter<ChatState> emit) async {
    final currentState = state;
    if (currentState is! ChatLoaded || _conversationId == null) return;
    try {
      final wallpaperBox = await Hive.openBox('chat_wallpapers');
      final themeBox = await Hive.openBox('chat_themes');

      if (event.applyToAll) {
        if (event.customWallpaperUrl != null) {
          await wallpaperBox.put('default_wallpaper', event.customWallpaperUrl);
          await wallpaperBox.put(_conversationId!, event.customWallpaperUrl);
        } else if (event.clearWallpaper) {
          await wallpaperBox.delete('default_wallpaper');
          await wallpaperBox.delete(_conversationId!);
        }

        if (event.themeColor != null) {
          await themeBox.put('default_theme', event.themeColor!.toJson());
          await themeBox.put(_conversationId!, event.themeColor!.toJson());
        } else if (event.themeColorId == null) {
          await themeBox.delete('default_theme');
          await themeBox.delete(_conversationId!);
        }
      } else {
        if (event.customWallpaperUrl != null) {
          await wallpaperBox.put(_conversationId!, event.customWallpaperUrl);
        } else if (event.clearWallpaper) {
          await wallpaperBox.delete(_conversationId!);
        }

        if (event.themeColor != null) {
          await themeBox.put(_conversationId!, event.themeColor!.toJson());
        } else if (event.themeColorId == null) {
          await themeBox.delete(_conversationId!);
        }
      }

      emit(currentState.copyWith(
        themeColor: event.themeColor,
        clearThemeColor: event.themeColorId == null && event.themeColor == null,
        customWallpaperUrl: event.customWallpaperUrl,
        clearCustomWallpaperUrl: event.clearWallpaper || (event.themeColor != null && event.customWallpaperUrl == null),
      ));

      await _chatRepository.updateTheme(
        conversationId: _conversationId!,
        themeColorId: event.themeColorId,
        customWallpaperUrl: event.customWallpaperUrl,
        applyToAll: event.applyToAll,
      );
    } catch (e) {
      debugPrint('Error updating theme: $e');
      final errorMsg = e.toString();
      if (errorMsg.contains('403') || errorMsg.toLowerCase().contains('subscription')) {
        add(const ShowNotificationEvent(
          message: 'Subscription required to customize chat wallpapers & themes.',
          isError: true,
        ));
      } else {
        add(const ShowNotificationEvent(message: 'Failed to update theme', isError: true));
      }
    }
  }

  Future<void> _onResetTheme(ResetThemeEvent event, Emitter<ChatState> emit) async {
    final currentState = state;
    if (currentState is! ChatLoaded || _conversationId == null) return;
    try {
      final wallpaperBox = await Hive.openBox('chat_wallpapers');
      final themeBox = await Hive.openBox('chat_themes');

      if (event.resetAll) {
        await wallpaperBox.clear();
        await themeBox.clear();
      } else {
        await wallpaperBox.delete(_conversationId!);
        await themeBox.delete(_conversationId!);
      }

      emit(currentState.copyWith(
        clearThemeColor: true,
        clearCustomWallpaperUrl: true,
      ));

      await _chatRepository.resetTheme(
        conversationId: _conversationId!,
        resetAll: event.resetAll,
      );
      add(const ShowNotificationEvent(message: 'Theme reset to default', isError: false));
    } catch (e) {
      debugPrint('Error resetting theme: $e');
      add(const ShowNotificationEvent(message: 'Failed to reset theme', isError: true));
    }
  }

  void _saveToCache(String conversationId, List<MessageModel> messages) {
    ChatMessageCacheHelper.saveMessages(conversationId, messages);
  }

  Future<void> _onUpdateMessageSecurity(
    UpdateMessageSecurityEvent event,
    Emitter<ChatState> emit,
  ) async {
    final currentState = state;
    if (currentState is! ChatLoaded) return;
    try {
      await _chatRepository.updateMessageSecurity(
        event.messageId,
        allowShare: event.allowShare,
        allowDownload: event.allowDownload,
        isLocked: event.isLocked,
      );
      // Update the local message model so the UI reflects the change immediately.
      final updatedMessages = currentState.messages.map((msg) {
        if (msg.id == event.messageId) {
          return msg.copyWith(
            allowShare: event.allowShare,
            allowDownload: event.allowDownload,
          );
        }
        return msg;
      }).toList();
      emit(currentState.copyWith(messages: updatedMessages));
      if (_conversationId != null) _saveToCache(_conversationId!, updatedMessages);

      _socketRepository.editMessage(
        messageId: event.messageId,
        security: {
          'isLocked': event.isLocked,
          'allowDownload': event.allowDownload,
          'allowShare': event.allowShare,
          'allowView': true,
        },
      );
      add(ShowNotificationEvent(
        message: event.allowShare ? 'Sharing re-enabled' : 'Sharing disabled for this file',
      ));
    } catch (e) {
      debugPrint('Error updating message security: $e');
      add(ShowNotificationEvent(message: 'Failed to update share settings', isError: true));
    }
  }

  Future<void> _onFetchMessageShares(
    FetchMessageSharesEvent event,
    Emitter<ChatState> emit,
  ) async {
    final currentState = state;
    if (currentState is! ChatLoaded) return;
    try {
      final sharesData = await _chatRepository.getMessageShares(event.messageId);
      emit(currentState.copyWith(
        sharesData: sharesData,
        sharesMessageId: event.messageId,
      ));
    } catch (e) {
      debugPrint('Error fetching message shares: $e');
      add(ShowNotificationEvent(message: 'Failed to load share info', isError: true));
    }
  }

  Future<void> _onReceiveGroupUpdated(
    ReceiveGroupUpdatedEvent event,
    Emitter<ChatState> emit,
  ) async {
    final currentState = state;
    if (currentState is! ChatLoaded) return;
    final data = event.data;
    final newName = (data['group_name'] ?? data['groupName'])?.toString();
    final newPictureUrl = (data['group_picture_url'] ?? data['groupPictureUrl'] ?? data['group_image_url'] ?? data['groupImageUrl'])?.toString();
    final onlyAdmins = data['only_admins_send_messages'] ?? data['onlyAdminsSendMessages'];
    final bool? onlyAdminsBool = onlyAdmins is bool ? onlyAdmins : null;
    emit(currentState.copyWith(
      groupName: newName ?? currentState.groupName,
      groupPictureUrl: newPictureUrl ?? currentState.groupPictureUrl,
      onlyAdminsSendMessages: onlyAdminsBool ?? currentState.onlyAdminsSendMessages,
    ));
    if (newName != null) {
      add(ShowNotificationEvent(message: 'Group name updated to "$newName"'));
    } else if (newPictureUrl != null) {
      add(ShowNotificationEvent(message: 'Group image was updated'));
    }
  }

  Future<void> _onReceiveGroupAdminUpdated(
    ReceiveGroupAdminUpdatedEvent event,
    Emitter<ChatState> emit,
  ) async {
    final data = event.data;
    final isAdmin = data['is_admin'] ?? data['isAdmin'];
    final label = isAdmin == true ? 'A participant is now an admin' : 'A participant is no longer an admin';
    add(ShowNotificationEvent(message: label));
  }

  Future<void> _onPromoteGroupAdmin(
    PromoteGroupAdminEvent event,
    Emitter<ChatState> emit,
  ) async {
    try {
      await _chatRepository.promoteGroupAdmin(groupId: event.groupId, userId: event.userId);
      add(ShowNotificationEvent(message: 'Participant promoted to admin'));
    } catch (e) {
      debugPrint('Error promoting group admin: $e');
      add(ShowNotificationEvent(message: 'Failed to promote admin: $e', isError: true));
    }
  }

  Future<void> _onDemoteGroupAdmin(
    DemoteGroupAdminEvent event,
    Emitter<ChatState> emit,
  ) async {
    try {
      await _chatRepository.demoteGroupAdmin(groupId: event.groupId, userId: event.userId);
      add(ShowNotificationEvent(message: 'Admin rights removed'));
    } catch (e) {
      debugPrint('Error demoting group admin: $e');
      add(ShowNotificationEvent(message: 'Failed to remove admin rights: $e', isError: true));
    }
  }

  Future<void> _onScheduleMessage(
    ScheduleMessageEvent event,
    Emitter<ChatState> emit,
  ) async {
    final currentState = state;
    if (currentState is ChatLoaded) {
      try {
        await _chatRepository.scheduleMessage(event.requestData);
        // We do not add the message to the local list yet, it will be delivered by the server when the schedule time hits
      } catch (e) {
        debugPrint('Error scheduling message: $e');
        add(ShowNotificationEvent(message: 'Failed to schedule message: $e', isError: true));
      }
    }
  }

  void _onReceiveScreenPermissionRequest(
    ReceiveScreenPermissionRequestEvent event,
    Emitter<ChatState> emit,
  ) {
    if (state is ChatLoaded) {
      final currentState = state as ChatLoaded;
      final model = ScreenPermissionModel.fromJson(event.requestData);
      final myId = _storageService.getUserId() ?? '';
      final isMe = myId.isNotEmpty && model.senderId == myId;
      final permLabel = model.permissionType == 'screen_record' ? 'screen record' : 'screenshot';
      final details = model.isScreenshot
          ? '${model.allowedCount ?? 1} screenshot${(model.allowedCount ?? 1) > 1 ? 's' : ''}'
          : '${model.durationSeconds ?? 30}s recording';
      final contentText = isMe
          ? '📷 You requested $permLabel permission ($details)'
          : '📷 ${model.senderName ?? 'Contact'} requested $permLabel permission ($details)';

      final systemMsg = MessageModel(
        id: 'perm_req_${model.id}',
        conversationId: model.conversationId,
        senderId: model.senderId,
        content: contentText,
        messageType: 'system',
        isDeleted: false,
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
      );

      final List<MessageModel> updatedMessages = List.from(currentState.messages);
      if (!updatedMessages.any((m) => m.id == 'perm_req_${model.id}')) {
        updatedMessages.add(systemMsg);
      }

      emit(currentState.copyWith(
        messages: updatedMessages,
        incomingScreenPermissionRequest: isMe ? null : model,
        clearIncomingScreenPermissionRequest: isMe,
      ));
      if (_conversationId != null) {
        _saveToCache(_conversationId!, updatedMessages);
      }
    }
  }

  void _onDismissIncomingScreenPermissionRequest(
    DismissIncomingScreenPermissionRequestEvent event,
    Emitter<ChatState> emit,
  ) {
    if (state is ChatLoaded) {
      final currentState = state as ChatLoaded;
      emit(currentState.copyWith(clearIncomingScreenPermissionRequest: true));
    }
  }

  Future<void> _onRespondScreenPermission(
    RespondScreenPermissionEvent event,
    Emitter<ChatState> emit,
  ) async {
    if (state is ChatLoaded) {
      final currentState = state as ChatLoaded;
      try {
        final updated = await _chatRepository.respondToScreenPermission(
          requestId: event.requestId,
          action: event.action,
        );
        final isAccepted = event.action == 'accept';
        final permText = updated.isScreenshot
            ? '${updated.allowedCount ?? 1} screenshot(s)'
            : '${updated.durationSeconds ?? 30}s recording';
        final contentText = isAccepted
            ? '✅ You granted $permText permission to ${updated.senderName ?? 'Contact'}'
            : '❌ You rejected $permText permission request';

        final systemMsg = MessageModel(
          id: 'perm_my_resp_${updated.id}',
          conversationId: updated.conversationId,
          senderId: updated.receiverId,
          content: contentText,
          messageType: 'system',
          isDeleted: false,
          createdAt: DateTime.now().toIso8601String(),
          updatedAt: DateTime.now().toIso8601String(),
        );

        final List<MessageModel> updatedMessages = List.from(currentState.messages);
        if (!updatedMessages.any((m) => m.id == 'perm_my_resp_${updated.id}')) {
          updatedMessages.add(systemMsg);
        }

        try {
          getIt<InAppNotificationService>().markScreenPermissionHandled(event.requestId);
        } catch (_) {}

        emit(currentState.copyWith(
          messages: updatedMessages,
          clearIncomingScreenPermissionRequest: true,
          notificationMessage: isAccepted
              ? 'Permission granted to ${updated.senderName ?? 'Contact'}'
              : 'Permission request rejected',
        ));
        if (_conversationId != null) {
          _saveToCache(_conversationId!, updatedMessages);
        }
      } catch (e) {
        debugPrint('Error responding to screen permission: $e');
        try {
          getIt<InAppNotificationService>().markScreenPermissionHandled(event.requestId);
        } catch (_) {}
        emit(currentState.copyWith(
          clearIncomingScreenPermissionRequest: true,
        ));
      }
    }
  }

  void _onReceiveScreenPermissionResponse(
    ReceiveScreenPermissionResponseEvent event,
    Emitter<ChatState> emit,
  ) {
    if (state is ChatLoaded) {
      final currentState = state as ChatLoaded;
      final model = ScreenPermissionModel.fromJson(event.requestData);
      try {
        getIt<InAppNotificationService>().markScreenPermissionHandled(model.id);
      } catch (_) {}
      final isAccepted = event.action.toLowerCase() == 'accept' || model.status == 'accepted';
      final receiverName = model.receiverName ?? 'Contact';
      final permText = model.isScreenshot
          ? '${model.allowedCount ?? 1} screenshot(s)'
          : '${model.durationSeconds ?? 30}s recording';
      final contentText = isAccepted
          ? '✅ $receiverName granted $permText permission'
          : '❌ $receiverName rejected $permText permission request';

      final systemMsg = MessageModel(
        id: 'perm_resp_${model.id}',
        conversationId: model.conversationId,
        senderId: model.receiverId,
        content: contentText,
        messageType: 'system',
        isDeleted: false,
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
      );

      final List<MessageModel> updatedMessages = List.from(currentState.messages);
      if (!updatedMessages.any((m) => m.id == 'perm_resp_${model.id}')) {
        updatedMessages.add(systemMsg);
      }

      if (isAccepted) {
        final currentList = List<ScreenPermissionModel>.from(currentState.activeScreenPermissions);
        final index = currentList.indexWhere((p) => p.id == model.id);
        if (index >= 0) {
          currentList[index] = model;
        } else {
          currentList.add(model);
        }
        final validList = currentList
            .where((p) =>
                !p.isCompleted &&
                !p.isRejected &&
                !p.isRevoked &&
                !p.isExpired &&
                ((p.isScreenshot && (p.remainingCount ?? p.allowedCount ?? 1) > 0) ||
                    (p.isScreenRecord && (p.expiresAt == null || p.computedRemainingSeconds > 0))))
            .toList();


        emit(currentState.copyWith(
          messages: updatedMessages,
          activeScreenPermissions: validList,
          clearIncomingScreenPermissionRequest: true,
          notificationMessage: '$receiverName accepted your request for $permText!',
        ));
      } else {
        final currentList = List<ScreenPermissionModel>.from(currentState.activeScreenPermissions)
          ..removeWhere((p) => p.id == model.id);
        emit(currentState.copyWith(
          messages: updatedMessages,
          activeScreenPermissions: currentList,
          clearActiveScreenPermissions: currentList.isEmpty,
          clearIncomingScreenPermissionRequest: true,
          notificationMessage: '$receiverName rejected your request for $permText.',
        ));
      }
      if (_conversationId != null) {
        _saveToCache(_conversationId!, updatedMessages);
      }
    }
  }

  void _onUpdateActiveScreenPermission(
    UpdateActiveScreenPermissionEvent event,
    Emitter<ChatState> emit,
  ) {
    if (state is ChatLoaded) {
      final currentState = state as ChatLoaded;
      if (event.permissionData == null) {
        emit(currentState.copyWith(clearActiveScreenPermissions: true));
      } else {
        final model = ScreenPermissionModel.fromJson(event.permissionData!);
        final currentList = List<ScreenPermissionModel>.from(currentState.activeScreenPermissions);
        final index = currentList.indexWhere((p) => p.id == model.id);
        if (index >= 0) {
          currentList[index] = model;
        } else {
          currentList.add(model);
        }
        emit(currentState.copyWith(activeScreenPermissions: currentList));
      }
    }
  }

  Future<void> _onConsumeScreenPermission(
    ConsumeScreenPermissionEvent event,
    Emitter<ChatState> emit,
  ) async {
    if (state is ChatLoaded) {
      final currentState = state as ChatLoaded;
      final currentList = List<ScreenPermissionModel>.from(currentState.activeScreenPermissions);

      // Optimistically update or clear active permission immediately
      final targetIdx = currentList.indexWhere((p) => p.id == event.requestId);
      if (targetIdx >= 0) {
        final target = currentList[targetIdx];
        final remaining = (target.remainingCount ?? target.allowedCount ?? 1) - 1;
        if (remaining <= 0) {
          currentList.removeAt(targetIdx);
        } else {
          currentList[targetIdx] = target.copyWith(remainingCount: remaining);
        }
        emit(currentState.copyWith(
          activeScreenPermissions: currentList,
          clearActiveScreenPermissions: currentList.isEmpty,
        ));
      }

      try {
        final updated = await _chatRepository.consumeScreenPermission(event.requestId);
        if (state is ChatLoaded) {
          final s = state as ChatLoaded;
          final updatedList = List<ScreenPermissionModel>.from(s.activeScreenPermissions);
          final idx = updatedList.indexWhere((p) => p.id == updated.id);
          if (updated.status == 'completed' || (updated.remainingCount != null && updated.remainingCount! <= 0)) {
            if (idx >= 0) updatedList.removeAt(idx);
          } else {
            if (idx >= 0) {
              updatedList[idx] = updated;
            } else {
              updatedList.add(updated);
            }
          }
          emit(s.copyWith(
            activeScreenPermissions: updatedList,
            clearActiveScreenPermissions: updatedList.isEmpty,
          ));
        }
      } catch (e) {
        debugPrint('Error consuming screen permission: $e');
      }
    }
  }

  Future<void> _onUpdateChatPrivacy(
    UpdateChatPrivacyEvent event,
    Emitter<ChatState> emit,
  ) async {
    if (state is ChatLoaded) {
      final currentState = state as ChatLoaded;
      try {
        final updatedReadReceipts = event.clearReadReceipts
            ? null
            : (event.readReceiptsEnabled ?? currentState.readReceiptsEnabled);
        final updatedTypingIndicators = event.clearTypingIndicators
            ? null
            : (event.typingIndicatorsEnabled ?? currentState.typingIndicatorsEnabled);

        await _chatRepository.updateChatPrivacySettings(
          conversationId: event.conversationId,
          readReceiptsEnabled: updatedReadReceipts,
          typingIndicatorsEnabled: updatedTypingIndicators,
        );
        emit(currentState.copyWith(
          readReceiptsEnabled: updatedReadReceipts,
          clearReadReceiptsEnabled: event.clearReadReceipts,
          typingIndicatorsEnabled: updatedTypingIndicators,
          clearTypingIndicatorsEnabled: event.clearTypingIndicators,
        ));
      } catch (e) {
        emit(currentState.copyWith(
          notificationMessage: 'Failed to update privacy settings: $e',
        ));
      }
    }
  }

  Future<void> _onToggleMessageReaction(ToggleMessageReactionEvent event, Emitter<ChatState> emit) async {
    final currentState = state;
    if (currentState is ChatLoaded) {
      final myId = currentState.myId;
      final updatedMessages = currentState.messages.map((msg) {
        if (msg.id == event.messageId) {
          final existing = List<MessageReaction>.from(msg.reactions);
          final existingIdx = existing.indexWhere((r) => r.userId == myId);
          if (existingIdx != -1) {
            if (existing[existingIdx].emoji == event.emoji) {
              // Tapping the same emoji removes/toggles it off
              existing.removeAt(existingIdx);
            } else {
              // Replace with new reaction emoji
              existing[existingIdx] = MessageReaction(
                emoji: event.emoji,
                userId: myId,
                userName: 'You',
                createdAt: DateTime.now().toIso8601String(),
              );
            }
          } else {
            // Add new reaction
            existing.add(MessageReaction(
              emoji: event.emoji,
              userId: myId,
              userName: 'You',
              createdAt: DateTime.now().toIso8601String(),
            ));
          }
          return msg.copyWith(reactions: existing);
        }
        return msg;
      }).toList();

      emit(currentState.copyWith(messages: updatedMessages));
      _saveToCache(event.conversationId, updatedMessages);

      // Send via socket
      _socketRepository.sendReaction(
        conversationId: event.conversationId,
        messageId: event.messageId,
        emoji: event.emoji,
      );

      // Persist via REST
      try {
        await _chatRepository.reactToMessage(
          conversationId: event.conversationId,
          messageId: event.messageId,
          emoji: event.emoji,
        );
      } catch (e) {
        debugPrint('Failed to persist reaction via REST: $e');
      }
    }
  }

  void _onReceiveMessageReaction(ReceiveMessageReactionEvent event, Emitter<ChatState> emit) {
    final currentState = state;
    if (currentState is ChatLoaded) {
      final effectiveUserId = event.userId.isNotEmpty ? event.userId : (_recipientId ?? 'other_user');
      final updatedMessages = currentState.messages.map((msg) {
        if (msg.id == event.messageId) {
          final existing = List<MessageReaction>.from(msg.reactions);
          final existingIdx = existing.indexWhere((r) =>
              (effectiveUserId.isNotEmpty && r.userId.isNotEmpty && r.userId == effectiveUserId) ||
              (r.userId.isEmpty && r.emoji == event.emoji) ||
              (r.userId == effectiveUserId));

          if (event.emoji.isEmpty) {
            if (existingIdx != -1) {
              existing.removeAt(existingIdx);
            }
          } else {
            if (existingIdx != -1) {
              existing[existingIdx] = MessageReaction(
                emoji: event.emoji,
                userId: effectiveUserId,
                userName: event.userName ?? existing[existingIdx].userName,
                createdAt: DateTime.now().toIso8601String(),
              );
            } else {
              existing.add(MessageReaction(
                emoji: event.emoji,
                userId: effectiveUserId,
                userName: event.userName,
                createdAt: DateTime.now().toIso8601String(),
              ));
            }
          }
          return msg.copyWith(reactions: existing);
        }
        return msg;
      }).toList();

      emit(currentState.copyWith(messages: updatedMessages));
      _saveToCache(event.conversationId, updatedMessages);
    }
  }

  @override
  Future<void> close() {
    _socketSubscription?.cancel();
    _typingTimer?.cancel();
    _expiryTimer?.cancel();
    return super.close();
  }
}
