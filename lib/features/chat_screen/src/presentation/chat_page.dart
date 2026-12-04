import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:record/record.dart';
import 'package:hive/hive.dart';
import 'package:schat/core/storage/storage_service.dart';
import 'package:schat/core/storage/chat_message_cache_helper.dart';
import 'package:schat/core/security/screen_protection_service.dart';
import 'package:schat/core/security/recording_permission_service.dart';
import 'package:schat/core/security/secure_attachment_service.dart';

import 'package:schat/injection.dart';
import 'package:schat/features/dashboard_screen/src/domain/repositories/dashboard_repository.dart';
import 'package:schat/features/profile_screen/src/domain/models/user_model.dart';
import 'package:schat/features/profile_screen/src/domain/repositories/profile_repository.dart';
import 'package:schat/features/chat_socket_screen/src/domain/chat_socket_repository.dart';
import 'package:schat/core/notifications/in_app_notification_service.dart';
import 'package:schat/core/notifications/push_notification_service.dart';
import 'package:schat/utils/common_fontstyles.dart';
import 'package:schat/utils/common_fonts.dart';
import 'package:schat/utils/common_strings.dart';
import 'package:schat/utils/common_spaces.dart';
import 'package:schat/utils/common_colors.dart';
import 'package:schat/utils/common_icons.dart';
import 'package:schat/utils/common_notifications.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:schat/main.dart' show routeObserver, navigatorKey;
import 'package:video_player/video_player.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:fast_contacts/fast_contacts.dart';
import 'package:schat/features/dashboard_screen/src/domain/repositories/contacts_repository.dart';
import 'package:schat/features/dashboard_screen/src/domain/models/chat_model.dart';
import 'package:schat/features/dashboard_screen/src/presentation/bloc/contacts_bloc.dart';
import 'package:schat/features/dashboard_screen/src/presentation/bloc/contacts_event.dart';
import 'package:schat/features/dashboard_screen/src/presentation/bloc/contacts_state.dart';
import 'package:schat/features/dashboard_screen/src/presentation/bloc/chats_bloc.dart';
import 'package:schat/features/dashboard_screen/src/presentation/bloc/chats_event.dart';
import 'package:schat/features/dashboard_screen/src/presentation/bloc/chats_state.dart';
import 'package:schat/features/dashboard_screen/src/domain/models/last_message_model.dart';
import 'package:schat/features/dashboard_screen/src/presentation/widgets/create_group_bottom_sheet.dart';
import 'widgets/message_bubble.dart';
import 'widgets/in_app_viewer.dart';
import 'widgets/media_protection_bottom_sheet.dart';
import 'package:schat/common/widgets/upgrade_plan_bottom_sheet.dart';
import 'widgets/schedule_message_bottom_sheet.dart';
import 'widgets/location_share_bottom_sheet.dart';
import 'package:schat/core/services/live_location_service.dart';
import 'package:schat/features/chat_screen/src/domain/models/screen_permission_model.dart';
import 'package:uuid/uuid.dart';
import 'package:permission_handler/permission_handler.dart';
import 'widgets/request_screen_permission_bottom_sheet.dart';
import 'widgets/chat_lock_bottom_sheet.dart';
import 'package:collection/collection.dart';
import 'contact_profile_page.dart';
import 'full_screen_image_page.dart';
import 'group_info_page.dart';
import 'shared_media_page.dart';
import 'attachment_preview_page.dart';
import 'package:schat/common/widgets/common_loading_overlay.dart';
import 'package:schat/utils/permission_helper.dart';
import '../../../call_screen/call_screen.dart';
import 'widgets/chat_theme_bottom_sheet.dart';
import 'widgets/camera_media_picker_bottom_sheet.dart';
import 'package:schat/utils/common_endpoints.dart';
import '../domain/models/message_model.dart';
import '../domain/models/chat_media_model.dart';
import '../domain/models/theme_color_model.dart';
import 'package:schat/features/chat_screen/src/presentation/bloc/chat_bloc.dart';
import 'package:schat/features/chat_screen/src/presentation/bloc/chat_event.dart';
import 'package:schat/features/chat_screen/src/presentation/bloc/chat_state.dart';
import 'package:schat/features/chat_socket_screen/src/presentation/bloc/chat_socket_bloc.dart';
import 'package:schat/features/chat_socket_screen/src/presentation/bloc/chat_socket_event.dart';
import 'package:schat/features/chat_screen/src/domain/repositories/chat_repository.dart';

class ChatPage extends StatefulWidget {
  final String conversationId;
  final String contactName;
  final Color contactColor;
  final bool isOnline;
  final String? profilePictureUrl;
  final String recipientId;
  final bool isGroup;
  final ThemeColorModel? initialThemeColor;
  final String? initialCustomWallpaperUrl;
  final String? initialSharedText;
  final String? initialSharedFilePath;
  final String? initialSharedFileName;
  final String? initialSharedFileType;
  final int? initialDisappearingTimer;
  final bool isReadOnly;
  final bool isBlocked;
  final bool isBlockedByMe;
  final bool isBlockedByOther;
  final bool? initialReadReceiptsEnabled;
  final bool? initialTypingIndicatorsEnabled;
  final bool initialIsLocked;
  final String? initialLastSeen;
  final bool initialLastSeenEnabled;

  const ChatPage({
    super.key,
    required this.conversationId,
    required this.contactName,
    required this.contactColor,
    required this.isOnline,
    required this.recipientId,
    this.isGroup = false,
    this.profilePictureUrl,
    this.initialThemeColor,
    this.initialCustomWallpaperUrl,
    this.initialSharedText,
    this.initialSharedFilePath,
    this.initialSharedFileName,
    this.initialSharedFileType,
    this.initialDisappearingTimer,
    this.isReadOnly = false,
    this.isBlocked = false,
    this.isBlockedByMe = false,
    this.isBlockedByOther = false,
    this.initialReadReceiptsEnabled,
    this.initialTypingIndicatorsEnabled,
    this.initialIsLocked = false,
    this.initialLastSeen,
    this.initialLastSeenEnabled = true,
    this.initialTargetMessageId,
    this.initialSearchQuery,
    this.targetUserId,
  });

  final String? initialTargetMessageId;
  final String? initialSearchQuery;
  final String? targetUserId;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage>
    with WidgetsBindingObserver, RouteAware {
  final TextEditingController _messageController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isTyping = false;
  bool _showAttachmentGrid = false;
  bool _isSearching = false;
  String _searchQuery = '';
  bool _isSearchingApi = false;
  List<MessageModel> _apiSearchResults = [];
  Timer? _searchDebounceTimer;
  final FocusNode _inputFocusNode = FocusNode();
  bool _isReloadingChats = false;
  bool _isDeleting = false;

  late ChatBloc _chatBloc;
  Timer? _typingIndicatorTimer;
  Timer? _lastSeenRefreshTimer;
  late CallWebRtcBloc _callWebRtcBloc;
  StreamSubscription? _callSocketSubscription;
  StreamSubscription? _screenshotSubscription;
  StreamSubscription? _screenRecordSubscription;
  Timer? _screenRecordTimer;
  Timer? _screenRecordCountdownTimer;
  Timer? _screenRecordPrepTimer;
  bool _isScreenRecordingActive = false;
  bool _isScreenRecordingPaused = false;
  bool _isSystemRecordingStarted = false;
  int _screenRecordRemainingSeconds = 0;
  String? _activeScreenRecordPermissionId;
  int? _lastRecordingSessionStartMs;
  bool _isSavingScreenRecording = false;
  Timer? _screenshotAutoExpireTimer;
  String? _activeScreenshotPermissionId;
  int? _localRemainingScreenshots;
  int? _localTotalAllowedScreenshots;
  final GlobalKey _chatRepaintKey = GlobalKey();
  bool _isTakingScreenshot = false;
  bool _hideBannerForCapture = false;
  String? _resolvedRecipientId;
  String? _peerSubscriptionType;
  bool _peerPlanResolved = false;

  bool get _canDirectCaptureWithoutPermission {
    if (_effectiveIsGroup || widget.isReadOnly || !_peerPlanResolved) {
      return false;
    }
    final hasMyPaidPlan =
        getIt.isRegistered<StorageService>() &&
        getIt<StorageService>().isVipOrBusinessPlan();
    if (!hasMyPaidPlan) return false;
    final peerPlan = _peerSubscriptionType?.toLowerCase().trim() ?? '';
    return peerPlan == 'free' ||
        peerPlan == 'standard free' ||
        peerPlan == 'none';
  }

  void _applyPeerPlanScreenProtection(String? subscriptionType) {
    _peerSubscriptionType = subscriptionType;
    _peerPlanResolved = true;
    if (_canDirectCaptureWithoutPermission) {
      getIt<ScreenProtectionService>().disableProtection();
    } else if (!_isScreenRecordingActive && !_isTakingScreenshot) {
      getIt<ScreenProtectionService>().enableProtection();
    }
    if (mounted) {
      setState(() {});
    }
  }

  String get _effectiveRecipientId {
    if (widget.recipientId.isNotEmpty) return widget.recipientId;
    if (_resolvedRecipientId != null && _resolvedRecipientId!.isNotEmpty) {
      return _resolvedRecipientId!;
    }
    return '';
  }

  String? _highlightedMessageId;
  Timer? _highlightTimer;
  bool _hasScrolledToInitialTarget = false;

  final Set<String> _selectedMessageIds = {};
  MessageModel? _replyingToMessage;

  bool _isMessageFromMe(MessageModel msg, String myId) {
    if (widget.isReadOnly) {
      if (msg.userView == 'send') return true;
      if (msg.userView == 'receive' || msg.userView == 'view') return false;
      if (widget.targetUserId != null && widget.targetUserId!.isNotEmpty) {
        return msg.senderId == widget.targetUserId;
      }
      if (widget.recipientId.isNotEmpty) {
        return msg.senderId != widget.recipientId;
      }
    }
    if (msg.userView == 'send') return true;
    if (msg.userView == 'receive') return false;
    return msg.senderId == myId;
  }

  MessageModel _resolveEffectivePermissions(MessageModel msg) {
    try {
      if (!getIt.isRegistered<StorageService>()) return msg;
      final storage = getIt<StorageService>();
      final cleanUrl = msg.mediaUrl != null
          ? msg.mediaUrl!.split('?').first
          : null;
      final isFwd =
          msg.isForwarded ||
          (msg.forwardedFromMessageId != null &&
              msg.forwardedFromMessageId!.isNotEmpty);
      final saved =
          storage.getSenderMediaPermissions(msg.id) ??
          (isFwd
              ? null
              : ((msg.mediaUrl != null
                        ? storage.getSenderMediaPermissions(msg.mediaUrl!)
                        : null) ??
                    (cleanUrl != null
                        ? storage.getSenderMediaPermissions(cleanUrl)
                        : null)));
      if (saved != null) {
        final v = saved['allowView'] ?? msg.allowView;
        final d = saved['allowDownload'] ?? msg.allowDownload;
        final s = saved['allowShare'] ?? msg.allowShare;
        return msg.copyWith(allowView: v, allowDownload: d, allowShare: s);
      }
    } catch (_) {}
    return msg;
  }

  MessageModel? _editingMessage;

  String? _selectedAttachmentPath;
  String? _selectedAttachmentName;
  String?
  _selectedAttachmentType; // 'image', 'video', 'audio', 'file', 'location', 'contact'
  Uint8List? _selectedAttachmentBytes;
  int _selectedAttachmentSize = 0;
  bool _attachmentAllowShare = false;
  bool _attachmentAllowDownload = false;
  bool _attachmentAllowView = true;
  bool _attachmentIsViewOnce = false;
  int _attachmentViewCount = 1;
  Offset? _tapPosition;
  MessageModel? _reactionMenuMessage;
  Offset? _reactionMenuPosition;
  final GlobalKey _chatBodyKey = GlobalKey();

  // Voice recording state
  final AudioRecorder _audioRecorder = AudioRecorder();
  bool _isRecording = false;
  int _recordDurationSeconds = 0;
  Timer? _recordingTimer;

  // Recorded voice preview state
  Uint8List? _recordedBytes;
  String? _recordedPath;
  String? _recordedName;
  int _recordedDurationSecs = 0;

  // Preview playback state
  final AudioPlayer _previewPlayer = AudioPlayer();
  bool _isPlayingPreview = false;
  int _previewPositionSecs = 0;
  Timer? _previewPositionTimer;

  bool _isAdmin = false;
  bool _onlyAdminsSendMessages = false;
  Map<String, String> _groupParticipantNames = {};
  Map<String, String?> _groupParticipantProfilePics = {};
  List<UserModel> _groupParticipants = [];
  bool _showMentionSuggestions = false;
  String _mentionQuery = '';
  bool _showUnknownContactBanner = false;
  bool _isChatAccepted = true;

  bool get _isChatUnaccepted =>
      !widget.isGroup &&
      !widget.isReadOnly &&
      (_showUnknownContactBanner || !_isChatAccepted);

  late String _effectiveContactName;
  late String? _effectiveProfilePic;
  late bool _effectiveIsGroup;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _effectiveContactName = widget.contactName;
    _effectiveProfilePic = widget.profilePictureUrl;
    _effectiveIsGroup = widget.isGroup;
    _attachmentAllowShare = widget.isGroup;
    _attachmentAllowDownload = widget.isGroup;
    _attachmentAllowView = true;
    _resolveConversationDetails();

    debugPrint(
      'DEBUG: ChatPage Initializing for conv: ${widget.conversationId}, recipient: ${widget.recipientId}, initialOnline: ${widget.isOnline}',
    );
    getIt<InAppNotificationService>().setActiveChat(
      conversationId: widget.conversationId,
      recipientId: widget.recipientId,
    );
    try {
      getIt<PushNotificationService>().clearAllNotifications();
    } catch (_) {}

    _chatBloc = ChatBloc()
      ..add(
        LoadMessagesEvent(
          conversationId: widget.conversationId,
          recipientId: widget.recipientId,
          initialIsOnline: widget.isOnline,
          initialLastSeen: widget.initialLastSeen,
          initialThemeColor: widget.initialThemeColor,
          initialCustomWallpaperUrl: widget.initialCustomWallpaperUrl,
          initialDisappearingTimer: widget.initialDisappearingTimer,
          initialIsBlocked: widget.isBlocked,
          initialIsBlockedByMe: widget.isBlockedByMe,
          initialIsBlockedByOther: widget.isBlockedByOther,
          initialReadReceiptsEnabled: widget.initialReadReceiptsEnabled,
          initialTypingIndicatorsEnabled: widget.initialTypingIndicatorsEnabled,
          initialLastSeenEnabled: widget.initialLastSeenEnabled,
          initialIsLocked: widget.initialIsLocked,
          isReadOnly: widget.isReadOnly,
        ),
      );

    _lastSeenRefreshTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() {});
      }
    });

    if (getIt.isRegistered<ChatsBloc>()) {
      getIt<ChatsBloc>().add(
        MarkConversationAsRead(conversationId: widget.conversationId),
      );
    }

    _checkUnknownContactStatus();

    if (widget.isGroup) {
      _checkIfAdmin();
    }

    final activeSession =
        getIt<ScreenProtectionService>().activeRecordingSession;
    if (activeSession != null &&
        activeSession.conversationId == widget.conversationId) {
      final rem = activeSession.remainingSeconds;
      if (rem > 0) {
        _isScreenRecordingActive = true;
        _isScreenRecordingPaused = false;
        _isSystemRecordingStarted = true;
        _screenRecordRemainingSeconds = rem;
        _activeScreenRecordPermissionId = activeSession.permissionId;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _isScreenRecordingActive) {
            _resumeScreenRecording();
          }
        });
      } else {
        getIt<ScreenProtectionService>().setActiveRecordingSession(null);
      }
    }
    _inputFocusNode.addListener(() {
      if (_inputFocusNode.hasFocus) {
        setState(() {
          _showAttachmentGrid = false;
        });
      }
    });

    // Pre-populate with search query if provided (highlight word without replacing top AppBar with search bar)
    if (widget.initialSearchQuery != null &&
        widget.initialSearchQuery!.isNotEmpty) {
      _searchQuery = widget.initialSearchQuery!;
      _searchController.text = widget.initialSearchQuery!;
      _isSearching = false;
    }

    // Pre-populate with shared text if provided
    if (widget.initialSharedText != null &&
        widget.initialSharedText!.isNotEmpty) {
      _messageController.text = widget.initialSharedText!;
      _isTyping = true;
    }

    // Init CallWebRtcBloc and listen for incoming call socket events
    _callWebRtcBloc = getIt<CallWebRtcBloc>();
    // _listenForCallEvents(); // CallWebRtcBloc now listens to socket internally

    // Listen to preview player events
    _previewPlayer.onPlayerComplete.listen((_) {
      if (mounted) {
        setState(() {
          _isPlayingPreview = false;
          _previewPositionSecs = _recordedDurationSecs;
        });
      }
    });
    _previewPlayer.onPositionChanged.listen((p) {
      if (mounted && _isPlayingPreview) {
        setState(() {
          _previewPositionSecs = p.inSeconds;
        });
      }
    });

    // Listen for native/system screenshots (hardware keys, 3-finger swipe, etc.)
    // Hardware and gesture screenshots are blocked. Screenshot permission can ONLY be used via the "Take it" button.
    _screenshotSubscription = getIt<ScreenProtectionService>().onScreenshot.listen((
      _,
    ) {
      if (_isTakingScreenshot || _canDirectCaptureWithoutPermission) return;
      final state = _chatBloc.state;
      if (state is ChatLoaded) {
        final activeScreenshotPerm =
            state.firstActiveScreenshotPermission ??
            (state.activeScreenPermission != null &&
                    state.activeScreenPermission!.isScreenshot
                ? state.activeScreenPermission
                : null);

        // Always delete unauthorized external screenshot file and re-assert protection
        getIt<ScreenProtectionService>().deleteLastScreenshot();
        getIt<ScreenProtectionService>().enableProtection();

        if (activeScreenshotPerm != null) {
          debugPrint(
            'ScreenProtection: Native screenshot blocked! Only in-app "Take it" button is allowed.',
          );
          if (mounted) {
            context.showErrorNotification(
              'Hardware buttons and gestures are blocked. Please use the "Take it" button to capture your screenshot.',
            );
          }
          // Note: DO NOT decrement remaining count and DO NOT consume permission!
        } else if (_isScreenRecordingActive ||
            state.activeScreenPermission?.isScreenRecord == true) {
          debugPrint(
            'ScreenProtection: Screenshot attempted during screen recording! Restricting screenshot.',
          );
          // Immediately stop and revoke the recording session
          if (_activeScreenRecordPermissionId != null) {
            _stopScreenRecording(
              _activeScreenRecordPermissionId!,
              completedByTimer: false,
            );
          }
          if (mounted) {
            context.showErrorNotification(
              'Screenshots are restricted. During screen recording, only recording is accepted.',
            );
          }
        } else {
          debugPrint(
            'ScreenProtection: Unauthorized screenshot attempt in chat.',
          );
          if (mounted) {
            context.showErrorNotification(
              'Screenshots are restricted in this chat.',
            );
          }
        }
      }
    });

    // Listen for screen recording events to strictly prevent screen recording when only screenshot permission is granted
    // and sync the timer when screen recording actively begins
    _screenRecordSubscription = getIt<ScreenProtectionService>().onScreenRecord.listen((
      isCaptured,
    ) {
      if (_canDirectCaptureWithoutPermission) return;
      debugPrint(
        'ScreenProtection: Screen capture state changed: isCaptured=$isCaptured',
      );
      final state = _chatBloc.state;
      if (state is ChatLoaded && state.activeScreenPermission != null) {
        final perm = state.activeScreenPermission!;
        if (perm.isScreenshot && isCaptured) {
          // Block unauthorized screen recording during screenshot-only permission
          getIt<ScreenProtectionService>().enableProtection();
          if (mounted) {
            context.showErrorNotification(
              'Screen recording is not allowed. Only screenshot permission was granted.',
            );
          }
        } else if (perm.isScreenshot &&
            !isCaptured &&
            !perm.isCompleted &&
            (perm.remainingCount ?? 1) > 0) {
          // Keep FLAG_SECURE active so hardware buttons and 3-finger swipe remain blocked
          getIt<ScreenProtectionService>().enableProtection();
        } else if (perm.isScreenRecord && _isScreenRecordingActive) {
          if (isCaptured) {
            _onSystemScreenRecordStarted(perm);
          } else {
            // User stopped system screen recording while session was active
            _stopScreenRecording(perm.id, completedByTimer: false);
          }
        }
      } else if (isCaptured && !_isScreenRecordingActive) {
        // No active screen record permission or user hasn't clicked Start Record yet, enforce protection immediately
        getIt<ScreenProtectionService>().enableProtection();
      } else if (!isCaptured && _lastRecordingSessionStartMs != null) {
        final sessionAge =
            DateTime.now().millisecondsSinceEpoch -
            _lastRecordingSessionStartMs!;
        if (sessionAge < 180000) {
          debugPrint(
            'ScreenProtection: System screen recording stopped after session! Triggering save to Schat folder...',
          );
          _triggerSaveScreenRecordingToSchat(
            _lastRecordingSessionStartMs!,
            force: true,
          );
        }
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final modalRoute = ModalRoute.of(context);
    if (modalRoute is PageRoute) {
      routeObserver.subscribe(this, modalRoute);
    }
  }

  @override
  void didPushNext() {
    debugPrint('ChatPage: didPushNext - navigated away to another screen');
    if (_isScreenRecordingActive && !_isScreenRecordingPaused) {
      _pauseScreenRecording();
    }
  }

  @override
  void didPopNext() {
    debugPrint('ChatPage: didPopNext - returned back to ChatPage');
    final activeSession =
        getIt<ScreenProtectionService>().activeRecordingSession;
    if (activeSession != null &&
        activeSession.conversationId == widget.conversationId &&
        activeSession.remainingSeconds > 0) {
      _resumeScreenRecording();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      if (_isScreenRecordingActive && !_isScreenRecordingPaused) {
        _pauseScreenRecording();
      }
    } else if (state == AppLifecycleState.resumed) {
      final isCurrent = ModalRoute.of(context)?.isCurrent ?? false;
      final activeSession =
          getIt<ScreenProtectionService>().activeRecordingSession;
      if (isCurrent &&
          activeSession != null &&
          activeSession.conversationId == widget.conversationId &&
          activeSession.remainingSeconds > 0) {
        _resumeScreenRecording();
      }
    }
  }

  bool _isGenericName(String? name) {
    if (name == null) return true;
    final trimmed = name.trim();
    if (trimmed.isEmpty) return true;
    final lower = trimmed.toLowerCase();
    return lower == 'schat' ||
        lower == 'chat' ||
        lower == 'user' ||
        lower == 'new message' ||
        lower == 'null';
  }

  Future<void> _resolveConversationDetails() async {
    try {
      // 1. Try to match from local ChatsBloc state
      try {
        final chatsBloc = getIt<ChatsBloc>();
        final state = chatsBloc.state;
        if (state is ChatsLoaded) {
          final matched = state.chats.firstWhereOrNull(
            (c) =>
                c.id.trim() == widget.conversationId.trim() ||
                (widget.recipientId.isNotEmpty &&
                    c.recipient.id.trim() == widget.recipientId.trim()),
          );
          if (matched != null) {
            if (!matched.isGroup && matched.recipient.id.isNotEmpty) {
              _resolvedRecipientId = matched.recipient.id;
              final cachedPeerPlan = matched.recipient.subscriptionType?.trim();
              if (cachedPeerPlan != null && cachedPeerPlan.isNotEmpty) {
                _applyPeerPlanScreenProtection(cachedPeerPlan);
              }
            }
            final resolvedName = matched.isGroup
                ? (matched.groupName ?? 'Group')
                : matched.recipient.displayName;
            if (mounted &&
                resolvedName.isNotEmpty &&
                !_isGenericName(resolvedName) &&
                (resolvedName != _effectiveContactName ||
                    _isGenericName(_effectiveContactName))) {
              setState(() {
                _effectiveContactName = resolvedName;
                _effectiveIsGroup = matched.isGroup;
                _effectiveProfilePic =
                    matched.recipient.profilePictureUrl ?? _effectiveProfilePic;
              });
              return;
            }
          }
        }
      } catch (_) {}

      // 2. Try to match from locked chats
      if (_isGenericName(_effectiveContactName)) {
        try {
          final lockedRes = await getIt<DashboardRepository>().getLockedChats();
          lockedRes.when(
            success: (chats) {
              final matched = chats.firstWhereOrNull(
                (c) =>
                    c.id.trim() == widget.conversationId.trim() ||
                    (widget.recipientId.isNotEmpty &&
                        c.recipient.id.trim() == widget.recipientId.trim()),
              );
              if (matched != null && mounted) {
                final resolvedName = matched.isGroup
                    ? (matched.groupName ?? 'Group')
                    : matched.recipient.displayName;
                if (resolvedName.isNotEmpty && !_isGenericName(resolvedName)) {
                  setState(() {
                    _effectiveContactName = resolvedName;
                    _effectiveIsGroup = matched.isGroup;
                    _effectiveProfilePic =
                        matched.recipient.profilePictureUrl ??
                        _effectiveProfilePic;
                  });
                }
              }
            },
            failure: (_, __) {},
          );
          if (!_isGenericName(_effectiveContactName)) return;
        } catch (_) {}
      }

      // 3. Fetch from backend chats if name is missing/generic or to guarantee up-to-date group info
      if (_isGenericName(_effectiveContactName)) {
        final result = await getIt<DashboardRepository>().getChats();
        result.when(
          success: (chats) {
            final matched = chats.firstWhereOrNull(
              (c) =>
                  c.id.trim() == widget.conversationId.trim() ||
                  (widget.recipientId.isNotEmpty &&
                      c.recipient.id.trim() == widget.recipientId.trim()),
            );
            if (matched != null && mounted) {
              final resolvedName = matched.isGroup
                  ? (matched.groupName ?? 'Group')
                  : matched.recipient.displayName;
              if (resolvedName.isNotEmpty && !_isGenericName(resolvedName)) {
                setState(() {
                  _effectiveContactName = resolvedName;
                  _effectiveIsGroup = matched.isGroup;
                  _effectiveProfilePic =
                      matched.recipient.profilePictureUrl ??
                      _effectiveProfilePic;
                });
              }
            }
          },
          failure: (error, code) {},
        );
        if (!_isGenericName(_effectiveContactName)) return;
      }

      // 4. Try local cached contacts
      if (_isGenericName(_effectiveContactName) &&
          widget.recipientId.isNotEmpty) {
        try {
          final contacts = await getIt<ContactsRepository>()
              .getCachedContacts();
          final matchedUser = contacts.firstWhereOrNull(
            (u) => u.id.trim() == widget.recipientId.trim(),
          );
          if (matchedUser != null &&
              matchedUser.displayName.isNotEmpty &&
              !_isGenericName(matchedUser.displayName) &&
              mounted) {
            setState(() {
              _effectiveContactName = matchedUser.displayName;
              _effectiveProfilePic =
                  matchedUser.profilePictureUrl ?? _effectiveProfilePic;
            });
            return;
          }
        } catch (_) {}
      }

      // 5. Try fetching profile by recipientId as last resort (or to resolve peer plan)
      if (!_peerPlanResolved &&
          !_effectiveIsGroup &&
          _effectiveRecipientId.isNotEmpty) {
        try {
          final profileResult = await getIt<ProfileRepository>().getUserById(
            _effectiveRecipientId,
          );
          profileResult.when(
            success: (user) {
              _applyPeerPlanScreenProtection(user.subscriptionType ?? 'Free');
              final name = user.displayName;
              if (name.isNotEmpty &&
                  !_isGenericName(name) &&
                  _isGenericName(_effectiveContactName) &&
                  mounted) {
                setState(() {
                  _effectiveContactName = name;
                  _effectiveProfilePic =
                      user.profilePictureUrl ?? _effectiveProfilePic;
                });
              }
            },
            failure: (_, __) {},
          );
        } catch (_) {}
      } else if (_isGenericName(_effectiveContactName) &&
          widget.recipientId.isNotEmpty) {
        try {
          final profileResult = await getIt<ProfileRepository>().getUserById(
            widget.recipientId,
          );
          profileResult.when(
            success: (user) {
              if (!_peerPlanResolved) {
                _applyPeerPlanScreenProtection(user.subscriptionType ?? 'Free');
              }
              final name = user.displayName;
              if (name.isNotEmpty && !_isGenericName(name) && mounted) {
                setState(() {
                  _effectiveContactName = name;
                  _effectiveProfilePic =
                      user.profilePictureUrl ?? _effectiveProfilePic;
                });
              }
            },
            failure: (_, __) {},
          );
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Error resolving conversation details in ChatPage: $e');
    }
  }

  Future<List<UserModel>> _getForwardContacts() async {
    try {
      final contactsRepo = getIt<ContactsRepository>();
      final Map<String, UserModel> userMap = {};

      // 1. Load cached contacts
      final cached = await contactsRepo.getCachedContacts();
      for (final u in cached) {
        if (u.id.isNotEmpty) userMap[u.id] = u;
      }

      // 2. If ContactsBloc is loaded, merge its synced contacts
      try {
        final contactsBloc = getIt<ContactsBloc>();
        if (contactsBloc.state is ContactsLoaded) {
          final blocUsers =
              (contactsBloc.state as ContactsLoaded).syncedContacts;
          for (final u in blocUsers) {
            if (u.id.isNotEmpty) userMap[u.id] = u;
          }
        }
      } catch (_) {}

      // 3. If list is still empty, fetch synced contacts from server
      if (userMap.isEmpty) {
        final res = await contactsRepo.fetchSyncedContacts();
        res.when(
          success: (list) {
            for (final u in list) {
              if (u.id.isNotEmpty) userMap[u.id] = u;
            }
          },
          failure: (_, _) {},
        );
      }

      // 4. Merge recent active chat recipients from ChatsBloc if available
      try {
        final chatsBloc = getIt<ChatsBloc>();
        if (chatsBloc.state is ChatsLoaded) {
          for (final chat in (chatsBloc.state as ChatsLoaded).chats) {
            if (!chat.isGroup && chat.recipient.id.isNotEmpty) {
              final r = chat.recipient;
              if (!userMap.containsKey(r.id)) {
                userMap[r.id] = UserModel(
                  id: r.id,
                  username: r.username,
                  phoneNumber: r.phoneNumber,
                  profilePictureUrl: r.profilePictureUrl,
                  contactName: r.displayName.isNotEmpty
                      ? r.displayName
                      : r.username,
                  about: r.about,
                  isOnline: r.isOnline,
                );
              } else {
                final existing = userMap[r.id]!;
                if ((existing.profilePictureUrl == null ||
                        existing.profilePictureUrl!.isEmpty) &&
                    (r.profilePictureUrl != null &&
                        r.profilePictureUrl!.isNotEmpty)) {
                  userMap[r.id] = existing.copyWith(
                    profilePictureUrl: r.profilePictureUrl,
                    about: existing.about ?? r.about,
                  );
                }
              }
            }
          }
        }
      } catch (_) {}

      final myId = getIt<StorageService>().getUserId();
      return userMap.values.where((user) {
        final isMe = user.id == myId;
        final isCurrentRecipient = user.id == widget.recipientId;
        return !isMe && !isCurrentRecipient;
      }).toList();
    } catch (e) {
      debugPrint('Error loading forward contacts: $e');
    }
    return [];
  }

  bool _isDisappearingSystemMessage(MessageModel m) {
    final content = m.content.toLowerCase().trim();
    final isSys =
        m.messageType == 'system' ||
        m.messageType == 'group_event' ||
        m.messageType == 'notification' ||
        m.mediaType == 'system' ||
        content.startsWith('you turned') ||
        content.startsWith('disappearing messages') ||
        content.contains('messages will disappear') ||
        content.contains('messages disappear');
    final hasDisappearingKeyword =
        content.contains('disappearing') || content.contains('disappear');
    return isSys && hasDisappearingKeyword;
  }

  bool _isSystemMessage(MessageModel msg) {
    if (msg.messageType == 'system' ||
        msg.messageType == 'group_event' ||
        msg.messageType == 'notification' ||
        msg.mediaType == 'system') {
      return true;
    }
    final lower = msg.content.toLowerCase().trim();
    if (lower.isEmpty) return false;
    final patterns = [
      'added',
      'removed',
      'left the group',
      'left group',
      'joined the group',
      'joined group',
      'joined using',
      'created the group',
      'created this group',
      'group created',
      'changed the group name',
      'changed group name',
      'group name changed',
      'changed the group icon',
      'changed group icon',
      'group icon changed',
      'group icon was updated',
      'promoted to admin',
      'demoted from admin',
      'changed group description',
      'group description updated',
      'changed the theme',
      'changed chat theme',
      'disappearing',
      'disappear',
      'only admins to send messages',
      'all members to send messages',
      'changed this group\'s settings',
      'group\'s settings',
      'now an admin',
      'no longer an admin',
      'is now an admin',
      'messages and calls are end-to-end encrypted',
    ];
    return patterns.any((p) => lower.contains(p));
  }

  void _onSearchChanged(String value) {
    final query = value.trim();
    setState(() {
      _searchQuery = query;
    });

    _searchDebounceTimer?.cancel();
    if (query.isEmpty) {
      setState(() {
        _isSearchingApi = false;
        _apiSearchResults = [];
      });
      return;
    }

    setState(() {
      _isSearchingApi = true;
    });

    _searchDebounceTimer = Timer(const Duration(milliseconds: 300), () async {
      try {
        final repo = getIt<ChatRepository>();
        final results = await repo.searchMessagesInChat(
          widget.conversationId,
          query,
        );
        if (mounted && _searchQuery == query) {
          setState(() {
            _apiSearchResults = results;
            _isSearchingApi = false;
          });
        }
      } catch (_) {
        if (mounted) {
          setState(() {
            _isSearchingApi = false;
          });
        }
      }
    });
  }

  bool _matchesSearch(MessageModel m, String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();

    // 1. Text content / Caption
    if (m.content.toLowerCase().contains(q)) return true;

    // 2. Attachment filename
    if (m.attachmentName != null && m.attachmentName!.toLowerCase().contains(q))
      return true;

    // 3. Media URL (filename inside URL)
    if (m.mediaUrl != null && m.mediaUrl!.toLowerCase().contains(q))
      return true;

    // 4. Location metadata
    if (m.address != null && m.address!.toLowerCase().contains(q)) return true;
    if (m.locationTitle != null && m.locationTitle!.toLowerCase().contains(q))
      return true;

    // 5. Image & Photo keywords
    final isImageKeyword =
        q == 'image' ||
        q == 'images' ||
        q == 'photo' ||
        q == 'photos' ||
        q == 'pic' ||
        q == 'pics' ||
        q == 'picture' ||
        q == 'pictures' ||
        q == 'img';
    if (isImageKeyword) {
      final type = (m.mediaType ?? m.messageType).toLowerCase();
      if (type == 'image' || type == 'chat_image' || type == 'photo')
        return true;
      if (m.mediaUrl != null) {
        final lower = m.mediaUrl!.toLowerCase();
        if (lower.contains('.jpg') ||
            lower.contains('.png') ||
            lower.contains('.jpeg') ||
            lower.contains('.webp') ||
            lower.contains('.gif')) {
          return true;
        }
      }
    }

    // 6. Video keywords
    final isVideoKeyword = q == 'video' || q == 'videos' || q == 'vid';
    if (isVideoKeyword) {
      final type = (m.mediaType ?? m.messageType).toLowerCase();
      if (type == 'video' || type == 'chat_video') return true;
      if (m.mediaUrl != null) {
        final lower = m.mediaUrl!.toLowerCase();
        if (lower.contains('.mp4') ||
            lower.contains('.mov') ||
            lower.contains('.mkv') ||
            lower.contains('.avi')) {
          return true;
        }
      }
    }

    // 7. Audio keywords
    final isAudioKeyword =
        q == 'audio' || q == 'voice' || q == 'recording' || q == 'voicenote';
    if (isAudioKeyword) {
      final type = (m.mediaType ?? m.messageType).toLowerCase();
      if (type == 'audio' || type == 'voice' || type == 'voice_note')
        return true;
    }

    // 8. Documents keywords
    final isDocKeyword =
        q == 'document' ||
        q == 'documents' ||
        q == 'doc' ||
        q == 'file' ||
        q == 'files' ||
        q == 'pdf';
    if (isDocKeyword) {
      final type = (m.mediaType ?? m.messageType).toLowerCase();
      if (type == 'file' || type == 'document' || type == 'pdf') return true;
    }

    return false;
  }

  List<MessageModel> _getDisplayedMessages(List<MessageModel> messages) {
    String? latestDisappearingMsgId;
    for (final m in messages.reversed) {
      if (_isDisappearingSystemMessage(m)) {
        latestDisappearingMsgId = m.id;
        break;
      }
    }

    final messageMap = <String, MessageModel>{};
    for (final m in messages) {
      if (m.id.isNotEmpty) {
        messageMap[m.id] = m;
      }
    }

    if (_isSearching &&
        _searchQuery.isNotEmpty &&
        _apiSearchResults.isNotEmpty) {
      for (final apiMsg in _apiSearchResults) {
        if (apiMsg.id.isNotEmpty && !messageMap.containsKey(apiMsg.id)) {
          messageMap[apiMsg.id] = apiMsg;
        }
      }
    }

    // Remove stale temporary messages older than 10 minutes
    final now = DateTime.now();
    messageMap.removeWhere((id, msg) {
      if (!id.startsWith('temp_')) return false;
      final dt = _parseMessageDate(msg.createdAt);
      if (dt != null && now.difference(dt).inMinutes > 10) return true;
      return false;
    });

    final pool = messageMap.values.toList()
      ..sort((a, b) {
        final dateA =
            _parseMessageDate(a.createdAt) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final dateB =
            _parseMessageDate(b.createdAt) ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final cmp = dateA.compareTo(dateB);
        if (cmp != 0) return cmp;
        return a.id.compareTo(b.id);
      });

    final displayed = <MessageModel>[];
    for (final m in pool) {
      if (m.isDeletedForMe) continue;
      if (_isSearching && _searchQuery.isNotEmpty) {
        if (!_matchesSearch(m, _searchQuery)) {
          continue;
        }
      }
      if (_isDisappearingSystemMessage(m) && m.id != latestDisappearingMsgId) {
        continue;
      }
      displayed.add(m);
    }
    return displayed;
  }

  void _scrollToMessage(String messageId, {bool highlight = true}) {
    if (_chatBloc.state is! ChatLoaded) return;
    final state = _chatBloc.state as ChatLoaded;

    final displayedMessages = _getDisplayedMessages(state.messages);

    final indexInList = displayedMessages.indexWhere((m) => m.id == messageId);
    if (indexInList != -1) {
      if (highlight) {
        _highlightTimer?.cancel();
        setState(() {
          _highlightedMessageId = messageId;
        });
        _highlightTimer = Timer(const Duration(seconds: 3), () {
          if (mounted) {
            setState(() {
              _highlightedMessageId = null;
            });
          }
        });
      }

      // In a reverse ListView, index 0 is at the bottom (newest).
      // Our displayedMessages list is oldest-to-newest.
      final builderIndex = displayedMessages.length - 1 - indexInList;
      const double estimatedItemHeight = 110.0;
      final targetOffset = (builderIndex * estimatedItemHeight).clamp(
        0.0,
        _scrollController.hasClients
            ? _scrollController.position.maxScrollExtent
            : 10000.0,
      );

      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          targetOffset,
          duration: const Duration(milliseconds: 600),
          curve: Curves.fastOutSlowIn,
        );
      }
    } else {
      context.showInfoNotification('Message not found in current view');
    }
  }

  Future<void> _reloadChats() async {
    if (_isReloadingChats) return;
    setState(() => _isReloadingChats = true);
    try {
      final chatRepo = getIt<ChatRepository>();
      final freshMessages = await chatRepo.getMessages(
        widget.conversationId,
        limit: 100,
        skip: 0,
      );
      _chatBloc.add(
        ReloadChatMessagesEvent(
          conversationId: widget.conversationId,
          freshMessages: freshMessages,
          isReadOnly: widget.isReadOnly,
        ),
      );
      if (mounted) {
        context.showSuccessNotification('Latest chats pulled successfully');
      }
    } catch (e) {
      debugPrint('Error reloading chats: $e');
      _chatBloc.add(
        LoadMessagesEvent(
          conversationId: widget.conversationId,
          recipientId: widget.recipientId,
          isReadOnly: widget.isReadOnly,
        ),
      );
      if (mounted) {
        context.showSuccessNotification('Chats refreshed');
      }
    } finally {
      if (mounted) {
        setState(() => _isReloadingChats = false);
      }
    }
  }

  Widget _buildOngoingCallBanner() {
    return ValueListenableBuilder(
      valueListenable: _callWebRtcBloc.ongoingGroupCallsNotifier,
      builder: (context, ongoingCallsMap, _) {
        return BlocBuilder<CallWebRtcBloc, CallWebRtcState>(
          bloc: _callWebRtcBloc,
          builder: (context, callState) {
            final bool isCurrentInCall =
                (callState is CallActive &&
                    callState.conversationId == widget.conversationId) ||
                (callState is CallConnecting &&
                    callState.conversationId == widget.conversationId);

            final ongoingGroupCall = ongoingCallsMap[widget.conversationId];
            final bool hasOngoingGroupCall =
                widget.isGroup &&
                ongoingGroupCall != null &&
                ongoingGroupCall.connectedParticipantIds.isNotEmpty;

            if ((!isCurrentInCall && !hasOngoingGroupCall) ||
                CallWebRtcBloc.isCallScreenMounted) {
              return const SizedBox.shrink();
            }

            final bool isVideo = isCurrentInCall
                ? (callState is CallActive
                      ? callState.isVideo
                      : (callState as CallConnecting).isVideo)
                : (ongoingGroupCall?.isVideo ?? false);

            String contactName = isCurrentInCall
                ? (callState is CallActive
                      ? callState.contactName
                      : (callState as CallConnecting).contactName)
                : (ongoingGroupCall?.groupName ?? widget.contactName);
            if (contactName.isEmpty ||
                contactName.toLowerCase() == 'unknown' ||
                contactName.toLowerCase() == 'unknown user') {
              contactName = widget.contactName;
            }

            final String? profilePic = isCurrentInCall
                ? (callState is CallActive
                      ? callState.profilePictureUrl
                      : (callState as CallConnecting).profilePictureUrl)
                : (ongoingGroupCall?.profilePictureUrl ??
                      widget.profilePictureUrl);

            final bool isGroup = isCurrentInCall
                ? (callState is CallActive
                      ? callState.isGroup
                      : (callState as CallConnecting).isGroup)
                : widget.isGroup;

            String? groupName = isCurrentInCall
                ? (callState is CallActive
                      ? callState.groupName
                      : (callState as CallConnecting).groupName)
                : (ongoingGroupCall?.groupName ?? widget.contactName);
            if (groupName == null ||
                groupName.isEmpty ||
                groupName.toLowerCase() == 'unknown') {
              groupName = widget.contactName;
            }

            final String recipientId = isCurrentInCall
                ? (callState is CallActive
                      ? callState.recipientId
                      : (callState as CallConnecting).recipientId)
                : widget.recipientId;

            final List<UserModel> extraParticipants = isCurrentInCall
                ? (callState is CallActive
                      ? callState.extraParticipants
                      : (callState as CallConnecting).extraParticipants)
                : (ongoingGroupCall?.participants ?? <UserModel>[]);

            final int activeParticipantCount = hasOngoingGroupCall
                ? ongoingGroupCall.connectedParticipantIds.length
                : (extraParticipants.length + 1);

            final String bannerTitle = isCurrentInCall
                ? 'Ongoing ${isVideo ? 'Video' : 'Voice'} Call'
                : 'Group ${isVideo ? 'Video' : 'Voice'} Call in Progress';

            final String bannerSubtitle = isCurrentInCall
                ? (callState is CallActive
                      ? 'Tap to return to call'
                      : 'Connecting...')
                : '$activeParticipantCount in call • Tap to join';

            final String actionButtonText = isCurrentInCall
                ? 'Return'
                : 'Rejoin';

            return Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF007A33), Color(0xFF004D21)],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
                border: Border.all(
                  color: const Color(0xFF00A859).withValues(alpha: 0.5),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(
                          isVideo
                              ? Icons.videocam_rounded
                              : Icons.phone_in_talk_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                        Positioned(
                          top: 3,
                          right: 3,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFF00A859),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0xFF00A859),
                                  blurRadius: 4,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          bannerTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          bannerSubtitle,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 11.5,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: () async {
                      final hasPermission =
                          await PermissionHelper.checkCallPermissions(
                            isVideo: isVideo,
                          );
                      if (!context.mounted || !hasPermission) return;

                      _callWebRtcBloc.add(const SetCallMinimizedEvent(false));
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => BlocProvider.value(
                            value: _callWebRtcBloc,
                            child: isVideo
                                ? VideoCallPage(
                                    conversationId: widget.conversationId,
                                    contactName: contactName.isNotEmpty
                                        ? contactName
                                        : widget.contactName,
                                    contactColor: widget.contactColor,
                                    recipientId: recipientId.isNotEmpty
                                        ? recipientId
                                        : widget.recipientId,
                                    isOutgoing: !isCurrentInCall,
                                    profilePictureUrl:
                                        profilePic ?? widget.profilePictureUrl,
                                    myProfilePictureUrl: getIt<StorageService>()
                                        .getProfilePic(),
                                    isGroup: isGroup,
                                    groupName: groupName ?? widget.contactName,
                                    extraParticipants: extraParticipants,
                                  )
                                : AudioCallPage(
                                    conversationId: widget.conversationId,
                                    contactName: contactName.isNotEmpty
                                        ? contactName
                                        : widget.contactName,
                                    contactColor: widget.contactColor,
                                    recipientId: recipientId.isNotEmpty
                                        ? recipientId
                                        : widget.recipientId,
                                    isOutgoing: !isCurrentInCall,
                                    profilePictureUrl:
                                        profilePic ?? widget.profilePictureUrl,
                                    myProfilePictureUrl: getIt<StorageService>()
                                        .getProfilePic(),
                                    isGroup: isGroup,
                                    groupName: groupName ?? widget.contactName,
                                    extraParticipants: extraParticipants,
                                  ),
                          ),
                        ),
                      );
                    },
                    icon: Icon(
                      isCurrentInCall
                          ? Icons.open_in_full_rounded
                          : (isVideo
                                ? Icons.videocam_rounded
                                : Icons.call_rounded),
                      size: 15,
                      color: const Color(0xFF005A24),
                    ),
                    label: Text(
                      actionButtonText,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF005A24),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      elevation: 2,
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPinnedMessageBanner(ChatState state) {
    if (state is! ChatLoaded || state.pinnedMessages.isEmpty)
      return const SizedBox.shrink();

    final latestPinned = state.pinnedMessages.first;
    final totalPinned = state.pinnedMessages.length;

    return GestureDetector(
      onTap: () => _scrollToMessage(latestPinned.id),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: context.colors.lightBackground,
          border: Border(
            bottom: BorderSide(color: context.colors.border, width: 1),
          ),
        ),
        child: Row(
          children: [
            Icon(CommonIcons.pin, color: context.colors.primary, size: 20),
            CommonSpaces.w12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    totalPinned > 1
                        ? 'Pinned Messages ($totalPinned)'
                        : 'Pinned Message',
                    style: context.bodySmall.copyWith(
                      fontWeight: FontWeight.bold,
                      color: context.colors.primary,
                    ),
                  ),
                  Text(
                    latestPinned.content.isEmpty
                        ? (latestPinned.mediaType ?? 'Attachment')
                        : latestPinned.content,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.bodyMedium.copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            if (totalPinned > 1)
              IconButton(
                icon: Icon(
                  Icons.keyboard_arrow_down,
                  color: context.colors.textSecondary,
                ),
                onPressed: () =>
                    _showPinnedMessagesList(context, state.pinnedMessages),
              ),
            IconButton(
              icon: Icon(
                CommonIcons.close,
                color: context.colors.textSecondary,
                size: 18,
              ),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              onPressed: () {
                _chatBloc.add(
                  PinMessageEvent(
                    messageId: latestPinned.id,
                    conversationId: widget.conversationId,
                    isPinned: false,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showPinnedMessagesList(
    BuildContext context,
    List<MessageModel> pinnedMessages,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
          decoration: BoxDecoration(
            color: context.colors.scaffoldBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: context.colors.textHint.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Row(
                children: [
                  Icon(
                    CommonIcons.pin,
                    color: context.colors.primary,
                    size: 24,
                  ),
                  CommonSpaces.w12,
                  Text(
                    'Pinned Messages',
                    style: context.titleLarge.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              CommonSpaces.h16,
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: pinnedMessages.length,
                  separatorBuilder: (_, _) => const Divider(),
                  itemBuilder: (context, index) {
                    final msg = pinnedMessages[index];
                    return ListTile(
                      onTap: () {
                        Navigator.pop(context);
                        _scrollToMessage(msg.id);
                      },
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        msg.content.isEmpty
                            ? (msg.mediaType ?? 'Attachment')
                            : msg.content,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.bodyMedium,
                      ),
                      subtitle: Text(
                        _formatTime(msg.createdAt),
                        style: context.bodySmall.copyWith(
                          color: context.colors.textSecondary,
                        ),
                      ),
                      trailing: IconButton(
                        icon: Icon(CommonIcons.close, size: 20),
                        onPressed: () {
                          _chatBloc.add(
                            PinMessageEvent(
                              messageId: msg.id,
                              conversationId: widget.conversationId,
                              isPinned: false,
                            ),
                          );
                          if (pinnedMessages.length == 1) {
                            Navigator.pop(context);
                          }
                        },
                      ),
                    );
                  },
                ),
              ),
              CommonSpaces.h20,
            ],
          ),
        );
      },
    );
  }

  Widget _buildRecordingBanner() {
    final isDark = context.colors.isDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF2B1414) : const Color(0xFFFFF1F1),
        border: Border(
          top: BorderSide(
            color: Colors.redAccent.withValues(alpha: isDark ? 0.5 : 0.3),
            width: 1,
          ),
          bottom: BorderSide(
            color: Colors.redAccent.withValues(alpha: isDark ? 0.35 : 0.15),
            width: 0.5,
          ),
        ),
      ),
      child: Row(
        children: [
          // Pulsing red dot with glow
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.4, end: 1.0),
            duration: const Duration(milliseconds: 600),
            builder: (context, value, _) => Opacity(
              opacity: value,
              child: Container(
                width: 12,
                height: 12,
                decoration: const BoxDecoration(
                  color: Colors.redAccent,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.redAccent,
                      blurRadius: 6,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
            ),
          ),
          CommonSpaces.w10,
          const Icon(CommonIcons.mic, color: Colors.redAccent, size: 20),
          CommonSpaces.w8,
          Text(
            _formatRecordingDuration(_recordDurationSeconds),
            style: context.bodyMedium.copyWith(
              color: Colors.redAccent,
              fontWeight: FontWeight.bold,
              fontSize: 15,
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(right: 6),
                  decoration: const BoxDecoration(
                    color: Colors.redAccent,
                    shape: BoxShape.circle,
                  ),
                ),
                Text(
                  'Tap red button to stop',
                  style: context.bodySmall.copyWith(
                    color: isDark ? Colors.white : Colors.black87,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVoicePreviewBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: context.colors.lightBackground,
        border: Border(top: BorderSide(color: context.colors.border, width: 1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              // Cancel button
              GestureDetector(
                onTap: _cancelRecording,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: context.colors.error.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    CommonIcons.close,
                    color: context.colors.error,
                    size: 18,
                  ),
                ),
              ),
              CommonSpaces.w12,
              // Play/Pause + waveform + duration
              Expanded(
                child: GestureDetector(
                  onTap: _togglePreviewPlayback,
                  child: Container(
                    height: 48,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: context.colors.lightBackground,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: context.colors.primary.withValues(alpha: 0.3),
                        width: 1,
                      ),
                    ),
                    child: Row(
                      children: [
                        // Play / Pause icon
                        Icon(
                          _isPlayingPreview
                              ? CommonIcons.pause
                              : CommonIcons.playArrowRounded,
                          color: context.colors.primary,
                          size: 22,
                        ),
                        CommonSpaces.w8,
                        // Waveform bars (progress-tinted)
                        Expanded(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              const barCount = 20;
                              final progress = _recordedDurationSecs > 0
                                  ? (_previewPositionSecs /
                                            _recordedDurationSecs)
                                        .clamp(0.0, 1.0)
                                  : 0.0;
                              final filledBars = (barCount * progress).round();
                              final heights = [
                                12.0,
                                20.0,
                                14.0,
                                24.0,
                                16.0,
                                28.0,
                                18.0,
                                22.0,
                                10.0,
                                26.0,
                                14.0,
                                20.0,
                                12.0,
                                18.0,
                                24.0,
                                16.0,
                                20.0,
                                12.0,
                                22.0,
                                14.0,
                              ];
                              return Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceEvenly,
                                children: List.generate(barCount, (i) {
                                  final filled = i < filledBars;
                                  return Container(
                                    width: 3,
                                    height: heights[i % heights.length],
                                    decoration: BoxDecoration(
                                      color: filled
                                          ? context.colors.primary
                                          : context.colors.primary.withValues(
                                              alpha: 0.3,
                                            ),
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  );
                                }),
                              );
                            },
                          ),
                        ),
                        CommonSpaces.w8,
                        Text(
                          _isPlayingPreview
                              ? _formatRecordingDuration(_previewPositionSecs)
                              : _formatRecordingDuration(_recordedDurationSecs),
                          style: context.bodySmall.copyWith(
                            color: context.colors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              CommonSpaces.w12,
              // Send button
              GestureDetector(
                onTap: _sendRecordedVoice,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: context.colors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    CommonIcons.send,
                    color: context.colors.pureWhite,
                    size: 20,
                  ),
                ),
              ),
            ],
          ),
          if (!widget.isGroup) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8.0),
              child: Divider(height: 1),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildPermissionToggle(
                  icon: CommonIcons.visibility,
                  label: 'View',
                  isActive: true,
                  onTap: () {
                    context.showInfoNotification(
                      'View is enabled by default. You can remove view access after sending.',
                    );
                  },
                ),
                _buildPermissionToggle(
                  icon: _attachmentAllowDownload
                      ? CommonIcons.download
                      : CommonIcons.downloadOff,
                  label: 'Download',
                  isActive: _attachmentAllowDownload,
                  onTap: () {
                    setState(
                      () =>
                          _attachmentAllowDownload = !_attachmentAllowDownload,
                    );
                  },
                ),
                _buildPermissionToggle(
                  icon: _attachmentAllowShare
                      ? CommonIcons.share
                      : CommonIcons.shareOff,
                  label: 'Share',
                  isActive: _attachmentAllowShare,
                  onTap: () {
                    setState(
                      () => _attachmentAllowShare = !_attachmentAllowShare,
                    );
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReplyPreview() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: context.colors.lightBackground,
        border: Border(top: BorderSide(color: context.colors.border, width: 1)),
      ),
      child: Row(
        children: [
          Container(width: 4, height: 36, color: context.colors.primary),
          CommonSpaces.w12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Replying to ${_resolveSenderName(_replyingToMessage?.senderId ?? '', _replyingToMessage?.senderName)}',
                  style: context.bodySmall.copyWith(
                    fontWeight: FontWeight.bold,
                    color: context.colors.primary,
                  ),
                ),
                Text(
                  _getReplyMessageBody(_replyingToMessage) ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.bodyMedium.copyWith(
                    color: context.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(
              CommonIcons.close,
              color: context.colors.textSecondary,
              size: 20,
            ),
            onPressed: () {
              setState(() {
                _replyingToMessage = null;
              });
            },
          ),
        ],
      ),
    );
  }

  String? _getReplyMessageBody(MessageModel? msg) {
    if (msg == null) return null;
    final isMedia = msg.mediaType != null && msg.mediaType != 'text';
    if (isMedia) {
      final name = msg.attachmentName ?? '';
      if (name.isNotEmpty) return name;
      final content = msg.content;
      if (content.isNotEmpty) return content;
      if (msg.mediaType == 'image') return 'Photo';
      if (msg.mediaType == 'video') return 'Video';
      if (msg.mediaType == 'audio' || msg.mediaType == 'voice_note')
        return 'Voice note';
      return 'File';
    }
    return msg.content;
  }

  Widget _buildEditPreview() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: context.colors.lightBackground,
        border: Border(top: BorderSide(color: context.colors.border, width: 1)),
      ),
      child: Row(
        children: [
          Container(width: 4, height: 36, color: context.colors.warning),
          CommonSpaces.w12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Editing Message',
                  style: context.bodySmall.copyWith(
                    fontWeight: FontWeight.bold,
                    color: context.colors.warning,
                  ),
                ),
                Text(
                  _editingMessage!.content,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.bodyMedium.copyWith(
                    color: context.colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(
              CommonIcons.close,
              color: context.colors.textSecondary,
              size: 20,
            ),
            onPressed: () {
              setState(() {
                _editingMessage = null;
                _messageController.clear();
                _isTyping = false;
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildBottomSection(BuildContext context) {
    if (_isSearching) {
      return const SizedBox.shrink();
    }

    // Voice preview state takes priority
    if (_recordedBytes != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [_buildVoicePreviewBar(), _buildInputBar(context)],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!widget.isReadOnly &&
            widget.targetUserId == null &&
            !_isRecording &&
            _showUnknownContactBanner &&
            _chatBloc.state is ChatLoaded)
          _buildUnknownContactBanner(context),
        if (_isRecording) _buildRecordingBanner(),
        if (!_isRecording && _replyingToMessage != null) _buildReplyPreview(),
        if (!_isRecording && _editingMessage != null) _buildEditPreview(),
        if (!_isRecording && _selectedAttachmentType != null)
          _buildAttachmentPreview(),
        _buildInputBar(context),
        if (!_isRecording && _showAttachmentGrid) _buildAttachmentGrid(context),
      ],
    );
  }

  Offset _getReactionMenuLocalPosition(BuildContext context) {
    final globalPos = _reactionMenuPosition;
    final RenderBox? bodyBox =
        _chatBodyKey.currentContext?.findRenderObject() as RenderBox?;
    if (bodyBox != null && globalPos != null) {
      try {
        return bodyBox.globalToLocal(globalPos);
      } catch (_) {}
    }
    final screenWidth = MediaQuery.of(context).size.width;
    final screenHeight = MediaQuery.of(context).size.height;
    final topPadding = MediaQuery.paddingOf(context).top + kToolbarHeight;
    return Offset(
      globalPos?.dx ?? (screenWidth / 2),
      (globalPos?.dy ?? (screenHeight / 2)) - topPadding,
    );
  }

  Widget _buildFloatingReactionMenu(BuildContext context, MessageModel msg) {
    final localPos = _getReactionMenuLocalPosition(context);
    final RenderBox? bodyBox =
        _chatBodyKey.currentContext?.findRenderObject() as RenderBox?;
    final bodyHeight =
        bodyBox?.size.height ??
        (MediaQuery.of(context).size.height -
            kToolbarHeight -
            MediaQuery.paddingOf(context).top);
    final screenWidth = MediaQuery.of(context).size.width;

    const menuWidth = 296.0;
    const menuHeight = 52.0;

    double left = localPos.dx - (menuWidth / 2);
    if (left < 16) left = 16;
    if (left + menuWidth > screenWidth - 16) {
      left = screenWidth - menuWidth - 16;
    }

    double top = localPos.dy - 64;
    if (top < 12) {
      top = localPos.dy + 30;
    }
    if (top + menuHeight > bodyHeight - 12) {
      top = bodyHeight - menuHeight - 12;
    }
    if (top < 12) top = 12;

    final myId = _chatBloc.state is ChatLoaded
        ? (_chatBloc.state as ChatLoaded).myId
        : '';
    const quickReactions = ['👍', '❤️', '😂', '😮', '😢', '🙏'];

    return Positioned(
      top: top,
      left: left,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.6, end: 1.0),
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutBack,
        builder: (context, scale, child) {
          return Transform.scale(
            scale: scale,
            alignment: Alignment.center,
            child: child,
          );
        },
        child: Material(
          elevation: 6,
          shadowColor: Colors.black.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(28),
          color: context.colors.cardBackground,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: context.colors.cardBackground,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: context.colors.divider.withValues(alpha: 0.15),
                width: 0.5,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ...quickReactions.map((emoji) {
                  final hasReacted =
                      myId.isNotEmpty &&
                      msg.reactions.any(
                        (r) => r.userId == myId && r.emoji == emoji,
                      );
                  return Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () {
                        setState(() {
                          _reactionMenuMessage = null;
                          _selectedMessageIds.clear();
                        });
                        _chatBloc.add(
                          ToggleMessageReactionEvent(
                            conversationId: widget.conversationId,
                            messageId: msg.id,
                            emoji: emoji,
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: hasReacted
                              ? context.colors.primary.withValues(alpha: 0.2)
                              : Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 22),
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(width: 4),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () {
                      setState(() {
                        _reactionMenuMessage = null;
                        _selectedMessageIds.clear();
                      });
                      _showEmojiReactionPicker(context, msg);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: context.colors.textSecondary.withValues(
                          alpha: 0.1,
                        ),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.add_rounded,
                        size: 20,
                        color: context.colors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showEmojiReactionPicker(BuildContext context, MessageModel msg) {
    const List<String> allEmojis = [
      '👍',
      '👎',
      '❤️',
      '🔥',
      '🎉',
      '👏',
      '😂',
      '🥰',
      '😍',
      '🤩',
      '😘',
      '😊',
      '🥳',
      '🥺',
      '💖',
      '💯',
      '✨',
      '⚡',
      '🌟',
      '👀',
      '💪',
      '🚀',
      '🎯',
      '💡',
      '🏆',
      '💔',
      '😴',
      '🤔',
      '🤨',
      '😐',
      '🤐',
      '🙄',
      '😬',
      '🥱',
      '😢',
      '😭',
      '😤',
      '😡',
      '🤬',
      '🤯',
      '🙏',
      '🤝',
      '🙌',
      '🍕',
      '☕',
      '🍻',
      '🎈',
      '🎁',
      '🌹',
      '💐',
      '🕊️',
      '🎶',
      '🎵',
      '💤',
      '👻',
      '💀',
      '🤡',
      '👽',
      '🤖',
      '👑',
      '💎',
      '🔑',
      '🌈',
      '☀️',
      '🌙',
      '⭐',
      '❌',
      '❓',
      '❗',
      '✅',
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetContext) {
        return Container(
          height: 380,
          decoration: BoxDecoration(
            color: context.colors.cardBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 10,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: context.colors.textSecondary.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'React to message',
                      style: context.titleMedium.copyWith(
                        fontWeight: FontWeight.bold,
                        color: context.colors.textPrimary,
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close,
                        color: context.colors.textSecondary,
                        size: 20,
                      ),
                      onPressed: () => Navigator.of(bottomSheetContext).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.0,
                  ),
                  itemCount: allEmojis.length,
                  itemBuilder: (context, index) {
                    final emoji = allEmojis[index];
                    return InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () {
                        Navigator.of(bottomSheetContext).pop();
                        _chatBloc.add(
                          ToggleMessageReactionEvent(
                            conversationId: widget.conversationId,
                            messageId: msg.id,
                            emoji: emoji,
                          ),
                        );
                        if (mounted) {
                          setState(() {
                            _selectedMessageIds.clear();
                          });
                        }
                      },
                      child: Center(
                        child: Text(
                          emoji,
                          style: const TextStyle(fontSize: 26),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMemberStatusTile(
    BuildContext context,
    UserModel user,
    String timeStr,
    Color checkmarkColor, {
    IconData icon = Icons.done_all_rounded,
    String? subtitle,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: isDark
                ? const Color(0xFF2A3942)
                : const Color(0xFFE1F3FB),
            backgroundImage:
                (user.profilePictureUrl != null &&
                    user.profilePictureUrl!.isNotEmpty)
                ? CachedNetworkImageProvider(user.profilePictureUrl!)
                : null,
            child:
                (user.profilePictureUrl == null ||
                    user.profilePictureUrl!.isEmpty)
                ? Text(
                    user.displayName.isNotEmpty
                        ? user.displayName[0].toUpperCase()
                        : '?',
                    style: TextStyle(
                      color: checkmarkColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  )
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  user.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.bodyMedium.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                  ),
                ),
                if (subtitle != null && subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.bodySmall.copyWith(
                      color: context.colors.textSecondary,
                      fontSize: 11.5,
                    ),
                  )
                else if ((user.username ?? '').isNotEmpty)
                  Text(
                    '@${user.username}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.bodySmall.copyWith(
                      color: context.colors.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                timeStr,
                style: context.bodySmall.copyWith(
                  color: context.colors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Icon(icon, size: 15, color: checkmarkColor),
            ],
          ),
        ],
      ),
    );
  }

  void _showMessageInfo(
    BuildContext context,
    MessageModel msg,
    bool isRecipientOnline,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final myId = (_chatBloc.state is ChatLoaded)
            ? (_chatBloc.state as ChatLoaded).myId
            : (getIt<StorageService>().getUserId() ?? '');
        final senderId = msg.senderId.isNotEmpty ? msg.senderId : myId;

        // Group participants resolution
        final List<UserModel> otherParticipants = [];
        if (widget.isGroup) {
          final parts = _groupParticipants
              .where((u) => u.id.isNotEmpty && u.id != senderId && u.id != myId)
              .toList();
          otherParticipants.addAll(parts);
          // If _groupParticipants had not populated yet, build from _groupParticipantNames
          if (otherParticipants.isEmpty && _groupParticipantNames.isNotEmpty) {
            _groupParticipantNames.forEach((id, name) {
              if (id.isNotEmpty && id != senderId && id != myId) {
                otherParticipants.add(
                  UserModel(
                    id: id,
                    username: name,
                    contactName: name,
                    profilePictureUrl: _groupParticipantProfilePics[id],
                  ),
                );
              }
            });
          }
        }

        // Categorize read, delivered, pending participants
        final List<UserModel> readParticipants = [];
        final List<UserModel> deliveredParticipants = [];
        final List<UserModel> pendingParticipants = [];

        final readSet = msg.readBy.map((id) => id.toLowerCase().trim()).toSet();
        final deliveredSet = msg.deliveredTo
            .map((id) => id.toLowerCase().trim())
            .toSet();

        if (widget.isGroup) {
          for (final user in otherParticipants) {
            final uIdLower = user.id.toLowerCase().trim();
            final uPhoneLower = user.phoneNumber.toLowerCase().trim();
            final uNameLower = (user.username ?? '').toLowerCase().trim();

            final isUserRead =
                (uIdLower.isNotEmpty && readSet.contains(uIdLower)) ||
                (uPhoneLower.isNotEmpty && readSet.contains(uPhoneLower)) ||
                (uNameLower.isNotEmpty && readSet.contains(uNameLower));

            final isUserDelivered =
                (uIdLower.isNotEmpty && deliveredSet.contains(uIdLower)) ||
                (uPhoneLower.isNotEmpty &&
                    deliveredSet.contains(uPhoneLower)) ||
                (uNameLower.isNotEmpty && deliveredSet.contains(uNameLower));

            if (isUserRead) {
              readParticipants.add(user);
            } else if (isUserDelivered) {
              deliveredParticipants.add(user);
            } else {
              pendingParticipants.add(user);
            }
          }
        } else {
          // Direct 1-to-1 chat
          for (final user in otherParticipants) {
            final uIdLower = user.id.toLowerCase().trim();
            final isUserRead =
                (uIdLower.isNotEmpty && readSet.contains(uIdLower)) ||
                msg.isRead;
            final isUserDelivered =
                isUserRead ||
                (uIdLower.isNotEmpty && deliveredSet.contains(uIdLower)) ||
                msg.isDelivered ||
                isRecipientOnline;

            if (isUserRead) {
              readParticipants.add(user);
            } else if (isUserDelivered) {
              deliveredParticipants.add(user);
            } else {
              pendingParticipants.add(user);
            }
          }
        }

        final isDelivered = widget.isGroup
            ? (readParticipants.isNotEmpty || deliveredParticipants.isNotEmpty)
            : (msg.isRead || msg.isDelivered || isRecipientOnline);
        final totalCount = otherParticipants.isNotEmpty
            ? otherParticipants.length
            : (widget.isGroup ? 0 : 1);

        const emeraldGreen = Color(0xFF00D084);
        const skyBlue = Color(0xFF34B7F1);
        final cardBg = isDark
            ? const Color(0xFF1E262C)
            : const Color(0xFFF4F7F9);
        final bubbleBg = isDark
            ? const Color(0xFF132B25)
            : context.colors.sentBubble;
        final borderColor = isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.black.withValues(alpha: 0.06);

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          decoration: BoxDecoration(
            color: context.colors.scaffoldBackground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 20,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Drag Handle
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(top: 12, bottom: 8),
                    decoration: BoxDecoration(
                      color: context.colors.textHint.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Header Bar
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: emeraldGreen.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.info_outline_rounded,
                          color: emeraldGreen,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Message info',
                              style: context.titleMedium.copyWith(
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                              ),
                            ),
                            Text(
                              widget.isGroup
                                  ? 'Group details ($totalCount members)'
                                  : 'Delivery & read receipts',
                              style: context.bodySmall.copyWith(
                                color: context.colors.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(sheetCtx).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          color: context.colors.textSecondary,
                          size: 22,
                        ),
                        splashRadius: 20,
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, thickness: 0.8),
                // Scrollable Content
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 1. Message Bubble Card Preview
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: bubbleBg,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: emeraldGreen.withValues(alpha: 0.2),
                              width: 0.8,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: context.colors.textPrimary.withValues(
                                  alpha: 0.04,
                                ),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (msg.mediaUrl != null ||
                                  msg.attachmentBytes != null ||
                                  msg.attachmentName != null) ...[
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: emeraldGreen.withValues(
                                          alpha: 0.15,
                                        ),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        msg.mediaType == 'image'
                                            ? Icons.image_rounded
                                            : msg.mediaType == 'video'
                                            ? Icons.videocam_rounded
                                            : (msg.mediaType == 'audio' ||
                                                  msg.mediaType == 'voice_note')
                                            ? Icons.audiotrack_rounded
                                            : Icons.insert_drive_file_rounded,
                                        color: emeraldGreen,
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        msg.attachmentName ??
                                            (msg.mediaType != null
                                                ? msg.mediaType!.toUpperCase()
                                                : 'Attachment'),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: context.bodyMedium.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (msg.content.isNotEmpty &&
                                    msg.content != msg.attachmentName)
                                  const SizedBox(height: 8),
                              ],
                              if (msg.content.isNotEmpty &&
                                  (msg.attachmentName == null ||
                                      msg.content != msg.attachmentName))
                                Text(
                                  msg.content,
                                  style: context.bodyLarge.copyWith(
                                    fontSize: 15,
                                    color: context.colors.textPrimary,
                                    height: 1.35,
                                  ),
                                ),
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  if (msg.isEdited) ...[
                                    Icon(
                                      Icons.edit_outlined,
                                      size: 12,
                                      color: context.colors.textSecondary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Edited  •  ',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: context.colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                  Text(
                                    _formatTime(
                                      msg.isEdited && msg.updatedAt.isNotEmpty
                                          ? msg.updatedAt
                                          : msg.createdAt,
                                    ),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: context.colors.textSecondary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    (widget.isGroup
                                            ? (readParticipants.length ==
                                                      totalCount &&
                                                  totalCount > 0)
                                            : (_isReadReceiptsEnabled()
                                                  ? msg.isRead
                                                  : false))
                                        ? Icons.done_all_rounded
                                        : (isDelivered
                                              ? Icons.done_all_rounded
                                              : Icons.done_rounded),
                                    size: 14,
                                    color:
                                        (widget.isGroup
                                            ? (readParticipants.length ==
                                                      totalCount &&
                                                  totalCount > 0)
                                            : (_isReadReceiptsEnabled()
                                                  ? msg.isRead
                                                  : false))
                                        ? skyBlue
                                        : (isDelivered
                                              ? emeraldGreen
                                              : context.colors.textSecondary),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),

                        // Section Label
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 8),
                          child: Text(
                            'MESSAGE STATUS',
                            style: context.bodySmall.copyWith(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                              color: context.colors.textSecondary,
                            ),
                          ),
                        ),

                        // 2. Status Timeline Card
                        Container(
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: borderColor, width: 0.8),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // 1. Read by Section
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color:
                                                (widget.isGroup
                                                    ? readParticipants
                                                          .isNotEmpty
                                                    : (_isReadReceiptsEnabled()
                                                          ? msg.isRead
                                                          : false))
                                                ? skyBlue.withValues(
                                                    alpha: 0.15,
                                                  )
                                                : context.colors.textHint
                                                      .withValues(alpha: 0.1),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            Icons.done_all_rounded,
                                            color:
                                                (widget.isGroup
                                                    ? readParticipants
                                                          .isNotEmpty
                                                    : (_isReadReceiptsEnabled()
                                                          ? msg.isRead
                                                          : false))
                                                ? skyBlue
                                                : context.colors.textHint,
                                            size: 18,
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                widget.isGroup
                                                    ? 'Read by'
                                                    : 'Read',
                                                style: context.titleSmall.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 15,
                                                  color:
                                                      (widget.isGroup
                                                          ? readParticipants
                                                                .isNotEmpty
                                                          : (_isReadReceiptsEnabled()
                                                                ? msg.isRead
                                                                : false))
                                                      ? skyBlue
                                                      : context
                                                            .colors
                                                            .textPrimary,
                                                ),
                                              ),
                                              if (widget.isGroup)
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 9,
                                                        vertical: 3,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        readParticipants
                                                            .isNotEmpty
                                                        ? skyBlue.withValues(
                                                            alpha: 0.15,
                                                          )
                                                        : context
                                                              .colors
                                                              .textHint
                                                              .withValues(
                                                                alpha: 0.1,
                                                              ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          12,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    '${readParticipants.length} of $totalCount',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color:
                                                          readParticipants
                                                              .isNotEmpty
                                                          ? skyBlue
                                                          : context
                                                                .colors
                                                                .textSecondary,
                                                    ),
                                                  ),
                                                )
                                              else if (msg.isRead)
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 7,
                                                        vertical: 2,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: skyBlue.withValues(
                                                      alpha: 0.15,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: const Text(
                                                    'Seen',
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: skyBlue,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    if (!widget.isGroup)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          left: 46,
                                        ),
                                        child: Text(
                                          msg.isRead
                                              ? _formatFullDateTime(
                                                  msg.updatedAt.isNotEmpty
                                                      ? msg.updatedAt
                                                      : msg.createdAt,
                                                )
                                              : 'Not read yet',
                                          style: context.bodyMedium.copyWith(
                                            color: msg.isRead
                                                ? context.colors.textSecondary
                                                : context.colors.textHint,
                                            fontSize: 13,
                                            fontStyle: msg.isRead
                                                ? FontStyle.normal
                                                : FontStyle.italic,
                                          ),
                                        ),
                                      )
                                    else if (readParticipants.isEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          left: 46,
                                        ),
                                        child: Text(
                                          'No one has read this message yet',
                                          style: context.bodyMedium.copyWith(
                                            color: context.colors.textHint,
                                            fontSize: 13,
                                            fontStyle: FontStyle.italic,
                                          ),
                                        ),
                                      )
                                    else
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          left: 46,
                                        ),
                                        child: Column(
                                          children: readParticipants
                                              .map(
                                                (u) => _buildMemberStatusTile(
                                                  context,
                                                  u,
                                                  _formatFullDateTime(
                                                    msg.updatedAt.isNotEmpty
                                                        ? msg.updatedAt
                                                        : msg.createdAt,
                                                  ),
                                                  skyBlue,
                                                  icon: Icons.done_all_rounded,
                                                ),
                                              )
                                              .toList(),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Divider(
                                height: 1,
                                thickness: 0.8,
                                color: borderColor,
                                indent: 56,
                              ),

                              // 2. Delivered to Section
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color:
                                                (widget.isGroup
                                                    ? deliveredParticipants
                                                          .isNotEmpty
                                                    : isDelivered)
                                                ? emeraldGreen.withValues(
                                                    alpha: 0.15,
                                                  )
                                                : context.colors.textHint
                                                      .withValues(alpha: 0.1),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            Icons.done_all_rounded,
                                            color:
                                                (widget.isGroup
                                                    ? deliveredParticipants
                                                          .isNotEmpty
                                                    : isDelivered)
                                                ? emeraldGreen
                                                : context.colors.textHint,
                                            size: 18,
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                widget.isGroup
                                                    ? 'Delivered to'
                                                    : 'Delivered',
                                                style: context.titleSmall
                                                    .copyWith(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 15,
                                                    ),
                                              ),
                                              if (widget.isGroup)
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 9,
                                                        vertical: 3,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        deliveredParticipants
                                                            .isNotEmpty
                                                        ? emeraldGreen
                                                              .withValues(
                                                                alpha: 0.15,
                                                              )
                                                        : context
                                                              .colors
                                                              .textHint
                                                              .withValues(
                                                                alpha: 0.1,
                                                              ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          12,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    '${deliveredParticipants.length} of $totalCount',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color:
                                                          deliveredParticipants
                                                              .isNotEmpty
                                                          ? emeraldGreen
                                                          : context
                                                                .colors
                                                                .textSecondary,
                                                    ),
                                                  ),
                                                )
                                              else if (isDelivered)
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 7,
                                                        vertical: 2,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: emeraldGreen
                                                        .withValues(
                                                          alpha: 0.15,
                                                        ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          6,
                                                        ),
                                                  ),
                                                  child: const Text(
                                                    'Delivered',
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: emeraldGreen,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    if (!widget.isGroup)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          left: 46,
                                        ),
                                        child: Text(
                                          isDelivered
                                              ? _formatFullDateTime(
                                                  msg.createdAt,
                                                )
                                              : 'Pending delivery',
                                          style: context.bodyMedium.copyWith(
                                            color: isDelivered
                                                ? context.colors.textSecondary
                                                : context.colors.textHint,
                                            fontSize: 13,
                                            fontStyle: isDelivered
                                                ? FontStyle.normal
                                                : FontStyle.italic,
                                          ),
                                        ),
                                      )
                                    else if (deliveredParticipants.isEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          left: 46,
                                        ),
                                        child: Text(
                                          readParticipants.length == totalCount
                                              ? 'All members have read this message'
                                              : 'Pending delivery to remaining members',
                                          style: context.bodyMedium.copyWith(
                                            color: context.colors.textSecondary,
                                            fontSize: 13,
                                            fontStyle: FontStyle.italic,
                                          ),
                                        ),
                                      )
                                    else
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          left: 46,
                                        ),
                                        child: Column(
                                          children: deliveredParticipants
                                              .map(
                                                (u) => _buildMemberStatusTile(
                                                  context,
                                                  u,
                                                  _formatFullDateTime(
                                                    msg.createdAt,
                                                  ),
                                                  emeraldGreen,
                                                  icon: Icons.done_all_rounded,
                                                ),
                                              )
                                              .toList(),
                                        ),
                                      ),
                                  ],
                                ),
                              ),

                              // 3. Pending Section (for group chats when some members haven't received it yet)
                              if (widget.isGroup &&
                                  pendingParticipants.isNotEmpty) ...[
                                Divider(
                                  height: 1,
                                  thickness: 0.8,
                                  color: borderColor,
                                  indent: 56,
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(8),
                                            decoration: BoxDecoration(
                                              color: context.colors.textHint
                                                  .withValues(alpha: 0.1),
                                              shape: BoxShape.circle,
                                            ),
                                            child: Icon(
                                              Icons.done_rounded,
                                              color: context.colors.textHint,
                                              size: 18,
                                            ),
                                          ),
                                          const SizedBox(width: 14),
                                          Expanded(
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Text(
                                                  'Pending',
                                                  style: context.titleSmall
                                                      .copyWith(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 15,
                                                        color: context
                                                            .colors
                                                            .textSecondary,
                                                      ),
                                                ),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 9,
                                                        vertical: 3,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: context
                                                        .colors
                                                        .textHint
                                                        .withValues(alpha: 0.1),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          12,
                                                        ),
                                                  ),
                                                  child: Text(
                                                    '${pendingParticipants.length} of $totalCount',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: context
                                                          .colors
                                                          .textSecondary,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          left: 46,
                                        ),
                                        child: Column(
                                          children: pendingParticipants
                                              .map(
                                                (u) => _buildMemberStatusTile(
                                                  context,
                                                  u,
                                                  'Pending...',
                                                  context.colors.textHint,
                                                  icon: Icons.done_rounded,
                                                ),
                                              )
                                              .toList(),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],

                              Divider(
                                height: 1,
                                thickness: 0.8,
                                color: borderColor,
                                indent: 56,
                              ),

                              // 4. Sent Section
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: emeraldGreen.withValues(
                                          alpha: 0.15,
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.check_rounded,
                                        color: emeraldGreen,
                                        size: 18,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Sent',
                                            style: context.titleSmall.copyWith(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                            ),
                                          ),
                                          const SizedBox(height: 3),
                                          Text(
                                            _formatFullDateTime(msg.createdAt),
                                            style: context.bodyMedium.copyWith(
                                              color:
                                                  context.colors.textSecondary,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Extra Badges / Security details
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 13,
                              color: context.colors.textHint,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'End-to-end encrypted',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: context.colors.textHint,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _formatFullDateTime(String timestamp) {
    try {
      DateTime date;
      final parsedInt = int.tryParse(timestamp);
      if (parsedInt != null) {
        if (timestamp.length <= 10) {
          date = DateTime.fromMillisecondsSinceEpoch(
            parsedInt * 1000,
          ).toLocal();
        } else {
          date = DateTime.fromMillisecondsSinceEpoch(parsedInt).toLocal();
        }
      } else {
        date = DateTime.parse(timestamp).toLocal();
      }
      final months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      final monthName = months[date.month - 1];
      final hour = date.hour > 12
          ? date.hour - 12
          : (date.hour == 0 ? 12 : date.hour);
      final minute = date.minute.toString().padLeft(2, '0');
      final period = date.hour >= 12 ? 'PM' : 'AM';
      return '$monthName ${date.day}, ${date.year} at $hour:$minute $period';
    } catch (e) {
      return timestamp;
    }
  }

  Future<void> _sendForwardSocketMessage(
    ChatSocketRepository repo,
    String conversationId,
    MessageModel msg, {
    String? recipientId,
  }) async {
    final effectiveShare = msg.allowShare;
    final effectiveDownload = msg.allowDownload;
    final effectiveView = msg.allowView;

    final storage = getIt<StorageService>();
    await storage.markMediaAsNotOwned(msg.id);
    if (msg.mediaUrl != null && msg.mediaUrl!.isNotEmpty) {
      await storage.markMediaAsNotOwned(msg.mediaUrl!);
    }
    if (msg.attachmentName != null && msg.attachmentName!.isNotEmpty) {
      await storage.markMediaAsNotOwned(msg.attachmentName!);
    }

    if (recipientId != null && recipientId.isNotEmpty) {
      final resolvedMediaId =
          SecureAttachmentService.findMediaId(msg.mediaUrl) ??
          SecureAttachmentService.findMediaId(msg.attachmentName);
      if (resolvedMediaId != null && resolvedMediaId.isNotEmpty) {
        try {
          await getIt<ChatRepository>().shareMedia(
            mediaId: resolvedMediaId,
            granteeId: recipientId,
            canView: effectiveView,
            canDownload: effectiveDownload,
            canShare: effectiveShare,
          );
        } catch (e) {
          debugPrint('Fallback forward shareMedia error: $e');
        }
      }
    }

    repo.sendMessage(
      conversationId: conversationId,
      type: msg.mediaType ?? 'text',
      text: msg.content,
      fileKey: msg.mediaUrl,
      fileName: msg.attachmentName,
      fileSize: msg.fileSize,
      mimeType: msg.attachmentName != null
          ? _getMimeType(msg.attachmentName!, msg.mediaType ?? 'file')
          : null,
      isForwarded: true,
      forwardedFromMessageId: msg.id,
      security: {
        'allowShare': effectiveShare,
        'allowDownload': effectiveDownload,
        'allowView': effectiveView,
      },
      viewControl: {
        'allowShare': effectiveShare,
        'allowDownload': effectiveDownload,
        'allowView': effectiveView,
      },
    );

    final MessageModel forwardMsg = MessageModel(
      id: 'temp_${DateTime.now().millisecondsSinceEpoch}',
      conversationId: conversationId,
      senderId: storage.getUserId() ?? '',
      content: msg.content,
      mediaUrl: msg.mediaUrl,
      mediaType: msg.mediaType ?? 'text',
      messageType: msg.mediaType ?? 'text',
      attachmentName: msg.attachmentName,
      fileSize: msg.fileSize,
      allowShare: effectiveShare,
      allowDownload: effectiveDownload,
      allowView: effectiveView,
      isForwarded: true,
      forwardedFromMessageId: msg.id,
      isDeleted: false,
      createdAt: DateTime.now().toIso8601String(),
      updatedAt: DateTime.now().toIso8601String(),
    );
    try {
      final confirmed = await getIt<ChatRepository>().sendMessageAndGetResult(
        forwardMsg,
      );
      final msgToCache = (confirmed ?? forwardMsg).copyWith(
        allowView: effectiveView,
        allowDownload: effectiveDownload,
        allowShare: effectiveShare,
        isForwarded: true,
        forwardedFromMessageId: msg.id,
      );
      await storage.markMediaAsNotOwned(msgToCache.id);
      await storage.saveSenderMediaPermissions(
        msgToCache.id,
        allowView: effectiveView,
        allowDownload: effectiveDownload,
        allowShare: effectiveShare,
      );
      await ChatMessageCacheHelper.appendRawMessage(
        conversationId,
        msgToCache.toJson(),
      );
      if (getIt.isRegistered<ChatsBloc>()) {
        getIt<ChatsBloc>().add(
          NewMessageReceived(
            conversationId: conversationId,
            lastMessage: LastMessageModel.fromJson(msgToCache.toJson()),
            updatedAt: DateTime.now().toIso8601String(),
          ),
        );
      }
    } catch (_) {}
  }

  void _showForwardBottomSheet(BuildContext context, MessageModel msg) async {
    final myId = getIt<StorageService>().getUserId() ?? '';
    final bool isFileOwner =
        _isMessageFromMe(msg, myId) &&
        !msg.isForwarded &&
        (msg.forwardedFromMessageId == null ||
            msg.forwardedFromMessageId!.isEmpty);
    if (!msg.allowShare && !isFileOwner) {
      context.showErrorNotification(
        'Sharing has been turned off for this file by the owner.',
      );
      return;
    }
    final messageId = msg.id;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    final contacts = await _getForwardContacts();

    if (context.mounted) {
      Navigator.pop(context);
    }

    if (contacts.isEmpty) {
      if (context.mounted) {
        context.showInfoNotification('No contacts available for forwarding');
      }
      return;
    }

    if (context.mounted) {
      final Set<UserModel> selectedUsers = {};
      final bool isMediaMessage =
          (msg.mediaUrl != null && msg.mediaUrl!.isNotEmpty) ||
          (msg.attachmentName != null && msg.attachmentName!.isNotEmpty) ||
          msg.messageType == 'image' ||
          msg.messageType == 'video' ||
          msg.messageType == 'audio' ||
          msg.messageType == 'document' ||
          msg.messageType == 'file' ||
          msg.mediaType == 'image' ||
          msg.mediaType == 'video' ||
          msg.mediaType == 'audio' ||
          msg.mediaType == 'document' ||
          msg.mediaType == 'file';

      StreamSubscription? contactsSub;
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (bottomSheetCtx) {
          List<UserModel> localContacts = List.from(contacts);
          bool isSyncing = false;
          String forwardSearchQuery = '';

          final bool canGrantView = isFileOwner || msg.allowView;
          final bool canGrantDownload = isFileOwner || msg.allowDownload;
          final bool canGrantShare = isFileOwner || msg.allowShare;

          // Recommended least-privilege defaults: View ON when allowed, Download OFF, Share OFF
          bool canViewToggle = canGrantView;
          bool canDownloadToggle = false;
          bool canShareToggle = false;

          return StatefulBuilder(
            builder: (context, setModalState) {
              return Material(
                color: context.colors.scaffoldBackground,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                child: Container(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).viewInsets.bottom,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CommonSpaces.h16,
                      Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: context.colors.textSecondary.withValues(
                            alpha: 0.2,
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      CommonSpaces.h16,
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isMediaMessage
                                        ? 'Share File${msg.attachmentName != null && msg.attachmentName!.isNotEmpty ? ': ${msg.attachmentName}' : ''}'
                                        : 'Forward Message',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.titleLarge.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: context.colors.textPrimary,
                                    ),
                                  ),
                                  if (selectedUsers.isNotEmpty)
                                    Text(
                                      '${selectedUsers.length}/5 selected',
                                      style: context.bodySmall.copyWith(
                                        color: selectedUsers.length >= 5
                                            ? context.colors.error
                                            : context.colors.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.share_outlined, size: 20),
                              tooltip: 'Share via other apps',
                              onPressed: () async {
                                Navigator.pop(bottomSheetCtx);
                                _shareMessageExternally(msg);
                              },
                            ),
                            IconButton(
                              onPressed: isSyncing
                                  ? null
                                  : () {
                                      setModalState(() {
                                        isSyncing = true;
                                      });
                                      final bloc = getIt<ContactsBloc>();
                                      bloc.add(const SyncContactsEvent());
                                      contactsSub?.cancel();
                                      contactsSub = bloc.stream.listen((
                                        contactsState,
                                      ) async {
                                        if (contactsState is ContactsLoaded) {
                                          contactsSub?.cancel();
                                          final updated =
                                              await _getForwardContacts();
                                          setModalState(() {
                                            localContacts = updated;
                                            isSyncing = false;
                                          });
                                        } else if (contactsState
                                            is ContactsFailure) {
                                          contactsSub?.cancel();
                                          setModalState(() {
                                            isSyncing = false;
                                          });
                                          if (context.mounted) {
                                            context.showErrorNotification(
                                              'Sync failed: ${contactsState.errorMessage}',
                                            );
                                          }
                                        }
                                      });
                                    },
                              icon: isSyncing
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Icon(
                                      Icons.refresh,
                                      color: context.colors.primary,
                                    ),
                              tooltip: 'Sync Contacts',
                            ),
                            IconButton(
                              onPressed: () {
                                contactsSub?.cancel();
                                Navigator.pop(bottomSheetCtx);
                              },
                              icon: Icon(
                                Icons.close,
                                color: context.colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Divider(
                        color: context.colors.textSecondary.withValues(
                          alpha: 0.1,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 6,
                        ),
                        child: Container(
                          decoration: BoxDecoration(
                            color: context.colors.border.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: TextField(
                            decoration: InputDecoration(
                              hintText: 'Search contacts...',
                              hintStyle: context.bodySmall.copyWith(
                                color: context.colors.textSecondary,
                              ),
                              prefixIcon: Icon(
                                Icons.search_rounded,
                                size: 20,
                                color: context.colors.textSecondary,
                              ),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                            ),
                            onChanged: (val) {
                              setModalState(() {
                                forwardSearchQuery = val.trim();
                              });
                            },
                          ),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxHeight:
                              MediaQuery.of(context).size.height *
                              (isMediaMessage ? 0.30 : 0.45),
                        ),
                        child: Builder(
                          builder: (context) {
                            final filtered = localContacts.where((u) {
                              return u.displayName.toLowerCase().contains(
                                    forwardSearchQuery.toLowerCase(),
                                  ) ||
                                  (u.phoneNumber.isNotEmpty &&
                                      u.phoneNumber.contains(
                                        forwardSearchQuery,
                                      )) ||
                                  (u.about != null &&
                                      u.about!.toLowerCase().contains(
                                        forwardSearchQuery.toLowerCase(),
                                      ));
                            }).toList();

                            if (filtered.isEmpty) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 24,
                                ),
                                child: Center(
                                  child: Text(
                                    forwardSearchQuery.isNotEmpty
                                        ? 'No contacts found'
                                        : 'No contacts available',
                                    style: context.bodySmall.copyWith(
                                      color: context.colors.textSecondary,
                                    ),
                                  ),
                                ),
                              );
                            }

                            return ListView.builder(
                              shrinkWrap: true,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final user = filtered[index];
                                final name = user.displayName;
                                final isSelected = selectedUsers.any(
                                  (u) => u.id == user.id,
                                );
                                final hasAvatar =
                                    user.profilePictureUrl != null &&
                                    user.profilePictureUrl!.trim().isNotEmpty;

                                return ListTile(
                                  onTap: () {
                                    setModalState(() {
                                      if (isSelected) {
                                        selectedUsers.removeWhere(
                                          (u) => u.id == user.id,
                                        );
                                      } else {
                                        if (selectedUsers.length < 5) {
                                          selectedUsers.add(user);
                                        } else {
                                          context.showInfoNotification(
                                            'Maximum 5 members allowed',
                                          );
                                        }
                                      }
                                    });
                                  },
                                  leading: Stack(
                                    children: [
                                      CircleAvatar(
                                        radius: 22,
                                        backgroundColor: context.colors.primary
                                            .withValues(alpha: 0.12),
                                        backgroundImage: hasAvatar
                                            ? CachedNetworkImageProvider(
                                                user.profilePictureUrl!.trim(),
                                              )
                                            : null,
                                        onBackgroundImageError: hasAvatar
                                            ? (e, s) {}
                                            : null,
                                        child: !hasAvatar
                                            ? Text(
                                                name.isNotEmpty
                                                    ? name[0].toUpperCase()
                                                    : '?',
                                                style: TextStyle(
                                                  color: context.colors.primary,
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16,
                                                ),
                                              )
                                            : null,
                                      ),
                                      if (isSelected)
                                        Positioned(
                                          right: 0,
                                          bottom: 0,
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: context.colors.primary,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: context
                                                    .colors
                                                    .scaffoldBackground,
                                                width: 2,
                                              ),
                                            ),
                                            child: const Icon(
                                              Icons.check,
                                              size: 12,
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  title: Text(
                                    name,
                                    style: context.bodyLarge.copyWith(
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.w600,
                                      color: isSelected
                                          ? context.colors.primary
                                          : context.colors.textPrimary,
                                    ),
                                  ),
                                  subtitle: Text(
                                    user.about ??
                                        'Hey there! I am using S-CHAT.',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.bodySmall.copyWith(
                                      color: context.colors.textSecondary,
                                    ),
                                  ),
                                  trailing: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isSelected
                                          ? context.colors.primary
                                          : Colors.transparent,
                                      border: Border.all(
                                        color: isSelected
                                            ? context.colors.primary
                                            : context.colors.textSecondary
                                                  .withValues(alpha: 0.4),
                                        width: 2,
                                      ),
                                    ),
                                    child: isSelected
                                        ? const Center(
                                            child: Icon(
                                              Icons.check_rounded,
                                              color: Colors.white,
                                              size: 14,
                                            ),
                                          )
                                        : null,
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                      if (isMediaMessage) ...[
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 8,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.shield_outlined,
                                        size: 16,
                                        color: context.colors.primary,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Permissions for Recipient:',
                                        style: context.titleSmall.copyWith(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          color: context.colors.textPrimary,
                                        ),
                                      ),
                                    ],
                                  ),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: () {
                                      Navigator.pop(bottomSheetCtx);
                                      String? cachedMediaId =
                                          SecureAttachmentService.findMediaId(
                                            msg.mediaUrl,
                                          ) ??
                                          SecureAttachmentService.findMediaId(
                                            msg.id,
                                          ) ??
                                          SecureAttachmentService.findMediaId(
                                            msg.attachmentName,
                                          );
                                      final idToUse =
                                          (cachedMediaId != null &&
                                              cachedMediaId.isNotEmpty)
                                          ? cachedMediaId
                                          : msg.id;
                                      if (getIt.isRegistered<StorageService>() &&
                                          !getIt<StorageService>().isPaidPlan()) {
                                        UpgradePlanBottomSheet.show(
                                          context,
                                          featureName: 'Shared File Logs',
                                          description:
                                              'Upgrade your plan to view detailed file share logs, lineage tracking, and recipient access history.',
                                        );
                                        return;
                                      }
                                      MediaProtectionBottomSheet.show(
                                        context,
                                        mediaId: idToUse,
                                        fileName: msg.attachmentName,
                                        messageId: msg.id,
                                        recipientId: widget.recipientId,
                                        initialAllowView: msg.allowView,
                                        initialAllowDownload: msg.allowDownload,
                                        initialAllowShare: msg.allowShare,
                                        onPermissionsChanged: (v, d, s) {
                                          _chatBloc.add(
                                            UpdateAttachmentPermissionsEvent(
                                              messageId: msg.id,
                                              conversationId:
                                                  widget.conversationId,
                                              allowShare: s,
                                              allowDownload: d,
                                              allowView: v,
                                            ),
                                          );
                                        },
                                      );
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 2,
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            Icons.account_tree_outlined,
                                            size: 14,
                                            color: context.colors.primary,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            'Manage Access',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: context.colors.primary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Container(
                                decoration: BoxDecoration(
                                  color: context.colors.isDark
                                      ? const Color(0xFF1E2830)
                                      : const Color(0xFFF7F9F8),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: context.colors.isDark
                                        ? const Color(0xFF2A3630)
                                        : const Color(0xFFE8ECE9),
                                  ),
                                ),
                                child: Material(
                                  color: Colors.transparent,
                                  child: Column(
                                    children: [
                                      SwitchListTile(
                                        dense: true,
                                        title: const Text(
                                          'Allow View',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                        subtitle: Text(
                                          canGrantView
                                              ? 'Permits opening and viewing the file'
                                              : 'View restricted by sender',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: canGrantView
                                                ? null
                                                : context.colors.error,
                                          ),
                                        ),
                                        value: canViewToggle,
                                        activeThumbColor:
                                            context.colors.primary,
                                        activeTrackColor: context.colors.primary
                                            .withValues(alpha: 0.4),
                                        onChanged: canGrantView
                                            ? (val) {
                                                setModalState(() {
                                                  canViewToggle = val;
                                                });
                                              }
                                            : null,
                                      ),
                                      const Divider(height: 1),
                                      SwitchListTile(
                                        dense: true,
                                        title: const Text(
                                          'Allow Download',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                        subtitle: Text(
                                          canGrantDownload
                                              ? 'Allows saving to local device storage'
                                              : 'Download restricted by original sender',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: canGrantDownload
                                                ? null
                                                : context.colors.error,
                                          ),
                                        ),
                                        value: canDownloadToggle,
                                        activeThumbColor:
                                            context.colors.primary,
                                        activeTrackColor: context.colors.primary
                                            .withValues(alpha: 0.4),
                                        onChanged: canGrantDownload
                                            ? (val) {
                                                setModalState(() {
                                                  canDownloadToggle = val;
                                                });
                                              }
                                            : null,
                                      ),
                                      const Divider(height: 1),
                                      SwitchListTile(
                                        dense: true,
                                        title: const Text(
                                          'Allow Re-sharing / Forwarding',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            fontSize: 13,
                                          ),
                                        ),
                                        subtitle: Text(
                                          canGrantShare
                                              ? 'Allows forwarding to other contacts'
                                              : 'Forwarding restricted by original sender',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: canGrantShare
                                                ? null
                                                : context.colors.error,
                                          ),
                                        ),
                                        value: canShareToggle,
                                        activeThumbColor:
                                            context.colors.primary,
                                        activeTrackColor: context.colors.primary
                                            .withValues(alpha: 0.4),
                                        onChanged: canGrantShare
                                            ? (val) {
                                                setModalState(() {
                                                  canShareToggle = val;
                                                });
                                              }
                                            : null,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 16,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: () {
                                  contactsSub?.cancel();
                                  Navigator.pop(bottomSheetCtx);
                                },
                                child: Text(
                                  'Cancel',
                                  style: TextStyle(
                                    color: context.colors.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: context.colors.primary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: selectedUsers.isEmpty
                                    ? null
                                    : () async {
                                        Navigator.pop(bottomSheetCtx);

                                        context.showInfoNotification(
                                          'Forwarding to ${selectedUsers.length} contacts...',
                                        );

                                        for (final user in selectedUsers) {
                                          try {
                                            final dashboardRepo =
                                                getIt<DashboardRepository>();
                                            final chatRepo =
                                                getIt<ChatRepository>();
                                            final socketRepo =
                                                getIt<ChatSocketRepository>();
                                            final result = await dashboardRepo
                                                .startDirectChat(user.id);

                                            ChatModel? targetChat;
                                            result.when(
                                              success: (c) => targetChat = c,
                                              failure: (err, code) => debugPrint(
                                                'Failed to resolve direct chat for ${user.id}: $err ($code)',
                                              ),
                                            );
                                            if (targetChat == null) continue;
                                            final chat = targetChat!;

                                            final storage =
                                                getIt<StorageService>();
                                            final effectiveView = isMediaMessage
                                                ? canViewToggle
                                                : msg.allowView;
                                            final effectiveDownload =
                                                isMediaMessage
                                                ? canDownloadToggle
                                                : msg.allowDownload;
                                            final effectiveShare =
                                                isMediaMessage
                                                ? canShareToggle
                                                : msg.allowShare;

                                            // Grant file share permissions on backend first so downstream access tree is maintained
                                            String? resolvedMediaId =
                                                SecureAttachmentService.findMediaId(
                                                  msg.mediaUrl,
                                                ) ??
                                                SecureAttachmentService.findMediaId(
                                                  msg.id,
                                                ) ??
                                                SecureAttachmentService.findMediaId(
                                                  msg.attachmentName,
                                                );
                                            final targetMediaId =
                                                (resolvedMediaId != null &&
                                                    resolvedMediaId.isNotEmpty)
                                                ? resolvedMediaId
                                                : messageId;
                                            if (targetMediaId.isNotEmpty) {
                                              try {
                                                await chatRepo.shareMedia(
                                                  mediaId: targetMediaId,
                                                  granteeId: user.id,
                                                  canView: effectiveView,
                                                  canDownload:
                                                      effectiveDownload,
                                                  canShare: effectiveShare,
                                                );
                                              } catch (e) {
                                                debugPrint(
                                                  'Forward shareMedia warning: $e',
                                                );
                                              }
                                            }

                                            if (messageId.isNotEmpty &&
                                                !messageId.startsWith(
                                                  'temp_',
                                                )) {
                                              try {
                                                final fwdRes = await chatRepo
                                                    .forwardMessage(
                                                      messageId: messageId,
                                                      targetConversationId:
                                                          chat.id,
                                                    );
                                                String? newId;
                                                Map<String, dynamic>? newMsgMap;
                                                if (fwdRes is Map) {
                                                  final rawNewMsg =
                                                      fwdRes['message'] ??
                                                      fwdRes['data'] ??
                                                      fwdRes;
                                                  if (rawNewMsg is Map) {
                                                    newMsgMap =
                                                        Map<
                                                          String,
                                                          dynamic
                                                        >.from(rawNewMsg);
                                                    newId =
                                                        (newMsgMap['id'] ??
                                                                newMsgMap['_id'] ??
                                                                newMsgMap['messageId'])
                                                            ?.toString();
                                                    if (newId != null &&
                                                        newId.isNotEmpty) {
                                                      await storage
                                                          .saveSenderMediaPermissions(
                                                            newId,
                                                            allowView:
                                                                effectiveView,
                                                            allowDownload:
                                                                effectiveDownload,
                                                            allowShare:
                                                                effectiveShare,
                                                          );
                                                      await storage
                                                          .markMediaAsNotOwned(
                                                            newId,
                                                          );
                                                    }
                                                  }
                                                }

                                                // Persist owner's permissions onto the newly created forwarded message
                                                if (newId != null &&
                                                    newId.isNotEmpty) {
                                                  try {
                                                    await chatRepo
                                                        .updateMessageSecurity(
                                                          newId,
                                                          allowShare:
                                                              effectiveShare,
                                                          allowDownload:
                                                              effectiveDownload,
                                                          allowView:
                                                              effectiveView,
                                                        );
                                                  } catch (_) {}
                                                  socketRepo.editMessage(
                                                    messageId: newId,
                                                    conversationId: chat.id,
                                                    security: {
                                                      'isLocked': false,
                                                      'accessUsers': [],
                                                      'allowShare':
                                                          effectiveShare,
                                                      'allowDownload':
                                                          effectiveDownload,
                                                      'allowView':
                                                          effectiveView,
                                                    },
                                                  );
                                                }

                                                // Immediately cache and update ChatsBloc so target conversation reflects the forwarded file
                                                if (newMsgMap != null) {
                                                  newMsgMap['isForwarded'] =
                                                      true;
                                                  newMsgMap['forwardedFromMessageId'] =
                                                      messageId;
                                                  newMsgMap['security'] = {
                                                    'isLocked': false,
                                                    'accessUsers': [],
                                                    'allowView': effectiveView,
                                                    'allowDownload':
                                                        effectiveDownload,
                                                    'allowShare':
                                                        effectiveShare,
                                                  };
                                                  await ChatMessageCacheHelper.appendRawMessage(
                                                    chat.id,
                                                    newMsgMap,
                                                  );
                                                  if (getIt
                                                      .isRegistered<
                                                        ChatsBloc
                                                      >()) {
                                                    getIt<ChatsBloc>().add(
                                                      NewMessageReceived(
                                                        conversationId: chat.id,
                                                        lastMessage:
                                                            LastMessageModel.fromJson(
                                                              newMsgMap,
                                                            ),
                                                        updatedAt: DateTime.now()
                                                            .toIso8601String(),
                                                      ),
                                                    );
                                                  }
                                                }

                                                // Broadcast inherited permissions to target conversation over socket (by newId only so original message isn't downgraded)
                                                if (newId != null &&
                                                    newId.isNotEmpty) {
                                                  socketRepo.sendFileAction(
                                                    type:
                                                        'media_permissions_updated',
                                                    conversationId: chat.id,
                                                    messageId: newId,
                                                    fileKey: '',
                                                    permissions: {
                                                      'allowView':
                                                          effectiveView,
                                                      'allowDownload':
                                                          effectiveDownload,
                                                      'allowShare':
                                                          effectiveShare,
                                                      'can_view': effectiveView,
                                                      'can_download':
                                                          effectiveDownload,
                                                      'can_share':
                                                          effectiveShare,
                                                    },
                                                  );
                                                }
                                                continue;
                                              } catch (e) {
                                                debugPrint(
                                                  'Forward API failed fallback to socket: $e',
                                                );
                                                final errStr = e
                                                    .toString()
                                                    .toLowerCase();
                                                if (errStr.contains(
                                                      'sharing',
                                                    ) ||
                                                    errStr.contains(
                                                      'disabled',
                                                    ) ||
                                                    errStr.contains(
                                                      'turned off',
                                                    ) ||
                                                    errStr.contains('403') ||
                                                    errStr.contains(
                                                      'forbidden',
                                                    )) {
                                                  if (context.mounted) {
                                                    context.showErrorNotification(
                                                      'Sharing has been turned off for this file by the owner.',
                                                    );
                                                  }
                                                  continue; // Do NOT fall back to socket, abort forwarding
                                                }
                                              }
                                            }
                                            // Send socket message only if API is skipped (temp message) or fails
                                            await _sendForwardSocketMessage(
                                              socketRepo,
                                              chat.id,
                                              msg,
                                              recipientId: user.id,
                                            );
                                          } catch (e) {
                                            debugPrint(
                                              'Error forwarding to ${user.username}: $e',
                                            );
                                          }
                                        }
                                        if (getIt.isRegistered<ChatsBloc>()) {
                                          getIt<ChatsBloc>().add(
                                            const FetchChats(),
                                          );
                                        }
                                        if (context.mounted) {
                                          context.showSuccessNotification(
                                            'Message forwarded successfully',
                                          );
                                        }
                                      },
                                child: Text(
                                  selectedUsers.isEmpty
                                      ? (isMediaMessage
                                            ? 'Select Recipient'
                                            : 'Select Contacts')
                                      : (isMediaMessage
                                            ? 'Send File (${selectedUsers.length})'
                                            : 'Send to ${selectedUsers.length} Contact${selectedUsers.length > 1 ? 's' : ''}'),
                                  style: context.bodyLarge.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ).then((_) {
        contactsSub?.cancel();
      });
    }
  }

  Future<void> _shareMessageExternally(MessageModel msg) async {
    try {
      final path = msg.mediaUrl;
      if (path == null || path.isEmpty) {
        if (msg.content.isNotEmpty) {
          await Share.share(msg.content);
        }
        return;
      }
      final clean =
          msg.attachmentName ??
          (msg.mediaType == 'video' ? 'video.mp4' : 'file');
      String? localPath =
          SecureAttachmentService.findCachedLocalPath(path) ??
          SecureAttachmentService.findLocalFile(
            pathOrKey: path,
            fileName: clean,
          );
      if (localPath != null && File(localPath).existsSync()) {
        final isEnc =
            localPath.toLowerCase().endsWith('.enc') ||
            (!kIsWeb && SecureAttachmentService.isFileEncryptedSync(localPath));
        if (isEnc) {
          final decFile = await getIt<SecureAttachmentService>()
              .decryptToTemporaryFile(
                encryptedFilePath: localPath,
                originalFileName: clean,
              );
          localPath = decFile.path;
        }
        await Share.shareXFiles([
          XFile(localPath, name: clean),
        ], text: msg.content.isNotEmpty ? msg.content : null);
      } else {
        context.showInfoNotification(
          'Please download the file first before sharing to external apps',
        );
      }
    } catch (e) {
      debugPrint('Error sharing message externally: $e');
    }
  }

  void _showDeleteDialog(BuildContext context, List<MessageModel> messages) {
    final myId = (_chatBloc.state as ChatLoaded).myId;
    final now = DateTime.now();
    final allFromMe =
        messages.isNotEmpty && messages.every((msg) => msg.senderId == myId);

    // In one-to-one messages, allow delete for everyone option within 6 hours. After that, only delete for me.
    final maxAllowedDuration = widget.isGroup
        ? const Duration(minutes: 90)
        : const Duration(hours: 6);

    final allWithinAllowedTime =
        messages.isNotEmpty &&
        messages.every((msg) {
          if (msg.createdAt.isEmpty) return true; // newly sent message
          final msgDate = _parseMessageDate(msg.createdAt);
          if (msgDate == null) return true;
          return now.difference(msgDate) <= maxAllowedDuration;
        });
    final canDeleteForEveryone = allFromMe && allWithinAllowedTime;

    showDialog(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          backgroundColor: context.colors.scaffoldBackground,
          title: Text(
            'Delete Message${messages.length > 1 ? "s" : ""}',
            style: context.titleLarge.copyWith(fontWeight: FontWeight.bold),
          ),
          content: Text(
            'Are you sure you want to delete ${messages.length > 1 ? "these messages" : "this message"}?',
            style: context.bodyMedium,
          ),
          actions: [
            TextButton(
              child: Text(
                'Cancel',
                style: TextStyle(color: context.colors.textSecondary),
              ),
              onPressed: () => Navigator.pop(dialogCtx),
            ),
            TextButton(
              child: Text(
                'Delete for me',
                style: TextStyle(color: context.colors.error),
              ),
              onPressed: () {
                Navigator.pop(dialogCtx);
                final ids = messages.map((m) => m.id).toList();
                _chatBloc.add(
                  DeleteMessagesEvent(
                    messageIds: ids,
                    conversationId: widget.conversationId,
                    deleteType: 'me',
                  ),
                );
                if (getIt.isRegistered<ChatsBloc>()) {
                  for (final id in ids) {
                    getIt<ChatsBloc>().add(
                      MessageDeleted(
                        conversationId: widget.conversationId,
                        messageId: id,
                      ),
                    );
                  }
                }
                setState(() {
                  _reactionMenuMessage = null;
                  _selectedMessageIds.clear();
                });
              },
            ),
            if (canDeleteForEveryone)
              TextButton(
                child: Text(
                  'Delete for everyone',
                  style: TextStyle(
                    color: context.colors.error,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                onPressed: () {
                  if (getIt.isRegistered<StorageService>() &&
                      !getIt<StorageService>().isPaidPlan()) {
                    Navigator.pop(dialogCtx);
                    UpgradePlanBottomSheet.show(
                      context,
                      featureName: 'Delete for Everyone',
                      description:
                          'Upgrade your plan to delete messages for everyone. Free plan users cannot delete messages for everyone.',
                    );
                    return;
                  }
                  Navigator.pop(dialogCtx);
                  final ids = messages.map((m) => m.id).toList();
                  _chatBloc.add(
                    DeleteMessagesEvent(
                      messageIds: ids,
                      conversationId: widget.conversationId,
                      deleteType: 'everyone',
                    ),
                  );
                  if (getIt.isRegistered<ChatsBloc>()) {
                    for (final id in ids) {
                      getIt<ChatsBloc>().add(
                        MessageDeleted(
                          conversationId: widget.conversationId,
                          messageId: id,
                        ),
                      );
                    }
                  }
                  setState(() {
                    _reactionMenuMessage = null;
                    _selectedMessageIds.clear();
                  });
                },
              ),
          ],
        );
      },
    );
  }

  Future<void> _checkIfAdmin() async {
    if (!widget.isGroup) return;
    try {
      final repo = getIt<ChatRepository>();
      final data = await repo.getGroupDetails(widget.conversationId);
      final myId = getIt<StorageService>().getUserId() ?? '';
      final participantsData = data['participants'];
      bool isAdmin = false;
      final Map<String, String> namesMap = {};
      final Map<String, String?> picsMap = {};
      final List<UserModel> participantsList = [];
      if (participantsData is List) {
        for (var p in participantsData) {
          if (p is Map) {
            final userJson = p['user'] ?? p;
            if (userJson is Map) {
              final user = UserModel.fromJson(
                Map<String, dynamic>.from(userJson),
              );
              if (user.id.isNotEmpty) {
                namesMap[user.id] = user.displayName;
                if (user.profilePictureUrl != null &&
                    user.profilePictureUrl!.isNotEmpty) {
                  picsMap[user.id] = user.profilePictureUrl;
                }
                if (user.id != myId) {
                  participantsList.add(user);
                }
              }
              if (user.id == myId && p['is_admin'] == true) {
                isAdmin = true;
              }
            }
          }
        }
      }
      final bool onlyAdmins =
          data['only_admins_send_messages'] == true ||
          data['onlyAdminsSendMessages'] == true;
      if (mounted) {
        setState(() {
          _isAdmin = isAdmin;
          _onlyAdminsSendMessages = onlyAdmins;
          _groupParticipantNames = namesMap;
          _groupParticipantProfilePics = picsMap;
          _groupParticipants = participantsList;
        });
      }
    } catch (e) {
      debugPrint('Error loading group details: $e');
    }
  }

  String _resolveSenderName(String senderId, [String? fallbackSenderName]) {
    final myId = getIt<StorageService>().getUserId() ?? '';
    if (senderId.isNotEmpty && senderId == myId) {
      return 'You';
    }
    if (fallbackSenderName != null && fallbackSenderName.trim().isNotEmpty) {
      return fallbackSenderName.trim();
    }
    if (_groupParticipantNames.containsKey(senderId) &&
        _groupParticipantNames[senderId]!.trim().isNotEmpty) {
      return _groupParticipantNames[senderId]!.trim();
    }
    try {
      if (getIt.isRegistered<ContactsBloc>()) {
        final contactsState = getIt<ContactsBloc>().state;
        if (contactsState is ContactsLoaded) {
          final matched = contactsState.syncedContacts.firstWhere(
            (c) => c.id == senderId,
            orElse: () => const UserModel(),
          );
          if (matched.id.isNotEmpty && matched.displayName.isNotEmpty) {
            return matched.displayName;
          }
        }
      }
    } catch (_) {}

    if (!widget.isGroup) {
      return widget.contactName;
    }
    return 'Member';
  }

  String? _resolveSenderProfilePic(String senderId, [String? fallbackUrl]) {
    if (fallbackUrl != null && fallbackUrl.isNotEmpty) {
      return fallbackUrl;
    }
    if (_groupParticipantProfilePics.containsKey(senderId) &&
        _groupParticipantProfilePics[senderId] != null &&
        _groupParticipantProfilePics[senderId]!.isNotEmpty) {
      return _groupParticipantProfilePics[senderId];
    }
    try {
      if (getIt.isRegistered<ContactsBloc>()) {
        final contactsState = getIt<ContactsBloc>().state;
        if (contactsState is ContactsLoaded) {
          final matched = contactsState.syncedContacts.firstWhere(
            (c) => c.id == senderId,
            orElse: () => const UserModel(),
          );
          if (matched.id.isNotEmpty &&
              matched.profilePictureUrl != null &&
              matched.profilePictureUrl!.isNotEmpty) {
            return matched.profilePictureUrl;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  @override
  void dispose() {
    getIt<InAppNotificationService>().clearActiveChat();
    routeObserver.unsubscribe(this);
    WidgetsBinding.instance.removeObserver(this);
    if (_isScreenRecordingActive) {
      _pauseScreenRecording(isPageDisposing: true);
    }
    _callSocketSubscription?.cancel();
    _screenshotSubscription?.cancel();
    _screenRecordSubscription?.cancel();
    _screenRecordTimer?.cancel();
    _screenRecordTimer = null;
    _screenRecordCountdownTimer?.cancel();
    _screenRecordCountdownTimer = null;
    _screenRecordPrepTimer?.cancel();
    _screenRecordPrepTimer = null;
    _screenRecordSaveRetryTimer?.cancel();
    _screenRecordSaveRetryTimer = null;
    _isScreenRecordingActive = false;
    _isScreenRecordingPaused = false;
    _isSystemRecordingStarted = false;
    _screenshotAutoExpireTimer?.cancel();
    _screenshotAutoExpireTimer = null;
    _highlightTimer?.cancel();
    getIt<ScreenProtectionService>().setScreenRecordingMode(false);
    getIt<ScreenProtectionService>().enableProtection();
    _stopTypingTimer();
    _messageController.dispose();
    _inputFocusNode.dispose();
    _scrollController.dispose();
    _chatBloc.close();
    _recordingTimer?.cancel();
    _audioRecorder.dispose();
    _previewPlayer.dispose();
    _previewPositionTimer?.cancel();
    _searchDebounceTimer?.cancel();
    _lastSeenRefreshTimer?.cancel();
    _lastSeenRefreshTimer = null;
    _searchController.dispose();

    if (getIt.isRegistered<ChatsBloc>()) {
      getIt<ChatsBloc>().add(
        MarkConversationAsRead(conversationId: widget.conversationId),
      );
      getIt<ChatsBloc>().add(const FetchChats());
    }

    super.dispose();
  }

  void _notifyChatsBlocMessageSent({
    required String messageId,
    required String text,
    required String type,
  }) {
    try {
      if (getIt.isRegistered<ChatsBloc>()) {
        final myId = getIt<StorageService>().getUserId() ?? '';
        final now = DateTime.now().toIso8601String();
        final lastMsg = LastMessageModel(
          id: messageId,
          conversationId: widget.conversationId,
          senderId: myId,
          content: text,
          mediaType: type,
          createdAt: now,
          updatedAt: now,
          isRead: false,
          isDelivered: false,
          status: 'sent',
        );
        getIt<ChatsBloc>().add(
          NewMessageReceived(
            conversationId: widget.conversationId,
            lastMessage: lastMsg,
            updatedAt: now,
            unreadCount: 0,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error notifying ChatsBloc of sent message: $e');
    }
  }

  // ── Voice recording helpers ──────────────────────────────────────────────

  Future<void> _startRecording() async {
    // Request permission
    final hasPermission = await _audioRecorder.hasPermission();
    if (!hasPermission) {
      if (mounted)
        context.showErrorNotification('Microphone permission denied');
      return;
    }

    try {
      final dir = kIsWeb ? null : await getTemporaryDirectory();
      final path = kIsWeb
          ? 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a'
          : '${dir!.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await _audioRecorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
        ),
        path: path,
      );

      setState(() {
        _isRecording = true;
        _recordDurationSeconds = 0;
      });

      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) {
          setState(() => _recordDurationSeconds++);
        }
      });
    } catch (e) {
      debugPrint('Recording start error: $e');
      if (mounted)
        context.showErrorNotification('Failed to start recording: $e');
    }
  }

  Future<void> _stopAndPreviewRecording() async {
    _recordingTimer?.cancel();
    _recordingTimer = null;

    if (!_isRecording) return;

    final durationSecs = _recordDurationSeconds;
    setState(() {
      _isRecording = false;
      _recordDurationSeconds = 0;
    });

    try {
      final path = await _audioRecorder.stop();
      if (path == null) {
        if (mounted) context.showErrorNotification('Recording failed');
        return;
      }

      if (durationSecs < 1) {
        try {
          File(path).deleteSync();
        } catch (_) {}
        if (mounted)
          context.showInfoNotification('Recording too short, try again');
        return;
      }

      // Read bytes
      Uint8List? bytes;
      int size = 0;

      if (kIsWeb) {
        try {
          final response = await http.get(Uri.parse(path));
          if (response.statusCode == 200) {
            bytes = response.bodyBytes;
            size = bytes.length;
          }
        } catch (e) {
          debugPrint('Web: failed to fetch blob bytes: $e');
        }
      } else {
        final file = File(path);
        if (await file.exists()) {
          bytes = await file.readAsBytes();
          size = bytes.length;
        }
      }

      if (bytes == null || size == 0) {
        if (mounted)
          context.showErrorNotification('Recording is empty, please try again');
        return;
      }

      final name = 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

      // Show preview — don't send yet
      setState(() {
        _recordedBytes = bytes;
        _recordedPath = path;
        _recordedName = name;
        _recordedDurationSecs = durationSecs;
      });
    } catch (e) {
      debugPrint('Stop recording error: $e');
      if (mounted)
        context.showErrorNotification('Failed to process recording: $e');
    }
  }

  Future<void> _sendRecordedVoice() async {
    final bytes = _recordedBytes;
    final path = _recordedPath;
    final name =
        _recordedName ?? 'voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
    final durationSecs = _recordedDurationSecs;
    final size = bytes?.length ?? 0;
    final allowShare = _attachmentAllowShare;
    final allowDownload = _attachmentAllowDownload;
    final allowView = _attachmentAllowView;

    if (bytes == null || size == 0) return;

    // Stop playback if any
    await _previewPlayer.stop();

    // Clear preview immediately
    setState(() {
      _isPlayingPreview = false;
      _previewPositionSecs = 0;
      _recordedBytes = null;
      _recordedPath = null;
      _recordedName = null;
      _recordedDurationSecs = 0;
      _attachmentAllowShare = false;
      _attachmentAllowDownload = false;
      _attachmentAllowView = true;
    });

    final String tempId = 'temp_${DateTime.now().millisecondsSinceEpoch}';

    _chatBloc.add(
      SendMessageEvent(
        conversationId: widget.conversationId,
        text: '',
        type: 'audio',
        attachmentPath: path,
        attachmentName: name,
        attachmentBytes: bytes,
        allowShare: allowShare,
        allowDownload: allowDownload,
        allowView: allowView,
        fileSize: size,
        messageId: tempId,
      ),
    );

    _performVoiceUploadAndSend(
      path: path ?? '',
      name: name,
      bytes: bytes,
      size: size,
      durationSecs: durationSecs,
      tempId: tempId,
      allowShare: allowShare,
      allowDownload: allowDownload,
      allowView: allowView,
    );
  }

  Future<void> _performVoiceUploadAndSend({
    required String path,
    required String name,
    required Uint8List bytes,
    required int size,
    required int durationSecs,
    required String tempId,
    bool allowShare = false,
    bool allowDownload = false,
    bool allowView = true,
  }) async {
    String? fileKey;
    try {
      final repo = getIt<ChatRepository>();
      fileKey = await repo.uploadMedia(
        conversationId: widget.conversationId,
        recipientId: _effectiveRecipientId.isNotEmpty
            ? _effectiveRecipientId
            : widget.recipientId,
        filePath: path,
        fileName: name,
        mediaType: 'VOICE_NOTE',
        mimeType: 'audio/mpeg',
        fileSizeBytes: size,
        fileBytes: bytes,
        allowView: allowView,
        allowDownload: allowDownload,
        allowShare: allowShare,
      );
    } catch (e) {
      debugPrint('Voice upload error: $e');
      if (mounted) {
        _chatBloc.add(
          MarkMessageFailedEvent(
            messageId: tempId,
            conversationId: widget.conversationId,
          ),
        );
      }
      return;
    }

    if (fileKey != null && mounted) {
      final bool isSocketConnected = getIt<ChatSocketRepository>().isConnected;
      if (!isSocketConnected) {
        _chatBloc.add(
          MarkMessageFailedEvent(
            messageId: tempId,
            conversationId: widget.conversationId,
          ),
        );
      } else {
        context.read<ChatSocketBloc>().add(
          SendMessage(
            conversationId: widget.conversationId,
            type: 'voice_note',
            fileKey: fileKey,
            fileName: name,
            fileSize: size,
            mimeType: 'audio/mpeg',
            duration: durationSecs.toDouble(),
            security: {
              'allowShare': allowShare,
              'allowDownload': allowDownload,
              'allowView': allowView,
            },
            viewControl: {
              'allowShare': allowShare,
              'allowDownload': allowDownload,
              'allowView': allowView,
            },
            expiry: _getExpiryData(),
          ),
        );
      }
    } else if (mounted) {
      _chatBloc.add(
        MarkMessageFailedEvent(
          messageId: tempId,
          conversationId: widget.conversationId,
        ),
      );
    }
  }

  Future<void> _cancelRecording() async {
    _recordingTimer?.cancel();
    _recordingTimer = null;

    // Stop playback if any
    await _previewPlayer.stop();

    // If actively recording, stop the recorder
    if (_isRecording) {
      setState(() {
        _isRecording = false;
        _recordDurationSeconds = 0;
      });
      try {
        final path = await _audioRecorder.stop();
        if (path != null && !kIsWeb) {
          try {
            File(path).deleteSync();
          } catch (_) {}
        }
      } catch (_) {}
    }

    // Also clear any preview
    if (_recordedBytes != null) {
      if (_recordedPath != null && !kIsWeb) {
        try {
          File(_recordedPath!).deleteSync();
        } catch (_) {}
      }
      setState(() {
        _isPlayingPreview = false;
        _previewPositionSecs = 0;
        _recordedBytes = null;
        _recordedPath = null;
        _recordedName = null;
        _recordedDurationSecs = 0;
        _attachmentAllowShare = false;
        _attachmentAllowDownload = false;
        _attachmentAllowView = true;
      });
    }
  }

  String _formatRecordingDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _togglePreviewPlayback() async {
    if (_isPlayingPreview) {
      await _previewPlayer.pause();
      if (mounted) setState(() => _isPlayingPreview = false);
    } else {
      if (_recordedPath != null) {
        // If at the end, restart
        if (_previewPositionSecs >= _recordedDurationSecs) {
          await _previewPlayer.seek(Duration.zero);
          _previewPositionSecs = 0;
        }

        await _previewPlayer.play(
          kIsWeb ? UrlSource(_recordedPath!) : DeviceFileSource(_recordedPath!),
        );
        if (mounted) setState(() => _isPlayingPreview = true);
      }
    }
  }

  bool _isTypingIndicatorEnabled() {
    final state = _chatBloc.state;
    final chatOverride = state is ChatLoaded
        ? state.typingIndicatorsEnabled
        : widget.initialTypingIndicatorsEnabled;
    final globalSetting = getIt<StorageService>().getTypingIndicatorsEnabled();
    return chatOverride ?? globalSetting;
  }

  bool _isReadReceiptsEnabled() {
    final state = _chatBloc.state;
    final chatOverride = state is ChatLoaded
        ? state.readReceiptsEnabled
        : widget.initialReadReceiptsEnabled;
    final globalSetting = getIt<StorageService>().getReadReceiptsEnabled();
    return chatOverride ?? globalSetting;
  }

  void _sendTypingStatus(bool isTyping) {
    if (_isChatUnaccepted) return;
    if (!_isTypingIndicatorEnabled()) return;
    context.read<ChatSocketBloc>().add(
      SendTypingIndicator(widget.conversationId, isTyping: isTyping),
    );
  }

  void _onTextChanged(String value) {
    final hasText = value.trim().isNotEmpty;
    final hasAttachment = _selectedAttachmentType != null;
    final shouldShowSend = hasText || hasAttachment;
    if (shouldShowSend != _isTyping) {
      setState(() {
        _isTyping = shouldShowSend;
      });
      // Immediately notify about change if enabled
      _sendTypingStatus(hasText);
    }

    if (widget.isGroup) {
      final text = value;
      final selection = _messageController.selection;
      final cursorIndex = selection.baseOffset;
      if (cursorIndex > 0 && cursorIndex <= text.length) {
        final textBeforeCursor = text.substring(0, cursorIndex);
        final lastAtIndex = textBeforeCursor.lastIndexOf('@');
        if (lastAtIndex != -1) {
          final query = textBeforeCursor.substring(lastAtIndex + 1);
          if (!query.contains(' ') && !query.contains('\n')) {
            setState(() {
              _mentionQuery = query.toLowerCase();
              _showMentionSuggestions = true;
            });
          } else {
            if (_showMentionSuggestions) {
              setState(() => _showMentionSuggestions = false);
            }
          }
        } else {
          if (_showMentionSuggestions) {
            setState(() => _showMentionSuggestions = false);
          }
        }
      } else {
        if (_showMentionSuggestions) {
          setState(() => _showMentionSuggestions = false);
        }
      }
    } else {
      if (_showMentionSuggestions) {
        setState(() => _showMentionSuggestions = false);
      }
    }

    if (hasText && _isTypingIndicatorEnabled()) {
      _startTypingTimer();
    } else {
      _stopTypingTimer();
    }
  }

  void _insertMention(UserModel user) {
    final text = _messageController.text;
    final selection = _messageController.selection;
    final cursorIndex = selection.baseOffset;
    if (cursorIndex >= 0 && cursorIndex <= text.length) {
      final textBeforeCursor = text.substring(0, cursorIndex);
      final lastAtIndex = textBeforeCursor.lastIndexOf('@');
      if (lastAtIndex != -1) {
        final textAfterCursor = text.substring(cursorIndex);
        final mentionName =
            (user.displayName.isNotEmpty ? user.displayName : user.username) ??
            'user';
        final newText =
            '${textBeforeCursor.substring(0, lastAtIndex)}@$mentionName $textAfterCursor';
        final newCursorPosition = lastAtIndex + mentionName.length + 2;
        _messageController.value = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: newCursorPosition),
        );
      }
    }
    setState(() {
      _showMentionSuggestions = false;
    });
  }

  void _insertRawMention(String mentionName) {
    final text = _messageController.text;
    final selection = _messageController.selection;
    final cursorIndex = selection.baseOffset;
    if (cursorIndex >= 0 && cursorIndex <= text.length) {
      final textBeforeCursor = text.substring(0, cursorIndex);
      final lastAtIndex = textBeforeCursor.lastIndexOf('@');
      if (lastAtIndex != -1) {
        final textAfterCursor = text.substring(cursorIndex);
        final newText =
            '${textBeforeCursor.substring(0, lastAtIndex)}@$mentionName $textAfterCursor';
        final newCursorPosition = lastAtIndex + mentionName.length + 2;
        _messageController.value = TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: newCursorPosition),
        );
      }
    }
    setState(() {
      _showMentionSuggestions = false;
    });
  }

  void _handleMentionTap(BuildContext context, String rawMention) {
    final cleanName = rawMention.startsWith('@')
        ? rawMention.substring(1).trim()
        : rawMention.trim();
    if (cleanName.isEmpty) return;

    // Handle @all or @everyone in group chats
    if (cleanName.toLowerCase() == 'all' ||
        cleanName.toLowerCase() == 'everyone') {
      if (widget.isGroup) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => MultiBlocProvider(
              providers: [
                BlocProvider.value(value: _chatBloc),
                BlocProvider.value(value: _callWebRtcBloc),
              ],
              child: GroupInfoPage(
                conversationId: widget.conversationId,
                groupName: widget.contactName,
                groupColor: widget.contactColor,
              ),
            ),
          ),
        );
        return;
      }
    }

    UserModel? targetUser;
    for (final user in _groupParticipants) {
      final dName = user.displayName.toLowerCase();
      final uName = (user.username ?? '').toLowerCase();
      final query = cleanName.toLowerCase();
      if (dName == query ||
          uName == query ||
          dName.contains(query) ||
          (uName.isNotEmpty && uName.contains(query))) {
        targetUser = user;
        break;
      }
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => MultiBlocProvider(
          providers: [
            BlocProvider.value(value: _chatBloc),
            BlocProvider.value(value: _callWebRtcBloc),
          ],
          child: ContactProfilePage(
            conversationId: widget.conversationId,
            contactName: targetUser?.displayName ?? cleanName,
            contactColor: Colors.blueAccent,
            isOnline: false,
            recipientId: targetUser?.id,
            isFromGroup: true,
            profilePictureUrl: targetUser?.profilePictureUrl,
          ),
        ),
      ),
    );
  }

  void _startTypingTimer() {
    if (!_isTypingIndicatorEnabled()) return;
    if (_typingIndicatorTimer?.isActive ?? false) return;

    _typingIndicatorTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (_messageController.text.trim().isNotEmpty) {
        _sendTypingStatus(true);
      } else {
        _stopTypingTimer();
      }
    });
  }

  void _stopTypingTimer() {
    _typingIndicatorTimer?.cancel();
    _typingIndicatorTimer = null;
  }

  Map<String, dynamic>? _getExpiryData() {
    final state = _chatBloc.state;
    if (state is ChatLoaded) {
      final timer = state.disappearingTimer;
      if (timer != null && timer != 0) {
        if (timer > 0) {
          final expiresAt =
              (DateTime.now().millisecondsSinceEpoch ~/ 1000) + timer;
          return {
            'isEnabled': true,
            'is_enabled': true,
            'expireType': '${timer}s',
            'expire_type': '${timer}s',
            'timer_seconds': timer,
            'expires_at': expiresAt,
            'expireAt': expiresAt,
          };
        } else if (timer < 0) {
          final secondsFromMidnight = (-timer) - 1;
          final targetHour = secondsFromMidnight ~/ 3600;
          final targetMinute = (secondsFromMidnight % 3600) ~/ 60;
          final now = DateTime.now();
          DateTime nextCutoff = DateTime(
            now.year,
            now.month,
            now.day,
            targetHour,
            targetMinute,
          );
          if (!nextCutoff.isAfter(now)) {
            nextCutoff = nextCutoff.add(const Duration(days: 1));
          }
          final expiresAt = nextCutoff.millisecondsSinceEpoch ~/ 1000;
          return {
            'isEnabled': true,
            'is_enabled': true,
            'expireType': 'daily',
            'expire_type': 'daily',
            'timer_seconds': timer,
            'expires_at': expiresAt,
            'expireAt': expiresAt,
          };
        }
      }
    }
    return null;
  }

  Future<void> _sendMessage(BuildContext context) async {
    final chatState = _chatBloc.state;
    if (chatState is ChatLoaded && chatState.isBlocked) {
      context.showErrorNotification(
        chatState.isBlockedByMe
            ? 'You blocked this contact. Unblock to send messages.'
            : 'Cannot send messages to this contact.',
      );
      return;
    }

    final text = _messageController.text.trim();

    if (_selectedAttachmentType != null) {
      await _uploadAndSendAttachment(context);
      return;
    }

    if (text.isEmpty) return;

    if (_editingMessage != null) {
      _chatBloc.add(
        EditMessageEvent(
          messageId: _editingMessage!.id,
          conversationId: widget.conversationId,
          newContent: text,
        ),
      );
      if (getIt.isRegistered<ChatsBloc>()) {
        getIt<ChatsBloc>().add(
          MessageEdited(
            conversationId: widget.conversationId,
            message: LastMessageModel(
              id: _editingMessage!.id,
              conversationId: widget.conversationId,
              senderId: _editingMessage!.senderId,
              content: text,
              mediaType: _editingMessage!.mediaType,
              createdAt: _editingMessage!.createdAt,
              updatedAt: DateTime.now().toIso8601String(),
            ),
          ),
        );
      }
      setState(() {
        _editingMessage = null;
      });
    } else {
      final String tempId = 'temp_${DateTime.now().millisecondsSinceEpoch}';

      // Optimistically update UI
      _chatBloc.add(
        SendMessageEvent(
          conversationId: widget.conversationId,
          text: text,
          replyMessageId: _replyingToMessage?.id,
          replyMessageBody: _getReplyMessageBody(_replyingToMessage),
          messageId: tempId,
        ),
      );

      _notifyChatsBlocMessageSent(messageId: tempId, text: text, type: 'text');

      final MessageModel msgToSend = MessageModel(
        id: tempId,
        conversationId: widget.conversationId,
        senderId: '',
        content: text,
        messageType: 'text',
        isDeleted: false,
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
        replyMessageId: _replyingToMessage?.id,
        replyMessageBody: _getReplyMessageBody(_replyingToMessage),
      );

      final bool isSocketConnected = getIt<ChatSocketRepository>().isConnected;
      if (isSocketConnected) {
        // Primary real-time transport: Send via socket
        context.read<ChatSocketBloc>().add(
          SendMessage(
            conversationId: widget.conversationId,
            type: 'text',
            text: text,
            replyMessageId: _replyingToMessage?.id,
            expiry: _getExpiryData(),
          ),
        );
      } else {
        // Fallback: Send via REST when socket is disconnected
        getIt<ChatRepository>()
            .sendMessageAndGetResult(msgToSend)
            .then((confirmedMsg) {
              if (confirmedMsg != null) {
                debugPrint(
                  'ChatPage._sendMessage: Persisted via REST -> ${confirmedMsg.id}',
                );
                _chatBloc.add(
                  ReceiveMessageEvent(
                    messageData: confirmedMsg.toJson()..['userView'] = 'send',
                  ),
                );
              } else {
                _chatBloc.add(
                  MarkMessageFailedEvent(
                    messageId: tempId,
                    conversationId: widget.conversationId,
                  ),
                );
              }
            })
            .catchError((e) {
              debugPrint('ChatPage._sendMessage: REST error $e');
              _chatBloc.add(
                MarkMessageFailedEvent(
                  messageId: tempId,
                  conversationId: widget.conversationId,
                ),
              );
            });
      }

      setState(() {
        _replyingToMessage = null;
      });
    }

    _messageController.clear();
    _stopTypingTimer();
    context.read<ChatSocketBloc>().add(
      SendTypingIndicator(widget.conversationId, isTyping: false),
    );
    setState(() {
      _isTyping = false;
    });
  }

  Future<void> _uploadAndSendAttachment(BuildContext context) async {
    final String type = _selectedAttachmentType!;
    final String name = _selectedAttachmentName ?? 'File';
    final Uint8List? bytes = _selectedAttachmentBytes;
    final String? path = _selectedAttachmentPath;
    final int size = _selectedAttachmentSize;
    final String caption = _messageController.text.trim();
    final bool allowShare = _attachmentAllowShare;
    final bool allowDownload = _attachmentAllowDownload;
    final bool allowView = _attachmentAllowView;
    final bool isViewOnce = _attachmentIsViewOnce;
    final int viewCount = _attachmentViewCount;

    // Clear preview states immediately so UI is responsive
    setState(() {
      _selectedAttachmentPath = null;
      _selectedAttachmentBytes = null;
      _selectedAttachmentName = null;
      _selectedAttachmentType = null;
      _selectedAttachmentSize = 0;
      _attachmentAllowShare = false;
      _attachmentAllowDownload = false;
      _attachmentAllowView = true;
      _attachmentIsViewOnce = false;
      _attachmentViewCount = 1;
      _messageController.clear();
      _isTyping = false;
    });

    if (type == 'location' || type == 'contact') {
      final String tempId = 'temp_${DateTime.now().millisecondsSinceEpoch}';

      double? lat;
      double? lng;
      if (type == 'location' && path != null && path.contains(',')) {
        final parts = path.split(',');
        lat = double.tryParse(parts[0]);
        lng = double.tryParse(parts[1]);
      }

      _chatBloc.add(
        SendMessageEvent(
          conversationId: widget.conversationId,
          text: caption.isNotEmpty ? caption : name,
          type: type,
          attachmentPath: type == 'location'
              ? null
              : path, // Remove from fileKey
          attachmentName: name,
          latitude: lat,
          longitude: lng,
          title: type == 'location' ? name : null,
          allowShare: allowShare,
          allowDownload: allowDownload,
          allowView: allowView,
          isViewOnce: isViewOnce,
          maxViews: viewCount,
          fileSize: size,
          messageId: tempId,
        ),
      );

      _notifyChatsBlocMessageSent(
        messageId: tempId,
        text: caption.isNotEmpty
            ? caption
            : (type == 'location' ? '📍 Location' : '👤 $name'),
        type: type,
      );

      final MessageModel locOrContactMsg = MessageModel(
        id: tempId,
        conversationId: widget.conversationId,
        senderId: '',
        content: caption.isNotEmpty ? caption : name,
        mediaType: type,
        messageType: type,
        latitude: lat,
        longitude: lng,
        locationTitle: type == 'location' ? name : null,
        allowShare: isViewOnce ? false : allowShare,
        allowDownload: isViewOnce ? false : allowDownload,
        allowView: allowView,
        isViewOnce: isViewOnce,
        maxViews: viewCount,
        fileSize: size,
        isDeleted: false,
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
      );

      final bool isSocketConnected = getIt<ChatSocketRepository>().isConnected;
      if (isSocketConnected) {
        context.read<ChatSocketBloc>().add(
          SendMessage(
            conversationId: widget.conversationId,
            type: type,
            text: caption.isNotEmpty ? caption : name,
            fileKey: type == 'location' ? null : path, // Remove from fileKey
            latitude: lat,
            longitude: lng,
            title: type == 'location' ? name : null,
            security: {
              'allowShare': isViewOnce ? false : allowShare,
              'allowDownload': isViewOnce ? false : allowDownload,
              'allowView': allowView,
            },
            viewControl: {
              'type': isViewOnce ? 'once' : 'normal',
              'maxViews': viewCount,
              'isViewOnce': isViewOnce,
              'allowShare': isViewOnce ? false : allowShare,
              'allowDownload': isViewOnce ? false : allowDownload,
              'allowView': allowView,
            },
            expiry: _getExpiryData(),
          ),
        );
      }

      if (!isSocketConnected) {
        getIt<ChatRepository>()
            .sendMessageAndGetResult(locOrContactMsg)
            .then((confirmedMsg) {
              if (confirmedMsg != null) {
                _chatBloc.add(
                  ReceiveMessageEvent(
                    messageData: confirmedMsg.toJson()..['userView'] = 'send',
                  ),
                );
              } else {
                _chatBloc.add(
                  MarkMessageFailedEvent(
                    messageId: tempId,
                    conversationId: widget.conversationId,
                  ),
                );
              }
            })
            .catchError((e) {
              _chatBloc.add(
                MarkMessageFailedEvent(
                  messageId: tempId,
                  conversationId: widget.conversationId,
                ),
              );
            });
      }
      return;
    }

    String sendType = type;
    String sendName = name;
    Uint8List? sendBytes = bytes;
    String? sendPath = path;
    int sendSize = size;

    final bool isSendEnc =
        sendName.toLowerCase().endsWith('.enc') ||
        (sendPath != null &&
            sendPath.isNotEmpty &&
            (sendPath.toLowerCase().endsWith('.enc') ||
                SecureAttachmentService.isFileEncryptedSync(sendPath))) ||
        (sendBytes != null &&
            sendBytes.isNotEmpty &&
            !SecureAttachmentService.isPlaintextFile(sendBytes, sendName));

    if (isSendEnc) {
      try {
        final normal = await getIt<SecureAttachmentService>()
            .prepareNormalFileForUpload(
              filePath: sendPath,
              fileBytes: sendBytes,
              fileName: sendName,
              explicitMediaType: sendType,
            );
        sendType = normal.mediaType;
        sendName = normal.fileName;
        sendBytes = normal.bytes;
        sendPath = normal.filePath;
        sendSize = normal.fileSizeBytes;
        debugPrint(
          'ChatPage._uploadAndSendAttachment: Pre-normalized .enc file -> $sendName ($sendType, $sendSize bytes)',
        );
      } catch (e) {
        debugPrint(
          'ChatPage._uploadAndSendAttachment: Error pre-normalizing .enc file: $e',
        );
      }
    }

    final String tempId = 'temp_${DateTime.now().millisecondsSinceEpoch}';

    try {
      final storage = getIt<StorageService>();
      final effectiveDownload = isViewOnce ? false : allowDownload;
      final effectiveShare = isViewOnce ? false : allowShare;
      storage.saveSenderMediaPermissions(
        tempId,
        allowView: allowView,
        allowDownload: effectiveDownload,
        allowShare: effectiveShare,
      );
      storage.markMediaAsOwnedByMe(tempId);
      if (sendPath != null && sendPath.isNotEmpty) {
        storage.saveSenderMediaPermissions(
          sendPath,
          allowView: allowView,
          allowDownload: effectiveDownload,
          allowShare: effectiveShare,
        );
        storage.markMediaAsOwnedByMe(sendPath);
      }
    } catch (_) {}

    if (sendPath != null &&
        sendPath.isNotEmpty &&
        !sendPath.startsWith('http')) {
      SecureAttachmentService.cacheMediaMapping(
        key: sendPath,
        localPath: sendPath,
      );
      SecureAttachmentService.cacheMediaMapping(
        key: sendName,
        localPath: sendPath,
      );
      SecureAttachmentService.cacheMediaMapping(
        key: tempId,
        localPath: sendPath,
      );
    }

    // 1. Send optimistic message event immediately to ChatBloc (shows loader)
    _chatBloc.add(
      SendMessageEvent(
        conversationId: widget.conversationId,
        text: caption.isNotEmpty
            ? caption
            : (sendType == 'image' ? '' : sendName),
        type: sendType,
        attachmentPath: sendPath,
        attachmentName: sendName,
        attachmentBytes: sendBytes,
        allowShare: isViewOnce ? false : allowShare,
        allowDownload: isViewOnce ? false : allowDownload,
        allowView: allowView,
        isViewOnce: isViewOnce,
        maxViews: viewCount,
        fileSize: sendSize,
        messageId: tempId,
      ),
    );

    final String previewLabel;
    if (caption.isNotEmpty) {
      previewLabel = caption;
    } else if (sendType == 'image') {
      previewLabel = '📷 Photo';
    } else if (sendType == 'video') {
      previewLabel = '🎥 Video';
    } else if (sendType == 'audio' || sendType == 'voice') {
      previewLabel = '🎵 Audio';
    } else {
      previewLabel = '📄 $sendName';
    }
    _notifyChatsBlocMessageSent(
      messageId: tempId,
      text: previewLabel,
      type: sendType,
    );

    if (!mounted) return;

    // 2. Perform the upload and socket broadcast in the background
    _performBackgroundUploadAndSend(
      context: context,
      type: sendType,
      name: sendName,
      bytes: sendBytes,
      path: sendPath,
      size: sendSize,
      caption: caption,
      allowShare: isViewOnce ? false : allowShare,
      allowDownload: isViewOnce ? false : allowDownload,
      allowView: allowView,
      isViewOnce: isViewOnce,
      viewCount: viewCount,
      tempId: tempId,
    );
  }

  Future<void> _performBackgroundUploadAndSend({
    required BuildContext context,
    required String type,
    required String name,
    required Uint8List? bytes,
    required String? path,
    required int size,
    required String caption,
    required bool allowShare,
    required bool allowDownload,
    required bool allowView,
    bool isViewOnce = false,
    int viewCount = 1,
    required String tempId,
  }) async {
    // Automatically remove encryption from .enc files and normalize to standard format
    String uploadType = type;
    String uploadName = name;
    Uint8List? uploadBytes = bytes;
    String? uploadPath = path;
    int uploadSize = size;

    final bool isUploadEnc =
        uploadName.toLowerCase().endsWith('.enc') ||
        (uploadPath != null &&
            uploadPath.isNotEmpty &&
            (uploadPath.toLowerCase().endsWith('.enc') ||
                SecureAttachmentService.isFileEncryptedSync(uploadPath))) ||
        (uploadBytes != null &&
            uploadBytes.isNotEmpty &&
            !SecureAttachmentService.isPlaintextFile(uploadBytes, uploadName));

    if (isUploadEnc) {
      try {
        final normal = await getIt<SecureAttachmentService>()
            .prepareNormalFileForUpload(
              filePath: uploadPath,
              fileBytes: uploadBytes,
              fileName: uploadName,
              explicitMediaType: uploadType,
            );
        uploadType = normal.mediaType;
        uploadName = normal.fileName;
        uploadBytes = normal.bytes;
        uploadPath = normal.filePath;
        uploadSize = normal.fileSizeBytes;
        debugPrint(
          'ChatPage._performBackgroundUploadAndSend: Normalized .enc -> $uploadName ($uploadType, $uploadSize bytes)',
        );
      } catch (e) {
        debugPrint(
          'ChatPage._performBackgroundUploadAndSend: Error normalizing .enc file: $e',
        );
      }
    }

    final bool isAlreadyRemote =
        uploadPath != null &&
        (uploadPath.startsWith('http://') ||
            uploadPath.startsWith('https://') ||
            uploadPath.startsWith('chat-media/') ||
            uploadPath.startsWith('conversations/') ||
            uploadPath.startsWith('documents/') ||
            uploadPath.startsWith('voice-notes/') ||
            uploadPath.startsWith('status-media/'));

    String? fileKey;
    if (isAlreadyRemote) {
      fileKey = uploadPath;
      debugPrint(
        'ChatPage._performBackgroundUploadAndSend: File is already uploaded, reusing remote key -> $fileKey',
      );
    } else {
      if (uploadPath != null &&
          uploadPath.isNotEmpty &&
          !File(uploadPath).existsSync()) {
        final recovered =
            SecureAttachmentService.findCachedLocalPath(uploadPath) ??
            SecureAttachmentService.findLocalFile(
              pathOrKey: uploadPath,
              fileName: uploadName,
            );
        if (recovered != null && File(recovered).existsSync()) {
          uploadPath = recovered;
        }
      }
      if ((uploadPath == null ||
              uploadPath.isEmpty ||
              !File(uploadPath).existsSync()) &&
          uploadBytes != null &&
          uploadBytes.isNotEmpty &&
          !kIsWeb) {
        try {
          uploadPath = await getIt<SecureAttachmentService>()
              .saveToPersistentStorage(
                originalPath: uploadPath ?? '',
                fileName: uploadName,
                bytes: uploadBytes,
              );
        } catch (_) {}
      }
      try {
        final repo = getIt<ChatRepository>();
        fileKey = await repo.uploadMedia(
          conversationId: widget.conversationId,
          recipientId: _effectiveRecipientId.isNotEmpty
              ? _effectiveRecipientId
              : widget.recipientId,
          filePath: uploadPath ?? '',
          fileName: uploadName,
          mediaType: _getMediaType(uploadType),
          mimeType: _getMimeType(uploadName, uploadType),
          fileSizeBytes: uploadSize,
          fileBytes: uploadBytes,
          allowView: allowView,
          allowDownload: allowDownload,
          allowShare: allowShare,
        );
      } catch (e) {
        debugPrint('Background upload error: $e');
        if (context.mounted) {
          _chatBloc.add(
            MarkMessageFailedEvent(
              messageId: tempId,
              conversationId: widget.conversationId,
            ),
          );
        }
        return;
      }
    }

    if (fileKey != null && context.mounted) {
      _chatBloc.add(
        UpdateMessageMediaUrlEvent(
          messageId: tempId,
          conversationId: widget.conversationId,
          mediaUrl: fileKey,
          persistentLocalPath: uploadPath,
          attachmentName: uploadName,
          mediaType: uploadType,
          fileSize: uploadSize,
        ),
      );

      final extractedMediaId = SecureAttachmentService.findMediaId(fileKey);
      try {
        final storage = getIt<StorageService>();
        final effDown = isViewOnce ? false : allowDownload;
        final effShare = isViewOnce ? false : allowShare;
        final cleanKey = fileKey.split('?').first;
        storage.saveSenderMediaPermissions(
          fileKey,
          allowView: allowView,
          allowDownload: effDown,
          allowShare: effShare,
        );
        storage.saveSenderMediaPermissions(
          cleanKey,
          allowView: allowView,
          allowDownload: effDown,
          allowShare: effShare,
        );
        storage.saveSenderMediaPermissions(
          tempId,
          allowView: allowView,
          allowDownload: effDown,
          allowShare: effShare,
        );
        if (extractedMediaId != null && extractedMediaId.isNotEmpty) {
          storage.saveSenderMediaPermissions(
            extractedMediaId,
            allowView: allowView,
            allowDownload: effDown,
            allowShare: effShare,
          );
          storage.markMediaAsOwnedByMe(extractedMediaId);
        }
        storage.markMediaAsOwnedByMe(fileKey);
        storage.markMediaAsOwnedByMe(cleanKey);
        storage.markMediaAsOwnedByMe(tempId);
      } catch (_) {}

      if (uploadPath != null &&
          uploadPath.isNotEmpty &&
          !uploadPath.startsWith('http')) {
        SecureAttachmentService.cacheMediaMapping(
          key: fileKey,
          localPath: uploadPath,
          mediaId: extractedMediaId,
        );
        SecureAttachmentService.cacheMediaMapping(
          key: uploadName,
          localPath: uploadPath,
          mediaId: extractedMediaId,
        );
        SecureAttachmentService.cacheMediaMapping(
          key: tempId,
          localPath: uploadPath,
          mediaId: extractedMediaId,
        );
      }

      final MessageModel mediaMsg = MessageModel(
        id: tempId,
        conversationId: widget.conversationId,
        senderId: '',
        content: caption.isNotEmpty
            ? caption
            : (uploadType == 'image' ? '' : uploadName),
        mediaUrl: fileKey,
        mediaType: uploadType,
        messageType: uploadType,
        attachmentName: uploadName,
        fileSize: uploadSize,
        allowShare: isViewOnce ? false : allowShare,
        allowDownload: isViewOnce ? false : allowDownload,
        allowView: allowView,
        isViewOnce: isViewOnce,
        maxViews: viewCount,
        isDeleted: false,
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
      );

      final bool isSocketConnected = getIt<ChatSocketRepository>().isConnected;
      if (isSocketConnected) {
        context.read<ChatSocketBloc>().add(
          SendMessage(
            conversationId: widget.conversationId,
            type: uploadType,
            text: caption.isNotEmpty
                ? caption
                : (uploadType == 'image' ? '' : uploadName),
            fileKey: fileKey,
            fileName: uploadName,
            fileSize: uploadSize,
            mimeType: _getMimeType(uploadName, uploadType),
            security: {
              'allowShare': isViewOnce ? false : allowShare,
              'allowDownload': isViewOnce ? false : allowDownload,
              'allowView': allowView,
            },
            viewControl: {
              'type': isViewOnce ? 'once' : 'normal',
              'maxViews': viewCount,
              'isViewOnce': isViewOnce,
              'allowShare': isViewOnce ? false : allowShare,
              'allowDownload': isViewOnce ? false : allowDownload,
              'allowView': allowView,
            },
            expiry: _getExpiryData(),
          ),
        );
      }

      if (!isSocketConnected) {
        getIt<ChatRepository>()
            .sendMessageAndGetResult(mediaMsg)
            .then((confirmedMsg) {
              if (confirmedMsg != null) {
                debugPrint(
                  'ChatPage._performBackgroundUploadAndSend: Persisted via REST -> ${confirmedMsg.id}',
                );
                _chatBloc.add(
                  ReceiveMessageEvent(
                    messageData: confirmedMsg.toJson()..['userView'] = 'send',
                  ),
                );
              } else if (context.mounted) {
                _chatBloc.add(
                  MarkMessageFailedEvent(
                    messageId: tempId,
                    conversationId: widget.conversationId,
                  ),
                );
              }
            })
            .catchError((e) {
              debugPrint(
                'ChatPage._performBackgroundUploadAndSend: REST error $e',
              );
              if (context.mounted) {
                _chatBloc.add(
                  MarkMessageFailedEvent(
                    messageId: tempId,
                    conversationId: widget.conversationId,
                  ),
                );
              }
            });
      }
    } else if (context.mounted) {
      _chatBloc.add(
        MarkMessageFailedEvent(
          messageId: tempId,
          conversationId: widget.conversationId,
        ),
      );
    }
  }

  void _resendMessage(MessageModel msg) {
    _chatBloc.add(
      DeleteMessagesEvent(
        messageIds: [msg.id],
        conversationId: widget.conversationId,
        deleteType: 'me',
      ),
    );

    final String tempId = 'temp_${DateTime.now().millisecondsSinceEpoch}';

    if (msg.mediaType == null || msg.mediaType == 'text') {
      _chatBloc.add(
        SendMessageEvent(
          conversationId: widget.conversationId,
          text: msg.content,
          replyMessageId: msg.replyMessageId,
          replyMessageBody: msg.replyMessageBody,
          messageId: tempId,
        ),
      );

      _notifyChatsBlocMessageSent(
        messageId: tempId,
        text: msg.content,
        type: 'text',
      );

      final MessageModel msgToSend = MessageModel(
        id: tempId,
        conversationId: widget.conversationId,
        senderId: '',
        content: msg.content,
        messageType: 'text',
        isDeleted: false,
        createdAt: DateTime.now().toIso8601String(),
        updatedAt: DateTime.now().toIso8601String(),
        replyMessageId: msg.replyMessageId,
        replyMessageBody: msg.replyMessageBody,
      );

      final bool isSocketConnected = getIt<ChatSocketRepository>().isConnected;
      if (isSocketConnected) {
        context.read<ChatSocketBloc>().add(
          SendMessage(
            conversationId: widget.conversationId,
            type: 'text',
            text: msg.content,
            replyMessageId: msg.replyMessageId,
            expiry: _getExpiryData(),
          ),
        );
      }

      getIt<ChatRepository>()
          .sendMessageAndGetResult(msgToSend)
          .then((confirmedMsg) {
            if (confirmedMsg != null) {
              _chatBloc.add(
                ReceiveMessageEvent(
                  messageData: confirmedMsg.toJson()..['userView'] = 'send',
                ),
              );
            } else if (!isSocketConnected) {
              _chatBloc.add(
                MarkMessageFailedEvent(
                  messageId: tempId,
                  conversationId: widget.conversationId,
                ),
              );
            }
          })
          .catchError((e) {
            if (!isSocketConnected) {
              _chatBloc.add(
                MarkMessageFailedEvent(
                  messageId: tempId,
                  conversationId: widget.conversationId,
                ),
              );
            }
          });
    } else {
      _chatBloc.add(
        SendMessageEvent(
          conversationId: widget.conversationId,
          text: msg.content,
          type: msg.mediaType!,
          attachmentPath: msg.mediaUrl,
          attachmentName: msg.attachmentName,
          attachmentBytes: msg.attachmentBytes,
          allowShare: msg.allowShare,
          allowDownload: msg.allowDownload,
          allowView: msg.allowView,
          isViewOnce: msg.isViewOnce,
          maxViews: msg.maxViews,
          fileSize: msg.fileSize,
          messageId: tempId,
        ),
      );

      _notifyChatsBlocMessageSent(
        messageId: tempId,
        text: msg.content,
        type: msg.mediaType!,
      );

      if (msg.mediaType == 'location' || msg.mediaType == 'contact') {
        final MessageModel locOrContactMsg = MessageModel(
          id: tempId,
          conversationId: widget.conversationId,
          senderId: '',
          content: msg.content,
          mediaType: msg.mediaType!,
          messageType: msg.mediaType!,
          mediaUrl: msg.mediaUrl,
          latitude: msg.latitude,
          longitude: msg.longitude,
          locationTitle: msg.locationTitle,
          allowShare: msg.allowShare,
          allowDownload: msg.allowDownload,
          allowView: msg.allowView,
          isViewOnce: msg.isViewOnce,
          maxViews: msg.maxViews,
          fileSize: msg.fileSize,
          isDeleted: false,
          createdAt: DateTime.now().toIso8601String(),
          updatedAt: DateTime.now().toIso8601String(),
        );

        final bool isSocketConnected =
            getIt<ChatSocketRepository>().isConnected;
        if (isSocketConnected) {
          context.read<ChatSocketBloc>().add(
            SendMessage(
              conversationId: widget.conversationId,
              type: msg.mediaType!,
              text: msg.content,
              fileKey: msg.mediaUrl,
              security: {
                'allowShare': msg.allowShare,
                'allowDownload': msg.allowDownload,
                'allowView': msg.allowView,
              },
              viewControl: {
                'allowShare': msg.allowShare,
                'allowDownload': msg.allowDownload,
                'allowView': msg.allowView,
              },
              expiry: _getExpiryData(),
            ),
          );
        }

        getIt<ChatRepository>()
            .sendMessageAndGetResult(locOrContactMsg)
            .then((confirmedMsg) {
              if (confirmedMsg != null) {
                _chatBloc.add(
                  ReceiveMessageEvent(
                    messageData: confirmedMsg.toJson()..['userView'] = 'send',
                  ),
                );
              } else if (!isSocketConnected) {
                _chatBloc.add(
                  MarkMessageFailedEvent(
                    messageId: tempId,
                    conversationId: widget.conversationId,
                  ),
                );
              }
            })
            .catchError((e) {
              if (!isSocketConnected) {
                _chatBloc.add(
                  MarkMessageFailedEvent(
                    messageId: tempId,
                    conversationId: widget.conversationId,
                  ),
                );
              }
            });
      } else {
        String? resolvedPath = msg.mediaUrl;
        final bool isAlreadyRemote =
            resolvedPath != null &&
            (resolvedPath.startsWith('http://') ||
                resolvedPath.startsWith('https://') ||
                resolvedPath.startsWith('chat-media/') ||
                resolvedPath.startsWith('conversations/') ||
                resolvedPath.startsWith('documents/') ||
                resolvedPath.startsWith('voice-notes/') ||
                resolvedPath.startsWith('status-media/'));

        if (!isAlreadyRemote &&
            (resolvedPath == null || !File(resolvedPath).existsSync())) {
          resolvedPath =
              SecureAttachmentService.findCachedLocalPath(msg.mediaUrl) ??
              SecureAttachmentService.findCachedLocalPath(msg.attachmentName) ??
              SecureAttachmentService.findCachedLocalPath(msg.id) ??
              SecureAttachmentService.findLocalFile(
                pathOrKey: msg.mediaUrl,
                fileName: msg.attachmentName,
              ) ??
              resolvedPath;
        }

        _performBackgroundUploadAndSend(
          context: context,
          type: msg.mediaType!,
          name: msg.attachmentName ?? 'File',
          bytes: msg.attachmentBytes,
          path: resolvedPath,
          size: msg.fileSize ?? 0,
          caption: msg.content,
          allowShare: msg.allowShare,
          allowDownload: msg.allowDownload,
          allowView: msg.allowView,
          isViewOnce: msg.isViewOnce,
          viewCount: msg.maxViews,
          tempId: tempId,
        );
      }
    }
  }

  Widget _buildAttachmentPreview() {
    final isImage = _selectedAttachmentType == 'image';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: context.colors.lightBackground,
        border: Border(top: BorderSide(color: context.colors.border, width: 1)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              // Preview thumbnail/icon
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 56,
                  height: 56,
                  color: context.colors.border.withValues(alpha: 0.3),
                  child: isImage
                      ? (_selectedAttachmentBytes != null
                            ? Image.memory(
                                _selectedAttachmentBytes!,
                                fit: BoxFit.cover,
                              )
                            : const Icon(CommonIcons.gallery, size: 28))
                      : (_selectedAttachmentType == 'video' &&
                                _selectedAttachmentPath != null
                            ? _VideoPreviewThumbnail(
                                path: _selectedAttachmentPath!,
                              )
                            : Center(
                                child: Icon(
                                  _selectedAttachmentType == 'video'
                                      ? CommonIcons.playCircle
                                      : _selectedAttachmentType == 'audio'
                                      ? CommonIcons.audio
                                      : _selectedAttachmentType == 'location'
                                      ? CommonIcons.location
                                      : _selectedAttachmentType == 'contact'
                                      ? CommonIcons.person
                                      : CommonIcons.document,
                                  color: context.colors.primary,
                                  size: 28,
                                ),
                              )),
                ),
              ),
              CommonSpaces.w12,
              // Attachment Name / Size details
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _selectedAttachmentName ?? 'Attachment',
                      style: context.bodyMedium.copyWith(
                        fontWeight: FontWeight.bold,
                        color: context.colors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    CommonSpaces.h4,
                    Text(
                      _selectedAttachmentType == 'location'
                          ? 'Location share'
                          : _selectedAttachmentType == 'contact'
                          ? 'Contact card'
                          : _formatBytes(_selectedAttachmentSize),
                      style: context.bodySmall.copyWith(
                        color: context.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              // Clear Button
              IconButton(
                icon: Icon(
                  CommonIcons.close,
                  color: context.colors.textSecondary,
                ),
                onPressed: () {
                  setState(() {
                    _selectedAttachmentPath = null;
                    _selectedAttachmentBytes = null;
                    _selectedAttachmentName = null;
                    _selectedAttachmentType = null;
                    _selectedAttachmentSize = 0;
                    _attachmentAllowShare = false;
                    _attachmentAllowDownload = false;
                    _attachmentAllowView = true;
                    _isTyping = _messageController.text.trim().isNotEmpty;
                  });
                },
              ),
            ],
          ),
          if (!widget.isGroup &&
              (_selectedAttachmentType == 'image' ||
                  _selectedAttachmentType == 'video' ||
                  _selectedAttachmentType == 'audio' ||
                  _selectedAttachmentType == 'file')) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8.0),
              child: Divider(height: 1),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildPermissionToggle(
                  icon: CommonIcons.visibility,
                  label: 'View',
                  isActive: true,
                  onTap: () {
                    context.showInfoNotification(
                      'View is enabled by default. You can remove view access after sending.',
                    );
                  },
                ),
                _buildPermissionToggle(
                  icon: _attachmentAllowDownload
                      ? CommonIcons.download
                      : CommonIcons.downloadOff,
                  label: 'Download',
                  isActive: _attachmentAllowDownload,
                  onTap: () {
                    setState(
                      () =>
                          _attachmentAllowDownload = !_attachmentAllowDownload,
                    );
                  },
                ),
                _buildPermissionToggle(
                  icon: _attachmentAllowShare
                      ? CommonIcons.share
                      : CommonIcons.shareOff,
                  label: 'Share',
                  isActive: _attachmentAllowShare,
                  onTap: () {
                    setState(
                      () => _attachmentAllowShare = !_attachmentAllowShare,
                    );
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPermissionToggle({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isActive
              ? context.colors.primary.withValues(alpha: 0.1)
              : context.colors.textHint.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isActive
                ? context.colors.primary.withValues(alpha: 0.3)
                : context.colors.textHint.withValues(alpha: 0.1),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: isActive
                  ? context.colors.primary
                  : context.colors.textHint,
            ),
            CommonSpaces.w6,
            Text(
              label,
              style: context.bodySmall.copyWith(
                color: isActive
                    ? context.colors.primary
                    : context.colors.textHint,
                fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return "0 B";
    const suffixes = ["B", "KB", "MB", "GB"];
    var i = 0;
    double w = bytes.toDouble();
    while (w >= 1024 && i < suffixes.length - 1) {
      w /= 1024;
      i++;
    }
    return "${w.toStringAsFixed(1)} ${suffixes[i]}";
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider<ChatBloc>.value(
      value: _chatBloc,
      child: BlocListener<CallWebRtcBloc, CallWebRtcState>(
        bloc: _callWebRtcBloc,
        listener: (context, callState) {
          if (callState is CallEnded ||
              callState is CallRejected ||
              callState is CallIdle) {
            _chatBloc.add(
              ReceiveCallLogUpdateEvent(
                callLogData: {'conversation_id': widget.conversationId},
              ),
            );
          }
        },
        child: BlocConsumer<ChatBloc, ChatState>(
          listener: (context, state) {
            if (state is ChatError) {
              context.showErrorNotification(state.errorMessage);
            } else if (state is ChatDeleted) {
              if (ModalRoute.of(context)?.isCurrent == true) {
                Navigator.of(context).pop();
              }
            } else if (state is ChatLoaded &&
                state.notificationMessage != null) {
              context.showInfoNotification(state.notificationMessage!);
            }

            if (state is ChatLoaded) {
              _checkUnknownContactStatus(state.messages);

              // Dynamically resolve contact name from loaded messages if currently generic
              if (!_effectiveIsGroup &&
                  !widget.isGroup &&
                  _isGenericName(_effectiveContactName)) {
                final senderMsg = state.messages.firstWhereOrNull(
                  (m) =>
                      !_isMessageFromMe(m, state.myId) &&
                      (m.senderName != null &&
                          !_isGenericName(m.senderName!.trim())),
                );
                if (senderMsg != null && mounted) {
                  setState(() {
                    _effectiveContactName = senderMsg.senderName!.trim();
                  });
                }
              }
              final activeScreenshotPerm =
                  state.firstActiveScreenshotPermission ??
                  (state.activeScreenPermission != null &&
                          state.activeScreenPermission!.isScreenshot
                      ? state.activeScreenPermission
                      : null);
              final activeRecordPerm =
                  state.firstActiveScreenRecordPermission ??
                  (state.activeScreenPermission != null &&
                          state.activeScreenPermission!.isScreenRecord
                      ? state.activeScreenPermission
                      : null);

              final isScreenshotAllowed =
                  (_localRemainingScreenshots == null ||
                      _localRemainingScreenshots! > 0) &&
                  (state.totalRemainingScreenshots > 0 ||
                      (activeScreenshotPerm != null &&
                          !activeScreenshotPerm.isCompleted &&
                          !activeScreenshotPerm.isRejected &&
                          (activeScreenshotPerm.remainingCount ??
                                  activeScreenshotPerm.allowedCount ??
                                  1) >
                              0));
              final isScreenRecordAllowed =
                  activeRecordPerm != null &&
                  !activeRecordPerm.isCompleted &&
                  !activeRecordPerm.isRejected &&
                  activeRecordPerm.durationSeconds != null;

              if (isScreenshotAllowed) {
                // FLAG_SECURE remains enabled to completely disable hardware buttons (Power+Down)
                // and 3-finger swipe gestures. Screenshots can only be taken via in-app "Take it" button.
                getIt<ScreenProtectionService>().enableProtection();

                final targetId =
                    activeScreenshotPerm?.id ?? 'screenshot_active';
                if (_activeScreenshotPermissionId != targetId) {
                  _screenshotAutoExpireTimer?.cancel();
                  _screenshotAutoExpireTimer = null;
                  _activeScreenshotPermissionId = targetId;
                  _localRemainingScreenshots =
                      state.totalRemainingScreenshots > 0
                      ? state.totalRemainingScreenshots
                      : (activeScreenshotPerm?.remainingCount ??
                            activeScreenshotPerm?.allowedCount ??
                            1);
                  _localTotalAllowedScreenshots =
                      state.totalAllowedScreenshots > 0
                      ? state.totalAllowedScreenshots
                      : (activeScreenshotPerm?.allowedCount ?? 1);
                }
              } else if (_localRemainingScreenshots != null &&
                  _localRemainingScreenshots! <= 0) {
                getIt<ScreenProtectionService>().enableProtection();
              } else if (isScreenRecordAllowed) {
                // Screen recording approved: check for existing paused session to resume
                final existingSession =
                    getIt<ScreenProtectionService>().activeRecordingSession;
                if (existingSession != null &&
                    existingSession.permissionId == activeRecordPerm.id &&
                    existingSession.conversationId == widget.conversationId) {
                  if (_isScreenRecordingPaused || !_isScreenRecordingActive) {
                    _resumeScreenRecording();
                  }
                }
                // NOTE: Do NOT auto-start! Screen recording starts ONLY when user taps "Start Record" button.
              } else if (activeRecordPerm != null &&
                  (activeRecordPerm.isCompleted ||
                      activeRecordPerm.isRejected ||
                      activeRecordPerm.isRevoked)) {
                // Explicitly terminated on server
                if (_isScreenRecordingActive) {
                  _stopScreenRecording(
                    _activeScreenRecordPermissionId ?? '',
                    completedByTimer: false,
                  );
                }
                _screenRecordTimer?.cancel();
                _screenRecordTimer = null;
                _screenRecordCountdownTimer?.cancel();
                _screenRecordCountdownTimer = null;
                _activeScreenRecordPermissionId = null;
                _screenshotAutoExpireTimer?.cancel();
                _screenshotAutoExpireTimer = null;
                _activeScreenshotPermissionId = null;
                _localRemainingScreenshots = null;
                _localTotalAllowedScreenshots = null;
                getIt<ScreenProtectionService>().setActiveRecordingSession(
                  null,
                );
                getIt<ScreenProtectionService>().enableProtection();
              }
            }

            if (state is ChatLoaded &&
                !_hasScrolledToInitialTarget &&
                widget.initialTargetMessageId != null) {
              _hasScrolledToInitialTarget = true;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) {
                  _scrollToMessage(
                    widget.initialTargetMessageId!,
                    highlight: true,
                  );
                }
              });
            }
          },
          builder: (context, state) {
            final isLoading = state is ChatLoading || state is ChatInitial;
            final messages = state is ChatLoaded
                ? state.messages
                : <MessageModel>[];
            final displayedMessages = _getDisplayedMessages(messages);
            final isOtherUserTyping =
                state is ChatLoaded &&
                state.isRecipientTyping &&
                !_isChatUnaccepted &&
                _isTypingIndicatorEnabled();
            // Custom Wallpaper or Color Theme
            final customWallpaperUrl = state is ChatLoaded
                ? state.customWallpaperUrl
                : null;
            final apiThemeColor = state is ChatLoaded
                ? state.themeColor?.toColor()
                : null;
            final customBgColor =
                apiThemeColor ??
                (state is ChatLoaded ? state.customBgColor : null);

            DecorationImage? bgDecorationImage;
            if (customWallpaperUrl != null && customWallpaperUrl.isNotEmpty) {
              ImageProvider? imgProvider;
              final cleanUrl = customWallpaperUrl.replaceFirst('file://', '');
              if (customWallpaperUrl.startsWith('http://') ||
                  customWallpaperUrl.startsWith('https://')) {
                var networkUrl = customWallpaperUrl;
                if (networkUrl.contains('minio')) {
                  try {
                    final serverUri = Uri.parse(CommonEndpoints.baseUrl);
                    if (serverUri.host.isNotEmpty) {
                      networkUrl = networkUrl.replaceAll(
                        'minio',
                        serverUri.host,
                      );
                    }
                  } catch (_) {}
                }
                imgProvider = NetworkImage(networkUrl);
              } else if (customWallpaperUrl.startsWith('assets/')) {
                imgProvider = AssetImage(customWallpaperUrl);
              } else if (!kIsWeb &&
                  (customWallpaperUrl.startsWith('/') ||
                      customWallpaperUrl.startsWith('file:'))) {
                final file = File(cleanUrl);
                if (file.existsSync()) {
                  imgProvider = FileImage(file);
                }
              } else {
                imgProvider = NetworkImage(customWallpaperUrl);
              }
              if (imgProvider != null) {
                bgDecorationImage = DecorationImage(
                  image: imgProvider,
                  fit: BoxFit.cover,
                );
              }
            }
            if (bgDecorationImage == null) {
              bgDecorationImage = DecorationImage(
                image: const AssetImage('assets/images/chat_bg.png'),
                fit: BoxFit.cover,
                opacity: context.colors.isDark ? 0.08 : 0.42,
                colorFilter: context.colors.isDark
                    ? const ColorFilter.matrix(<double>[
                        -1.0, 0.0, 0.0, 0.0, 255.0, // red
                        0.0, -1.0, 0.0, 0.0, 255.0, // green
                        0.0, 0.0, -1.0, 0.0, 255.0, // blue
                        0.0, 0.0, 0.0, 1.0, 0.0, // alpha
                      ])
                    : null,
              );
            }

            final defaultChatBgColor = context.colors.isDark
                ? const Color(0xFF0C1317)
                : const Color(0xFFEFEAE2);

            return PopScope(
              canPop:
                  _selectedMessageIds.isEmpty && _reactionMenuMessage == null,
              onPopInvokedWithResult: (didPop, _) {
                if (didPop) return;
                setState(() {
                  _reactionMenuMessage = null;
                  _selectedMessageIds.clear();
                });
              },
              child: RepaintBoundary(
                key: _chatRepaintKey,
                child: Scaffold(
                  backgroundColor: customBgColor ?? defaultChatBgColor,
                  appBar: _buildAppBar(context, state),
                  body: Stack(
                    key: _chatBodyKey,
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: () {
                          if (_reactionMenuMessage != null ||
                              _selectedMessageIds.isNotEmpty) {
                            setState(() {
                              _reactionMenuMessage = null;
                              _selectedMessageIds.clear();
                            });
                          }
                        },
                        child: Container(
                          decoration: BoxDecoration(image: bgDecorationImage),
                          child: Column(
                            children: [
                              SafeArea(
                                bottom: false,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _buildOngoingCallBanner(),
                                    _buildPinnedMessageBanner(state),
                                    _buildIncomingScreenPermissionBanner(state),
                                    _buildActiveScreenPermissionBanner(state),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: NotificationListener<ScrollNotification>(
                                  onNotification:
                                      (ScrollNotification notification) {
                                        if (_reactionMenuMessage != null) {
                                          setState(() {
                                            _reactionMenuMessage = null;
                                          });
                                        }
                                        if (notification.metrics.pixels >=
                                            notification
                                                    .metrics
                                                    .maxScrollExtent -
                                                300) {
                                          _chatBloc.add(
                                            LoadMoreMessagesEvent(
                                              conversationId:
                                                  widget.conversationId,
                                            ),
                                          );
                                        }
                                        return false;
                                      },
                                  child: RefreshIndicator(
                                    onRefresh: _reloadChats,
                                    color: context.colors.primary,
                                    child: isLoading
                                        ? Center(
                                            child: CircularProgressIndicator(
                                              color: context.colors.primary,
                                            ),
                                          )
                                        : displayedMessages.isEmpty
                                        ? SingleChildScrollView(
                                            physics: const BouncingScrollPhysics(
                                              parent:
                                                  AlwaysScrollableScrollPhysics(),
                                            ),
                                            controller: _scrollController,
                                            child: Container(
                                              height:
                                                  MediaQuery.of(
                                                    context,
                                                  ).size.height *
                                                  0.7,
                                              alignment: Alignment.center,
                                              child: _buildEmptyScreen(context),
                                            ),
                                          )
                                        : Builder(
                                            builder: (context) {
                                              final groupedItems =
                                                  _groupChatMessages(
                                                    displayedMessages,
                                                  );
                                              return ListView.builder(
                                                controller: _scrollController,
                                                reverse: true,
                                                physics:
                                                    const BouncingScrollPhysics(
                                                      parent:
                                                          AlwaysScrollableScrollPhysics(),
                                                    ),
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      vertical: 16,
                                                    ),
                                                itemCount:
                                                    groupedItems.length +
                                                    (isOtherUserTyping ? 1 : 0),
                                                itemBuilder: (context, index) {
                                                  if (isOtherUserTyping &&
                                                      index == 0) {
                                                    return _buildTypingIndicator();
                                                  }

                                                  final adjustedIndex =
                                                      isOtherUserTyping
                                                      ? index - 1
                                                      : index;
                                                  final item =
                                                      groupedItems[groupedItems
                                                              .length -
                                                          1 -
                                                          adjustedIndex];
                                                  final rawMsg =
                                                      item.primaryMessage;
                                                  final isMe =
                                                      state is ChatLoaded &&
                                                      _isMessageFromMe(
                                                        rawMsg,
                                                        state.myId,
                                                      );
                                                  final msg =
                                                      _resolveEffectivePermissions(
                                                        rawMsg,
                                                      );
                                                  final isGrouped =
                                                      item.groupedImages !=
                                                          null &&
                                                      item
                                                              .groupedImages!
                                                              .length >
                                                          1;
                                                  final groupedList = item
                                                      .groupedImages
                                                      ?.map((m) {
                                                        return _resolveEffectivePermissions(
                                                          m,
                                                        );
                                                      })
                                                      .toList();
                                                  final allGroupIds = isGrouped
                                                      ? groupedList!
                                                            .map((m) => m.id)
                                                            .toSet()
                                                      : {msg.id};
                                                  final isSelected = allGroupIds
                                                      .any(
                                                        (id) =>
                                                            _selectedMessageIds
                                                                .contains(id),
                                                      );

                                                  String? replySenderName;
                                                  String? replyBody;
                                                  if (msg.isReply &&
                                                      msg.replyMessageId !=
                                                          null) {
                                                    try {
                                                      final parent = messages
                                                          .firstWhere(
                                                            (m) =>
                                                                m.id ==
                                                                msg.replyMessageId,
                                                          );
                                                      replySenderName =
                                                          (state
                                                                  is ChatLoaded &&
                                                              _isMessageFromMe(
                                                                parent,
                                                                state.myId,
                                                              ))
                                                          ? 'You'
                                                          : (widget.isGroup
                                                                ? _resolveSenderName(
                                                                    parent
                                                                        .senderId,
                                                                    parent
                                                                        .senderName,
                                                                  )
                                                                : widget
                                                                      .contactName);
                                                      replyBody =
                                                          _getReplyMessageBody(
                                                            parent,
                                                          );
                                                    } catch (_) {
                                                      replySenderName = isMe
                                                          ? (widget.isGroup
                                                                ? 'Group'
                                                                : widget
                                                                      .contactName)
                                                          : 'You';
                                                      replyBody =
                                                          msg.replyMessageBody;
                                                    }
                                                  }

                                                  // --- Date separator logic ---
                                                  final msgDate =
                                                      _parseMessageDate(
                                                        msg.createdAt,
                                                      );
                                                  final msgDay = msgDate != null
                                                      ? DateTime(
                                                          msgDate.year,
                                                          msgDate.month,
                                                          msgDate.day,
                                                        )
                                                      : null;

                                                  bool showDateSeparator =
                                                      false;
                                                  if (msgDay != null) {
                                                    final olderIndex =
                                                        adjustedIndex + 1;
                                                    if (olderIndex <
                                                        groupedItems.length) {
                                                      final olderItem =
                                                          groupedItems[groupedItems
                                                                  .length -
                                                              1 -
                                                              olderIndex];
                                                      final olderDate =
                                                          _parseMessageDate(
                                                            olderItem
                                                                .primaryMessage
                                                                .createdAt,
                                                          );
                                                      if (olderDate != null) {
                                                        final olderDay =
                                                            DateTime(
                                                              olderDate.year,
                                                              olderDate.month,
                                                              olderDate.day,
                                                            );
                                                        showDateSeparator =
                                                            msgDay != olderDay;
                                                      }
                                                    } else {
                                                      showDateSeparator = true;
                                                    }
                                                  }

                                                  final bubble = Dismissible(
                                                    key: ValueKey(
                                                      'dismiss_${msg.id}',
                                                    ),
                                                    direction:
                                                        (widget.isReadOnly ||
                                                            _isSystemMessage(
                                                              msg,
                                                            ))
                                                        ? DismissDirection.none
                                                        : DismissDirection
                                                              .horizontal,
                                                    confirmDismiss: (direction) async {
                                                      if (widget.isReadOnly)
                                                        return false;
                                                      if (direction ==
                                                          DismissDirection
                                                              .startToEnd) {
                                                        // Swipe right to delete
                                                        _showDeleteDialog(
                                                          context,
                                                          isGrouped
                                                              ? groupedList!
                                                              : [msg],
                                                        );
                                                        return false;
                                                      } else if (direction ==
                                                          DismissDirection
                                                              .endToStart) {
                                                        // Swipe left to reply
                                                        setState(() {
                                                          _replyingToMessage =
                                                              msg;
                                                          _editingMessage =
                                                              null;
                                                          _messageController
                                                              .clear();
                                                          _inputFocusNode
                                                              .requestFocus();
                                                        });
                                                        return false;
                                                      }
                                                      return false;
                                                    },
                                                    background: Container(
                                                      alignment:
                                                          Alignment.centerLeft,
                                                      padding:
                                                          const EdgeInsets.only(
                                                            left: 20.0,
                                                          ),
                                                      color: Colors.redAccent
                                                          .withValues(
                                                            alpha: 0.15,
                                                          ),
                                                      child: const Icon(
                                                        CommonIcons
                                                            .deleteOutline,
                                                        color: Colors.redAccent,
                                                      ),
                                                    ),
                                                    secondaryBackground: Container(
                                                      alignment:
                                                          Alignment.centerRight,
                                                      padding:
                                                          const EdgeInsets.only(
                                                            right: 20.0,
                                                          ),
                                                      color: context
                                                          .colors
                                                          .primary
                                                          .withValues(
                                                            alpha: 0.15,
                                                          ),
                                                      child: Icon(
                                                        CommonIcons.reply,
                                                        color: context
                                                            .colors
                                                            .primary,
                                                      ),
                                                    ),
                                                    child: GestureDetector(
                                                      behavior: HitTestBehavior
                                                          .opaque,
                                                      onTapDown: (details) {
                                                        _tapPosition = details
                                                            .globalPosition;
                                                      },
                                                      onLongPress: () {
                                                        if (widget.isReadOnly ||
                                                            msg.isDeleted)
                                                          return;
                                                        HapticFeedback.mediumImpact();
                                                        setState(() {
                                                          if (_selectedMessageIds
                                                              .isNotEmpty) {
                                                            _reactionMenuMessage =
                                                                null;
                                                            if (isSelected) {
                                                              _selectedMessageIds
                                                                  .removeAll(
                                                                    allGroupIds,
                                                                  );
                                                            } else {
                                                              _selectedMessageIds
                                                                  .addAll(
                                                                    allGroupIds,
                                                                  );
                                                            }
                                                          } else {
                                                            _selectedMessageIds
                                                                .clear();
                                                            _selectedMessageIds
                                                                .addAll(
                                                                  allGroupIds,
                                                                );
                                                            _reactionMenuMessage =
                                                                msg;
                                                            _reactionMenuPosition =
                                                                _tapPosition;
                                                          }
                                                        });
                                                      },
                                                      onTap: () {
                                                        if (widget.isReadOnly ||
                                                            msg.isDeleted)
                                                          return;
                                                        if (_selectedMessageIds
                                                            .isNotEmpty) {
                                                          setState(() {
                                                            _reactionMenuMessage =
                                                                null;
                                                            if (isSelected) {
                                                              _selectedMessageIds
                                                                  .removeAll(
                                                                    allGroupIds,
                                                                  );
                                                            } else {
                                                              _selectedMessageIds
                                                                  .addAll(
                                                                    allGroupIds,
                                                                  );
                                                            }
                                                          });
                                                        }
                                                      },
                                                      child: IgnorePointer(
                                                        ignoring:
                                                            _selectedMessageIds
                                                                .isNotEmpty,
                                                        child: MessageBubble(
                                                          messageId: msg.id,
                                                          conversationId: widget
                                                              .conversationId,
                                                          message: msg.content,
                                                          time: _formatTime(
                                                            msg.isEdited &&
                                                                    msg
                                                                        .updatedAt
                                                                        .isNotEmpty
                                                                ? msg.updatedAt
                                                                : msg.createdAt,
                                                          ),
                                                          isMe: isMe,
                                                          isRead:
                                                              _isReadReceiptsEnabled()
                                                              ? msg.isRead
                                                              : false,
                                                          isDelivered:
                                                              msg.isDelivered ||
                                                              msg.isRead,
                                                          isDeleted:
                                                              msg.isDeleted,
                                                          isGroup:
                                                              widget.isGroup,
                                                          isForwarded:
                                                              msg.isForwarded,
                                                          forwardedFromMessageId:
                                                              msg.forwardedFromMessageId,
                                                          mediaOwnerId:
                                                              msg.mediaOwnerId,
                                                          recipientId:
                                                              widget
                                                                  .recipientId
                                                                  .isNotEmpty
                                                              ? widget
                                                                    .recipientId
                                                              : (isMe
                                                                    ? null
                                                                    : msg.senderId),
                                                          senderName:
                                                              widget.isGroup &&
                                                                  !isMe
                                                              ? _resolveSenderName(
                                                                  msg.senderId,
                                                                  msg.senderName,
                                                                )
                                                              : null,
                                                          senderProfilePictureUrl:
                                                              widget.isGroup &&
                                                                  !isMe
                                                              ? _resolveSenderProfilePic(
                                                                  msg.senderId,
                                                                  msg.senderProfilePictureUrl,
                                                                )
                                                              : null,
                                                          type:
                                                              (msg.messageType ==
                                                                      'system' ||
                                                                  msg.messageType ==
                                                                      'group_event' ||
                                                                  msg.messageType ==
                                                                      'notification')
                                                              ? msg.messageType
                                                              : (msg.mediaType ??
                                                                    'text'),
                                                          latitude:
                                                              msg.latitude,
                                                          longitude:
                                                              msg.longitude,
                                                          address: msg.address,
                                                          locationTitle:
                                                              msg.locationTitle,
                                                          attachmentPath:
                                                              msg.mediaUrl,
                                                          attachmentName:
                                                              msg.attachmentName ??
                                                              (msg
                                                                      .content
                                                                      .isNotEmpty
                                                                  ? msg.content
                                                                  : 'File'),
                                                          attachmentBytes: msg
                                                              .attachmentBytes,
                                                          groupedImages:
                                                              groupedList,
                                                          isReply: msg.isReply,
                                                          replyMessageBody:
                                                              replyBody ??
                                                              msg.replyMessageBody,
                                                          replyMessageSenderName:
                                                              replySenderName,
                                                          isEdited:
                                                              msg.isEdited,
                                                          isPinned:
                                                              msg.isPinned,
                                                          isSelected:
                                                              isSelected,
                                                          isHighlighted:
                                                              isSelected ||
                                                              (msg.id ==
                                                                  _highlightedMessageId),
                                                          searchQuery:
                                                              (_isSearching &&
                                                                  _searchQuery
                                                                      .isNotEmpty)
                                                              ? _searchQuery
                                                              : (widget.initialSearchQuery ??
                                                                    ''),
                                                          isUploading:
                                                              msg.isUploading,
                                                          isFailed:
                                                              msg.isFailed,
                                                          onResendPressed: () =>
                                                              _resendMessage(
                                                                msg,
                                                              ),
                                                          allowShare:
                                                              widget.isReadOnly
                                                              ? false
                                                              : msg.allowShare,
                                                          allowDownload:
                                                              widget.isReadOnly
                                                              ? false
                                                              : msg.allowDownload,
                                                          allowView:
                                                              msg.allowView,
                                                          isViewOnce:
                                                              msg.isViewOnce,
                                                          maxViews:
                                                              msg.maxViews,
                                                          isViewOnceOpened: msg
                                                              .isViewOnceOpened,
                                                          isFileViewed:
                                                              msg.isFileViewed,
                                                          isFileDownloaded: msg
                                                              .isFileDownloaded,
                                                          isFileShared:
                                                              msg.isFileShared,
                                                          onSharePressed:
                                                              (widget.isReadOnly ||
                                                                  (!msg.allowShare &&
                                                                      !(isMe &&
                                                                          !msg.isForwarded)))
                                                              ? null
                                                              : () =>
                                                                    _showForwardBottomSheet(
                                                                      context,
                                                                      msg,
                                                                    ),
                                                          fileSize:
                                                              msg.fileSize,
                                                          callMeta:
                                                              msg.callMeta,
                                                          isReadOnly:
                                                              widget.isReadOnly,
                                                          expiry: msg.expiry,
                                                          reactions:
                                                              msg.reactions,
                                                          onReactionTap: (emoji) {
                                                            _chatBloc.add(
                                                              ToggleMessageReactionEvent(
                                                                conversationId:
                                                                    widget
                                                                        .conversationId,
                                                                messageId:
                                                                    msg.id,
                                                                emoji: emoji,
                                                              ),
                                                            );
                                                          },
                                                          isRecipientOnline:
                                                              state
                                                                  is ChatLoaded
                                                              ? state
                                                                    .isRecipientOnline
                                                              : false,
                                                          onMentionTap: (mention) =>
                                                              _handleMentionTap(
                                                                context,
                                                                mention,
                                                              ),
                                                          isLive: msg.isLive,
                                                          isLiveActive:
                                                              msg.isLiveActive,
                                                          liveDurationSeconds: msg
                                                              .liveDurationSeconds,
                                                          liveExpiresAt:
                                                              msg.liveExpiresAt,
                                                          liveComment:
                                                              msg.liveComment,
                                                          onStopLiveLocation: () =>
                                                              _stopLiveLocation(
                                                                msg.id,
                                                              ),
                                                        ),
                                                      ),
                                                    ),
                                                  );

                                                  if (showDateSeparator &&
                                                      msgDay != null) {
                                                    return Column(
                                                      mainAxisSize:
                                                          MainAxisSize.min,
                                                      children: [
                                                        _buildDateSeparator(
                                                          _getDateLabel(msgDay),
                                                        ),
                                                        bubble,
                                                      ],
                                                    );
                                                  }
                                                  return bubble;
                                                },
                                              );
                                            },
                                          ),
                                  ),
                                ),
                              ),
                              Container(
                                color: Colors.transparent,
                                child: SafeArea(
                                  top: false,
                                  child: _buildBottomSection(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_reactionMenuMessage != null) ...[
                        _buildFloatingReactionMenu(
                          context,
                          _reactionMenuMessage!,
                        ),
                      ],
                      if (_isDeleting) const CommonLoadingOverlay(),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildTypingIndicator() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: context.colors.lightBackground,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(3, (index) {
                return _TypingDot(index: index);
              }),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyScreen(BuildContext context) {
    if (_isSearching && _searchQuery.isNotEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 72,
              color: context.colors.textHint.withValues(alpha: 0.5),
            ),
            CommonSpaces.h16,
            Text(
              'No messages found',
              style: context.titleMedium.copyWith(
                color: context.colors.textSecondary,
                fontWeight: FontWeight.bold,
              ),
            ),
            CommonSpaces.h8,
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                'No messages, photos, or media match "$_searchQuery"',
                textAlign: TextAlign.center,
                style: context.bodySmall.copyWith(
                  color: context.colors.textHint,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            CommonIcons.chatBubbleOutline,
            size: 80,
            color: context.colors.textHint.withValues(alpha: 0.5),
          ),
          CommonSpaces.h16,
          Text(
            'No messages yet',
            style: context.titleMedium.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
          CommonSpaces.h8,
          Text(
            'Send a message to start the conversation',
            style: context.bodySmall.copyWith(color: context.colors.textHint),
          ),
        ],
      ),
    );
  }

  /// Parses a createdAt string (unix timestamp or ISO 8601) into a local DateTime.
  DateTime? _parseMessageDate(String createdAt) {
    try {
      final parsedInt = int.tryParse(createdAt);
      if (parsedInt != null) {
        if (createdAt.length <= 10) {
          return DateTime.fromMillisecondsSinceEpoch(
            parsedInt * 1000,
          ).toLocal();
        } else {
          return DateTime.fromMillisecondsSinceEpoch(parsedInt).toLocal();
        }
      } else {
        return DateTime.parse(createdAt).toLocal();
      }
    } catch (_) {
      return null;
    }
  }

  /// Returns "Today", "Yesterday", or a formatted date string for a given day.
  String _getDateLabel(DateTime day) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final target = DateTime(day.year, day.month, day.day);

    if (target == today) return 'Today';
    if (target == yesterday) return 'Yesterday';

    // Format: "Mon, 2 Jun 2025"
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final weekday = weekdays[day.weekday - 1];
    final month = months[day.month - 1];
    return '$weekday, ${day.day} $month ${day.year}';
  }

  /// Builds a centered date chip separator, e.g. "Today", "Yesterday", "Mon, 2 Jun 2025".
  Widget _buildDateSeparator(String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          const Expanded(child: Divider(indent: 16, endIndent: 8)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: context.colors.lightBackground,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.colors.border, width: 0.5),
            ),
            child: Text(
              label,
              style: context.bodySmall.copyWith(
                color: context.colors.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const Expanded(child: Divider(indent: 8, endIndent: 16)),
        ],
      ),
    );
  }

  String _formatTime(String createdAt) {
    try {
      DateTime date;
      final parsedInt = int.tryParse(createdAt);
      if (parsedInt != null) {
        if (createdAt.length <= 10) {
          date = DateTime.fromMillisecondsSinceEpoch(
            parsedInt * 1000,
          ).toLocal();
        } else {
          date = DateTime.fromMillisecondsSinceEpoch(parsedInt).toLocal();
        }
      } else {
        date = DateTime.parse(createdAt).toLocal();
      }
      final hour = date.hour > 12
          ? date.hour - 12
          : (date.hour == 0 ? 12 : date.hour);
      final minute = date.minute.toString().padLeft(2, '0');
      final period = date.hour >= 12 ? 'PM' : 'AM';
      return '$hour:$minute $period';
    } catch (e) {
      return '';
    }
  }

  String _formatLastSeenStatus(String? lastSeenStr) {
    if (lastSeenStr == null ||
        lastSeenStr.trim().isEmpty ||
        lastSeenStr == 'null' ||
        lastSeenStr == '0')
      return '';
    try {
      DateTime date;
      final parsedInt = int.tryParse(lastSeenStr);
      if (parsedInt != null) {
        if (parsedInt <= 0) return '';
        if (lastSeenStr.length <= 10) {
          date = DateTime.fromMillisecondsSinceEpoch(
            parsedInt * 1000,
          ).toLocal();
        } else {
          date = DateTime.fromMillisecondsSinceEpoch(parsedInt).toLocal();
        }
      } else {
        date = DateTime.parse(lastSeenStr).toLocal();
      }
      if (date.year <= 2000) return '';
      final now = DateTime.now();
      final diff = now.difference(date);

      if (diff.isNegative || diff.inSeconds < 60) {
        return 'last seen just now';
      } else if (diff.inMinutes < 60) {
        final m = diff.inMinutes;
        return 'last seen $m ${m == 1 ? 'min' : 'mins'} ago';
      } else if (diff.inHours < 24) {
        final h = diff.inHours;
        return 'last seen $h ${h == 1 ? 'hour' : 'hours'} ago';
      } else if (diff.inDays == 1) {
        return 'last seen 1 day ago';
      } else if (diff.inDays < 365) {
        final d = diff.inDays;
        return 'last seen $d days ago';
      } else {
        final y = (diff.inDays / 365).floor();
        return 'last seen $y ${y == 1 ? 'year' : 'years'} ago';
      }
    } catch (e) {
      return '';
    }
  }

  PreferredSizeWidget _buildAppBar(BuildContext context, ChatState state) {
    if (_isSearching) {
      final messages = state is ChatLoaded ? state.messages : <MessageModel>[];
      final displayedMessages = _getDisplayedMessages(messages);

      return AppBar(
        backgroundColor: context.colors.scaffoldBackground,
        elevation: 0,
        leading: IconButton(
          icon: Icon(CommonIcons.arrowBack, color: context.colors.textPrimary),
          onPressed: () {
            setState(() {
              _isSearching = false;
              _searchQuery = '';
              _apiSearchResults = [];
              _isSearchingApi = false;
              _searchController.clear();
            });
          },
        ),
        title: Container(
          height: 42,
          decoration: BoxDecoration(
            color: context.colors.isDark
                ? const Color(0xFF1E2822)
                : const Color(0xFFF0F4F2),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: context.colors.primary.withValues(alpha: 0.6),
              width: 1.2,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              Icon(Icons.search, size: 20, color: context.colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _searchController,
                  autofocus: true,
                  style: TextStyle(
                    fontSize: 16,
                    fontFamily: CommonFonts.primaryFont,
                    color: context.colors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Search messages, photos, docs...',
                    hintStyle: TextStyle(
                      fontSize: 15,
                      fontFamily: CommonFonts.primaryFont,
                      color: context.colors.textHint,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onChanged: _onSearchChanged,
                ),
              ),
              if (_isSearchingApi)
                Container(
                  width: 16,
                  height: 16,
                  margin: const EdgeInsets.only(right: 6),
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: context.colors.primary,
                  ),
                ),
              if (_searchQuery.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    setState(() {
                      _searchQuery = '';
                      _searchController.clear();
                      _apiSearchResults = [];
                      _isSearchingApi = false;
                    });
                  },
                  child: Icon(
                    Icons.close,
                    size: 18,
                    color: context.colors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
        actions: [
          if (_searchQuery.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: context.colors.primary.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${displayedMessages.length}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: context.colors.primary,
                    ),
                  ),
                ),
              ),
            )
          else
            const SizedBox(width: 8),
        ],
      );
    }

    if (_selectedMessageIds.isNotEmpty) {
      final myId = state is ChatLoaded ? state.myId : '';
      final selectedMsgs = state is ChatLoaded
          ? state.messages
                .where((m) => _selectedMessageIds.contains(m.id))
                .toList()
          : <MessageModel>[];
      final isSingle = selectedMsgs.length == 1;
      final singleMsg = isSingle ? selectedMsgs.first : null;
      final isSingleMe =
          singleMsg != null &&
          (singleMsg.senderId == myId || singleMsg.senderId == 'me');
      final isSingleText =
          singleMsg != null &&
          (singleMsg.mediaType == null || singleMsg.mediaType == 'text');
      final hasAnyText = selectedMsgs.any(
        (m) =>
            (m.mediaType == null || m.mediaType == 'text') &&
            m.content.isNotEmpty,
      );
      final canForward =
          selectedMsgs.isNotEmpty && selectedMsgs.every((m) => m.allowShare);
      final isRecipientOnline = state is ChatLoaded
          ? state.isRecipientOnline
          : false;

      return AppBar(
        backgroundColor: context.colors.primary,
        elevation: 1,
        titleSpacing: 0,
        leading: IconButton(
          icon: Icon(CommonIcons.close, color: context.colors.pureWhite),
          tooltip: 'Close',
          padding: const EdgeInsets.symmetric(horizontal: 4),
          constraints: const BoxConstraints(minWidth: 38, minHeight: 40),
          visualDensity: VisualDensity.compact,
          onPressed: () {
            setState(() {
              _reactionMenuMessage = null;
              _selectedMessageIds.clear();
            });
          },
        ),
        title: Text(
          '${_selectedMessageIds.length}',
          style: context.titleMedium.copyWith(
            color: context.colors.pureWhite,
            fontWeight: FontWeight.bold,
          ),
        ),
        actions: [
          if (isSingle && singleMsg != null) ...[
            // Reply
            IconButton(
              icon: Icon(Icons.reply_rounded, color: context.colors.pureWhite),
              tooltip: 'Reply',
              padding: const EdgeInsets.symmetric(horizontal: 4),
              constraints: const BoxConstraints(minWidth: 38, minHeight: 40),
              visualDensity: VisualDensity.compact,
              onPressed: () {
                setState(() {
                  _reactionMenuMessage = null;
                  _replyingToMessage = singleMsg;
                  _editingMessage = null;
                  _selectedMessageIds.clear();
                });
                _inputFocusNode.requestFocus();
              },
            ),
            // Edit (if sent by me and is text and not deleted)
            if (isSingleMe && isSingleText && !singleMsg.isDeleted)
              IconButton(
                icon: Icon(
                  Icons.edit_outlined,
                  color: context.colors.pureWhite,
                ),
                tooltip: 'Edit',
                padding: const EdgeInsets.symmetric(horizontal: 4),
                constraints: const BoxConstraints(minWidth: 38, minHeight: 40),
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  setState(() {
                    _reactionMenuMessage = null;
                    _editingMessage = singleMsg;
                    _replyingToMessage = null;
                    _messageController.text = singleMsg.content;
                    _isTyping = true;
                    _selectedMessageIds.clear();
                  });
                  _inputFocusNode.requestFocus();
                },
              ),
            // Pin / Unpin
            IconButton(
              icon: Icon(
                singleMsg.isPinned
                    ? Icons.push_pin_rounded
                    : Icons.push_pin_outlined,
                color: context.colors.pureWhite,
              ),
              tooltip: singleMsg.isPinned ? 'Unpin' : 'Pin',
              padding: const EdgeInsets.symmetric(horizontal: 4),
              constraints: const BoxConstraints(minWidth: 38, minHeight: 40),
              visualDensity: VisualDensity.compact,
              onPressed: () {
                final shouldPin = !singleMsg.isPinned;
                _chatBloc.add(
                  PinMessageEvent(
                    messageId: singleMsg.id,
                    conversationId: widget.conversationId,
                    isPinned: shouldPin,
                  ),
                );
                setState(() {
                  _reactionMenuMessage = null;
                  _selectedMessageIds.clear();
                });
              },
            ),
          ],
          // Copy (if text is present)
          if (hasAnyText)
            IconButton(
              icon: Icon(CommonIcons.copy, color: context.colors.pureWhite),
              tooltip: 'Copy',
              padding: const EdgeInsets.symmetric(horizontal: 4),
              constraints: const BoxConstraints(minWidth: 38, minHeight: 40),
              visualDensity: VisualDensity.compact,
              onPressed: () {
                final text = selectedMsgs
                    .where(
                      (m) =>
                          (m.mediaType == null || m.mediaType == 'text') &&
                          m.content.isNotEmpty,
                    )
                    .map((m) => m.content)
                    .join('\n');
                if (text.isNotEmpty) {
                  Clipboard.setData(ClipboardData(text: text));
                  context.showSuccessNotification(
                    selectedMsgs.length > 1
                        ? 'Messages copied to clipboard'
                        : 'Message copied to clipboard',
                  );
                }
                setState(() {
                  _reactionMenuMessage = null;
                  _selectedMessageIds.clear();
                });
              },
            ),
          // Forward
          if (canForward && selectedMsgs.isNotEmpty)
            IconButton(
              icon: Transform.flip(
                flipX: true,
                child: Icon(
                  Icons.reply_rounded,
                  color: context.colors.pureWhite,
                ),
              ),
              tooltip: 'Forward',
              padding: const EdgeInsets.symmetric(horizontal: 4),
              constraints: const BoxConstraints(minWidth: 38, minHeight: 40),
              visualDensity: VisualDensity.compact,
              onPressed: () {
                final msgToForward = isSingle ? singleMsg! : selectedMsgs.first;
                setState(() {
                  _reactionMenuMessage = null;
                  _selectedMessageIds.clear();
                });
                _showForwardBottomSheet(context, msgToForward);
              },
            ),
          // Info (if sent by me)
          if (isSingleMe)
            IconButton(
              icon: Icon(
                Icons.info_outline_rounded,
                color: context.colors.pureWhite,
              ),
              tooltip: 'Info',
              padding: const EdgeInsets.symmetric(horizontal: 4),
              constraints: const BoxConstraints(minWidth: 38, minHeight: 40),
              visualDensity: VisualDensity.compact,
              onPressed: () {
                _showMessageInfo(context, singleMsg, isRecipientOnline);
                setState(() {
                  _reactionMenuMessage = null;
                  _selectedMessageIds.clear();
                });
              },
            ),
          // Delete
          if (selectedMsgs.isNotEmpty)
            IconButton(
              icon: Icon(CommonIcons.delete, color: context.colors.pureWhite),
              tooltip: 'Delete',
              padding: const EdgeInsets.symmetric(horizontal: 4),
              constraints: const BoxConstraints(minWidth: 38, minHeight: 40),
              visualDensity: VisualDensity.compact,
              onPressed: () {
                setState(() {
                  _reactionMenuMessage = null;
                });
                _showDeleteDialog(context, selectedMsgs);
              },
            ),
          CommonSpaces.w8,
        ],
      );
    }

    final isBlocked = state is ChatLoaded && state.isBlocked;
    final isUnaccepted = _isChatUnaccepted;
    final myLastSeenEnabled = getIt<StorageService>().getLastSeenEnabled();
    final recipientLastSeenEnabled = (state is ChatLoaded
        ? state.lastSeenEnabled
        : widget.initialLastSeenEnabled);
    final isLastSeenAllowed = myLastSeenEnabled && recipientLastSeenEnabled;
    final isOnline =
        (state is ChatLoaded ? state.isRecipientOnline : widget.isOnline) &&
        !isBlocked &&
        !isUnaccepted &&
        isLastSeenAllowed;
    final isTyping =
        (state is ChatLoaded && state.isRecipientTyping) &&
        !isBlocked &&
        !isUnaccepted &&
        _isTypingIndicatorEnabled();
    final lastSeen = (isBlocked || isUnaccepted || !isLastSeenAllowed)
        ? null
        : (state is ChatLoaded ? state.lastSeen : null);
    final effectivePicUrl = isBlocked
        ? null
        : (_effectiveProfilePic ?? widget.profilePictureUrl);
    final isGroup = _effectiveIsGroup || widget.isGroup;
    String? fallbackSenderName;
    if (state is ChatLoaded && !isGroup) {
      final senderMsg = state.messages.firstWhereOrNull(
        (m) =>
            !_isMessageFromMe(m, state.myId) &&
            (m.senderName != null && !_isGenericName(m.senderName!.trim())),
      );
      fallbackSenderName = senderMsg?.senderName?.trim();
    }

    final displayTitle = !_isGenericName(_effectiveContactName)
        ? _effectiveContactName
        : (!_isGenericName(widget.contactName)
              ? widget.contactName
              : (fallbackSenderName != null && fallbackSenderName.isNotEmpty
                    ? fallbackSenderName
                    : (isGroup ? 'Group Chat' : 'Chat')));

    return AppBar(
      backgroundColor: context.colors.scaffoldBackground,
      elevation: 0,
      iconTheme: IconThemeData(color: context.colors.textPrimary),
      titleSpacing: 0,
      title: GestureDetector(
        onTap: () {
          if (widget.isReadOnly) return;
          if (isGroup) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => BlocProvider.value(
                  value: _chatBloc,
                  child: GroupInfoPage(
                    conversationId: widget.conversationId,
                    groupName: displayTitle,
                    groupColor: widget.contactColor,
                  ),
                ),
              ),
            );
          } else {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => BlocProvider.value(
                  value: _chatBloc,
                  child: ContactProfilePage(
                    conversationId: widget.conversationId,
                    contactName: displayTitle,
                    contactColor: widget.contactColor,
                    isOnline: isOnline,
                    recipientId: widget.recipientId,
                    profilePictureUrl: effectivePicUrl,
                  ),
                ),
              ),
            );
          }
        },
        child: Row(
          children: [
            GestureDetector(
              onTap: () {
                if (effectivePicUrl != null && effectivePicUrl.isNotEmpty) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          FullScreenImagePage(imageUrl: effectivePicUrl),
                    ),
                  );
                }
              },
              child: Stack(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: widget.contactColor.withValues(alpha: 0.2),
                      shape: BoxShape.circle,
                    ),
                    child: ClipOval(
                      child:
                          (effectivePicUrl != null &&
                              effectivePicUrl.isNotEmpty)
                          ? CachedNetworkImage(
                              imageUrl: effectivePicUrl,
                              fit: BoxFit.cover,
                              placeholder: (context, url) => Center(
                                child: Text(
                                  displayTitle.isNotEmpty
                                      ? displayTitle.substring(0, 1)
                                      : '?',
                                  style: context.titleMedium.copyWith(
                                    color: widget.contactColor,
                                  ),
                                ),
                              ),
                              errorWidget: (context, url, error) => Center(
                                child: Text(
                                  displayTitle.isNotEmpty
                                      ? displayTitle.substring(0, 1)
                                      : '?',
                                  style: context.titleMedium.copyWith(
                                    color: widget.contactColor,
                                  ),
                                ),
                              ),
                            )
                          : Center(
                              child: Text(
                                displayTitle.isNotEmpty
                                    ? displayTitle.substring(0, 1)
                                    : '?',
                                style: context.titleMedium.copyWith(
                                  color: widget.contactColor,
                                ),
                              ),
                            ),
                    ),
                  ),
                  if (isOnline)
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: context.colors.success,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: context.colors.scaffoldBackground,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            CommonSpaces.w12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    displayTitle,
                    style: context.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (!isGroup && (isBlocked || isUnaccepted))
                    const SizedBox.shrink()
                  else
                    Builder(
                      builder: (context) {
                        String subtitleText = '';
                        if (isTyping) {
                          subtitleText = 'Typing...';
                        } else if (isGroup) {
                          subtitleText = 'Group Chat';
                        } else if (isOnline) {
                          subtitleText = 'Online';
                        } else if (isLastSeenAllowed &&
                            lastSeen != null &&
                            lastSeen.isNotEmpty) {
                          subtitleText = _formatLastSeenStatus(lastSeen);
                        } else {
                          subtitleText = '';
                        }

                        if (subtitleText.isEmpty) {
                          return const SizedBox.shrink();
                        }

                        return Text(
                          subtitleText,
                          style: context.bodyMedium.copyWith(
                            color: (isTyping || (!isGroup && isOnline))
                                ? context.colors.success
                                : context.colors.textHint,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (widget.isReadOnly) ...[
          Center(
            child: Container(
              margin: const EdgeInsets.only(right: 4),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: context.colors.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: context.colors.primary.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 14,
                    color: context.colors.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Read Only',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: context.colors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          PopupMenuButton<String>(
            icon: Icon(CommonIcons.moreVert),
            color: context.colors.scaffoldBackground,
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onSelected: (value) async {
              if (value == 'reload_chats') {
                _reloadChats();
              } else if (value == 'search') {
                setState(() => _isSearching = true);
              } else if (value == 'media') {
                if (state is ChatLoaded) {
                  _navigateToSharedMedia(context, state);
                }
              }
            },
            itemBuilder: (BuildContext context) {
              return [
                _buildMenuItem(
                  'reload_chats',
                  Icons.refresh_rounded,
                  'Reload chat',
                ),
                _buildMenuItem('search', CommonIcons.search, 'Search message'),
                _buildMenuItem(
                  'media',
                  CommonIcons.gallery,
                  widget.isGroup ? 'Group media' : 'Media, links, and docs',
                ),
              ];
            },
          ),
        ],
        if (!widget.isReadOnly)
          IconButton(
            icon: Icon(CommonIcons.videocam),
            onPressed: () async {
              if (state is ChatLoaded && state.isBlocked) {
                context.showErrorNotification(
                  state.isBlockedByMe
                      ? 'You blocked this contact. Unblock to make calls.'
                      : 'Cannot call this contact.',
                );
                return;
              }
              final hasPermission = await PermissionHelper.checkCallPermissions(
                isVideo: true,
              );
              if (!hasPermission) {
                if (mounted) {
                  context.showErrorNotification(
                    'Camera and Microphone permissions are required for video calls',
                  );
                }
                return;
              }

              final isAlreadyInCall = _callWebRtcBloc.isCallActiveFor(
                widget.conversationId,
              );

              if (!mounted) return;
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => BlocProvider.value(
                    value: _callWebRtcBloc,
                    child: VideoCallPage(
                      conversationId: widget.conversationId,
                      contactName: widget.contactName,
                      contactColor: widget.contactColor,
                      recipientId: _effectiveRecipientId,
                      isOutgoing: !isAlreadyInCall,
                      profilePictureUrl: effectivePicUrl,
                      myProfilePictureUrl: getIt<StorageService>()
                          .getProfilePic(),
                      isGroup: widget.isGroup,
                      groupName: widget.isGroup ? widget.contactName : null,
                      extraParticipants: widget.isGroup
                          ? _groupParticipants
                          : const [],
                    ),
                  ),
                ),
              );
              if (mounted) {
                _chatBloc.add(
                  ReceiveCallLogUpdateEvent(
                    callLogData: {'conversation_id': widget.conversationId},
                  ),
                );
              }
            },
          ),
        if (!widget.isReadOnly)
          IconButton(
            icon: Icon(CommonIcons.phone),
            onPressed: () async {
              if (state is ChatLoaded && state.isBlocked) {
                context.showErrorNotification(
                  state.isBlockedByMe
                      ? 'You blocked this contact. Unblock to make calls.'
                      : 'Cannot call this contact.',
                );
                return;
              }
              final hasPermission = await PermissionHelper.checkCallPermissions(
                isVideo: false,
              );
              if (!hasPermission) {
                if (mounted) {
                  context.showErrorNotification(
                    'Microphone permission is required for audio calls',
                  );
                }
                return;
              }

              final isAlreadyInCall = _callWebRtcBloc.isCallActiveFor(
                widget.conversationId,
              );

              if (!mounted) return;
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => BlocProvider.value(
                    value: _callWebRtcBloc,
                    child: AudioCallPage(
                      conversationId: widget.conversationId,
                      contactName: widget.contactName,
                      contactColor: widget.contactColor,
                      recipientId: _effectiveRecipientId,
                      isOutgoing: !isAlreadyInCall,
                      profilePictureUrl: effectivePicUrl,
                      myProfilePictureUrl: getIt<StorageService>()
                          .getProfilePic(),
                      isGroup: widget.isGroup,
                      groupName: widget.isGroup ? widget.contactName : null,
                      extraParticipants: widget.isGroup
                          ? _groupParticipants
                          : const [],
                    ),
                  ),
                ),
              );
              if (mounted) {
                _chatBloc.add(
                  ReceiveCallLogUpdateEvent(
                    callLogData: {'conversation_id': widget.conversationId},
                  ),
                );
              }
            },
          ),
        if (state is ChatLoaded && !widget.isReadOnly) ...[
          () {
            final activeScreenshotPerm =
                state.firstActiveScreenshotPermission ??
                (state.activeScreenPermission != null &&
                        state.activeScreenPermission!.isScreenshot
                    ? state.activeScreenPermission
                    : null);
            final rem =
                _localRemainingScreenshots ??
                (state.totalRemainingScreenshots > 0
                    ? state.totalRemainingScreenshots
                    : (activeScreenshotPerm?.remainingCount ??
                          activeScreenshotPerm?.allowedCount ??
                          0));
            if (rem > 0 &&
                activeScreenshotPerm != null &&
                !activeScreenshotPerm.isCompleted &&
                !activeScreenshotPerm.isRejected) {
              return IconButton(
                icon: _isTakingScreenshot
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.camera_alt_rounded, color: Colors.white),
                tooltip: 'Take Screenshot ($rem remaining)',
                onPressed: _isTakingScreenshot
                    ? null
                    : () => _takeInAppScreenshot(activeScreenshotPerm),
              );
            }
            return const SizedBox.shrink();
          }(),
        ],
        if (!widget.isReadOnly)
          PopupMenuButton<String>(
            icon: Icon(CommonIcons.moreVert),
            color: context.colors.scaffoldBackground,
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onSelected: (value) async {
              if (value == 'reload_chats') {
                _reloadChats();
              } else if (value == 'background_color') {
                _showBackgroundColorBottomSheet(context);
              } else if (value == 'search') {
                setState(() => _isSearching = true);
              } else if (value == 'view_contact' || value == 'group_info') {
                if (widget.isGroup) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => BlocProvider.value(
                        value: _chatBloc,
                        child: GroupInfoPage(
                          conversationId: widget.conversationId,
                          groupName: widget.contactName,
                          groupColor: widget.contactColor,
                        ),
                      ),
                    ),
                  );
                } else {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => MultiBlocProvider(
                        providers: [
                          BlocProvider.value(value: _chatBloc),
                          BlocProvider.value(value: _callWebRtcBloc),
                        ],
                        child: ContactProfilePage(
                          conversationId: widget.conversationId,
                          contactName: widget.contactName,
                          contactColor: widget.contactColor,
                          isOnline: isOnline,
                          recipientId: widget.recipientId,
                          profilePictureUrl: widget.profilePictureUrl,
                        ),
                      ),
                    ),
                  );
                }
              } else if (value == 'disappearing') {
                final currentTimer = state is ChatLoaded
                    ? state.disappearingTimer
                    : null;
                _showDisappearingMessagesBottomSheet(context, currentTimer);
              } else if (value == 'mute') {
                final isMuted = state is ChatLoaded && state.isMuted;
                _chatBloc.add(ToggleMuteEvent(isMuted: !isMuted));
                context.showInfoNotification(
                  isMuted ? 'Notifications unmuted' : 'Notifications muted',
                );
              } else if (value == 'media') {
                if (state is ChatLoaded) {
                  _navigateToSharedMedia(context, state);
                }
              } else if (value == 'favourite') {
                final isFav = state is ChatLoaded && state.isFavorite;
                _chatBloc.add(ToggleFavoriteEvent(isFavorite: !isFav));
                context.showSuccessNotification(
                  isFav ? 'Removed from favorites' : 'Added to favorites',
                );
              } else if (value == 'new_group') {
                final chat = await showModalBottomSheet<ChatModel>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (dialogCtx) => BlocProvider.value(
                    value: getIt<ContactsBloc>()..add(const LoadContacts()),
                    child: const CreateGroupBottomSheet(),
                  ),
                );
                if (chat != null) {
                  final navContext = mounted
                      ? context
                      : (navigatorKey.currentContext ?? context);
                  navContext.showSuccessNotification(
                    'Group created successfully',
                  );
                  if (getIt.isRegistered<ChatsBloc>()) {
                    getIt<ChatsBloc>().add(const FetchChats());
                  }
                  final navState =
                      (mounted ? Navigator.maybeOf(context) : null) ??
                      navigatorKey.currentState;
                  navState
                      ?.push(
                        MaterialPageRoute(
                          builder: (context) => ChatPage(
                            conversationId: chat.id,
                            contactName: chat.groupName ?? 'Group',
                            contactColor: navContext.colors.primary,
                            isOnline: false,
                            recipientId: chat.id,
                            isGroup: true,
                            initialThemeColor: chat.themeColor,
                            initialDisappearingTimer: chat.disappearingTimer,
                          ),
                        ),
                      )
                      .then((_) {
                        if (getIt.isRegistered<ChatsBloc>()) {
                          getIt<ChatsBloc>().add(const FetchChats());
                        }
                      });
                }
              } else if (value == 'clear_chat') {
                _showClearChatBottomSheet(context);
              } else if (value == 'delete_chat') {
                _showDeleteConfirmationDialog(context);
              } else if (value == 'scheduled') {
                _showScheduleMessageBottomSheet(context);
              } else if (value == 'screen_permission') {
                _showRequestScreenPermissionBottomSheet(context);
              } else if (value == 'chat_privacy') {
                _showChatPrivacyBottomSheet(context);
              } else if (value == 'lock_chat') {
                final isCurrentlyLocked = state is ChatLoaded && state.isLocked;
                final changed = await ChatLockBottomSheet.show(
                  context,
                  conversationId: widget.conversationId,
                  contactName: widget.contactName,
                  isCurrentlyLocked: isCurrentlyLocked,
                );
                if (changed == true && context.mounted) {
                  _chatBloc.add(ToggleLockEvent(isLocked: !isCurrentlyLocked));
                  if (!isCurrentlyLocked) {
                    Navigator.of(context).pop();
                  }
                }
              }
            },
            itemBuilder: (BuildContext context) {
              final isMuted = state is ChatLoaded && state.isMuted;
              final muteLabel = isMuted
                  ? 'Unmute notifications'
                  : 'Mute notifications';
              final muteIcon = isMuted
                  ? Icons.notifications_active_outlined
                  : Icons.notifications_off_outlined;
              final isLocked = state is ChatLoaded && state.isLocked;
              final lockLabel = isLocked ? 'Unlock chat' : 'Lock chat';
              final lockIcon = isLocked
                  ? Icons.lock_open_rounded
                  : Icons.lock_outline_rounded;

              if (widget.isGroup) {
                return [
                  _buildMenuItem(
                    'reload_chats',
                    Icons.refresh_rounded,
                    'Reload chat',
                  ),
                  _buildMenuItem('search', CommonIcons.search, 'Search'),
                  _buildMenuItem(
                    'group_info',
                    CommonIcons.infoOutline,
                    'Group info',
                  ),
                  _buildMenuItem('media', CommonIcons.gallery, 'Group media'),
                  _buildMenuItem('mute', muteIcon, muteLabel),
                  _buildMenuItem(
                    'scheduled',
                    Icons.schedule_rounded,
                    'Scheduled messages',
                  ),
                  _buildMenuItem('lock_chat', lockIcon, lockLabel),
                  if (_isAdmin)
                    _buildMenuItem(
                      'background_color',
                      Icons.color_lens_outlined,
                      'Chat theme',
                    ),
                  if (_isAdmin) ...[
                    _buildMenuItem(
                      'disappearing',
                      Icons.timer_outlined,
                      'Disappearing messages',
                    ),
                    _buildMenuItem(
                      'clear_chat',
                      Icons.cleaning_services_rounded,
                      'Clear chat',
                    ),
                  ],
                ];
              } else {
                return [
                  _buildMenuItem(
                    'reload_chats',
                    Icons.refresh_rounded,
                    'Reload chat',
                  ),
                  _buildMenuItem(
                    'search',
                    CommonIcons.search,
                    'Search message',
                  ),
                  _buildMenuItem(
                    'view_contact',
                    CommonIcons.personOutline,
                    'View contact',
                  ),
                  _buildMenuItem(
                    'media',
                    CommonIcons.gallery,
                    'Media, links, and docs',
                  ),
                  _buildMenuItem('mute', muteIcon, muteLabel),
                  _buildMenuItem(
                    'scheduled',
                    Icons.schedule_rounded,
                    'Scheduled messages',
                  ),
                  _buildMenuItem('lock_chat', lockIcon, lockLabel),
                  if (!_canDirectCaptureWithoutPermission)
                    _buildMenuItem(
                      'screen_permission',
                      Icons.security_rounded,
                      'Request Screenshot / Record',
                    ),
                  _buildMenuItem(
                    'new_group',
                    Icons.group_add_rounded,
                    'New group',
                  ),
                  _buildMenuItem(
                    'background_color',
                    Icons.color_lens_outlined,
                    'Chat theme',
                  ),
                  _buildMenuItem(
                    'disappearing',
                    Icons.timer_outlined,
                    'Disappearing messages',
                  ),
                  _buildMenuItem(
                    'clear_chat',
                    Icons.cleaning_services_rounded,
                    'Clear chat',
                  ),
                  _buildMenuItem(
                    'delete_chat',
                    CommonIcons.deleteOutline,
                    'Delete chat',
                  ),
                ];
              }
            },
          ),
        CommonSpaces.w8,
      ],
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1.0),
        child: Container(color: context.colors.border, height: 1.0),
      ),
    );
  }

  Widget _buildMicButton() {
    final bool hasPreview = _recordedBytes != null;
    final isRecording = _isRecording;
    return GestureDetector(
      onTap: () {
        if (hasPreview) return;
        if (_isRecording) {
          _stopAndPreviewRecording();
        } else {
          _startRecording();
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        width: isRecording ? 52 : 48,
        height: isRecording ? 52 : 48,
        decoration: BoxDecoration(
          color: isRecording ? Colors.redAccent : context.colors.primary,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: isRecording
                  ? Colors.redAccent.withValues(alpha: 0.5)
                  : Colors.black.withValues(alpha: 0.1),
              blurRadius: isRecording ? 10 : 4,
              spreadRadius: isRecording ? 2 : 0,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (isRecording)
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.85, end: 1.25),
                duration: const Duration(milliseconds: 600),
                builder: (_, value, child) =>
                    Transform.scale(scale: value, child: child),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.28),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            Icon(
              isRecording ? Icons.stop_rounded : CommonIcons.mic,
              color: Colors.white,
              size: isRecording ? 28 : 24,
            ),
          ],
        ),
      ),
    );
  }

  bool _hasUserSentAnyMessage(List<MessageModel> messages, String myId) {
    for (final m in messages) {
      if (m.isDeleted || m.isDeletedForMe) continue;
      if (m.messageType == 'system' ||
          m.messageType == 'group_event' ||
          m.messageType == 'notification')
        continue;
      if (_isMessageFromMe(m, myId)) return true;
    }
    return false;
  }

  bool _hasBothSentMessages(List<MessageModel> messages, String myId) {
    bool meSent = false;
    bool otherSent = false;
    final Set<String> distinctSenders = {};

    for (final m in messages) {
      if (m.isDeleted || m.isDeletedForMe) continue;
      if (m.messageType == 'system' ||
          m.messageType == 'group_event' ||
          m.messageType == 'notification')
        continue;

      if (_isMessageFromMe(m, myId)) {
        meSent = true;
      } else {
        otherSent = true;
      }

      if (m.senderId.isNotEmpty) {
        distinctSenders.add(m.senderId);
      }

      if ((meSent && otherSent) || distinctSenders.length >= 2) {
        return true;
      }
    }
    return false;
  }

  Future<void> _checkUnknownContactStatus([
    List<MessageModel>? messageList,
  ]) async {
    // Never show in read-only / chat monitoring mode, group chats, or invalid recipient
    if (widget.isReadOnly ||
        widget.targetUserId != null ||
        widget.isGroup ||
        widget.recipientId.isEmpty) {
      if (mounted && (_showUnknownContactBanner || !_isChatAccepted)) {
        setState(() {
          _showUnknownContactBanner = false;
          _isChatAccepted = true;
        });
      }
      return;
    }
    final ChatState chatState;
    try {
      chatState = _chatBloc.state;
    } catch (_) {
      return;
    }
    if (chatState is! ChatLoaded) {
      if (mounted && (_showUnknownContactBanner || !_isChatAccepted)) {
        setState(() {
          _showUnknownContactBanner = false;
          _isChatAccepted = true;
        });
      }
      return;
    }

    try {
      final box = await Hive.openBox('accepted_unknown_contacts');
      if (box.get(widget.recipientId) == true ||
          box.get(widget.conversationId) == true) {
        if (mounted && (_showUnknownContactBanner || !_isChatAccepted)) {
          setState(() {
            _showUnknownContactBanner = false;
            _isChatAccepted = true;
          });
        }
        return;
      }

      // Check if contact is already in user's saved contacts
      try {
        final cachedContacts = await getIt<ContactsRepository>()
            .getCachedContacts();
        final isKnown = cachedContacts.any(
          (c) =>
              c.id == widget.recipientId ||
              (c.phoneNumber.isNotEmpty &&
                  widget.contactName.isNotEmpty &&
                  c.displayName.toLowerCase() ==
                      widget.contactName.toLowerCase()),
        );
        if (isKnown) {
          await box.put(widget.recipientId, true);
          await box.put(widget.conversationId, true);
          if (mounted && (_showUnknownContactBanner || !_isChatAccepted)) {
            setState(() {
              _showUnknownContactBanner = false;
              _isChatAccepted = true;
            });
          }
          return;
        }
      } catch (_) {}

      final myId = chatState.myId.isNotEmpty
          ? chatState.myId
          : (getIt<StorageService>().getUserId() ?? '');
      final msgs = messageList ?? chatState.messages;

      // If user has sent any message or both users have exchanged messages, auto-continue and don't show banner
      if (_hasUserSentAnyMessage(msgs, myId) ||
          _hasBothSentMessages(msgs, myId)) {
        await box.put(widget.recipientId, true);
        await box.put(widget.conversationId, true);
        if (mounted && (_showUnknownContactBanner || !_isChatAccepted)) {
          setState(() {
            _showUnknownContactBanner = false;
            _isChatAccepted = true;
          });
        }
        return;
      }

      // If there are no incoming messages from the other user (e.g. empty new chat), don't show banner
      final hasIncomingMessage = msgs.any(
        (m) =>
            !m.isDeleted &&
            !m.isDeletedForMe &&
            m.messageType != 'system' &&
            m.messageType != 'group_event' &&
            m.messageType != 'notification' &&
            !_isMessageFromMe(m, myId),
      );

      if (!hasIncomingMessage) {
        if (mounted && (_showUnknownContactBanner || !_isChatAccepted)) {
          setState(() {
            _showUnknownContactBanner = false;
            _isChatAccepted = true;
          });
        }
        return;
      }

      final isBlocked = chatState.isBlocked;
      if (!isBlocked && mounted) {
        if (!_showUnknownContactBanner || _isChatAccepted) {
          setState(() {
            _showUnknownContactBanner = true;
            _isChatAccepted = false;
          });
        }
      }
    } catch (e) {
      debugPrint('Error checking unknown contact status: $e');
    }
  }

  Future<void> _continueUnknownContact({String action = 'continued'}) async {
    try {
      final box = await Hive.openBox('accepted_unknown_contacts');
      await box.put(widget.recipientId, true);
      await box.put(widget.conversationId, true);
    } catch (_) {}
    if (mounted) {
      setState(() {
        _showUnknownContactBanner = false;
        _isChatAccepted = true;
      });
      context.showSuccessNotification(
        action == 'accepted'
            ? 'Chat accepted with ${_effectiveContactName.isNotEmpty ? _effectiveContactName : 'contact'}'
            : 'Chat continued with ${_effectiveContactName.isNotEmpty ? _effectiveContactName : 'contact'}',
      );
    }
  }

  Future<void> _blockContact(BuildContext context) async {
    if (widget.recipientId.isEmpty) return;
    try {
      final result = await getIt<ProfileRepository>().blockUser(
        widget.recipientId,
      );
      await result.when(
        success: (_) async {
          final box = await Hive.openBox('blocked_users_box');
          final String? jsonString = box.get('blocked_list');
          List<dynamic> blockedList = [];
          if (jsonString != null) {
            blockedList = jsonDecode(jsonString);
          }
          final exists = blockedList.any((e) => e['id'] == widget.recipientId);
          if (!exists) {
            blockedList.add({
              'id': widget.recipientId,
              'name': widget.contactName,
              'profilePictureUrl': widget.profilePictureUrl,
              'colorValue': widget.contactColor.toARGB32(),
            });
            await box.put('blocked_list', jsonEncode(blockedList));
          }
          _chatBloc.add(
            const UpdateBlockStatusEvent(
              isBlocked: true,
              isBlockedByMe: true,
              isBlockedByOther: false,
            ),
          );
          if (mounted) {
            setState(() {
              _showUnknownContactBanner = false;
            });
            context.showSuccessNotification(
              '${_effectiveContactName.isNotEmpty ? _effectiveContactName : 'Contact'} blocked',
            );
          }
        },
        failure: (error, _) {
          if (context.mounted) {
            context.showErrorNotification('Failed to block: $error');
          }
        },
      );
    } catch (e) {
      debugPrint('Error blocking contact: $e');
    }
  }

  void _showBlockConfirmationDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        backgroundColor: context.colors.lightBackground,
        title: Text(
          'Block ${_effectiveContactName.isNotEmpty ? _effectiveContactName : 'this contact'}?',
          style: context.bodyLarge.copyWith(fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Blocked contacts will no longer be able to call you or send you messages.',
          style: context.bodyMedium.copyWith(
            color: context.colors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: TextStyle(color: context.colors.textSecondary),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _blockContact(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('Block'),
          ),
        ],
      ),
    );
  }

  Widget _buildUnknownContactBanner(BuildContext context) {
    final isDark = context.colors.isDark;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E2428) : const Color(0xFFF0F4F8),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: context.colors.border.withValues(alpha: 0.35),
          width: 0.8,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: context.colors.primary.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.shield_outlined,
                  size: 18,
                  color: context.colors.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Unknown Contact',
                      style: TextStyle(
                        color: context.colors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'This sender is not in your contacts. Choose to continue, accept, or block them.',
                      style: TextStyle(
                        color: context.colors.textSecondary,
                        fontSize: 11.5,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              // Block Button
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _showBlockConfirmationDialog(context),
                  icon: const Icon(
                    Icons.block_rounded,
                    size: 15,
                    color: Colors.redAccent,
                  ),
                  label: const Text(
                    'Block',
                    style: TextStyle(
                      color: Colors.redAccent,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      vertical: 9,
                      horizontal: 4,
                    ),
                    side: const BorderSide(color: Colors.redAccent, width: 1),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Continue Button
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _continueUnknownContact(action: 'continued'),
                  icon: Icon(
                    Icons.arrow_forward_rounded,
                    size: 15,
                    color: context.colors.primary,
                  ),
                  label: Text(
                    'Continue',
                    style: TextStyle(
                      color: context.colors.primary,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      vertical: 9,
                      horizontal: 4,
                    ),
                    side: BorderSide(color: context.colors.primary, width: 1),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Accept Button
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _continueUnknownContact(action: 'accepted'),
                  icon: const Icon(
                    Icons.check_circle_outline,
                    size: 15,
                    color: Colors.white,
                  ),
                  label: const Text(
                    'Accept',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.colors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      vertical: 9,
                      horizontal: 4,
                    ),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _unblockContact(BuildContext context) async {
    if (widget.recipientId.isEmpty) return;
    try {
      final result = await getIt<ProfileRepository>().unblockUser(
        widget.recipientId,
      );
      await result.when(
        success: (_) async {
          final box = await Hive.openBox('blocked_users_box');
          final String? jsonString = box.get('blocked_list');
          if (jsonString != null) {
            final List<dynamic> blockedList = jsonDecode(jsonString);
            blockedList.removeWhere((e) => e['id'] == widget.recipientId);
            await box.put('blocked_list', jsonEncode(blockedList));
          }
          _chatBloc.add(
            const UpdateBlockStatusEvent(
              isBlocked: false,
              isBlockedByMe: false,
              isBlockedByOther: false,
            ),
          );
          if (context.mounted) {
            context.showSuccessNotification('${widget.contactName} unblocked');
          }
        },
        failure: (error, _) {
          if (context.mounted) {
            context.showErrorNotification('Failed to unblock: $error');
          }
        },
      );
    } catch (e) {
      debugPrint('Error unblocking contact: $e');
    }
  }

  Widget _buildInputBar(BuildContext context) {
    if (_isSearching) {
      return const SizedBox.shrink();
    }
    final chatState = context.read<ChatBloc>().state;
    if (chatState is ChatLoaded && chatState.isBlocked) {
      final isBlockedByMe = chatState.isBlockedByMe;
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
        decoration: BoxDecoration(
          color:
              (context.colors.isDark ? const Color(0xFF24272C) : Colors.white)
                  .withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: context.colors.border.withValues(alpha: 0.2),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: isBlockedByMe
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.block_rounded,
                    color: Colors.redAccent,
                    size: 15,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'You blocked this contact.',
                      style: context.bodySmall.copyWith(
                        color: context.colors.textSecondary,
                        fontWeight: FontWeight.w600,
                        fontSize: 12.5,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: () => _unblockContact(context),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'Unblock',
                      style: TextStyle(
                        color: context.colors.primary,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.block_rounded,
                    color: context.colors.textSecondary,
                    size: 15,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'You cannot message or call this contact',
                      style: context.bodySmall.copyWith(
                        color: context.colors.textSecondary,
                        fontWeight: FontWeight.w500,
                        fontSize: 12.5,
                      ),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
      );
    }
    if (widget.isReadOnly) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
        decoration: BoxDecoration(
          color:
              (context.colors.isDark ? const Color(0xFF24272C) : Colors.white)
                  .withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: context.colors.primary.withValues(alpha: 0.2),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lock_outline_rounded,
              color: context.colors.primary,
              size: 15,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'This conversation is in read-only mode',
                style: context.bodySmall.copyWith(
                  color: context.colors.textSecondary,
                  fontWeight: FontWeight.w500,
                  fontSize: 12.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }

    final bool isOnlyAdminsRestricted =
        widget.isGroup &&
        (_onlyAdminsSendMessages ||
            (chatState is ChatLoaded && chatState.onlyAdminsSendMessages)) &&
        !_isAdmin;

    if (isOnlyAdminsRestricted) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
        decoration: BoxDecoration(
          color:
              (context.colors.isDark ? const Color(0xFF24272C) : Colors.white)
                  .withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: context.colors.border.withValues(alpha: 0.2),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lock_rounded,
              color: context.colors.textSecondary,
              size: 15,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'Only admins can send messages',
                style: context.bodySmall.copyWith(
                  color: context.colors.textSecondary,
                  fontWeight: FontWeight.w500,
                  fontSize: 12.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_showMentionSuggestions && widget.isGroup)
          _buildMentionOverlay(context),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: context.colors.isDark
                        ? const Color(0xFF2D2D2D)
                        : Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      CommonSpaces.w16,
                      Expanded(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 120),
                          child: TextField(
                            focusNode: _inputFocusNode,
                            controller: _messageController,
                            textCapitalization: TextCapitalization.sentences,
                            maxLines: null,
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w400,
                              fontFamily: CommonFonts.primaryFont,
                              color: context.colors.textPrimary,
                              height: 1.25,
                            ),
                            onChanged: _onTextChanged,
                            contextMenuBuilder: (context, editableTextState) {
                              final isDark =
                                  Theme.of(context).brightness ==
                                  Brightness.dark;
                              return Theme(
                                data: Theme.of(context).copyWith(
                                  colorScheme: Theme.of(context).colorScheme
                                      .copyWith(
                                        surface: isDark
                                            ? const Color(0xFF24322B)
                                            : Colors.white,
                                        onSurface: isDark
                                            ? Colors.white
                                            : Colors.black87,
                                        surfaceContainer: isDark
                                            ? const Color(0xFF24322B)
                                            : Colors.white,
                                        surfaceContainerHigh: isDark
                                            ? const Color(0xFF2F4037)
                                            : const Color(0xFFF3F4F6),
                                      ),
                                ),
                                child:
                                    AdaptiveTextSelectionToolbar.editableText(
                                      editableTextState: editableTextState,
                                    ),
                              );
                            },
                            decoration: InputDecoration(
                              hintText: CommonStrings.typeMessage,
                              hintStyle: TextStyle(
                                fontSize: 16,
                                fontFamily: CommonFonts.primaryFont,
                                color: context.colors.textHint,
                              ),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        icon: Icon(
                          _showAttachmentGrid
                              ? CommonIcons.close
                              : CommonIcons.attach,
                          color: context.colors.primary,
                          size: 24,
                        ),
                        onPressed: () {
                          if (!_showAttachmentGrid) {
                            _inputFocusNode.unfocus();
                          }
                          setState(() {
                            _showAttachmentGrid = !_showAttachmentGrid;
                          });
                        },
                      ),
                      if (!_isTyping)
                        IconButton(
                          icon: Icon(
                            CommonIcons.camera,
                            color: context.colors.primary,
                            size: 24,
                          ),
                          onPressed: () => _showCameraOptions(context),
                        ),
                      CommonSpaces.w4,
                    ],
                  ),
                ),
              ),
              CommonSpaces.w8,
              if (!_isTyping) _buildMicButton(),
              if (_isTyping)
                GestureDetector(
                  onTap: () => _sendMessage(context),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: context.colors.primary,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Icon(
                      CommonIcons.send,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMentionOverlay(BuildContext context) {
    if (!_showMentionSuggestions ||
        !widget.isGroup ||
        _groupParticipants.isEmpty) {
      return const SizedBox.shrink();
    }
    final showAllOption =
        _mentionQuery.isEmpty ||
        'all'.contains(_mentionQuery) ||
        'everyone'.contains(_mentionQuery);

    final filtered = _groupParticipants.where((u) {
      if (_mentionQuery.isEmpty) return true;
      final name = u.displayName.toLowerCase();
      final uname = (u.username ?? '').toLowerCase();
      final phone = u.phoneNumber;
      return name.contains(_mentionQuery) ||
          uname.contains(_mentionQuery) ||
          phone.contains(_mentionQuery);
    }).toList();

    if (!showAllOption && filtered.isEmpty) return const SizedBox.shrink();

    final totalItems = (showAllOption ? 1 : 0) + filtered.length;

    return Container(
      constraints: const BoxConstraints(maxHeight: 220),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: context.colors.isDark ? const Color(0xFF2D2D2D) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 12,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: ListView.separated(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 6),
        itemCount: totalItems,
        separatorBuilder: (_, index) =>
            Divider(height: 1, color: Colors.grey.withValues(alpha: 0.2)),
        itemBuilder: (ctx, index) {
          if (showAllOption && index == 0) {
            return ListTile(
              dense: true,
              leading: CircleAvatar(
                radius: 18,
                backgroundColor: const Color(
                  0xFF1E88E5,
                ).withValues(alpha: 0.15),
                child: const Icon(
                  Icons.groups_rounded,
                  color: Color(0xFF1E88E5),
                  size: 20,
                ),
              ),
              title: Text(
                '@all',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  fontFamily: CommonFonts.primaryFont,
                  color: const Color(0xFF1E88E5),
                ),
              ),
              subtitle: Text(
                'Notify everyone in this group',
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: CommonFonts.primaryFont,
                  color: context.colors.textSecondary,
                ),
              ),
              onTap: () => _insertRawMention('all'),
            );
          }

          final userIndex = showAllOption ? index - 1 : index;
          final user = filtered[userIndex];
          final hasUsername = (user.username ?? '').isNotEmpty;
          return ListTile(
            dense: true,
            leading: CircleAvatar(
              radius: 18,
              backgroundColor: context.colors.primary.withValues(alpha: 0.15),
              backgroundImage:
                  (user.profilePictureUrl != null &&
                      user.profilePictureUrl!.isNotEmpty)
                  ? CachedNetworkImageProvider(user.profilePictureUrl!)
                  : null,
              child:
                  (user.profilePictureUrl == null ||
                      user.profilePictureUrl!.isEmpty)
                  ? Text(
                      user.displayName.isNotEmpty
                          ? user.displayName[0].toUpperCase()
                          : '?',
                      style: TextStyle(
                        color: context.colors.primary,
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    )
                  : null,
            ),
            title: Text(
              user.displayName,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 15,
                fontFamily: CommonFonts.primaryFont,
                color: context.colors.textPrimary,
              ),
            ),
            subtitle: hasUsername
                ? Text(
                    '@${user.username}',
                    style: TextStyle(
                      fontSize: 13,
                      fontFamily: CommonFonts.primaryFont,
                      color: context.colors.textSecondary,
                    ),
                  )
                : null,
            onTap: () => _insertMention(user),
          );
        },
      ),
    );
  }

  Widget _buildAttachmentGrid(BuildContext context) {
    final items = [
      _AttachmentGridItem(
        icon: CommonIcons.document,
        label: 'Documents',
        color: const Color(0xFF7F56D9),
        onTap: () {
          setState(() => _showAttachmentGrid = false);
          _pickDocument();
        },
      ),
      _AttachmentGridItem(
        icon: CommonIcons.videoFile,
        label: 'Video',
        color: const Color(0xFFF04438),
        onTap: () {
          setState(() => _showAttachmentGrid = false);
          _pickVideo(ImageSource.gallery);
        },
      ),
      _AttachmentGridItem(
        icon: CommonIcons.gallery,
        label: 'Gallery',
        color: const Color(0xFF9E00FF),
        onTap: () {
          setState(() => _showAttachmentGrid = false);
          _pickImage(ImageSource.gallery);
        },
      ),
      _AttachmentGridItem(
        icon: CommonIcons.audio,
        label: 'Audio',
        color: const Color(0xFFF79009),
        onTap: () {
          setState(() => _showAttachmentGrid = false);
          _pickAudio();
        },
      ),
      _AttachmentGridItem(
        icon: CommonIcons.location,
        label: 'Location',
        color: const Color(0xFF12B76A),
        onTap: () {
          setState(() => _showAttachmentGrid = false);
          _showLocationPicker(context);
        },
      ),
      _AttachmentGridItem(
        icon: CommonIcons.person,
        label: 'Contact',
        color: const Color(0xFF0086C9),
        onTap: () {
          setState(() => _showAttachmentGrid = false);
          _showContactPicker(context);
        },
      ),
    ];

    return Container(
      height: 260,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: context.colors.lightBackground,
        border: Border(top: BorderSide(color: context.colors.border, width: 1)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              childAspectRatio: 1.0,
            ),
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              return GestureDetector(
                onTap: item.onTap,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: item.color.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: item.color.withValues(alpha: 0.3),
                          width: 1.5,
                        ),
                      ),
                      child: Center(
                        child: Icon(item.icon, color: item.color, size: 24),
                      ),
                    ),
                    CommonSpaces.h8,
                    Text(
                      item.label,
                      style: context.bodyMedium.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.colors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  void _navigateToSharedMedia(BuildContext context, ChatLoaded state) {
    final mediaMsgs = state.messages
        .where((m) => m.mediaUrl != null && m.mediaUrl!.isNotEmpty)
        .map(
          (m) => ChatMediaModel(
            id: m.id,
            uploaderId: m.senderId,
            mediaType: _getMediaTypeFromMsg(m),
            mimeType: _getMimeTypeFromMsg(m),
            filename: m.attachmentName ?? 'File',
            fileSizeBytes: m.fileSize ?? 0,
            status: 'completed',
            createdAt: m.createdAt,
            url: m.mediaUrl!,
            thumbnails: [],
          ),
        )
        .toList();

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SharedMediaPage(
          conversationId: widget.conversationId,
          initialMediaList: mediaMsgs,
          isReadOnly: true,
        ),
      ),
    );
  }

  String _getMimeType(String filename, String type) {
    final ext = filename.split('.').last.toLowerCase();
    if (type == 'image') {
      switch (ext) {
        case 'png':
          return 'image/png';
        case 'webp':
          return 'image/webp';
        case 'gif':
          return 'image/gif';
        case 'svg':
          return 'image/svg+xml';
        default:
          return 'image/jpeg';
      }
    } else if (type == 'video') {
      switch (ext) {
        case 'mov':
          return 'video/quicktime';
        case 'webm':
          return 'video/webm';
        case 'avi':
          return 'video/x-msvideo';
        case 'mkv':
          return 'video/x-matroska';
        case '3gp':
          return 'video/3gpp';
        default:
          return 'video/mp4';
      }
    } else if (type == 'audio' || type == 'voice_note' || type == 'voice') {
      switch (ext) {
        case 'mp3':
          return 'audio/mpeg';
        case 'm4a':
          return 'audio/mp4';
        case 'aac':
          return 'audio/aac';
        case 'wav':
          return 'audio/wav';
        case 'ogg':
          return 'audio/ogg';
        case 'opus':
          return 'audio/opus';
        case 'webm':
          return 'audio/webm';
        default:
          return 'audio/mpeg';
      }
    }

    switch (ext) {
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'gif':
        return 'image/gif';
      case 'webp':
        return 'image/webp';
      case 'svg':
        return 'image/svg+xml';
      case 'mov':
        return 'video/quicktime';
      case 'mp4':
        return 'video/mp4';
      case 'webm':
        return 'video/webm';
      case 'avi':
        return 'video/x-msvideo';
      case 'mkv':
        return 'video/x-matroska';
      case 'mp3':
        return 'audio/mpeg';
      case 'wav':
        return 'audio/wav';
      case 'm4a':
        return 'audio/mp4';
      case 'aac':
        return 'audio/aac';
      case 'ogg':
        return 'audio/ogg';
      case 'opus':
        return 'audio/opus';
      case 'pdf':
        return 'application/pdf';
      case 'txt':
        return 'text/plain';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'xls':
        return 'application/vnd.ms-excel';
      case 'xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case 'ppt':
        return 'application/vnd.ms-powerpoint';
      case 'pptx':
        return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
      case 'csv':
        return 'text/csv';
      case 'json':
        return 'application/json';
      case 'zip':
        return 'application/zip';
      case 'xml':
        return 'application/xml';
      case 'md':
        return 'text/markdown';
      case 'rtf':
        return 'application/rtf';
      case 'html':
      case 'htm':
        return 'text/html';
      default:
        return 'application/octet-stream';
    }
  }

  List<_GroupedChatItem> _groupChatMessages(List<MessageModel> rawMessages) {
    final List<_GroupedChatItem> result = [];
    for (final msg in rawMessages) {
      result.add(_GroupedChatItem(primaryMessage: msg));
    }
    return result;
  }

  String _getMediaType(String type) {
    switch (type) {
      case 'image':
        return 'CHAT_IMAGE';
      case 'video':
        return 'CHAT_VIDEO';
      case 'audio':
      case 'voice_note':
        return 'VOICE_NOTE';
      default:
        return 'DOCUMENT';
    }
  }

  Future<void> _handleContactSelected(String name, String phone) async {
    final cleanPhone = phone.replaceAll(RegExp(r'\D'), '');

    // Set initial preview status assuming non-schat first (immediate UI feedback)
    setState(() {
      _selectedAttachmentPath = 'contact:$phone';
      _selectedAttachmentName = '$name · $phone';
      _selectedAttachmentType = 'contact';
      _selectedAttachmentBytes = null;
      _selectedAttachmentSize = 0;
      _attachmentAllowShare = false;
      _attachmentAllowDownload = false;
      _attachmentAllowView = true;
      _isTyping = true;
    });

    if (cleanPhone.isEmpty) return;

    try {
      // 1. Check local cache
      final cached = await getIt<ContactsRepository>().getCachedContacts();
      final matched = cached.firstWhereOrNull(
        (u) => u.phoneNumber.replaceAll(RegExp(r'\D'), '') == cleanPhone,
      );
      if (matched != null) {
        if (mounted) {
          setState(() {
            _selectedAttachmentPath = 'contact:$phone:${matched.id}';
          });
        }
        return;
      }

      // 2. Check server
      final result = await getIt<ContactsRepository>().syncContacts([
        {'phone_number': cleanPhone, 'contact_name': name},
      ]);
      result.when(
        success: (users) {
          if (users.isNotEmpty && mounted) {
            setState(() {
              _selectedAttachmentPath = 'contact:$phone:${users.first.id}';
            });
          }
        },
        failure: (_, _) {},
      );
    } catch (e) {
      debugPrint('Error checking contact: $e');
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final ImagePicker picker = ImagePicker();
      final XFile? file = (source == ImageSource.gallery)
          ? await picker.pickMedia(imageQuality: 80)
          : await picker.pickImage(
              source: ImageSource.camera,
              imageQuality: 80,
            );
      if (file == null || !mounted) return;

      final ext = file.name.split('.').last.toLowerCase();
      final isHeic = ext == 'heic' || ext == 'heif';
      final String name = isHeic
          ? file.name.replaceAll(
              RegExp(r'\.hei[cf]$', caseSensitive: false),
              '.jpg',
            )
          : file.name;
      final int size = await file.length();
      if (!mounted) return;
      final Uint8List bytes = await file.readAsBytes();
      if (!mounted) return;

      final isVideo = {
        'mp4',
        'mov',
        'avi',
        'mkv',
        'flv',
        'wmv',
        'webm',
        '3gp',
        'm4v',
      }.contains(ext);
      String fileType = isVideo ? 'video' : 'image';
      String resolvedPath = file.path;
      String resolvedName = name;
      Uint8List resolvedBytes = bytes;
      int resolvedSize = size;

      final bool isEnc = resolvedName.toLowerCase().endsWith('.enc') ||
          (file.path.isNotEmpty && (file.path.toLowerCase().endsWith('.enc') || SecureAttachmentService.isFileEncryptedSync(file.path))) ||
          !SecureAttachmentService.isPlaintextFile(bytes, resolvedName);
      if (isEnc) {
        try {
          final normal = await getIt<SecureAttachmentService>().prepareNormalFileForUpload(
            filePath: file.path,
            fileBytes: bytes,
            fileName: resolvedName,
            explicitMediaType: fileType,
          );
          resolvedPath = normal.filePath;
          resolvedName = normal.fileName;
          resolvedBytes = normal.bytes;
          resolvedSize = normal.fileSizeBytes;
          fileType = normal.mediaType;
          debugPrint('ChatPage._pickImage: Auto-decrypted media -> $resolvedName ($fileType, $resolvedSize bytes)');
        } catch (e) {
          debugPrint('ChatPage._pickImage: Error auto-decrypting picked image/media: $e');
        }
      }

      if (fileType == 'video' && resolvedSize > 1024 * 1024 * 1024) {
        if (mounted) context.showErrorNotification('Video file exceeds 1 GB limit.');
        return;
      }

      final persistentPath = kIsWeb
          ? null
          : await getIt<SecureAttachmentService>().saveToPersistentStorage(
              originalPath: resolvedPath,
              fileName: resolvedName,
              bytes: resolvedBytes,
            );
      if (!mounted) return;

      final result = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => AttachmentPreviewPage(
            path: persistentPath ?? (kIsWeb ? null : resolvedPath),
            bytes: resolvedBytes,
            name: resolvedName,
            type: fileType,
            size: resolvedSize,
            contactName: widget.contactName,
            isGroup: widget.isGroup,
            initialAllowDownload: widget.isGroup,
            initialAllowShare: widget.isGroup,
          ),
        ),
      );

      if (result != null && result['send'] == true && mounted) {
        final caption = (result['caption'] as String?) ?? '';
        final sendBytes = (result['bytes'] as Uint8List?) ?? bytes;
        final sendPath = (result['path'] as String?) ?? persistentPath ?? (kIsWeb ? null : file.path);
        setState(() {
          _selectedAttachmentPath = sendPath;
          _selectedAttachmentBytes = sendBytes;
          _selectedAttachmentName = (result['name'] as String?) ?? name;
          _selectedAttachmentType = (result['type'] as String?) ?? fileType;
          _selectedAttachmentSize = (sendBytes.isNotEmpty) ? sendBytes.length : size;
          _attachmentAllowShare = (result['allowShare'] as bool?) ?? (false);
          _attachmentAllowDownload =
              (result['allowDownload'] as bool?) ?? (false);
          _attachmentAllowView = (result['allowView'] as bool?) ?? true;
          _attachmentIsViewOnce = (result['isViewOnce'] as bool?) ?? false;
          _attachmentViewCount = (result['maxViews'] as int?) ?? 1;
          _messageController.text = caption;
        });
        _uploadAndSendAttachment(context);
      }
    } catch (e) {
      debugPrint('Error picking image: $e');
      if (mounted) {
        context.showErrorNotification('Failed to pick image: $e');
      }
    }
  }

  /// Shows a WhatsApp-style bottom sheet with Photo / Video options and recent gallery media.
  void _showCameraOptions(BuildContext ctx) {
    CameraMediaPickerBottomSheet.show(
      context: ctx,
      onTakePhoto: () => _pickImage(ImageSource.camera),
      onRecordVideo: () => _pickVideo(ImageSource.camera),
      onOpenGallery: () => _pickImage(ImageSource.gallery),
      onMediaSelected: (file, isVideo) =>
          _handleSelectedMediaFile(file, isVideo),
    );
  }

  /// Handles media file (photo/video) selected directly from the camera media picker bottom sheet.
  Future<void> _handleSelectedMediaFile(File file, bool isVideo) async {
    try {
      final fileName = file.path.split('/').last;
      final ext = fileName.split('.').last.toLowerCase();
      final isHeic = ext == 'heic' || ext == 'heif';
      final String name = isHeic
          ? fileName.replaceAll(
              RegExp(r'\.hei[cf]$', caseSensitive: false),
              '.jpg',
            )
          : fileName;
      final int size = await file.length();
      if (!mounted) return;

      final Uint8List bytes = await file.readAsBytes();
      if (!mounted) return;

      String resolvedPath = file.path;
      String resolvedName = name;
      Uint8List resolvedBytes = bytes;
      int resolvedSize = size;
      String fileType = isVideo ? 'video' : 'image';

      final bool isEnc = resolvedName.toLowerCase().endsWith('.enc') ||
          (file.path.isNotEmpty && (file.path.toLowerCase().endsWith('.enc') || SecureAttachmentService.isFileEncryptedSync(file.path))) ||
          !SecureAttachmentService.isPlaintextFile(bytes, resolvedName);
      if (isEnc) {
        try {
          final normal = await getIt<SecureAttachmentService>().prepareNormalFileForUpload(
            filePath: file.path,
            fileBytes: bytes,
            fileName: resolvedName,
            explicitMediaType: fileType,
          );
          resolvedPath = normal.filePath;
          resolvedName = normal.fileName;
          resolvedBytes = normal.bytes;
          resolvedSize = normal.fileSizeBytes;
          fileType = normal.mediaType;
          debugPrint('ChatPage._handleSelectedMediaFile: Auto-decrypted media -> $resolvedName ($fileType, $resolvedSize bytes)');
        } catch (e) {
          debugPrint('ChatPage._handleSelectedMediaFile: Error auto-decrypting media: $e');
        }
      }

      final persistentPath = kIsWeb
          ? null
          : await getIt<SecureAttachmentService>().saveToPersistentStorage(
              originalPath: resolvedPath,
              fileName: resolvedName,
              bytes: resolvedBytes,
            );
      if (!mounted) return;

      final result = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => AttachmentPreviewPage(
            path: persistentPath,
            bytes: resolvedBytes,
            name: resolvedName,
            type: fileType,
            size: resolvedSize,
            contactName: widget.contactName,
            isGroup: widget.isGroup,
            initialAllowDownload: widget.isGroup,
            initialAllowShare: widget.isGroup,
          ),
        ),
      );

      if (result != null && result['send'] == true && mounted) {
        final caption = (result['caption'] as String?) ?? '';
        final sendBytes = (result['bytes'] as Uint8List?) ?? bytes;
        final sendPath = (result['path'] as String?) ?? persistentPath;
        final sendName = (result['name'] as String?) ?? name;
        final sendType =
            (result['type'] as String?) ?? (isVideo ? 'video' : 'image');
        setState(() {
          _selectedAttachmentPath = sendPath;
          _selectedAttachmentBytes = sendBytes;
          _selectedAttachmentName = sendName;
          _selectedAttachmentType = sendType;
          _selectedAttachmentSize = sendBytes.length;
          _attachmentAllowShare = (result['allowShare'] as bool?) ?? (false);
          _attachmentAllowDownload =
              (result['allowDownload'] as bool?) ?? (false);
          _attachmentAllowView = (result['allowView'] as bool?) ?? true;
          _attachmentIsViewOnce = (result['isViewOnce'] as bool?) ?? false;
          _attachmentViewCount = (result['maxViews'] as int?) ?? 1;
          _messageController.text = caption;
        });
        _uploadAndSendAttachment(context);
      }
    } catch (e) {
      debugPrint('Error handling selected media file: $e');
      if (mounted) {
        context.showErrorNotification('Failed to process media: $e');
      }
    }
  }

  /// Records/picks a video from [source] and sets it as a pending attachment.
  Future<void> _pickVideo(ImageSource source) async {
    if (kIsWeb) {
      // Web: fall back to file picker for video
      setState(() => _showAttachmentGrid = false);
      _pickFile(FileType.video);
      return;
    }
    try {
      final ImagePicker picker = ImagePicker();
      final XFile? video = await picker.pickVideo(source: source);
      if (video == null || !mounted) return;

      final String name = video.name.isEmpty
          ? 'video_${DateTime.now().millisecondsSinceEpoch}.mp4'
          : video.name;
      final int size = await video.length();
      if (!mounted) return;

      if (size > 1024 * 1024 * 1024) {
        if (mounted)
          context.showErrorNotification('Video file exceeds 1 GB limit.');
        return;
      }

      Uint8List? bytes;
      if (size <= 25 * 1024 * 1024) {
        bytes = await video.readAsBytes();
      }
      if (!mounted) return;

      String resolvedPath = video.path;
      String resolvedName = name;
      Uint8List? resolvedBytes = bytes;
      int resolvedSize = size;
      String fileType = 'video';

      final bool isEnc = resolvedName.toLowerCase().endsWith('.enc') ||
          (video.path.isNotEmpty && (video.path.toLowerCase().endsWith('.enc') || SecureAttachmentService.isFileEncryptedSync(video.path))) ||
          (bytes != null && bytes.isNotEmpty && !SecureAttachmentService.isPlaintextFile(bytes, resolvedName));
      if (isEnc) {
        try {
          final normal = await getIt<SecureAttachmentService>().prepareNormalFileForUpload(
            filePath: video.path,
            fileBytes: bytes,
            fileName: resolvedName,
            explicitMediaType: 'video',
          );
          resolvedPath = normal.filePath;
          resolvedName = normal.fileName;
          resolvedBytes = normal.bytes;
          resolvedSize = normal.fileSizeBytes;
          fileType = normal.mediaType;
          debugPrint('ChatPage._pickVideo: Auto-decrypted video -> $resolvedName ($fileType, $resolvedSize bytes)');
        } catch (e) {
          debugPrint('ChatPage._pickVideo: Error auto-decrypting picked video: $e');
        }
      }

      // Copy video to persistent app storage immediately so it survives OS /tmp cache purges!
      final persistentPath = await getIt<SecureAttachmentService>()
          .saveToPersistentStorage(
            originalPath: resolvedPath,
            fileName: resolvedName,
            bytes: resolvedBytes,
          );

      final result = await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => AttachmentPreviewPage(
            path: persistentPath,
            bytes: resolvedBytes,
            name: resolvedName,
            type: fileType,
            size: resolvedSize,
            contactName: widget.contactName,
            isGroup: widget.isGroup,
            initialAllowDownload: widget.isGroup,
            initialAllowShare: widget.isGroup,
          ),
        ),
      );

      if (result != null && result['send'] == true && mounted) {
        final caption = (result['caption'] as String?) ?? '';
        final sendPath = (result['path'] as String?) ?? persistentPath;
        final sendBytes = (result['bytes'] as Uint8List?) ?? bytes;
        final sendName = (result['name'] as String?) ?? name;
        final sendType = (result['type'] as String?) ?? 'video';
        setState(() {
          _selectedAttachmentPath = sendPath;
          _selectedAttachmentBytes = sendBytes;
          _selectedAttachmentName = sendName;
          _selectedAttachmentType = sendType;
          _selectedAttachmentSize = (sendBytes != null && sendBytes.isNotEmpty)
              ? sendBytes.length
              : size;
          _attachmentAllowShare = (result['allowShare'] as bool?) ?? (false);
          _attachmentAllowDownload =
              (result['allowDownload'] as bool?) ?? (false);
          _attachmentAllowView = (result['allowView'] as bool?) ?? true;
          _attachmentIsViewOnce = (result['isViewOnce'] as bool?) ?? false;
          _attachmentViewCount = (result['maxViews'] as int?) ?? 1;
          _messageController.text = caption;
        });
        _uploadAndSendAttachment(context);
      }
    } catch (e) {
      debugPrint('Video picker error: $e');
      if (mounted) {
        context.showErrorNotification('Failed to record video: $e');
      }
    }
  }

  Future<void> _pickDocument() async {
    // Using FileType.any so Android does not filter by MIME type and allows selecting .enc files as well as all documents
    await _pickFile(FileType.any, explicitType: 'file');
  }

  Future<void> _pickAudio() async {
    const audioExtensions = [
      'mp3',
      'wav',
      'm4a',
      'aac',
      'ogg',
      'opus',
      'flac',
      'amr',
      'wma',
    ];
    await _pickFile(
      FileType.custom,
      allowedExtensions: audioExtensions,
      explicitType: 'audio',
    );
  }

  Future<void> _pickFile(
    FileType type, {
    List<String>? allowedExtensions,
    String? explicitType,
  }) async {
    try {
      FilePickerResult? result;
      try {
        if (type == FileType.custom &&
            allowedExtensions != null &&
            allowedExtensions.isNotEmpty) {
          result = await FilePicker.pickFiles(
            type: FileType.custom,
            allowedExtensions: allowedExtensions,
            allowMultiple: false,
            withData: true,
          );
        } else {
          result = await FilePicker.pickFiles(
            type: type,
            allowMultiple: false,
            withData: true,
          );
        }
      } catch (e) {
        debugPrint('FilePicker error, falling back: $e');
        result = await FilePicker.pickFiles(
          type: FileType.any,
          allowMultiple: false,
          withData: true,
        );
      }

      if (result == null || result.files.isEmpty || !mounted) return;

      PlatformFile file = result.files.first;

        // Automatically decrypt encrypted .enc files selected from storage/downloads
        bool wasDecrypted = false;
        final bool isEnc =
            file.name.toLowerCase().endsWith('.enc') ||
            (file.path != null && (file.path!.toLowerCase().endsWith('.enc') || SecureAttachmentService.isFileEncryptedSync(file.path!))) ||
            (file.bytes != null && file.bytes!.isNotEmpty && !SecureAttachmentService.isPlaintextFile(file.bytes!, file.name));

        String fileType =
            explicitType ??
            (type == FileType.audio
                ? 'audio'
                : type == FileType.video
                ? 'video'
                : type == FileType.image
                ? 'image'
                : 'file');

        if (isEnc) {
          try {
            final normal = await getIt<SecureAttachmentService>()
                .prepareNormalFileForUpload(
                  filePath: file.path,
                  fileBytes: file.bytes,
                  fileName: file.name,
                  explicitMediaType: explicitType,
                );
            file = PlatformFile(
              path: normal.filePath,
              name: normal.fileName,
              size: normal.fileSizeBytes,
              bytes: normal.bytes,
            );
            fileType = normal.mediaType;
            wasDecrypted = true;
            debugPrint(
              'Auto-decrypted Schat attachment for re-upload: ${file.name} (${file.size} bytes)',
            );
          } catch (e) {
            debugPrint('Error auto-decrypting file during selection: $e');
          }
        }

        if (wasDecrypted && mounted) {
          context.showInfoNotification(
            'Decrypted encrypted attachment: ${file.name}',
          );
        }

        var checkName = file.name.toLowerCase();
        while (checkName.endsWith('.enc')) {
          checkName = checkName.substring(0, checkName.length - 4);
        }

        if (checkName.contains('.')) {
          final ext = checkName.split('.').last;
          if ([
            'png',
            'jpg',
            'jpeg',
            'gif',
            'webp',
            'svg',
            'heic',
            'bmp',
          ].contains(ext)) {
            fileType = 'image';
          } else if ([
            'mp4',
            'webm',
            'ogg',
            'avi',
            'mov',
            'mkv',
            '3gp',
            'flv',
            'm4v',
          ].contains(ext)) {
            fileType = 'video';
          } else if ([
            'mp3',
            'wav',
            'm4a',
            'aac',
            'flac',
            'opus',
            'amr',
            'wma',
          ].contains(ext)) {
            fileType = 'audio';
          } else {
            fileType = 'file';
          }
        }

        if (fileType == 'video' && file.size > 1024 * 1024 * 1024) {
          if (mounted)
            context.showErrorNotification('Video file exceeds 1 GB limit.');
          return;
        }

        String? localPath = file.path;
        if (!kIsWeb) {
          try {
            localPath = await getIt<SecureAttachmentService>()
                .saveToPersistentStorage(
                  originalPath: file.path ?? '',
                  fileName: file.name,
                  bytes: file.bytes,
                );
          } catch (_) {}
        }

        if (!mounted) return;
        final previewResult = await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => AttachmentPreviewPage(
              path: localPath ?? file.path,
              bytes: file.bytes,
              name: file.name,
              type: fileType,
              size: file.size,
              contactName: widget.contactName,
              isGroup: widget.isGroup,
              initialAllowDownload: widget.isGroup,
              initialAllowShare: widget.isGroup,
            ),
          ),
        );

        if (previewResult != null && previewResult['send'] == true && mounted) {
          final caption = (previewResult['caption'] as String?) ?? '';
          final sendBytes =
              (previewResult['bytes'] as Uint8List?) ?? file.bytes;
          final sendPath = (previewResult['path'] as String?) ?? file.path;
          final sendName = (previewResult['name'] as String?) ?? file.name;
          final sendType = (previewResult['type'] as String?) ?? fileType;
          setState(() {
            _selectedAttachmentPath = sendPath;
            _selectedAttachmentBytes = sendBytes;
            _selectedAttachmentName = sendName;
            _selectedAttachmentType = sendType;
            _selectedAttachmentSize =
                sendBytes?.length ??
                (sendPath != null && File(sendPath).existsSync()
                    ? File(sendPath).lengthSync()
                    : file.size);
            _attachmentAllowShare =
                (previewResult['allowShare'] as bool?) ?? (false);
            _attachmentAllowDownload =
                (previewResult['allowDownload'] as bool?) ?? (false);
            _attachmentAllowView =
                (previewResult['allowView'] as bool?) ?? true;
            _attachmentIsViewOnce =
                (previewResult['isViewOnce'] as bool?) ?? false;
            _attachmentViewCount = (previewResult['maxViews'] as int?) ?? 1;
            _messageController.text = caption;
          });
          _uploadAndSendAttachment(context);
        }
    } catch (e) {
      debugPrint('File picker error: $e');
      if (mounted) {
        context.showErrorNotification('Failed to open file picker: $e');
      }
    }
  }

  void _showLocationPicker(BuildContext ctx) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => LocationShareBottomSheet(
        onSendLocation: (lat, lng, [address]) {
          setState(() {
            _selectedAttachmentPath = '$lat,$lng';
            _selectedAttachmentName = (address != null && address.isNotEmpty)
                ? address
                : 'Location';
            _selectedAttachmentType = 'location';
            _selectedAttachmentBytes = null;
            _selectedAttachmentSize = 0;
            _attachmentAllowShare = false;
            _attachmentAllowDownload = false;
            _attachmentAllowView = true;
          });
          if (mounted) _uploadAndSendAttachment(context);
        },
        onSendLiveLocation: (lat, lng, durationSeconds, comment, [address]) {
          _sendLiveLocation(
            lat: lat,
            lng: lng,
            durationSeconds: durationSeconds,
            comment: comment,
            address: address,
          );
        },
      ),
    );
  }

  void _sendLiveLocation({
    required double lat,
    required double lng,
    required int durationSeconds,
    String? comment,
    String? address,
  }) {
    final int expiresAt =
        DateTime.now().millisecondsSinceEpoch + (durationSeconds * 1000);
    final String messageId = const Uuid().v4();

    _chatBloc.add(
      SendMessageEvent(
        conversationId: widget.conversationId,
        text: comment ?? '',
        type: 'live_location',
        latitude: lat,
        longitude: lng,
        title: address,
        messageId: messageId,
        isLive: true,
        isLiveActive: true,
        liveDurationSeconds: durationSeconds,
        liveExpiresAt: expiresAt,
        liveComment: comment,
      ),
    );

    context.read<ChatSocketBloc>().add(
      SendMessage(
        messageId: messageId,
        conversationId: widget.conversationId,
        type: 'live_location',
        text: comment ?? '',
        latitude: lat,
        longitude: lng,
        title: address,
        liveMeta: {
          'isLive': true,
          'isLiveActive': true,
          'durationSeconds': durationSeconds,
          'expiresAt': expiresAt,
          'comment': comment,
        },
      ),
    );

    LiveLocationService.instance.startLiveSharing(
      conversationId: widget.conversationId,
      messageId: messageId,
      durationSeconds: durationSeconds,
      initialLatitude: lat,
      initialLongitude: lng,
      comment: comment,
      onLocationUpdate: (session, currentLat, currentLng) {
        _chatBloc.add(
          UpdateLiveLocationEvent(
            conversationId: widget.conversationId,
            messageId: messageId,
            latitude: currentLat,
            longitude: currentLng,
          ),
        );
      },
      onSessionEnded: (session) {
        _chatBloc.add(
          StopLiveLocationEvent(
            conversationId: widget.conversationId,
            messageId: messageId,
          ),
        );
      },
    );
  }

  void _stopLiveLocation(String messageId) {
    LiveLocationService.instance.stopLiveSharing(
      widget.conversationId,
      messageId,
    );
    _chatBloc.add(
      StopLiveLocationEvent(
        conversationId: widget.conversationId,
        messageId: messageId,
      ),
    );
  }

  void _showContactPicker(BuildContext ctx) {
    String searchQuery = '';
    showModalBottomSheet(
      context: ctx,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (context, setSheetState) {
          return DraggableScrollableSheet(
            initialChildSize: 0.7,
            minChildSize: 0.4,
            maxChildSize: 0.9,
            expand: false,
            builder: (context, scrollController) {
              return Container(
                decoration: BoxDecoration(
                  color: context.colors.scaffoldBackground,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24),
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: context.colors.textHint.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: context.colors.primary.withValues(
                                alpha: 0.1,
                              ),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              CommonIcons.contacts,
                              color: context.colors.primary,
                              size: 24,
                            ),
                          ),
                          CommonSpaces.w16,
                          Text(
                            'Send Contact',
                            style: context.titleLarge.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 8,
                      ),
                      child: Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: context.colors.lightBackground,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: TextField(
                          onChanged: (value) {
                            setSheetState(() {
                              searchQuery = value.toLowerCase();
                            });
                          },
                          style: TextStyle(
                            fontSize: 18,
                            fontFamily: CommonFonts.primaryFont,
                            color: context.colors.textPrimary,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Search contacts...',
                            hintStyle: TextStyle(
                              fontSize: 18,
                              fontFamily: CommonFonts.primaryFont,
                              color: context.colors.textHint,
                            ),
                            prefixIcon: Icon(
                              CommonIcons.search,
                              size: 20,
                              color: context.colors.textHint,
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: FutureBuilder<List<Contact>>(
                        future: getIt<ContactsRepository>().getContacts(),
                        builder: (context, snapshot) {
                          log("Siva Contacts get ");
                          log(snapshot.data.toString());
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          if (snapshot.hasError ||
                              !snapshot.hasData ||
                              snapshot.data!.isEmpty) {
                            return Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    CommonIcons.person,
                                    size: 64,
                                    color: context.colors.textHint.withValues(
                                      alpha: 0.5,
                                    ),
                                  ),
                                  CommonSpaces.h16,
                                  Text(
                                    'No contacts found',
                                    style: context.bodyMedium.copyWith(
                                      color: context.colors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }

                          final allContacts = snapshot.data!;
                          final filteredContacts = allContacts.where((c) {
                            final name = c.displayName.toLowerCase();
                            final phone = c.phones.isNotEmpty
                                ? c.phones.first.number.toLowerCase()
                                : '';
                            return name.contains(searchQuery) ||
                                phone.contains(searchQuery);
                          }).toList();

                          if (filteredContacts.isEmpty) {
                            return Center(
                              child: Text(
                                'No results for "$searchQuery"',
                                style: context.bodyMedium,
                              ),
                            );
                          }

                          return ListView.separated(
                            controller: scrollController,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            itemCount: filteredContacts.length,
                            separatorBuilder: (context, index) => const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 24),
                              child: Divider(height: 1),
                            ),
                            itemBuilder: (context, index) {
                              final c = filteredContacts[index];
                              final name = c.displayName;
                              final phone = c.phones.isNotEmpty
                                  ? c.phones.first.number
                                  : 'No number';

                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 4,
                                ),
                                leading: CircleAvatar(
                                  radius: 24,
                                  backgroundColor: context.colors.primary
                                      .withValues(alpha: 0.1),
                                  child: Text(
                                    name.isNotEmpty
                                        ? name[0].toUpperCase()
                                        : '?',
                                    style: context.titleMedium.copyWith(
                                      color: context.colors.primary,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  name,
                                  style: context.titleSmall.copyWith(
                                    color: context.colors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  phone,
                                  style: context.bodyMedium.copyWith(
                                    color: context.colors.textSecondary,
                                    fontSize: 13,
                                  ),
                                ),
                                trailing: Text(
                                  'Send',
                                  style: context.bodyMedium.copyWith(
                                    color: context.colors.primary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  _handleContactSelected(name, phone);
                                },
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  PopupMenuItem<String> _buildMenuItem(
    String value,
    IconData icon,
    String label,
  ) {
    return PopupMenuItem<String>(
      value: value,
      height: 42,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: context.colors.primary, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w400,
                color: context.colors.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showScheduleMessageBottomSheet(BuildContext context) async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (dialogCtx) => ScheduleMessageBottomSheet(
        conversationId: widget.conversationId,
        contactName: widget.contactName,
        recipientId: _effectiveRecipientId.isNotEmpty
            ? _effectiveRecipientId
            : widget.recipientId,
      ),
    );

    if (result != null && mounted) {
      final DateTime scheduledTime = result['scheduledDateTime'] as DateTime;
      final String text = result['text'] ?? '';
      final File? attachment = result['attachment'] as File?;
      final ScheduledMessageType type = result['type'] as ScheduledMessageType;

      String messageTypeStr = 'text';
      String? fileKey;
      String? fileName;
      int fileSize = 0;
      String? mimeType;

      if (type == ScheduledMessageType.image) {
        messageTypeStr = 'image';
      } else if (type == ScheduledMessageType.video) {
        messageTypeStr = 'video';
      } else if (type == ScheduledMessageType.document) {
        messageTypeStr = 'document';
      } else if (type == ScheduledMessageType.audio) {
        messageTypeStr = 'audio';
      }

      if (attachment != null) {
        fileName = attachment.path.split('/').last;
        fileSize = await attachment.length();
        mimeType = _getMimeType(attachment.path, messageTypeStr);
        String filePathToUpload = attachment.path;

        final bool isDirectEnc =
            fileName.toLowerCase().endsWith('.enc') ||
            filePathToUpload.toLowerCase().endsWith('.enc') ||
            (!kIsWeb &&
                SecureAttachmentService.isFileEncryptedSync(filePathToUpload));

        if (isDirectEnc) {
          try {
            final normal = await getIt<SecureAttachmentService>()
                .prepareNormalFileForUpload(
                  filePath: filePathToUpload,
                  fileName: fileName,
                  explicitMediaType: messageTypeStr,
                );
            fileName = normal.fileName;
            fileSize = normal.fileSizeBytes;
            mimeType = normal.mimeType;
            messageTypeStr = normal.mediaType;
            filePathToUpload = normal.filePath;
          } catch (_) {}
        }

        fileKey = await getIt<ChatRepository>().uploadMedia(
          conversationId: widget.conversationId,
          recipientId: _effectiveRecipientId.isNotEmpty
              ? _effectiveRecipientId
              : widget.recipientId,
          filePath: filePathToUpload,
          fileName: fileName ?? 'file',
          mediaType: _getMediaType(messageTypeStr),
          mimeType: mimeType ?? _getMimeType(filePathToUpload, messageTypeStr),
          fileSizeBytes: fileSize,
          allowView: true,
          allowDownload: widget.isGroup,
          allowShare: widget.isGroup,
        );

        if (attachment.existsSync()) {
          try {
            final p1 = await getIt<SecureAttachmentService>()
                .saveToPersistentStorage(
                  originalPath: filePathToUpload,
                  fileName: fileName ?? filePathToUpload.split('/').last,
                );
            if (fileKey != null && fileKey.isNotEmpty) {
              final p2 = await getIt<SecureAttachmentService>()
                  .saveToPersistentStorage(
                    originalPath: filePathToUpload,
                    fileName: fileKey.split('/').last,
                  );
              SecureAttachmentService.cacheMediaMapping(
                key: fileKey,
                localPath: p2,
              );
              SecureAttachmentService.cacheMediaMapping(
                key: fileKey.split('/').last,
                localPath: p2,
              );
            }
            if (fileName != null)
              SecureAttachmentService.cacheMediaMapping(
                key: fileName,
                localPath: p1,
              );
          } catch (_) {}
        }
      }

      final mediaId =
          SecureAttachmentService.findMediaId(fileKey) ??
          SecureAttachmentService.findMediaId(fileName);

      final targetRecipient = _effectiveRecipientId.isNotEmpty
          ? _effectiveRecipientId
          : widget.recipientId;
      final resolvedMediaId =
          mediaId ??
          (fileKey != null
              ? fileKey.split('?').first.split('/').last.split('.').first
              : null);
      if (resolvedMediaId != null &&
          resolvedMediaId.isNotEmpty &&
          targetRecipient.isNotEmpty) {
        try {
          await getIt<ChatRepository>().shareMedia(
            mediaId: resolvedMediaId,
            granteeId: targetRecipient,
            canView: true,
            canDownload: widget.isGroup,
            canShare: widget.isGroup,
          );
        } catch (_) {}
      }

      try {
        final storage = getIt<StorageService>();
        final effDownload = widget.isGroup;
        final effShare = widget.isGroup;
        if (fileKey != null && fileKey.isNotEmpty) {
          await storage.saveSenderMediaPermissions(
            fileKey,
            allowView: true,
            allowDownload: effDownload,
            allowShare: effShare,
          );
          await storage.saveSenderMediaPermissions(
            fileKey.split('?').first,
            allowView: true,
            allowDownload: effDownload,
            allowShare: effShare,
          );
          await storage.saveSenderMediaPermissions(
            fileKey.split('?').first.split('/').last,
            allowView: true,
            allowDownload: effDownload,
            allowShare: effShare,
          );
        }
        if (fileName != null && fileName.isNotEmpty) {
          await storage.saveSenderMediaPermissions(
            fileName,
            allowView: true,
            allowDownload: effDownload,
            allowShare: effShare,
          );
        }
        if (mediaId != null && mediaId.isNotEmpty) {
          await storage.saveSenderMediaPermissions(
            mediaId,
            allowView: true,
            allowDownload: effDownload,
            allowShare: effShare,
          );
        }
        if (resolvedMediaId != null && resolvedMediaId.isNotEmpty) {
          await storage.saveSenderMediaPermissions(
            resolvedMediaId,
            allowView: true,
            allowDownload: effDownload,
            allowShare: effShare,
          );
        }
        if (attachment != null && attachment.path.isNotEmpty) {
          await storage.saveSenderMediaPermissions(
            attachment.path,
            allowView: true,
            allowDownload: effDownload,
            allowShare: effShare,
          );
        }
      } catch (_) {}

      final requestData = {
        "conversationId": widget.conversationId,
        "messageType": messageTypeStr,
        "parentMessageId": null,
        "content": {
          "text": text,
          "fileKey": fileKey,
          "thumbnail": null,
          "fileName": fileName,
          "fileSize": fileSize,
          "mimeType": mimeType,
          "mediaId": mediaId,
          "media_id": mediaId,
          "localPath": attachment?.path,
          "local_path": attachment?.path,
          "duration": 0,
          "isForwarded": false,
          "forwardedFromMessageId": null,
          "forwardCount": 0,
          "contactName": null,
          "phoneNumber": null,
          "latitude": null,
          "longitude": null,
          "address": null,
          "isEdited": false,
          "editedAt": null,
        },
        "security": {
          "isLocked": false,
          "accessUsers": [],
          "allowDownload": widget.isGroup,
          "allowShare": widget.isGroup,
          "allowView": true,
        },
        "viewControl": {
          "type": "normal",
          "maxViews": 1,
          "viewedBy": [],
          "isOpened": false,
          "openedAt": null,
        },
        "expiry": {
          "isEnabled": false,
          "expireType": null,
          "expireAt": null,
          "disappearAfterRead": false,
          "readTimerSeconds": 0,
        },
        "callMeta": null,
        "scheduledAt": scheduledTime.toUtc().toIso8601String(),
      };

      _chatBloc.add(ScheduleMessageEvent(requestData));

      final formattedTime =
          '${scheduledTime.year}-${scheduledTime.month.toString().padLeft(2, '0')}-${scheduledTime.day.toString().padLeft(2, '0')} '
          '${scheduledTime.hour.toString().padLeft(2, '0')}:${scheduledTime.minute.toString().padLeft(2, '0')}:${scheduledTime.second.toString().padLeft(2, '0')}';

      context.showSuccessNotification('Message scheduled for $formattedTime');
    }
  }

  void _showRequestScreenPermissionBottomSheet(
    BuildContext context, {
    int initialTabIndex = 0,
  }) {
    if (widget.isReadOnly || widget.targetUserId != null) return;
    final state = _chatBloc.state;
    final myId = state is ChatLoaded
        ? state.myId
        : (getIt<StorageService>().getUserId() ?? '');
    final rawIncomingReq = state is ChatLoaded
        ? state.incomingScreenPermissionRequest
        : null;
    final incomingReq =
        (rawIncomingReq != null && rawIncomingReq.senderId != myId)
        ? rawIncomingReq
        : null;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (dialogCtx) => RequestScreenPermissionBottomSheet(
        conversationId: widget.conversationId,
        contactName: widget.contactName,
        initialTabIndex: incomingReq != null ? 1 : initialTabIndex,
        incomingRequest: incomingReq,
        onRequestSent: (model) {
          _chatBloc.add(
            ReceiveScreenPermissionRequestEvent(requestData: model.toJson()),
          );
          final permLabel = model.permissionType == 'screen_record'
              ? 'screen record'
              : 'screenshot';
          final count = model.allowedCount ?? 1;
          final duration = model.durationSeconds ?? 30;
          final detail = model.isScreenshot
              ? '$count screenshot${count > 1 ? 's' : ''}'
              : '${duration}s recording';
          final contentText =
              '📷 You requested $permLabel permission ($detail)';

          final lastMsg = LastMessageModel(
            id: 'perm_${model.id}',
            conversationId: widget.conversationId,
            senderId: model.senderId,
            content: contentText,
            mediaType: 'system',
            createdAt: DateTime.now().toIso8601String(),
            updatedAt: DateTime.now().toIso8601String(),
          );
          try {
            context.read<ChatsBloc>().add(
              NewMessageReceived(
                conversationId: widget.conversationId,
                lastMessage: lastMsg,
                updatedAt: DateTime.now().toIso8601String(),
              ),
            );
          } catch (_) {}
        },
        onResponded: (updated) {
          _chatBloc.add(const DismissIncomingScreenPermissionRequestEvent());
        },
      ),
    );
  }

  Widget _buildIncomingScreenPermissionBanner(ChatState state) {
    if (widget.isReadOnly || widget.targetUserId != null) {
      return const SizedBox.shrink();
    }
    if (state is! ChatLoaded || state.incomingScreenPermissionRequest == null) {
      return const SizedBox.shrink();
    }
    final req = state.incomingScreenPermissionRequest!;
    final myId = (state.myId).isNotEmpty
        ? state.myId
        : (getIt<StorageService>().getUserId() ?? '');
    if (myId.isNotEmpty && req.senderId == myId) {
      return const SizedBox.shrink();
    }
    if (!req.isPending) return const SizedBox.shrink();

    final colors = context.colors;
    final isScreenshot = req.isScreenshot;
    final senderName = req.senderName ?? widget.contactName;
    final detailText = isScreenshot
        ? '${req.allowedCount ?? 1} screenshot${(req.allowedCount ?? 1) > 1 ? 's' : ''}'
        : '${req.durationSeconds ?? 30}s screen recording';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.cardBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.primary.withValues(alpha: 0.4)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isScreenshot
                      ? Icons.camera_alt_rounded
                      : Icons.videocam_rounded,
                  color: colors.primary,
                  size: 20,
                ),
              ),
              CommonSpaces.w10,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Capture Permission Request',
                      style: context.bodyMedium.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '$senderName requested $detailText',
                      style: context.bodySmall.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.open_in_new_rounded,
                  size: 18,
                  color: colors.textSecondary,
                ),
                tooltip: 'View Details',
                onPressed: () => _showRequestScreenPermissionBottomSheet(
                  context,
                  initialTabIndex: 1,
                ),
              ),
            ],
          ),
          CommonSpaces.h10,
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: OutlinedButton(
                    onPressed: () {
                      _chatBloc.add(
                        RespondScreenPermissionEvent(
                          requestId: req.id,
                          action: 'reject',
                        ),
                      );
                    },
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      side: const BorderSide(color: Colors.redAccent),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'Reject',
                      style: context.bodySmall.copyWith(
                        color: Colors.redAccent,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
              CommonSpaces.w10,
              Expanded(
                child: SizedBox(
                  height: 36,
                  child: ElevatedButton(
                    onPressed: () {
                      _chatBloc.add(
                        RespondScreenPermissionEvent(
                          requestId: req.id,
                          action: 'accept',
                        ),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colors.primary,
                      foregroundColor: colors.textLight,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'Accept',
                      style: context.bodySmall.copyWith(
                        color: colors.textLight,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _onSystemScreenRecordStarted(ScreenPermissionModel perm) {
    final remaining = (perm.expiresAt != null)
        ? perm.computedRemainingSeconds
        : (perm.durationSeconds ?? 30);

    if (remaining <= 0 && perm.expiresAt != null) {
      _stopScreenRecording(perm.id, completedByTimer: true);
      return;
    }

    if (!_isSystemRecordingStarted) {
      _screenRecordPrepTimer?.cancel();
      _screenRecordCountdownTimer?.cancel();
      final session = getIt<ScreenProtectionService>().activeRecordingSession;
      if (session != null) {
        session.isSystemRecordingStarted = true;
      }
      if (mounted) {
        setState(() {
          _isSystemRecordingStarted = true;
          _screenRecordRemainingSeconds = remaining;
        });
        context.showSuccessNotification(
          'Recording started! ${remaining}s countdown in progress.',
        );
      } else {
        _isSystemRecordingStarted = true;
        _screenRecordRemainingSeconds = remaining;
      }

      _startCountdownTicker(perm.id);
    }
  }

  void _startCountdownTicker(String permId) {
    _screenRecordCountdownTimer?.cancel();
    _screenRecordCountdownTimer = Timer.periodic(const Duration(seconds: 1), (
      timer,
    ) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_isScreenRecordingPaused) {
        timer.cancel();
        return;
      }

      final session = getIt<ScreenProtectionService>().activeRecordingSession;
      final currentRemaining = _screenRecordRemainingSeconds - 1;

      if (session != null && session.conversationId == widget.conversationId) {
        session.remainingSeconds = currentRemaining;
      }

      if (currentRemaining <= 0) {
        timer.cancel();
        _screenRecordCountdownTimer = null;
        _stopScreenRecording(permId, completedByTimer: true);
      } else {
        setState(() {
          _screenRecordRemainingSeconds = currentRemaining;
        });
      }
    });
  }

  void _pauseScreenRecording({bool isPageDisposing = false}) async {
    _screenRecordCountdownTimer?.cancel();
    _screenRecordCountdownTimer = null;
    _screenRecordPrepTimer?.cancel();
    _screenRecordPrepTimer = null;
    _screenRecordTimer?.cancel();
    _screenRecordTimer = null;

    final session = getIt<ScreenProtectionService>().activeRecordingSession;
    if (session != null && session.conversationId == widget.conversationId) {
      session.isPaused = true;
      session.remainingSeconds = _screenRecordRemainingSeconds;
      session.isSystemRecordingStarted = _isSystemRecordingStarted;
    }

    _isScreenRecordingPaused = true;

    if (mounted && !isPageDisposing) {
      setState(() {});
      context.showInfoNotification(
        'Screen recording paused (${_screenRecordRemainingSeconds}s remaining). Other screens are protected.',
      );
    }

    // Immediately enable protection so other screens cannot be recorded!
    await getIt<ScreenProtectionService>().setScreenRecordingMode(false);
    await getIt<ScreenProtectionService>().enableProtection();
  }

  void _resumeScreenRecording() async {
    final session = getIt<ScreenProtectionService>().activeRecordingSession;
    if (session == null || session.conversationId != widget.conversationId)
      return;

    final permId = session.permissionId.isNotEmpty
        ? session.permissionId
        : (_activeScreenRecordPermissionId ?? '');
    final rem = session.remainingSeconds;

    if (rem <= 0) {
      _stopScreenRecording(permId, completedByTimer: true);
      return;
    }

    session.isPaused = false;
    session.remainingSeconds = rem;

    _screenRecordRemainingSeconds = rem;
    _isScreenRecordingActive = true;
    _isScreenRecordingPaused = false;
    _isSystemRecordingStarted = true;
    _activeScreenRecordPermissionId = permId;

    if (mounted) {
      setState(() {});
      context.showSuccessNotification(
        'Screen recording resumed! ${rem}s remaining.',
      );
    } else {
      _isScreenRecordingActive = true;
      _isScreenRecordingPaused = false;
      _isSystemRecordingStarted = true;
      _screenRecordRemainingSeconds = rem;
      _activeScreenRecordPermissionId = permId;
    }

    await getIt<ScreenProtectionService>().setScreenRecordingMode(true);
    await getIt<ScreenProtectionService>().disableProtection();

    _startCountdownTicker(permId);

    _screenRecordTimer?.cancel();
    _screenRecordTimer = Timer(Duration(seconds: rem), () {
      if (_isScreenRecordingActive && !_isScreenRecordingPaused) {
        _stopScreenRecording(permId, completedByTimer: true);
      }
    });
  }

  void _startScreenRecording(ScreenPermissionModel perm) async {
    if (Platform.isAndroid) {
      try {
        final hasVideos = await Permission.videos.isGranted;
        if (!hasVideos) {
          await Permission.videos.request();
        }
        final hasStorage = await Permission.storage.isGranted;
        if (!hasStorage) {
          await Permission.storage.request();
        }
      } catch (e) {
        debugPrint(
          'ScreenProtection: Error requesting storage/video permissions: $e',
        );
      }
    }

    final totalSec = perm.durationSeconds ?? 30;

    final existingSession =
        getIt<ScreenProtectionService>().activeRecordingSession;
    int remaining;
    if (existingSession != null &&
        existingSession.permissionId == perm.id &&
        existingSession.conversationId == widget.conversationId &&
        existingSession.remainingSeconds > 0) {
      remaining = existingSession.remainingSeconds;
    } else {
      remaining = (perm.remainingSeconds != null && perm.remainingSeconds! > 0)
          ? perm.remainingSeconds!
          : totalSec;
    }

    if (remaining <= 0) {
      if (mounted) {
        context.showErrorNotification(
          'Screen recording permission has expired.',
        );
      }
      _stopScreenRecording(perm.id, completedByTimer: true);
      return;
    }

    // Server-side session verification (fails closed)
    try {
      final sessionResp = await getIt<RecordingPermissionService>()
          .authorizeRecordingSession(
            widget.conversationId,
            permissionId: perm.id,
          );
      if (sessionResp == null) {
        if (mounted) {
          context.showErrorNotification(
            'Unable to verify active recording grant with server.',
          );
        }
        await getIt<ScreenProtectionService>().enableProtection();
        return;
      }
      final respSec =
          (sessionResp['remainingSeconds'] ?? sessionResp['remaining_seconds'])
              as int?;
      if (respSec != null && respSec > 0) {
        remaining = respSec;
      }
    } catch (_) {
      if (mounted) {
        context.showErrorNotification(
          'Unable to verify active recording grant with server.',
        );
      }
      await getIt<ScreenProtectionService>().enableProtection();
      return;
    }

    if (remaining <= 0) {
      if (mounted) {
        context.showErrorNotification(
          'Screen recording permission has expired.',
        );
      }
      _stopScreenRecording(perm.id, completedByTimer: true);
      return;
    }

    _screenRecordTimer?.cancel();
    _screenRecordCountdownTimer?.cancel();
    _screenRecordPrepTimer?.cancel();

    final session = ScreenRecordingSession(
      permissionId: perm.id,
      conversationId: widget.conversationId,
      totalDurationSeconds: totalSec,
      remainingSeconds: remaining,
      startedAt: DateTime.now(),
      isSystemRecordingStarted: true,
      isPaused: false,
    );
    getIt<ScreenProtectionService>().setActiveRecordingSession(session);
    _lastRecordingSessionStartMs = session.startedAt.millisecondsSinceEpoch;

    setState(() {
      _isScreenRecordingActive = true;
      _isScreenRecordingPaused = false;
      _isSystemRecordingStarted = true;
      _screenRecordRemainingSeconds = remaining;
      _activeScreenRecordPermissionId = perm.id;
    });

    // Enable screen recording mode on native layer
    await getIt<ScreenProtectionService>().setScreenRecordingMode(true);
    // Disable screen protection so recording captures the chat view
    await getIt<ScreenProtectionService>().disableProtection();

    if (mounted) {
      context.showSuccessNotification(
        '⏺️ Screen recording active! ${remaining}s countdown running. Start your phone recorder now.',
      );
    }

    _startCountdownTicker(perm.id);

    // Auto-stop safety timer at exact remaining duration
    _screenRecordTimer = Timer(Duration(seconds: remaining), () {
      if (_isScreenRecordingActive && !_isScreenRecordingPaused) {
        _stopScreenRecording(perm.id, completedByTimer: true);
      }
    });
  }

  void _stopScreenRecording(
    String permId, {
    bool completedByTimer = false,
  }) async {
    _screenRecordTimer?.cancel();
    _screenRecordCountdownTimer?.cancel();
    _screenRecordPrepTimer?.cancel();
    _screenRecordTimer = null;
    _screenRecordCountdownTimer = null;
    _screenRecordPrepTimer = null;

    if (completedByTimer) {
      getIt<RecordingPermissionService>().clearGrantExpiration(permId);
    }

    final session = getIt<ScreenProtectionService>().activeRecordingSession;
    final sessionStartMs =
        _lastRecordingSessionStartMs ??
        session?.startedAt.millisecondsSinceEpoch ??
        (DateTime.now().millisecondsSinceEpoch - 60000);
    _lastRecordingSessionStartMs = sessionStartMs;

    getIt<ScreenProtectionService>().setActiveRecordingSession(null);

    if (mounted) {
      setState(() {
        _isScreenRecordingActive = false;
        _isScreenRecordingPaused = false;
        _isSystemRecordingStarted = false;
        _screenRecordRemainingSeconds = 0;
        _activeScreenRecordPermissionId = null;
      });
    } else {
      _isScreenRecordingActive = false;
      _isScreenRecordingPaused = false;
      _isSystemRecordingStarted = false;
      _screenRecordRemainingSeconds = 0;
      _activeScreenRecordPermissionId = null;
    }

    // 1. Disable screen recording mode on native layer
    await getIt<ScreenProtectionService>().setScreenRecordingMode(false);
    // 2. Immediately re-enable protection (FLAG_SECURE)
    await getIt<ScreenProtectionService>().enableProtection();

    if (permId.isNotEmpty) {
      _chatBloc.add(ConsumeScreenPermissionEvent(requestId: permId));
    }

    if (completedByTimer) {
      if (mounted) {
        context.showSuccessNotification(
          'Countdown complete! Stop screen recording on your phone to save in Schat folder.',
        );
      }
      _triggerSaveScreenRecordingToSchat(sessionStartMs);
    } else {
      if (mounted) {
        context.showInfoNotification(
          'Screen recording stopped. Saving to Schat folder...',
        );
      }
      _triggerSaveScreenRecordingToSchat(sessionStartMs);
    }
  }

  void _handleRecordedVideoSaved(String savedPath) async {
    if (!mounted) return;
    final file = File(savedPath);
    bool exists = false;
    for (int i = 0; i < 6; i++) {
      if (await file.exists() && (await file.length()) > 3000) {
        exists = true;
        break;
      }
      await Future.delayed(const Duration(milliseconds: 300));
    }
    if (!mounted) return;
    if (!exists && !(await file.exists())) {
      debugPrint('Recorded video file not found or too small: $savedPath');
    }
    final fileName = savedPath.split('/').last;
    if (mounted) {
      context.showSuccessNotification(
        'Screen recording saved to Schat folder ($fileName)',
      );

      // Automatically navigate to the newly recorded video in InAppViewer!
      InAppViewer.show(
        context,
        url: savedPath,
        fileName: fileName,
        type: 'video',
        allowShare: true,
        allowDownload: true,
      );
    }
  }

  Timer? _screenRecordSaveRetryTimer;

  void _triggerSaveScreenRecordingToSchat(
    int sessionStartMs, {
    bool force = false,
  }) {
    if (_isSavingScreenRecording && !force) return;
    _isSavingScreenRecording = true;
    _screenRecordSaveRetryTimer?.cancel();

    void attemptSave(int attempt) async {
      final saved = await getIt<ScreenProtectionService>()
          .saveLatestScreenRecordingToSchat(
            recordedSinceTimestamp: sessionStartMs,
          );
      if (saved != null && saved.isNotEmpty) {
        _isSavingScreenRecording = false;
        _lastRecordingSessionStartMs = null;
        _screenRecordSaveRetryTimer?.cancel();
        _screenRecordSaveRetryTimer = null;
        if (mounted) {
          _handleRecordedVideoSaved(saved);
        }
      } else if (attempt < 15) {
        // Retry with progressive intervals to give phone's media recorder time to finalize the MP4 file
        final delaySec = attempt <= 3 ? 2 : (attempt <= 7 ? 2 : 3);
        _screenRecordSaveRetryTimer = Timer(Duration(seconds: delaySec), () {
          attemptSave(attempt + 1);
        });
      } else {
        _isSavingScreenRecording = false;
        _screenRecordSaveRetryTimer = null;
        if (mounted) {
          context.showInfoNotification(
            'Recording finished. Saved in your Schat folder (Download/Schat or Movies/Schat).',
          );
        }
      }
    }

    _screenRecordSaveRetryTimer = Timer(
      Duration(milliseconds: force ? 500 : 1500),
      () => attemptSave(1),
    );
  }

  /// Takes an authentic in-app screenshot using RepaintBoundary and saves it directly to Pictures/Schat
  Future<void> _takeInAppScreenshot(dynamic activeScreenshotPerm) async {
    if (_isTakingScreenshot) return;
    if (_isScreenRecordingActive) {
      context.showErrorNotification(
        'Cannot take screenshots during active screen recording.',
      );
      return;
    }

    setState(() {
      _isTakingScreenshot = true;
      _hideBannerForCapture = true;
    });

    try {
      // Allow 1 frame to render so the banner and buttons are hidden from the capture
      await WidgetsBinding.instance.endOfFrame;
      await Future.delayed(const Duration(milliseconds: 60));

      final boundary =
          _chatRepaintKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) {
          setState(() {
            _isTakingScreenshot = false;
            _hideBannerForCapture = false;
          });
          context.showErrorNotification(
            'Failed to capture screen: view not ready.',
          );
        }
        return;
      }

      final pixelRatio = MediaQuery.of(context).devicePixelRatio;
      final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);

      if (mounted) {
        setState(() {
          _hideBannerForCapture = false;
        });
      }

      if (byteData == null) {
        if (mounted) {
          setState(() {
            _isTakingScreenshot = false;
          });
          context.showErrorNotification('Failed to encode screenshot.');
        }
        return;
      }

      final Uint8List pngBytes = byteData.buffer.asUint8List();

      final timeStamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '')
          .replaceAll('-', '')
          .split('.')
          .first;
      final fileName = 'Screenshot_$timeStamp.png';

      final savedPath = await getIt<ScreenProtectionService>().saveScreenshot(
        bytes: pngBytes,
        fileName: fileName,
      );

      final state = _chatBloc.state;
      int totalAllowed = 1;
      int currentRemaining = 1;
      if (state is ChatLoaded) {
        totalAllowed =
            _localTotalAllowedScreenshots ??
            (state.totalAllowedScreenshots > 0
                ? state.totalAllowedScreenshots
                : (activeScreenshotPerm?.allowedCount ?? 1));
        currentRemaining =
            _localRemainingScreenshots ??
            (state.totalRemainingScreenshots > 0
                ? state.totalRemainingScreenshots
                : (activeScreenshotPerm?.remainingCount ??
                      activeScreenshotPerm?.allowedCount ??
                      1));
      }

      final newRemaining = (currentRemaining - 1).clamp(0, totalAllowed);
      _localRemainingScreenshots = newRemaining;
      _localTotalAllowedScreenshots = totalAllowed;

      if (activeScreenshotPerm != null && activeScreenshotPerm.id != null) {
        _chatBloc.add(
          ConsumeScreenPermissionEvent(requestId: activeScreenshotPerm.id),
        );
      }

      if (mounted) {
        setState(() {
          _isTakingScreenshot = false;
        });

        final displayPath =
            savedPath ?? '/storage/emulated/0/Pictures/Schat/$fileName';
        if (newRemaining <= 0) {
          _screenshotAutoExpireTimer?.cancel();
          _screenshotAutoExpireTimer = null;
          context.showSuccessNotification(
            'Screenshot saved to $displayPath\nAll allowed screenshot(s) used ($totalAllowed/$totalAllowed).',
          );
        } else {
          context.showSuccessNotification(
            'Screenshot saved to $displayPath\n$newRemaining of $totalAllowed remaining.',
          );
        }
      }
    } catch (e) {
      debugPrint('Error taking in-app screenshot: $e');
      if (mounted) {
        setState(() {
          _isTakingScreenshot = false;
          _hideBannerForCapture = false;
        });
        context.showErrorNotification('Error saving screenshot: $e');
      }
    }
  }

  Widget _buildActiveScreenPermissionBanner(ChatState state) {
    if (state is! ChatLoaded) {
      return const SizedBox.shrink();
    }

    final activeScreenshotPerm =
        state.firstActiveScreenshotPermission ??
        (state.activeScreenPermission != null &&
                state.activeScreenPermission!.isScreenshot
            ? state.activeScreenPermission
            : null);
    final screenRecordPerm =
        state.firstActiveScreenRecordPermission ??
        (state.activeScreenPermission != null &&
                state.activeScreenPermission!.isScreenRecord
            ? state.activeScreenPermission
            : null);

    final totalRemaining =
        _localRemainingScreenshots ??
        (state.totalRemainingScreenshots > 0
            ? state.totalRemainingScreenshots
            : (activeScreenshotPerm?.remainingCount ??
                  activeScreenshotPerm?.allowedCount ??
                  0));
    final totalAllowed =
        _localTotalAllowedScreenshots ??
        (state.totalAllowedScreenshots > 0
            ? state.totalAllowedScreenshots
            : (activeScreenshotPerm?.allowedCount ?? 0));

    final isScreenshotAllowed =
        totalRemaining > 0 &&
        activeScreenshotPerm != null &&
        !activeScreenshotPerm.isCompleted &&
        !activeScreenshotPerm.isRejected;
    final isScreenRecordAllowed =
        screenRecordPerm != null &&
        !screenRecordPerm.isCompleted &&
        !screenRecordPerm.isRejected &&
        !screenRecordPerm.isExpired &&
        !screenRecordPerm.isRevoked &&
        screenRecordPerm.computedRemainingSeconds > 0 &&
        screenRecordPerm.durationSeconds != null;

    if (!isScreenshotAllowed && !isScreenRecordAllowed) {
      return const SizedBox.shrink();
    }

    final colors = context.colors;

    // ── Screen Recording Banner ──
    if (isScreenRecordAllowed && !isScreenshotAllowed) {
      final totalDuration = screenRecordPerm.durationSeconds ?? 30;

      if (_isScreenRecordingActive) {
        final progress = totalDuration > 0
            ? (_screenRecordRemainingSeconds / totalDuration)
            : 0.0;
        final isCountingDown = _isSystemRecordingStarted;
        final isPaused = _isScreenRecordingPaused;
        final bannerColor = isPaused ? Colors.amber : Colors.redAccent;

        return Container(
          width: double.infinity,
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: bannerColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: bannerColor.withValues(alpha: 0.5)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: bannerColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: bannerColor.withValues(alpha: 0.6),
                          blurRadius: 6,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                  ),
                  CommonSpaces.w10,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isPaused
                              ? '⏸️ Recording Paused'
                              : '⏺️ Recording In Progress',
                          style: context.bodyMedium.copyWith(
                            color: bannerColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          isPaused
                              ? '${_screenRecordRemainingSeconds}s remaining • Resumes automatically when on this screen'
                              : 'Recording chat screen • ${_screenRecordRemainingSeconds}s remaining • Tap Stop when done',
                          style: context.bodySmall.copyWith(
                            color: colors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 34,
                    child: ElevatedButton.icon(
                      onPressed: () => _stopScreenRecording(
                        screenRecordPerm.id,
                        completedByTimer: false,
                      ),
                      icon: const Icon(
                        Icons.stop_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
                      label: Text(
                        'Stop',
                        style: context.bodySmall.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: bannerColor,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 0,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (isCountingDown && !isPaused) ...[
                CommonSpaces.h8,
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress.clamp(0.0, 1.0),
                    backgroundColor: Colors.redAccent.withValues(alpha: 0.2),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Colors.redAccent,
                    ),
                    minHeight: 4,
                  ),
                ),
              ],
            ],
          ),
        );
      }

      // Approved, waiting for user to click "Start"
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: colors.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.primary.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.videocam_rounded,
                color: colors.primary,
                size: 20,
              ),
            ),
            CommonSpaces.w12,
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Screen Record Approved',
                    style: context.bodyMedium.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  Text(
                    'Duration: ${screenRecordPerm.computedRemainingSeconds}s remaining • Tap Start Record to begin',
                    style: context.bodySmall.copyWith(
                      color: colors.textSecondary,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            CommonSpaces.w8,
            SizedBox(
              height: 34,
              child: ElevatedButton.icon(
                onPressed: () => _startScreenRecording(screenRecordPerm),
                icon: const Icon(
                  Icons.fiber_manual_record,
                  size: 14,
                  color: Colors.white,
                ),
                label: Text(
                  'Start Record',
                  style: context.bodySmall.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 11.0,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 0,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // ── Screenshot Banner ──
    if (_hideBannerForCapture) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.primary.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.camera_alt_rounded,
              color: colors.primary,
              size: 18,
            ),
          ),
          CommonSpaces.w10,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Screenshot Allowed: $totalRemaining of $totalAllowed remaining',
                  style: context.bodyMedium.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
                Text(
                  'Hardware/gesture shots blocked. Tap "Take it" to capture & save.',
                  style: context.bodySmall.copyWith(
                    color: colors.textSecondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          CommonSpaces.w8,
          if (activeScreenshotPerm != null)
            SizedBox(
              height: 34,
              child: ElevatedButton.icon(
                onPressed: _isTakingScreenshot
                    ? null
                    : () => _takeInAppScreenshot(activeScreenshotPerm),
                icon: _isTakingScreenshot
                    ? const SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.camera_alt_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                label: Text(
                  _isTakingScreenshot ? 'Saving...' : 'Take it',
                  style: context.bodySmall.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 11.5,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: colors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 0,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showChatPrivacyBottomSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return BlocBuilder<ChatBloc, ChatState>(
          bloc: _chatBloc,
          builder: (context, state) {
            final readReceiptsEnabled = state is ChatLoaded
                ? state.readReceiptsEnabled
                : null;
            final typingIndicatorsEnabled = state is ChatLoaded
                ? state.typingIndicatorsEnabled
                : null;
            final globalRead = getIt<StorageService>().getReadReceiptsEnabled();
            final globalTyping = getIt<StorageService>()
                .getTypingIndicatorsEnabled();

            return Material(
              color: context.colors.scaffoldBackground,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(24),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 20,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 20),
                          decoration: BoxDecoration(
                            color: context.colors.textHint.withValues(
                              alpha: 0.3,
                            ),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8F5E9),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.security_rounded,
                              color: Color(0xFF00873C),
                              size: 20,
                            ),
                          ),
                          CommonSpaces.w12,
                          Text(
                            'Chat Privacy',
                            style: context.titleLarge.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      CommonSpaces.h8,
                      Text(
                        'Customize privacy settings for this chat with ${widget.contactName}.',
                        style: context.bodySmall.copyWith(
                          color: context.colors.textSecondary,
                        ),
                      ),
                      CommonSpaces.h20,

                      // Read Receipts Section
                      Text(
                        'Read Receipts',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: context.colors.primary,
                        ),
                      ),
                      CommonSpaces.h8,
                      _buildPrivacyOptionTile(
                        context: context,
                        title:
                            'Default (App setting: ${globalRead ? "On" : "Off"})',
                        subtitle: 'Follows your global privacy setting',
                        isSelected: readReceiptsEnabled == null,
                        onTap: () {
                          _chatBloc.add(
                            UpdateChatPrivacyEvent(
                              conversationId: widget.conversationId,
                              clearReadReceipts: true,
                            ),
                          );
                          context.showInfoNotification(
                            'Read receipts set to Default for ${widget.contactName}',
                          );
                        },
                      ),
                      _buildPrivacyOptionTile(
                        context: context,
                        title: 'Always On',
                        subtitle: 'Show read receipts for this person only',
                        isSelected: readReceiptsEnabled == true,
                        onTap: () {
                          _chatBloc.add(
                            UpdateChatPrivacyEvent(
                              conversationId: widget.conversationId,
                              readReceiptsEnabled: true,
                            ),
                          );
                          context.showInfoNotification(
                            'Read receipts enabled for ${widget.contactName}',
                          );
                        },
                      ),
                      _buildPrivacyOptionTile(
                        context: context,
                        title: 'Off',
                        subtitle: 'Turn off read receipts for this person only',
                        isSelected: readReceiptsEnabled == false,
                        onTap: () {
                          _chatBloc.add(
                            UpdateChatPrivacyEvent(
                              conversationId: widget.conversationId,
                              readReceiptsEnabled: false,
                            ),
                          );
                          context.showInfoNotification(
                            'Read receipts disabled for ${widget.contactName}',
                          );
                        },
                      ),
                      CommonSpaces.h20,

                      // Typing Indicators Section
                      Text(
                        'Typing Indicator',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: context.colors.primary,
                        ),
                      ),
                      CommonSpaces.h8,
                      _buildPrivacyOptionTile(
                        context: context,
                        title:
                            'Default (App setting: ${globalTyping ? "On" : "Off"})',
                        subtitle: 'Follows your global privacy setting',
                        isSelected: typingIndicatorsEnabled == null,
                        onTap: () {
                          _chatBloc.add(
                            UpdateChatPrivacyEvent(
                              conversationId: widget.conversationId,
                              clearTypingIndicators: true,
                            ),
                          );
                          context.showInfoNotification(
                            'Typing indicator set to Default for ${widget.contactName}',
                          );
                        },
                      ),
                      _buildPrivacyOptionTile(
                        context: context,
                        title: 'Always On',
                        subtitle: 'Show typing indicator for this person only',
                        isSelected: typingIndicatorsEnabled == true,
                        onTap: () {
                          _chatBloc.add(
                            UpdateChatPrivacyEvent(
                              conversationId: widget.conversationId,
                              typingIndicatorsEnabled: true,
                            ),
                          );
                          context.showInfoNotification(
                            'Typing indicator enabled for ${widget.contactName}',
                          );
                        },
                      ),
                      _buildPrivacyOptionTile(
                        context: context,
                        title: 'Off',
                        subtitle:
                            'Turn off typing indicator for this person only',
                        isSelected: typingIndicatorsEnabled == false,
                        onTap: () {
                          _chatBloc.add(
                            UpdateChatPrivacyEvent(
                              conversationId: widget.conversationId,
                              typingIndicatorsEnabled: false,
                            ),
                          );
                          context.showInfoNotification(
                            'Typing indicator disabled for ${widget.contactName}',
                          );
                        },
                      ),
                      CommonSpaces.h16,
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPrivacyOptionTile({
    required BuildContext context,
    required String title,
    required String subtitle,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final isDark = context.colors.isDark;
    const primaryColor = Color(0xFF00873C);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isSelected
            ? (isDark
                  ? const Color(0xFF00873C).withValues(alpha: 0.15)
                  : const Color(0xFFE8F5E9))
            : (isDark ? context.colors.cardBackground : Colors.white),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSelected
              ? primaryColor
              : context.colors.border.withValues(alpha: 0.3),
          width: isSelected ? 1.5 : 1.0,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        title: Text(
          title,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
            color: isSelected ? primaryColor : context.colors.textPrimary,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: TextStyle(
            fontSize: 12,
            color: isSelected
                ? (isDark ? Colors.white70 : const Color(0xFF027A48))
                : (isDark ? Colors.white54 : const Color(0xFF6B7280)),
          ),
        ),
        trailing: isSelected
            ? Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: primaryColor,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: 15,
                  color: isDark ? Colors.black : Colors.white,
                ),
              )
            : null,
        onTap: onTap,
      ),
    );
  }

  void _showClearChatBottomSheet(BuildContext context) {
    final isDark = context.colors.isDark;
    final canClearForEveryone =
        getIt.isRegistered<StorageService>() &&
        getIt<StorageService>().isVipOrBusinessPlan();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return Material(
          color: sheetCtx.colors.scaffoldBackground,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        color: sheetCtx.colors.textHint.withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEE4E2),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.cleaning_services_rounded,
                          color: Color(0xFFD92D20),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          'Clear Chat',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: sheetCtx.colors.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Are you sure you want to clear messages in this chat? Choose whether to clear for yourself or for both participants.',
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.45,
                      color: isDark ? Colors.white70 : const Color(0xFF4B5563),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Button 1: Clear for me
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () {
                        if (getIt.isRegistered<StorageService>() &&
                            !getIt<StorageService>().isPaidPlan()) {
                          Navigator.pop(sheetCtx);
                          UpgradePlanBottomSheet.show(
                            context,
                            featureName: 'Clear Chat',
                            description:
                                'Upgrade your plan to clear chat history. Free plan users cannot clear chat messages.',
                          );
                          return;
                        }
                        Navigator.pop(sheetCtx);
                        _chatBloc.add(
                          ClearChatEvent(
                            conversationId: widget.conversationId,
                            clearType: 'me',
                          ),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 16,
                        ),
                        alignment: Alignment.centerLeft,
                        side: BorderSide(
                          color: const Color(0xFFD92D20).withValues(alpha: 0.4),
                          width: 1.2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        backgroundColor: isDark
                            ? const Color(0xFFD92D20).withValues(alpha: 0.08)
                            : const Color(0xFFFEF3F2),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.person_outline_rounded,
                            color: Color(0xFFD92D20),
                            size: 24,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Clear for me',
                                  style: TextStyle(
                                    color: Color(0xFFD92D20),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Messages will be cleared for you only',
                                  style: TextStyle(
                                    color: isDark
                                        ? Colors.white60
                                        : const Color(0xFF6B7280),
                                    fontSize: 12,
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Button 2: Clear for everyone (shows UpgradePlanBottomSheet for Free users)
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        if (!canClearForEveryone) {
                          Navigator.pop(sheetCtx);
                          UpgradePlanBottomSheet.show(
                            context,
                            featureName: 'Clear for Everyone',
                            description:
                                'Clearing chat for both participants is only available on Business and VIP plans. Upgrade your plan to unlock this feature.',
                          );
                          return;
                        }
                        Navigator.pop(sheetCtx);
                        _chatBloc.add(
                          ClearChatEvent(
                            conversationId: widget.conversationId,
                            clearType: 'everyone',
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 16,
                        ),
                        alignment: Alignment.centerLeft,
                        backgroundColor: const Color(0xFFD92D20),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.groups_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Clear for everyone',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Permanently clears messages for all participants',
                                  style: TextStyle(
                                    color: Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.normal,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Cancel Button
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: () => Navigator.pop(sheetCtx),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        'Cancel',
                        style: TextStyle(
                          color: sheetCtx.colors.textSecondary,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showDeleteConfirmationDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: context.colors.scaffoldBackground,
        title: Text('Delete Chat?', style: context.titleMedium),
        content: Text(
          'Are you sure you want to delete this chat? This action cannot be undone.',
          style: context.bodyMedium,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text(
              'Cancel',
              style: TextStyle(color: context.colors.textSecondary),
            ),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(dialogCtx);
              await _handleDeleteChat(context);
            },
            child: const Text(
              'Delete',
              style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handleDeleteChat(BuildContext context) async {
    final convId = widget.conversationId;
    if (convId.isEmpty) return;

    setState(() {
      _isDeleting = true;
    });

    bool isSuccess = false;
    String? errorMsg;

    try {
      final result = await getIt<DashboardRepository>().deleteChat(convId);
      result.when(
        success: (_) {
          isSuccess = true;
        },
        failure: (msg, code) {
          if (code == 404) {
            isSuccess = true;
          } else {
            errorMsg = msg;
          }
        },
      );
    } catch (e) {
      debugPrint('Error deleting chat: $e');
      isSuccess = false;
      errorMsg = e.toString();
    }

    if (isSuccess) {
      await ChatMessageCacheHelper.clearConversation(convId);
      getIt<StorageService>().saveConversationClearedAt(
        convId,
        DateTime.now().toUtc().toIso8601String(),
      );

      if (getIt.isRegistered<ChatsBloc>()) {
        getIt<ChatsBloc>().add(RemoveChat(conversationId: convId));
        getIt<ChatsBloc>().add(const FetchChats());
      }

      try {
        _chatBloc.add(const CloseChatEvent());
      } catch (_) {}

      if (mounted) {
        context.showSuccessNotification('Chat deleted');

        // Navigate directly to home screen!
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } else {
      if (mounted) {
        setState(() {
          _isDeleting = false;
        });
        context.showErrorNotification(errorMsg ?? 'Failed to delete chat');
      }
    }
  }

  void _showDisappearingMessagesBottomSheet(
    BuildContext context,
    int? currentTimer,
  ) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        return Material(
          color: context.colors.scaffoldBackground,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                      color: context.colors.textHint.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      color: context.colors.primary,
                      size: 24,
                    ),
                    CommonSpaces.w12,
                    Text(
                      'Disappearing messages',
                      style: context.titleLarge.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                CommonSpaces.h16,
                Text(
                  'For more privacy and storage, all new messages will disappear from this chat for everyone after the selected duration.',
                  style: context.bodyMedium.copyWith(
                    color: context.colors.textSecondary,
                  ),
                ),
                CommonSpaces.h24,
                _buildDisappearingOption(context, 'Off', 0, currentTimer),
                _buildDisappearingOption(
                  context,
                  '24 hours',
                  86400,
                  currentTimer,
                ),
                _buildDisappearingOption(
                  context,
                  '7 days',
                  604800,
                  currentTimer,
                ),
                _buildDisappearingOption(
                  context,
                  '30 days',
                  2592000,
                  currentTimer,
                ),
                _buildCustomDailyTimeOption(context, currentTimer),
                CommonSpaces.h20,
              ],
            ),
          ),
        );
      },
    );
  }

  int _encodeDailyCutoffTime(int hour, int minute) {
    return -((hour * 3600 + minute * 60) + 1);
  }

  TimeOfDay? _decodeDailyCutoffTime(int? encoded) {
    if (encoded == null || encoded >= 0) return null;
    final totalSeconds = (-encoded) - 1;
    final hour = totalSeconds ~/ 3600;
    final minute = (totalSeconds % 3600) ~/ 60;
    return TimeOfDay(hour: hour, minute: minute);
  }

  String _formatDailyCutoffText(int hour, int minute) {
    final period = hour >= 12 ? 'PM' : 'AM';
    final displayHour = hour % 12 == 0 ? 12 : hour % 12;
    final displayMinute = minute == 0
        ? ''
        : ':${minute.toString().padLeft(2, '0')}';
    return 'Daily at $displayHour$displayMinute $period';
  }

  String _getDisappearingText(int? seconds) {
    if (seconds == null || seconds == 0) return 'Off';
    if (seconds < 0) {
      final tod = _decodeDailyCutoffTime(seconds);
      if (tod != null) {
        return _formatDailyCutoffText(tod.hour, tod.minute);
      }
      return 'Custom daily';
    }
    if (seconds == 1800) return '30 minutes';
    if (seconds == 86400) return '24 hours';
    if (seconds == 604800) return '7 days';
    if (seconds == 2592000) return '30 days';
    if (seconds == 7776000) return '90 days';
    if (seconds < 60) return '$seconds seconds';
    if (seconds < 3600) {
      return '${(seconds / 60).round()} minutes';
    } else if (seconds <= 86400) {
      return '${(seconds / 3600).round()} hours';
    } else {
      return '${(seconds / 86400).round()} days';
    }
  }

  Widget _buildCustomDailyTimeOption(BuildContext context, int? currentTimer) {
    final bool isCustom = currentTimer != null && currentTimer < 0;
    final customText = isCustom ? _getDisappearingText(currentTimer) : null;
    final presets = [
      {'label': '2 AM', 'h': 2, 'm': 0},
      {'label': '7 AM', 'h': 7, 'm': 0},
      {'label': '1 PM', 'h': 13, 'm': 0},
      {'label': '2 PM', 'h': 14, 'm': 0},
      {'label': '5 PM', 'h': 17, 'm': 0},
      {'label': '11 PM', 'h': 23, 'm': 0},
    ];

    void applyCustomTime(int encoded) {
      Navigator.pop(context);
      _chatBloc.add(SetDisappearingTimerEvent(seconds: encoded));
      context.showInfoNotification(
        'Disappearing messages set to ${_getDisappearingText(encoded)}',
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: isCustom
            ? context.colors.primary.withValues(alpha: 0.08)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        border: isCustom
            ? Border.all(color: context.colors.primary.withValues(alpha: 0.3))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.schedule,
              color: isCustom
                  ? context.colors.primary
                  : context.colors.textSecondary,
            ),
            title: Text(
              isCustom ? 'Custom ($customText)' : 'Custom daily time',
              style: context.bodyLarge.copyWith(
                fontWeight: isCustom ? FontWeight.bold : FontWeight.normal,
                color: isCustom ? context.colors.primary : null,
              ),
            ),
            subtitle: Text(
              'Clears last 24h chats daily at selected time',
              style: context.bodySmall.copyWith(
                fontSize: 11,
                color: context.colors.textSecondary,
              ),
            ),
            trailing: isCustom
                ? Icon(Icons.check_rounded, color: context.colors.primary)
                : const Icon(Icons.keyboard_arrow_down_rounded),
            onTap: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: isCustom
                    ? (_decodeDailyCutoffTime(currentTimer) ??
                          const TimeOfDay(hour: 14, minute: 0))
                    : const TimeOfDay(hour: 14, minute: 0),
              );
              if (picked != null) {
                final encoded = _encodeDailyCutoffTime(
                  picked.hour,
                  picked.minute,
                );
                applyCustomTime(encoded);
              }
            },
          ),
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 4, bottom: 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ...presets.map((p) {
                  final encoded = _encodeDailyCutoffTime(
                    p['h'] as int,
                    p['m'] as int,
                  );
                  final isSelected = currentTimer == encoded;
                  return InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => applyCustomTime(encoded),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? context.colors.primary
                            : context.colors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isSelected
                              ? context.colors.primary
                              : context.colors.primary.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Text(
                        p['label'] as String,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isSelected
                              ? Colors.white
                              : context.colors.primary,
                        ),
                      ),
                    ),
                  );
                }),
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: isCustom
                          ? (_decodeDailyCutoffTime(currentTimer) ??
                                const TimeOfDay(hour: 14, minute: 0))
                          : const TimeOfDay(hour: 14, minute: 0),
                    );
                    if (picked != null) {
                      final encoded = _encodeDailyCutoffTime(
                        picked.hour,
                        picked.minute,
                      );
                      applyCustomTime(encoded);
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: context.colors.primary.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: context.colors.primary.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.more_time,
                          size: 12,
                          color: context.colors.primary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Pick Time',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: context.colors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDisappearingOption(
    BuildContext context,
    String label,
    int? seconds,
    int? currentTimer,
  ) {
    final bool isSelected =
        (currentTimer == seconds) || (currentTimer == null && seconds == 0);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: context.bodyLarge),
      trailing: isSelected
          ? Icon(Icons.check_rounded, color: context.colors.primary)
          : const Icon(Icons.chevron_right_rounded),
      onTap: () {
        int? finalSeconds = seconds == 0 ? null : seconds;
        Navigator.pop(context);
        _chatBloc.add(SetDisappearingTimerEvent(seconds: finalSeconds));
        context.showInfoNotification('Disappearing messages set to $label');
      },
    );
  }

  String _getMediaTypeFromMsg(MessageModel msg) {
    switch (msg.mediaType) {
      case 'image':
        return 'CHAT_IMAGE';
      case 'video':
        return 'CHAT_VIDEO';
      case 'audio':
      case 'voice_note':
        return 'VOICE_NOTE';
      default:
        return 'DOCUMENT';
    }
  }

  String _getMimeTypeFromMsg(MessageModel msg) {
    if (msg.attachmentName != null) {
      return _getMimeType(msg.attachmentName!, msg.mediaType ?? 'file');
    }
    switch (msg.mediaType) {
      case 'image':
        return 'image/jpeg';
      case 'video':
        return 'video/mp4';
      case 'audio':
      case 'voice_note':
        return 'audio/mpeg';
      default:
        return 'application/octet-stream';
    }
  }

  void _showBackgroundColorBottomSheet(BuildContext context) {
    // Fire LoadThemesEvent to populate themes from server
    _chatBloc.add(const LoadThemesEvent());

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetCtx) => BlocProvider.value(
        value: _chatBloc,
        child: ChatThemeBottomSheet(
          conversationId: widget.conversationId,
          isGroup: widget.isGroup,
        ),
      ),
    );
  }
}

class _TypingDot extends StatefulWidget {
  final int index;
  const _TypingDot({required this.index});

  @override
  State<_TypingDot> createState() => _TypingDotState();
}

class _TypingDotState extends State<_TypingDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..repeat(reverse: true);

    _animation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Interval(
          widget.index * 0.2,
          0.6 + widget.index * 0.2,
          curve: Curves.easeInOut,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(0, -4 * _animation.value),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 2),
            height: 6,
            width: 6,
            decoration: BoxDecoration(
              color: context.colors.primary.withValues(
                alpha: 0.4 + (0.6 * _animation.value),
              ),
              shape: BoxShape.circle,
            ),
          ),
        );
      },
    );
  }
}

class _AttachmentGridItem {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  _AttachmentGridItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });
}

class _VideoPreviewThumbnail extends StatefulWidget {
  final String path;
  const _VideoPreviewThumbnail({required this.path});

  @override
  State<_VideoPreviewThumbnail> createState() => _VideoPreviewThumbnailState();
}

class _VideoPreviewThumbnailState extends State<_VideoPreviewThumbnail> {
  late VideoPlayerController _controller;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _controller = kIsWeb
        ? VideoPlayerController.networkUrl(Uri.parse(widget.path))
        : VideoPlayerController.file(File(widget.path));

    _controller.initialize().then((_) {
      if (mounted) setState(() => _isInitialized = true);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return const Center(
        child: Icon(Icons.play_circle_outline, color: Colors.grey),
      );
    }
    return VideoPlayer(_controller);
  }
}

class _GroupedChatItem {
  final MessageModel primaryMessage;
  final List<MessageModel>? groupedImages;

  _GroupedChatItem({required this.primaryMessage, this.groupedImages});
}
