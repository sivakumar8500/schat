import 'dart:async';
import 'package:flutter/material.dart';
import 'package:injectable/injectable.dart';
import 'package:schat/core/storage/storage_service.dart';
import 'package:schat/core/storage/chat_message_cache_helper.dart';
import 'package:schat/features/chat_screen/src/domain/models/screen_permission_model.dart';
import 'package:schat/features/chat_screen/src/domain/repositories/chat_repository.dart';
import 'package:schat/features/chat_screen/src/presentation/widgets/incoming_screen_permission_bottom_sheet.dart';
import 'package:schat/features/chat_socket_screen/src/domain/chat_socket_repository.dart';
import 'package:schat/injection.dart';
import 'package:schat/main.dart';
import 'package:schat/utils/common_notifications.dart';
import 'package:schat/core/notifications/push_notification_service.dart';

@lazySingleton
class InAppNotificationService {
  final ChatSocketRepository _socketRepository;
  final StorageService _storageService;
  StreamSubscription? _socketSubscription;

  String? _activeConversationId;
  String? _activeRecipientId;

  final Set<String> _shownScreenPermissionRequestIds = {};
  bool _isShowingScreenPermissionSheet = false;

  InAppNotificationService(
    this._socketRepository,
    this._storageService,
  );

  String? get activeConversationId => _activeConversationId;
  String? get activeRecipientId => _activeRecipientId;

  void setActiveChat({String? conversationId, String? recipientId}) {
    _activeConversationId = (conversationId != null && conversationId.trim().isNotEmpty)
        ? conversationId.trim()
        : _activeConversationId;
    _activeRecipientId = (recipientId != null && recipientId.trim().isNotEmpty)
        ? recipientId.trim()
        : _activeRecipientId;
    debugPrint('InAppNotificationService: Active chat set to conv: $_activeConversationId, recipient: $_activeRecipientId');
  }

  void setActiveConversationId(String? conversationId) {
    if (conversationId != null && conversationId.trim().isNotEmpty) {
      _activeConversationId = conversationId.trim();
    }
    debugPrint('InAppNotificationService: Active conversation set to: $_activeConversationId');
  }

  void clearActiveChat() {
    _activeConversationId = null;
    _activeRecipientId = null;
    debugPrint('InAppNotificationService: Active chat cleared');
  }

  bool isChatActive({String? conversationId, String? senderId}) {
    final conv = conversationId?.trim();
    final sender = senderId?.trim();

    if (conv != null &&
        conv.isNotEmpty &&
        _activeConversationId != null &&
        _activeConversationId!.isNotEmpty &&
        conv.toLowerCase() == _activeConversationId!.toLowerCase()) {
      return true;
    }

    if (sender != null &&
        sender.isNotEmpty &&
        _activeRecipientId != null &&
        _activeRecipientId!.isNotEmpty &&
        sender.toLowerCase() == _activeRecipientId!.toLowerCase()) {
      return true;
    }

    return false;
  }

  void initialize() {
    _socketSubscription?.cancel();
    _socketSubscription = _socketRepository.onMessage.listen(_handleSocketMessage);
    debugPrint('InAppNotificationService: Initialized socket listener for in-app message notifications & screen permissions');
  }

  void markScreenPermissionHandled(String requestId) {
    _shownScreenPermissionRequestIds.add(requestId);
  }

  void _handleSocketMessage(dynamic data) {
    if (data is! Map) return;

    final type = data['type']?.toString();

    // Handle screen permission response/respond (mark handled)
    if (type == 'screen_permission_response' || type == 'screen_permission_respond') {
      final reqMap = data['request'] ?? data['data'] ?? data;
      if (reqMap is Map) {
        final id = (reqMap['id'] ?? reqMap['_id'] ?? reqMap['requestId'] ?? reqMap['request_id'])?.toString();
        if (id != null && id.isNotEmpty) {
          _shownScreenPermissionRequestIds.add(id);
        }
      }
      return;
    }

    // Handle screen permission request popup
    if (type == 'screen_permission_request') {
      final reqMap = data['request'] ?? data['data'] ?? data;
      if (reqMap is Map) {
        try {
          final model = ScreenPermissionModel.fromJson(Map<String, dynamic>.from(reqMap));
          final myId = (_storageService.getUserId() ?? '').trim();
          // Never show incoming permission request popup to the requester themselves
          if (myId.isNotEmpty && model.senderId.trim() == myId) {
            return;
          }
          // If active in chat, chat page banner handles it inside the conversation
          if (isChatActive(conversationId: model.conversationId, senderId: model.senderId)) {
            debugPrint('InAppNotificationService: Suppressing popup because user is in conversation ${model.conversationId}');
            return;
          }
          if (model.isPending && (myId.isEmpty || model.receiverId.trim() == myId || model.senderId.trim() != myId)) {
            showIncomingScreenPermissionBottomSheet(model);
          }
        } catch (e) {
          debugPrint('InAppNotificationService: Error parsing screen permission request: $e');
        }
      }
      return;
    }

    // Handle in_app_notification event dispatched directly by backend for online users
    if (type == 'in_app_notification') {
      final notifData = data['data'] is Map ? Map<String, dynamic>.from(data['data']) : <String, dynamic>{};
      final convId = (data['conversation_id'] ?? notifData['conversationId'] ?? notifData['conversation_id'])?.toString().trim();
      final senderId = (data['sender_id'] ?? notifData['senderId'] ?? notifData['sender_id'])?.toString().trim();
      final myId = (_storageService.getUserId() ?? '').trim();

      if (senderId == null || senderId.isEmpty || (myId.isNotEmpty && senderId == myId)) return;
      if (isChatActive(conversationId: convId, senderId: senderId)) return;
      if (!_storageService.getNotificationsEnabled()) return;
      if (convId != null && _storageService.isChatMuted(convId)) return;

      final title = (data['title'] ?? notifData['title'] ?? notifData['sender_name'] ?? 'New message').toString();
      final body = (data['body'] ?? notifData['body'] ?? notifData['content'] ?? 'New message received').toString();
      final profilePic = (notifData['profile_picture_url'] ?? notifData['avatar'])?.toString();
      final isGroup = notifData['is_group'] == true || notifData['is_group'] == 'true' || notifData['isGroup'] == true || notifData['isGroup'] == 'true';
      final isLocked = notifData['is_locked'] == true || notifData['is_locked'] == 'true' || notifData['isLocked'] == true || notifData['isLocked'] == 'true' || (convId != null && _storageService.isChatLocked(convId));
      final isHidden = notifData['is_hidden'] == true || notifData['is_hidden'] == 'true' || notifData['isHidden'] == true || notifData['isHidden'] == 'true' || (convId != null && _storageService.isChatHidden(convId));
      final maskContent = isLocked || isHidden;

      final context = navigatorKey.currentContext;
      if (context != null) {
        InAppNotificationBannerManager.show(
          context: context,
          senderName: maskContent ? 'New message for schat user' : title,
          messageText: maskContent ? 'New message' : body,
          profilePictureUrl: maskContent ? null : profilePic,
          onTap: () {
            if (convId != null && convId.isNotEmpty) {
              if (isLocked) {
                getIt<PushNotificationService>().promptUnlockAndNavigate(
                  convId,
                  title,
                  senderId,
                  isGroup: isGroup,
                  profilePic: profilePic,
                );
              } else {
                getIt<PushNotificationService>().navigateToConversation(
                  convId,
                  title,
                  senderId,
                  isGroup: isGroup,
                  profilePic: profilePic,
                );
              }
            }
          },
        );
      }
      return;
    }

    if (type != 'new_message' && type != 'message') return;

    final message = data['message'] ?? (data.containsKey('id') ? data : null);
    if (message is! Map) return;

    final convId = (message['conversationId'] ??
            message['conversation_id'] ??
            data['conversation_id'] ??
            data['conversationId'])
        ?.toString()
        .trim();

    if (convId != null && convId.isNotEmpty) {
      ChatMessageCacheHelper.appendRawMessage(convId, Map<String, dynamic>.from(message));
    }

    final senderId = (message['senderId'] ??
            message['sender_id'] ??
            message['sender'] ??
            data['sender_id'] ??
            data['senderId'])
        ?.toString()
        .trim();

    final myId = (_storageService.getUserId() ?? '').trim();

    // Ignore monitored/transferred messages from triggering popup notifications
    if (data['is_monitored'] == true || data['isMonitored'] == true) return;

    // Ignore if sent by current user
    if (senderId == null || senderId.isEmpty || (myId.isNotEmpty && senderId == myId)) return;

    // For 1-on-1 conversations, ensure receiverId matches current user
    final receiverId = (message['receiverId'] ??
            message['receiver_id'] ??
            data['receiver_id'] ??
            data['receiverId'])
        ?.toString()
        .trim();
    if (receiverId != null && receiverId.isNotEmpty && myId.isNotEmpty && receiverId != myId) {
      debugPrint('InAppNotificationService: Suppressing message not intended for current user (me: $myId, intended: $receiverId)');
      return;
    }

    // Suppress notification if user disabled notifications at app level
    if (!_storageService.getNotificationsEnabled()) {
      debugPrint('InAppNotificationService: Suppressing in-app notification because account notifications are disabled');
      return;
    }

    // Suppress notification if this individual chat is muted
    if (convId != null && _storageService.isChatMuted(convId)) {
      debugPrint('InAppNotificationService: Suppressing in-app notification because chat $convId is muted');
      return;
    }

    // CRITICAL: Suppress in-app notification if user is currently chatting with this person / in this conversation
    if (isChatActive(conversationId: convId, senderId: senderId)) {
      debugPrint('InAppNotificationService: Suppressing in-app notification because user is actively in chat with $senderId / conv $convId');
      return;
    }

    final title = (message['sender_name'] ?? message['senderName'] ?? message['title'] ?? data['sender_name'] ?? 'New Message').toString();
    final bodyContent = message['content'];
    String body = 'New message received';
    if (bodyContent is Map && bodyContent['text'] != null) {
      body = bodyContent['text'].toString();
    } else if (bodyContent is String && bodyContent.isNotEmpty) {
      body = bodyContent;
    } else if (message['text'] != null) {
      body = message['text'].toString();
    } else if (message['message_type'] != null) {
      body = 'Sent a ${message['message_type']}';
    }

    final isLocked = convId != null && _storageService.isChatLocked(convId);
    final isHidden = convId != null && _storageService.isChatHidden(convId);
    final maskContent = isLocked || isHidden;
    final context = navigatorKey.currentContext;
    if (context != null) {
      InAppNotificationBannerManager.show(
        context: context,
        senderName: maskContent ? 'New message for schat user' : title,
        messageText: maskContent ? 'New message' : body,
        profilePictureUrl: maskContent ? null : (message['sender_profile_pic'] ?? message['avatar'])?.toString(),
        onTap: () {
          if (convId != null && convId.isNotEmpty) {
            if (isLocked) {
              getIt<PushNotificationService>().promptUnlockAndNavigate(
                convId,
                title,
                senderId,
                isGroup: message['is_group'] == true,
              );
            } else {
              getIt<PushNotificationService>().navigateToConversation(
                convId,
                title,
                senderId,
                isGroup: message['is_group'] == true,
              );
            }
          }
        },
      );
    }
  }

  void showIncomingScreenPermissionBottomSheet(ScreenPermissionModel request) {
    if (!request.isPending || _shownScreenPermissionRequestIds.contains(request.id) || _isShowingScreenPermissionSheet) {
      return;
    }

    final myId = (_storageService.getUserId() ?? '').trim();
    if (myId.isNotEmpty && request.senderId.trim() == myId) {
      return;
    }

    final context = navigatorKey.currentContext;
    if (context == null || !context.mounted) {
      // Retry in next frame if context not ready yet
      WidgetsBinding.instance.addPostFrameCallback((_) {
        showIncomingScreenPermissionBottomSheet(request);
      });
      return;
    }

    _shownScreenPermissionRequestIds.add(request.id);
    _isShowingScreenPermissionSheet = true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => IncomingScreenPermissionBottomSheet(
        request: request,
        onResponded: (updated) {},
      ),
    ).whenComplete(() {
      _isShowingScreenPermissionSheet = false;
    });
  }

  Future<void> checkPendingScreenPermissions() async {
    try {
      final token = _storageService.getAccessToken();
      if (token == null || token.isEmpty) return;

      final repo = getIt<ChatRepository>();
      final pendingList = await repo.getPendingScreenPermissions();
      final myId = (_storageService.getUserId() ?? '').trim();

      for (final req in pendingList) {
        if (req.isPending && !_shownScreenPermissionRequestIds.contains(req.id)) {
          if (req.receiverId == myId || (myId.isNotEmpty && req.senderId != myId)) {
            showIncomingScreenPermissionBottomSheet(req);
            break; // Show one at a time
          }
        }
      }
    } catch (e) {
      debugPrint('InAppNotificationService: Error checking pending screen permissions: $e');
    }
  }

  void dispose() {
    _socketSubscription?.cancel();
  }
}
