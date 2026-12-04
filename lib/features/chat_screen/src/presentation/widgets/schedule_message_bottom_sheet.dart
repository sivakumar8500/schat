import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:collection/collection.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:schat/core/security/secure_attachment_service.dart';
import 'package:schat/core/storage/storage_service.dart';
import 'package:schat/injection.dart';
import 'package:schat/utils/common_endpoints.dart';
import 'package:schat/utils/common_notifications.dart';
import 'package:schat/features/chat_screen/src/domain/models/scheduled_message_model.dart';
import 'package:schat/features/chat_screen/src/domain/repositories/chat_repository.dart';
import 'package:schat/features/dashboard_screen/src/presentation/bloc/chats_bloc.dart';
import 'package:schat/features/dashboard_screen/src/presentation/bloc/chats_state.dart';
import 'package:schat/utils/common_colors.dart';
import 'package:schat/utils/common_fonts.dart';
import 'package:schat/utils/common_fontstyles.dart';
import 'package:schat/utils/common_icons.dart';
import 'package:schat/utils/common_spaces.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:schat/features/chat_screen/src/presentation/widgets/in_app_viewer.dart';
import 'package:schat/common/widgets/upgrade_plan_bottom_sheet.dart';

enum ScheduledMessageType { text, image, video, document, audio }

class ScheduleMessageBottomSheet extends StatefulWidget {
  final String contactName;
  final String? conversationId;
  final String? recipientId;
  final Function(
    DateTime scheduledDateTime,
    String text,
    File? attachment,
    ScheduledMessageType type,
  )? onSchedule;

  const ScheduleMessageBottomSheet({
    super.key,
    required this.contactName,
    this.conversationId,
    this.recipientId,
    this.onSchedule,
  });

  @override
  State<ScheduleMessageBottomSheet> createState() =>
      _ScheduleMessageBottomSheetState();
}

class _ScheduleMessageBottomSheetState extends State<ScheduleMessageBottomSheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _messageController = TextEditingController();

  ScheduledMessageType _selectedType = ScheduledMessageType.text;
  File? _attachedFile;
  String? _attachedFileName;
  int? _attachedFileSize;

  late DateTime _selectedDate;
  int _selectedHour = 12;
  int _selectedMinute = 0;
  int _selectedSecond = 0;
  bool _isPm = true;

  String? _errorMessage;
  bool _isSubmitting = false;
  double _uploadProgress = 0.0;
  String _uploadStatusText = '';
  int _uploadPercentage = 0;
  CancelToken? _uploadCancelToken;
  bool _isUploadCancelled = false;

  void _cancelUpload() {
    if (_isSubmitting) {
      _isUploadCancelled = true;
      try {
        _uploadCancelToken?.cancel('Upload cancelled by user');
      } catch (_) {}
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _uploadProgress = 0.0;
          _uploadPercentage = 0;
          _uploadStatusText = '';
          _errorMessage = null;
        });
        context.showErrorNotification('Upload cancelled');
      }
    }
  }

  // Tab 2: Scheduled Messages List State
  List<ScheduledMessageModel> _scheduledMessages = [];
  bool _isLoadingList = false;
  String? _listErrorMessage;
  ScheduledMessageModel? _editingMessage;
  static final Map<String, String> _scheduledLocalPathCache = {};

  bool get _isGroup {
    if (getIt.isRegistered<ChatsBloc>()) {
      final chatsState = getIt<ChatsBloc>().state;
      if (chatsState is ChatsLoaded && widget.conversationId != null) {
        final chat = chatsState.chats.firstWhereOrNull((c) => c.id == widget.conversationId);
        if (chat != null) return chat.isGroup;
      }
    }
    return false;
  }

  String get _effectiveRecipientId {
    if (widget.recipientId != null && widget.recipientId!.trim().isNotEmpty) {
      return widget.recipientId!.trim();
    }
    if (getIt.isRegistered<ChatsBloc>()) {
      final chatsState = getIt<ChatsBloc>().state;
      if (chatsState is ChatsLoaded && widget.conversationId != null) {
        final chat = chatsState.chats.firstWhereOrNull((c) => c.id == widget.conversationId);
        if (chat != null && !chat.isGroup && chat.recipient.id.isNotEmpty) {
          return chat.recipient.id;
        }
      }
    }
    return '';
  }

  String? _resolveMediaId(String? key, String? fileName) {
    final fromCache = SecureAttachmentService.findMediaId(key) ?? SecureAttachmentService.findMediaId(fileName);
    if (fromCache != null && fromCache.isNotEmpty) return fromCache;
    if (key != null && key.isNotEmpty) {
      final clean = key.split('?').first.split('/').last;
      final nameWithoutExt = clean.contains('.') ? clean.substring(0, clean.lastIndexOf('.')) : clean;
      final uuidRegex = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
      if (uuidRegex.hasMatch(nameWithoutExt)) {
        return nameWithoutExt;
      }
    }
    return null;
  }

  String? _findLocalFileForScheduledMessage(ScheduledMessageModel msg) {
    if (kIsWeb) return null;

    // 1. Direct check if msg has localPath or filePath in rawContent
    final direct = (msg.rawContent['localPath'] ??
            msg.rawContent['local_path'] ??
            msg.rawContent['filePath'] ??
            msg.rawContent['file_path'])
        ?.toString();
    if (direct != null && direct.isNotEmpty && File(direct).existsSync()) {
      if (msg.fileKey != null) _scheduledLocalPathCache[msg.fileKey!] = direct;
      if (msg.fileName != null) _scheduledLocalPathCache[msg.fileName!] = direct;
      return direct;
    }

    // 2. Direct check if msg.fileKey is a local path
    if (msg.fileKey != null && msg.fileKey!.isNotEmpty) {
      final clean = msg.fileKey!.replaceAll('file://', '').trim();
      if ((clean.startsWith('/') || clean.contains(':\\')) && File(clean).existsSync()) {
        _scheduledLocalPathCache[msg.fileKey!] = clean;
        return clean;
      }
    }

    // 3. Cache lookup
    if (msg.fileKey != null && _scheduledLocalPathCache.containsKey(msg.fileKey)) {
      final p = _scheduledLocalPathCache[msg.fileKey]!;
      if (File(p).existsSync()) return p;
    }
    if (msg.fileName != null && _scheduledLocalPathCache.containsKey(msg.fileName)) {
      final p = _scheduledLocalPathCache[msg.fileName]!;
      if (File(p).existsSync()) return p;
    }
    final keyLast = msg.fileKey?.split('/').last;
    if (keyLast != null && _scheduledLocalPathCache.containsKey(keyLast)) {
      final p = _scheduledLocalPathCache[keyLast]!;
      if (File(p).existsSync()) return p;
    }

    // 4. Storage probe via SecureAttachmentService
    final recovered = SecureAttachmentService.findLocalFile(
      pathOrKey: msg.fileKey,
      fileName: msg.fileName,
    );
    if (recovered != null && File(recovered).existsSync()) {
      if (msg.fileKey != null) _scheduledLocalPathCache[msg.fileKey!] = recovered;
      if (msg.fileName != null) _scheduledLocalPathCache[msg.fileName!] = recovered;
      return recovered;
    }

    return null;
  }

  String _detectTypeFromFileName(String name, String fallback) {
    final nameBeforeCaption = name.contains(' · ') ? name.split(' · ').first.trim() : name;
    final clean = nameBeforeCaption.toLowerCase().replaceAll('.enc', '');
    final ext = clean.contains('.') ? clean.split('.').last.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '') : '';
    if (['txt', 'text', 'json', 'csv', 'xml', 'md', 'log'].contains(ext)) return 'text';
    if (['png', 'jpg', 'jpeg', 'gif', 'webp', 'heic', 'bmp', 'svg'].contains(ext)) return 'image';
    if (['mp4', 'mov', 'webm', 'mkv', 'avi', '3gp'].contains(ext)) return 'video';
    if (['mp3', 'm4a', 'wav', 'aac', 'ogg', 'opus', 'flac', 'caf', 'amr', 'wma'].contains(ext)) return 'audio';
    if (ext == 'pdf') return 'pdf';
    if (ext == 'doc' || ext == 'docx') return 'word';
    if (ext == 'xls' || ext == 'xlsx') return 'excel';
    if (['ppt', 'pptx'].contains(ext)) return 'file';
    return fallback;
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });

    _initDateTime(DateTime.now().add(const Duration(hours: 1)));
    _fetchScheduledMessages();
  }

  void _initDateTime(DateTime dt) {
    _selectedDate = DateTime(dt.year, dt.month, dt.day);
    int hour24 = dt.hour;
    _isPm = hour24 >= 12;
    _selectedHour = hour24 % 12 == 0 ? 12 : hour24 % 12;
    _selectedMinute = dt.minute;
    _selectedSecond = dt.second;
  }

  @override
  void dispose() {
    try {
      _uploadCancelToken?.cancel('Disposed');
    } catch (_) {}
    _tabController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _fetchScheduledMessages() async {
    if (!mounted) return;
    setState(() {
      _isLoadingList = true;
      _listErrorMessage = null;
    });

    try {
      if (getIt.isRegistered<ChatRepository>()) {
        final repo = getIt<ChatRepository>();
        final list = await repo.getScheduledMessages(
          conversationId: widget.conversationId,
        );
        if (mounted) {
          setState(() {
            _scheduledMessages = list;
            _isLoadingList = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _isLoadingList = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _listErrorMessage = 'Could not load scheduled messages';
          _isLoadingList = false;
        });
      }
    }
  }

  DateTime get _computedDateTime {
    int hour24 = _selectedHour % 12;
    if (_isPm) {
      hour24 += 12;
    }
    return DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      hour24,
      _selectedMinute,
      _selectedSecond,
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(now) ? now : _selectedDate,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: ColorScheme.dark(
              primary: context.colors.primary,
              onPrimary: context.colors.textLight,
              surface: context.colors.cardBackground,
              onSurface: context.colors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _selectedDate = picked;
        _errorMessage = null;
      });
    }
  }

  bool _isPickingFile = false;

  Future<void> _pickAttachment() async {
    if (_isPickingFile) return;
    _isPickingFile = true;
    try {
      const maxVideoBytes = 1024 * 1024 * 1024; // Strictly < 1 GB
      const maxFileBytes = 100 * 1024 * 1024; // Strictly < 100 MB
      const validVideoExts = ['mp4', 'mov', 'webm', 'mkv', 'avi', '3gp', 'flv'];
      const validAudioExts = ['mp3', 'm4a', 'wav', 'aac', 'ogg', 'opus', 'flac', 'caf', 'amr', 'wma'];
      const validImageExts = ['png', 'jpg', 'jpeg', 'gif', 'webp', 'heic', 'bmp', 'svg'];

      if (_selectedType == ScheduledMessageType.image) {
        final picker = ImagePicker();
        final picked = await picker.pickImage(source: ImageSource.gallery);
        if (picked != null) {
          final f = File(picked.path);
          final size = await f.length();
          final ext = picked.name.contains('.') ? picked.name.split('.').last.toLowerCase().replaceAll('.enc', '') : '';
          if (!validImageExts.contains(ext)) {
            setState(() {
              _errorMessage = 'Format not allowed. Only image formats (JPG, PNG, WEBP, GIF) are supported.';
            });
            return;
          }
          if (size >= maxFileBytes) {
            setState(() {
              _errorMessage = 'Image size must be less than 100 MB.';
            });
            return;
          }
          setState(() {
            _attachedFile = f;
            _attachedFileName = picked.name;
            _attachedFileSize = size;
            _errorMessage = null;
          });
        }
      } else if (_selectedType == ScheduledMessageType.video) {
        final picker = ImagePicker();
        final picked = await picker.pickVideo(source: ImageSource.gallery);
        if (picked != null) {
          final f = File(picked.path);
          final size = await f.length();
          final ext = picked.name.contains('.') ? picked.name.split('.').last.toLowerCase().replaceAll('.enc', '') : '';
          if (!validVideoExts.contains(ext)) {
            setState(() {
              _errorMessage = 'Format not allowed. Only video formats (MP4, MOV, WEBM, MKV, AVI, 3GP) are supported.';
            });
            return;
          }
          if (size >= maxVideoBytes) {
            setState(() {
              _errorMessage = 'Video file size must be less than 1 GB.';
            });
            return;
          }
          setState(() {
            _attachedFile = f;
            _attachedFileName = picked.name;
            _attachedFileSize = size;
            _errorMessage = null;
          });
        }
      } else if (_selectedType == ScheduledMessageType.audio) {
        FilePickerResult? result;
        try {
          result = await FilePicker.pickFiles(
            type: FileType.custom,
            allowedExtensions: validAudioExts,
          );
        } catch (_) {
          result = await FilePicker.pickFiles(type: FileType.audio);
        }
        final audioRes = result;
        if (audioRes != null && audioRes.files.isNotEmpty && audioRes.files.single.path != null) {
          final f = File(audioRes.files.single.path!);
          final size = audioRes.files.single.size > 0 ? audioRes.files.single.size : await f.length();
          final pickedName = audioRes.files.single.name;
          final ext = pickedName.contains('.') ? pickedName.split('.').last.toLowerCase().replaceAll('.enc', '') : '';

          if (!validAudioExts.contains(ext)) {
            setState(() {
              _errorMessage = 'Format not allowed. Only audio formats (MP3, M4A, WAV, AAC, OGG, OPUS, FLAC) are supported.';
            });
            return;
          }

          if (size >= maxFileBytes) {
            setState(() {
              _errorMessage = 'Audio file size must be less than 100 MB.';
            });
            return;
          }

          setState(() {
            _selectedType = ScheduledMessageType.audio;
            _attachedFile = f;
            _attachedFileName = pickedName;
            _attachedFileSize = size;
            _errorMessage = null;
          });
        }
      } else if (_selectedType == ScheduledMessageType.document) {
        FilePickerResult? result;
        try {
          result = await FilePicker.pickFiles(type: FileType.any);
        } catch (_) {}
        final docRes = result;
        if (docRes != null && docRes.files.isNotEmpty && docRes.files.single.path != null) {
          final f = File(docRes.files.single.path!);
          final size = docRes.files.single.size > 0 ? docRes.files.single.size : await f.length();
          final pickedName = docRes.files.single.name;

          if (size >= maxFileBytes) {
            setState(() {
              _errorMessage = 'File size must be less than 100 MB.';
            });
            return;
          }

          setState(() {
            _selectedType = ScheduledMessageType.document;
            _attachedFile = f;
            _attachedFileName = pickedName;
            _attachedFileSize = size;
            _errorMessage = null;
          });
        }
      }
    } catch (e) {
      if (!e.toString().contains('multiple_request')) {
        setState(() {
          _errorMessage = 'Failed to pick attachment: $e';
        });
      }
    } finally {
      _isPickingFile = false;
    }
  }

  void _startEditing(ScheduledMessageModel message) {
    if (getIt.isRegistered<StorageService>() &&
        !getIt<StorageService>().isPaidPlan()) {
      UpgradePlanBottomSheet.show(
        context,
        featureName: 'Edit Scheduled Messages',
        description:
            'Editing scheduled messages is only available on Business and VIP plans. Upgrade your plan to unlock this feature.',
      );
      return;
    }
    final localPath = _findLocalFileForScheduledMessage(message);
    setState(() {
      _editingMessage = message;
      _messageController.text = message.text;
      _attachedFile = (localPath != null && File(localPath).existsSync()) ? File(localPath) : null;
      _attachedFileName = message.fileName;
      _attachedFileSize = message.fileSize > 0 ? message.fileSize : null;

      if (message.isImage) {
        _selectedType = ScheduledMessageType.image;
      } else if (message.isVideo) {
        _selectedType = ScheduledMessageType.video;
      } else if (message.isDocument) {
        _selectedType = ScheduledMessageType.document;
      } else if (message.isAudio) {
        _selectedType = ScheduledMessageType.audio;
      } else {
        _selectedType = ScheduledMessageType.text;
      }

      _initDateTime(message.scheduledAt);
      _errorMessage = null;
    });

    _tabController.animateTo(0);
  }

  void _cancelEditing() {
    setState(() {
      _editingMessage = null;
      _messageController.clear();
      _attachedFile = null;
      _attachedFileName = null;
      _attachedFileSize = null;
      _selectedType = ScheduledMessageType.text;
      _initDateTime(DateTime.now().add(const Duration(hours: 1)));
      _errorMessage = null;
      _uploadProgress = 0.0;
      _uploadStatusText = '';
      _uploadPercentage = 0;
    });
  }

  Future<void> _validateAndSubmit() async {
    setState(() {
      _errorMessage = null;
    });

    final text = _messageController.text.trim();
    if (text.isEmpty && _attachedFile == null && (_attachedFileName == null || _attachedFileName!.isEmpty)) {
      setState(() {
        _errorMessage = 'Please enter a message or attach a file.';
      });
      return;
    }

    final scheduled = _computedDateTime;
    final now = DateTime.now();
    if (!scheduled.isAfter(now)) {
      setState(() {
        _errorMessage = 'Scheduled date & time must be in the future.';
      });
      return;
    }

    // If editing existing scheduled message
    if (_editingMessage != null) {
      _uploadCancelToken = CancelToken();
      _isUploadCancelled = false;
      setState(() {
        _isSubmitting = true;
        _uploadProgress = 0.0;
        _uploadPercentage = 0;
        _uploadStatusText = 'Updating scheduled message...';
      });

      try {
        if (getIt.isRegistered<ChatRepository>()) {
          final repo = getIt<ChatRepository>();
          final rawFileName = _attachedFile?.path ?? _attachedFileName ?? _editingMessage?.fileName ?? '';
          final activeExt = rawFileName.split('.').last.toLowerCase().replaceAll('.enc', '');
          String typeStr = 'text';
          if (['png', 'jpg', 'jpeg', 'gif', 'webp', 'heic', 'bmp', 'svg'].contains(activeExt)) {
            typeStr = 'image';
          } else if (['mp4', 'mov', 'webm', 'mkv', 'avi', '3gp', 'flv'].contains(activeExt)) {
            typeStr = 'video';
          } else if (['mp3', 'wav', 'm4a', 'aac', 'ogg', 'opus', 'flac', 'caf', 'amr', 'wma'].contains(activeExt)) {
            typeStr = 'audio';
          } else if (activeExt.isNotEmpty) {
            typeStr = 'document';
          } else {
            if (_selectedType == ScheduledMessageType.image) typeStr = 'image';
            if (_selectedType == ScheduledMessageType.video) typeStr = 'video';
            if (_selectedType == ScheduledMessageType.document) typeStr = 'document';
            if (_selectedType == ScheduledMessageType.audio) typeStr = 'audio';
          }

          String? fileKey = _editingMessage!.fileKey;
          String? fileName = _attachedFileName ?? _editingMessage!.fileName;
          int fileSize = _attachedFileSize ?? _editingMessage!.fileSize;
          String? mimeType = _editingMessage!.mimeType;

          if (_attachedFile != null) {
            final fLen = await _attachedFile!.length();
            final maxLimit = _selectedType == ScheduledMessageType.video ? 1024 * 1024 * 1024 : 100 * 1024 * 1024;
            if (fLen >= maxLimit) {
              setState(() {
                _errorMessage = _selectedType == ScheduledMessageType.video
                    ? 'Video file size must be less than 1 GB.'
                    : 'File size must be less than 100 MB.';
                _isSubmitting = false;
              });
              return;
            }
            fileName = _attachedFile!.path.split('/').last;
            fileSize = await _attachedFile!.length();
            mimeType = _getMimeType(_attachedFile!.path, typeStr);

            final bool isEnc = fileName.toLowerCase().endsWith('.enc') ||
                _attachedFile!.path.toLowerCase().endsWith('.enc') ||
                (!kIsWeb && SecureAttachmentService.isFileEncryptedSync(_attachedFile!.path));

            if (isEnc) {
              try {
                final normal = await getIt<SecureAttachmentService>().prepareNormalFileForUpload(
                  filePath: _attachedFile!.path,
                  fileName: fileName,
                  explicitMediaType: typeStr,
                );
                fileName = normal.fileName;
                fileSize = normal.fileSizeBytes;
                mimeType = normal.mimeType;
                _attachedFile = File(normal.filePath);
              } catch (_) {}
            }

            setState(() {
              _uploadProgress = 0.05;
              _uploadPercentage = 5;
              _uploadStatusText = 'Preparing $typeStr upload... 5%';
            });

            fileKey = await repo.uploadMedia(
              conversationId: widget.conversationId ?? _editingMessage!.conversationId,
              recipientId: _effectiveRecipientId,
              filePath: _attachedFile!.path,
              fileName: fileName ?? 'file',
              mediaType: _getMediaType(typeStr),
              mimeType: mimeType ?? _getMimeType(_attachedFile!.path, typeStr),
              fileSizeBytes: fileSize,
              allowView: true,
              allowDownload: false,
              allowShare: false,
              cancelToken: _uploadCancelToken,
              onProgress: (p) {
                if (_isUploadCancelled) return;
                if (mounted) {
                  setState(() {
                    _uploadProgress = p;
                    _uploadPercentage = (p * 100).clamp(0, 100).toInt();
                    _uploadStatusText = 'Uploading $typeStr... $_uploadPercentage%';
                  });
                }
              },
            );

            if (_isUploadCancelled) return;

            if (mounted) {
              setState(() {
                _uploadProgress = 0.95;
                _uploadPercentage = 95;
                _uploadStatusText = 'Finalizing update... 95%';
              });
            }

            if (_attachedFile != null && _attachedFile!.existsSync()) {
              final localP = _attachedFile!.path;
              if (fileName != null) {
                _scheduledLocalPathCache[fileName] = localP;
                SecureAttachmentService.cacheMediaMapping(key: fileName, localPath: localP);
              }
              if (fileKey != null && fileKey.isNotEmpty) {
                _scheduledLocalPathCache[fileKey] = localP;
                _scheduledLocalPathCache[fileKey.split('/').last] = localP;
                SecureAttachmentService.cacheMediaMapping(key: fileKey, localPath: localP);
                SecureAttachmentService.cacheMediaMapping(key: fileKey.split('/').last, localPath: localP);
              }
              try {
                final p1 = await getIt<SecureAttachmentService>().saveToPersistentStorage(
                  originalPath: localP,
                  fileName: fileName ?? localP.split('/').last,
                );
                if (fileKey != null) {
                  final p2 = await getIt<SecureAttachmentService>().saveToPersistentStorage(
                    originalPath: localP,
                    fileName: fileKey.split('/').last,
                  );
                  _scheduledLocalPathCache[fileKey] = p2;
                }
                if (fileName != null) _scheduledLocalPathCache[fileName] = p1;
              } catch (_) {}
            }
          }

          final mediaId = SecureAttachmentService.findMediaId(fileKey) ??
              SecureAttachmentService.findMediaId(fileName) ??
              _editingMessage!.mediaId;

          final targetRecipient = _effectiveRecipientId;
          final resolvedMediaId = _resolveMediaId(fileKey, fileName) ?? _editingMessage!.mediaId;
          if (resolvedMediaId != null && resolvedMediaId.isNotEmpty && targetRecipient.isNotEmpty) {
            try {
              await repo.shareMedia(
                mediaId: resolvedMediaId,
                granteeId: targetRecipient,
                canView: true,
                canDownload: false,
                canShare: false,
              );
            } catch (_) {}
          }

          try {
            final storage = getIt<StorageService>();
            if (fileKey != null && fileKey.isNotEmpty) {
              await storage.saveSenderMediaPermissions(fileKey, allowView: true, allowDownload: false, allowShare: false);
              await storage.saveSenderMediaPermissions(fileKey.split('?').first, allowView: true, allowDownload: false, allowShare: false);
              await storage.saveSenderMediaPermissions(fileKey.split('?').first.split('/').last, allowView: true, allowDownload: false, allowShare: false);
            }
            if (fileName != null && fileName.isNotEmpty) {
              await storage.saveSenderMediaPermissions(fileName, allowView: true, allowDownload: false, allowShare: false);
            }
            if (mediaId != null && mediaId.isNotEmpty) {
              await storage.saveSenderMediaPermissions(mediaId, allowView: true, allowDownload: false, allowShare: false);
            }
            if (resolvedMediaId != null && resolvedMediaId.isNotEmpty) {
              await storage.saveSenderMediaPermissions(resolvedMediaId, allowView: true, allowDownload: false, allowShare: false);
            }
            if (_attachedFile != null && _attachedFile!.path.isNotEmpty) {
              await storage.saveSenderMediaPermissions(_attachedFile!.path, allowView: true, allowDownload: false, allowShare: false);
            }
          } catch (_) {}

          final updatePayload = <String, dynamic>{
            'messageType': typeStr,
            'message_type': typeStr,
            'content': {
              'text': text,
              'fileName': fileName,
              'file_name': fileName,
              'fileKey': fileKey,
              'file_key': fileKey,
              'fileSize': fileSize,
              'file_size': fileSize,
              'mimeType': mimeType,
              'mime_type': mimeType,
              'mediaId': mediaId,
              'media_id': mediaId,
              'localPath': _attachedFile?.path,
              'local_path': _attachedFile?.path,
            },
            'security': {
              'isLocked': false,
              'accessUsers': [],
              'allowDownload': false,
              'allowShare': false,
              'allowView': true,
            },
            'viewControl': {
              'type': 'normal',
              'maxViews': 1,
              'viewedBy': [],
              'isOpened': false,
              'allowDownload': false,
              'allowShare': false,
              'allowView': true,
            },
            'scheduledAt': scheduled.toUtc().toIso8601String(),
            'scheduled_at': scheduled.toUtc().toIso8601String(),
          };

          await repo.updateScheduledMessage(_editingMessage!.id, updatePayload);
          if (mounted) {
            context.showSuccessNotification('Scheduled message updated');
            _cancelEditing();
            await _fetchScheduledMessages();
            _tabController.animateTo(1);
          }
        }
      } catch (e) {
        if (_isUploadCancelled || e.toString().toLowerCase().contains('cancel')) {
          debugPrint('Upload cancelled by user, suppressing error banner');
        } else if (mounted) {
          setState(() {
            _errorMessage = 'Failed to update scheduled message: $e';
          });
        }
      } finally {
        if (mounted) {
          setState(() {
            _isSubmitting = false;
            _uploadProgress = 0.0;
            _uploadPercentage = 0;
            _uploadStatusText = '';
          });
        }
      }
      return;
    }

    // New schedule submission
    if (widget.onSchedule != null) {
      widget.onSchedule!(scheduled, text, _attachedFile, _selectedType);
      Navigator.pop(context, {
        'scheduledDateTime': scheduled,
        'text': text,
        'attachment': _attachedFile,
        'type': _selectedType,
      });
    } else {
      // Direct API schedule if no callback provided
      if (widget.conversationId != null) {
        _uploadCancelToken = CancelToken();
        _isUploadCancelled = false;
        setState(() {
          _isSubmitting = true;
          _uploadProgress = 0.0;
          _uploadPercentage = 0;
          _uploadStatusText = 'Scheduling message...';
        });
        try {
          if (getIt.isRegistered<ChatRepository>()) {
            final repo = getIt<ChatRepository>();
            final rawFileName = _attachedFile?.path ?? _attachedFileName ?? '';
            final activeExt = rawFileName.split('.').last.toLowerCase().replaceAll('.enc', '');
            String typeStr = 'text';
            if (['png', 'jpg', 'jpeg', 'gif', 'webp', 'heic', 'bmp', 'svg'].contains(activeExt)) {
              typeStr = 'image';
            } else if (['mp4', 'mov', 'webm', 'mkv', 'avi', '3gp', 'flv'].contains(activeExt)) {
              typeStr = 'video';
            } else if (['mp3', 'wav', 'm4a', 'aac', 'ogg', 'opus', 'flac', 'caf', 'amr', 'wma'].contains(activeExt)) {
              typeStr = 'audio';
            } else if (activeExt.isNotEmpty) {
              typeStr = 'document';
            } else {
              if (_selectedType == ScheduledMessageType.image) typeStr = 'image';
              if (_selectedType == ScheduledMessageType.video) typeStr = 'video';
              if (_selectedType == ScheduledMessageType.document) typeStr = 'document';
              if (_selectedType == ScheduledMessageType.audio) typeStr = 'audio';
            }

            String? fileKey;
            String? fileName = _attachedFileName;
            int fileSize = _attachedFileSize ?? 0;
            String? mimeType;

            if (_attachedFile != null) {
              final fLen = await _attachedFile!.length();
              final maxLimit = _selectedType == ScheduledMessageType.video ? 1024 * 1024 * 1024 : 100 * 1024 * 1024;
              if (fLen >= maxLimit) {
                setState(() {
                  _errorMessage = _selectedType == ScheduledMessageType.video
                      ? 'Video file size must be less than 1 GB.'
                      : 'File size must be less than 100 MB.';
                  _isSubmitting = false;
                });
                return;
              }
              fileName = _attachedFile!.path.split('/').last;
              fileSize = await _attachedFile!.length();
              mimeType = _getMimeType(_attachedFile!.path, typeStr);

              final bool isEnc = fileName.toLowerCase().endsWith('.enc') ||
                _attachedFile!.path.toLowerCase().endsWith('.enc') ||
                (!kIsWeb && SecureAttachmentService.isFileEncryptedSync(_attachedFile!.path));

            if (isEnc) {
                try {
                  final normal = await getIt<SecureAttachmentService>().prepareNormalFileForUpload(
                    filePath: _attachedFile!.path,
                    fileName: fileName,
                    explicitMediaType: typeStr,
                  );
                  fileName = normal.fileName;
                  fileSize = normal.fileSizeBytes;
                  mimeType = normal.mimeType;
                  _attachedFile = File(normal.filePath);
                } catch (_) {}
              }

              setState(() {
                _uploadProgress = 0.05;
                _uploadPercentage = 5;
                _uploadStatusText = 'Preparing $typeStr upload... 5%';
              });

              fileKey = await repo.uploadMedia(
                conversationId: widget.conversationId ?? '',
                recipientId: _effectiveRecipientId,
                filePath: _attachedFile!.path,
                fileName: fileName ?? 'file',
                mediaType: _getMediaType(typeStr),
                mimeType: mimeType ?? _getMimeType(_attachedFile!.path, typeStr),
                fileSizeBytes: fileSize,
                allowView: true,
                allowDownload: false,
                allowShare: false,
                cancelToken: _uploadCancelToken,
                onProgress: (p) {
                  if (_isUploadCancelled) return;
                  if (mounted) {
                    setState(() {
                      _uploadProgress = p;
                      _uploadPercentage = (p * 100).clamp(0, 100).toInt();
                      _uploadStatusText = 'Uploading $typeStr... $_uploadPercentage%';
                    });
                  }
                },
              );

              if (_isUploadCancelled) return;

              if (mounted) {
                setState(() {
                  _uploadProgress = 0.95;
                  _uploadPercentage = 95;
                  _uploadStatusText = 'Saving scheduled message... 95%';
                });
              }

              if (_attachedFile != null && _attachedFile!.existsSync()) {
                final localP = _attachedFile!.path;
                if (fileName != null) {
                  _scheduledLocalPathCache[fileName] = localP;
                  SecureAttachmentService.cacheMediaMapping(key: fileName, localPath: localP);
                }
                if (fileKey != null && fileKey.isNotEmpty) {
                  _scheduledLocalPathCache[fileKey] = localP;
                  _scheduledLocalPathCache[fileKey.split('/').last] = localP;
                  SecureAttachmentService.cacheMediaMapping(key: fileKey, localPath: localP);
                  SecureAttachmentService.cacheMediaMapping(key: fileKey.split('/').last, localPath: localP);
                }
                try {
                  final p1 = await getIt<SecureAttachmentService>().saveToPersistentStorage(
                    originalPath: localP,
                    fileName: fileName ?? localP.split('/').last,
                  );
                  if (fileKey != null) {
                    final p2 = await getIt<SecureAttachmentService>().saveToPersistentStorage(
                      originalPath: localP,
                      fileName: fileKey.split('/').last,
                    );
                    _scheduledLocalPathCache[fileKey] = p2;
                  }
                  if (fileName != null) _scheduledLocalPathCache[fileName] = p1;
                } catch (_) {}
              }
            }

            final mediaId = SecureAttachmentService.findMediaId(fileKey) ??
                SecureAttachmentService.findMediaId(fileName);

            final targetRecipient = _effectiveRecipientId;
            final resolvedMediaId = _resolveMediaId(fileKey, fileName);
            if (resolvedMediaId != null && resolvedMediaId.isNotEmpty && targetRecipient.isNotEmpty) {
              try {
                await repo.shareMedia(
                  mediaId: resolvedMediaId,
                  granteeId: targetRecipient,
                  canView: true,
                  canDownload: false,
                  canShare: false,
                );
                debugPrint('ScheduleMessageBottomSheet: Granted view share for $resolvedMediaId to $targetRecipient');
              } catch (e) {
                debugPrint('ScheduleMessageBottomSheet: shareMedia error: $e');
              }
            }

            try {
              final storage = getIt<StorageService>();
              final effDownload = _isGroup;
              final effShare = _isGroup;
              if (fileKey != null && fileKey.isNotEmpty) {
                await storage.saveSenderMediaPermissions(fileKey, allowView: true, allowDownload: effDownload, allowShare: effShare);
                await storage.saveSenderMediaPermissions(fileKey.split('?').first, allowView: true, allowDownload: effDownload, allowShare: effShare);
                await storage.saveSenderMediaPermissions(fileKey.split('?').first.split('/').last, allowView: true, allowDownload: effDownload, allowShare: effShare);
              }
              if (fileName != null && fileName.isNotEmpty) {
                await storage.saveSenderMediaPermissions(fileName, allowView: true, allowDownload: effDownload, allowShare: effShare);
              }
              if (mediaId != null && mediaId.isNotEmpty) {
                await storage.saveSenderMediaPermissions(mediaId, allowView: true, allowDownload: effDownload, allowShare: effShare);
              }
              if (resolvedMediaId != null && resolvedMediaId.isNotEmpty) {
                await storage.saveSenderMediaPermissions(resolvedMediaId, allowView: true, allowDownload: effDownload, allowShare: effShare);
              }
              if (_attachedFile != null && _attachedFile!.path.isNotEmpty) {
                await storage.saveSenderMediaPermissions(_attachedFile!.path, allowView: true, allowDownload: effDownload, allowShare: effShare);
              }
            } catch (_) {}

            final requestData = <String, dynamic>{
              "conversationId": widget.conversationId,
              "conversation_id": widget.conversationId,
              "messageType": typeStr,
              "message_type": typeStr,
              "parentMessageId": null,
              "parent_message_id": null,
              "content": {
                "text": text,
                "fileKey": fileKey,
                "file_key": fileKey,
                "fileName": fileName,
                "file_name": fileName,
                "fileSize": fileSize,
                "file_size": fileSize,
                "mimeType": mimeType,
                "mime_type": mimeType,
                "mediaId": mediaId,
                "media_id": mediaId,
                "localPath": _attachedFile?.path,
                "local_path": _attachedFile?.path,
                "duration": 0,
                "isForwarded": false,
                "forwardCount": 0,
                "isEdited": false,
              },
              "security": {
                "isLocked": false,
                "accessUsers": [],
                "allowDownload": _isGroup,
                "allowShare": _isGroup,
                "allowView": true,
              },
              "viewControl": {
                "type": "normal",
                "maxViews": 1,
                "viewedBy": [],
                "isOpened": false,
              },
              "expiry": {
                "isEnabled": false,
                "disappearAfterRead": false,
                "readTimerSeconds": 0,
              },
              "callMeta": null,
              "call_meta": null,
              "scheduledAt": scheduled.toUtc().toIso8601String(),
              "scheduled_at": scheduled.toUtc().toIso8601String(),
            };

            await repo.scheduleMessage(requestData);
            if (mounted) {
              context.showSuccessNotification('Message scheduled successfully');
              _cancelEditing();
              await _fetchScheduledMessages();
              _tabController.animateTo(1);
            }
          }
        } catch (e) {
          if (_isUploadCancelled || e.toString().toLowerCase().contains('cancel')) {
            debugPrint('Upload cancelled by user, suppressing error banner');
          } else if (mounted) {
            setState(() {
              _errorMessage = 'Failed to schedule: $e';
            });
          }
        } finally {
          if (mounted) {
            setState(() {
              _isSubmitting = false;
              _uploadProgress = 0.0;
              _uploadPercentage = 0;
              _uploadStatusText = '';
            });
          }
        }
      }
    }
  }

  String _getMimeType(String path, String messageType) {
    final ext = path.split('.').last.toLowerCase();
    if (messageType == 'image') {
      if (ext == 'png') return 'image/png';
      if (ext == 'webp') return 'image/webp';
      if (ext == 'gif') return 'image/gif';
      return 'image/jpeg';
    } else if (messageType == 'video') {
      if (ext == 'mov') return 'video/quicktime';
      if (ext == 'webm') return 'video/webm';
      return 'video/mp4';
    } else if (messageType == 'audio' || messageType == 'voice_note') {
      if (ext == 'mp3') return 'audio/mpeg';
      if (ext == 'm4a') return 'audio/mp4';
      if (ext == 'aac') return 'audio/aac';
      if (ext == 'wav') return 'audio/wav';
      if (ext == 'ogg') return 'audio/ogg';
      if (ext == 'opus') return 'audio/opus';
      return 'audio/mpeg';
    } else {
      if (ext == 'pdf') return 'application/pdf';
      if (ext == 'txt') return 'text/plain';
      if (ext == 'csv') return 'text/csv';
      if (ext == 'doc') return 'application/msword';
      if (ext == 'docx') return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      if (ext == 'xls') return 'application/vnd.ms-excel';
      if (ext == 'xlsx') return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      if (ext == 'ppt') return 'application/vnd.ms-powerpoint';
      if (ext == 'pptx') return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
      if (ext == 'json') return 'application/json';
      if (ext == 'zip') return 'application/zip';
      return 'text/plain';
    }
  }

  String _getMediaType(String messageType) {
    switch (messageType) {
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

  Future<void> _confirmCancelScheduledMessage(ScheduledMessageModel msg) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: context.colors.cardBackground,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Color(0xFFE53935), size: 24),
            CommonSpaces.w8,
            Text(
              'Cancel Schedule?',
              style: context.titleMedium.copyWith(
                fontWeight: FontWeight.bold,
                color: context.colors.textPrimary,
              ),
            ),
          ],
        ),
        content: Text(
          'This scheduled message will be permanently deleted and will not be sent.',
          style: context.bodyMedium.copyWith(color: context.colors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Keep', style: TextStyle(color: context.colors.textSecondary)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE53935),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Cancel Message'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        if (getIt.isRegistered<ChatRepository>()) {
          final repo = getIt<ChatRepository>();
          await repo.cancelScheduledMessage(msg.id);
          if (mounted) {
            context.showSuccessNotification('Scheduled message cancelled');
            setState(() {
              _scheduledMessages.removeWhere((item) => item.id == msg.id);
              if (_editingMessage?.id == msg.id) {
                _cancelEditing();
              }
            });
          }
        }
      } catch (e) {
        if (mounted) {
          context.showErrorNotification('Failed to cancel message: $e');
        }
      }
    }
  }

  String _formatDate(DateTime date) {
    final months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${months[date.month - 1]} ${date.day.toString().padLeft(2, '0')}, ${date.year}';
  }

  String _formatTime() {
    final h = _selectedHour.toString().padLeft(2, '0');
    final m = _selectedMinute.toString().padLeft(2, '0');
    final s = _selectedSecond.toString().padLeft(2, '0');
    final period = _isPm ? 'PM' : 'AM';
    return '$h:$m:$s $period';
  }

  String _formatItemDateTime(DateTime dt) {
    final months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final h24 = dt.hour;
    final period = h24 >= 12 ? 'PM' : 'AM';
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final s = dt.second.toString().padLeft(2, '0');
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year} at ${h12.toString().padLeft(2, '0')}:$m:$s $period';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.colors.isDark;

    return PopScope(
      canPop: !_isSubmitting,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _isSubmitting) {
          _cancelUpload();
          Navigator.pop(context);
        }
      },
      child: Container(
        height: MediaQuery.of(context).size.height * 0.88,
        decoration: BoxDecoration(
          color: context.colors.scaffoldBackground,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
            // Top Drag Handle
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 8),
              child: Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.colors.textHint.withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),

            // Header Row
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: context.colors.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.schedule_rounded,
                            color: context.colors.primary, size: 22),
                      ),
                      CommonSpaces.w12,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Scheduled Messages',
                            style: context.titleLarge.copyWith(
                              color: context.colors.textPrimary,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                          Text(
                            widget.contactName,
                            style: context.bodySmall.copyWith(
                              color: context.colors.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  IconButton(
                    icon: Icon(CommonIcons.close, color: context.colors.textSecondary),
                    onPressed: () {
                      if (_isSubmitting) {
                        _cancelUpload();
                      }
                      Navigator.pop(context);
                    },
                  ),
                ],
              ),
            ),

            // Tabs Selector
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(14),
              ),
              child: TabBar(
                controller: _tabController,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: context.colors.primary,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: context.colors.primary.withValues(alpha: 0.3),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                labelColor: context.colors.textLight,
                unselectedLabelColor: context.colors.textSecondary,
                labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                tabs: [
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _editingMessage != null
                              ? Icons.edit_note_rounded
                              : Icons.add_circle_outline_rounded,
                          size: 16,
                        ),
                        CommonSpaces.w6,
                        Text(_editingMessage != null ? 'Edit Message' : 'Schedule New'),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.list_alt_rounded, size: 16),
                        CommonSpaces.w6,
                        Text('Scheduled (${_scheduledMessages.length})'),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Tab Views Content
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Form to Schedule / Edit Message
                  _buildScheduleFormTab(context),

                  // Tab 2: List of Scheduled Messages
                  _buildScheduledListTab(context),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
    );
  }

  Widget _buildScheduleFormTab(BuildContext context) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 8,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Editing Active Banner
            if (_editingMessage != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.amber.withValues(alpha: 0.5)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.edit_rounded, color: Colors.amber, size: 18),
                    CommonSpaces.w8,
                    Expanded(
                      child: Text(
                        'Editing scheduled message',
                        style: context.bodySmall.copyWith(
                          color: Colors.amber[800] ?? Colors.amber,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: _cancelEditing,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.amber.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'Cancel Edit',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.amber[900] ?? Colors.amber,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              CommonSpaces.h12,
            ],

            // Error Banner
            if (_errorMessage != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: context.colors.error.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: context.colors.error.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    Icon(CommonIcons.warning, color: context.colors.error, size: 18),
                    CommonSpaces.w8,
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: context.bodySmall.copyWith(
                          color: context.colors.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              CommonSpaces.h12,
            ],

            // Message Type Selector
            Text(
              'MESSAGE TYPE',
              style: context.bodySmall.copyWith(
                color: context.colors.textSecondary,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            CommonSpaces.h8,
            Row(
              children: [
                _buildTypeChip(ScheduledMessageType.text, 'Text', CommonIcons.textFields),
                CommonSpaces.w6,
                _buildTypeChip(ScheduledMessageType.image, 'Image', CommonIcons.gallery),
                CommonSpaces.w6,
                _buildTypeChip(ScheduledMessageType.video, 'Video', Icons.videocam_rounded),
                CommonSpaces.w6,
                _buildTypeChip(ScheduledMessageType.audio, 'Audio', CommonIcons.audio),
                CommonSpaces.w6,
                _buildTypeChip(ScheduledMessageType.document, 'File', Icons.insert_drive_file_rounded),
              ],
            ),
            CommonSpaces.h14,

            // Text / Caption Field
            TextFormField(
              controller: _messageController,
              maxLines: 3,
              minLines: 1,
              style: context.bodyMedium.copyWith(color: context.colors.textPrimary),
              decoration: InputDecoration(
                hintText: _selectedType == ScheduledMessageType.text
                    ? 'Type your scheduled message...'
                    : 'Add a caption (optional)...',
                hintStyle: context.bodyMedium.copyWith(color: context.colors.textHint),
                filled: true,
                fillColor: context.colors.lightBackground,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            CommonSpaces.h14,

            // Attachment Selector & Rich Preview (for Non-text types)
            if (_selectedType != ScheduledMessageType.text) ...[
              _buildAttachmentPickerAndPreview(context),
              CommonSpaces.h8,
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: context.colors.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: context.colors.primary.withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.visibility_outlined,
                      color: context.colors.primary,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'View-only: Download and Share will be disabled for recipients',
                        style: context.bodySmall.copyWith(
                          color: context.colors.textPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              CommonSpaces.h6,
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF04438).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: const Color(0xFFF04438).withValues(alpha: 0.2),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: Color(0xFFF04438),
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Allowed file size: Video < 1 GB, Files/Audio/Image < 100 MB.',
                        style: context.bodySmall.copyWith(
                          color: context.colors.textPrimary,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              CommonSpaces.h14,
            ],

            // Date Picker Section
            Text(
              'SCHEDULE DATE',
              style: context.bodySmall.copyWith(
                color: context.colors.textSecondary,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            CommonSpaces.h6,
            InkWell(
              onTap: _pickDate,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: context.colors.lightBackground,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: context.colors.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.calendar_today_rounded,
                        color: context.colors.primary, size: 18),
                    CommonSpaces.w8,
                    Expanded(
                      child: Text(
                        _formatDate(_selectedDate),
                        style: context.bodyMedium.copyWith(
                          color: context.colors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(Icons.edit_calendar_rounded,
                        size: 18, color: context.colors.textHint),
                  ],
                ),
              ),
            ),
            CommonSpaces.h14,

            // Time Selection with Seconds (Hours, Minutes, Seconds, AM/PM)
            Text(
              'SCHEDULE TIME (WITH SECONDS)',
              style: context.bodySmall.copyWith(
                color: context.colors.textSecondary,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            CommonSpaces.h8,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: context.colors.lightBackground,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: context.colors.primary.withValues(alpha: 0.25),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      // Hours Spin Box
                      _buildSpinPicker(
                        label: 'HH',
                        value: _selectedHour,
                        min: 1,
                        max: 12,
                        onChanged: (val) => setState(() => _selectedHour = val),
                      ),
                      Text(':',
                          style: context.titleLarge.copyWith(fontWeight: FontWeight.bold)),
                      // Minutes Spin Box
                      _buildSpinPicker(
                        label: 'MM',
                        value: _selectedMinute,
                        min: 0,
                        max: 59,
                        onChanged: (val) => setState(() => _selectedMinute = val),
                      ),
                      Text(':',
                          style: context.titleLarge.copyWith(fontWeight: FontWeight.bold)),
                      // Seconds Spin Box
                      _buildSpinPicker(
                        label: 'SS',
                        value: _selectedSecond,
                        min: 0,
                        max: 59,
                        onChanged: (val) => setState(() => _selectedSecond = val),
                      ),
                      CommonSpaces.w8,
                      // AM/PM Toggle
                      GestureDetector(
                        onTap: () => setState(() => _isPm = !_isPm),
                        child: Container(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: context.colors.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _isPm ? 'PM' : 'AM',
                            style: context.titleSmall.copyWith(
                              color: context.colors.textLight,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  CommonSpaces.h8,
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.access_time_filled_rounded,
                          size: 14, color: context.colors.primary),
                      CommonSpaces.w4,
                      Text(
                        'Selected: ${_formatTime()}',
                        style: context.bodySmall.copyWith(
                          color: context.colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            CommonSpaces.h16,

            // Live Upload Progress Bar with Percentage Card
            if (_isSubmitting) ...[
              _buildUploadProgressCard(context),
              CommonSpaces.h12,
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: _cancelUpload,
                  icon: const Icon(Icons.close_rounded, color: Colors.red, size: 20),
                  label: Text(
                    'Cancel Upload',
                    style: context.titleSmall.copyWith(
                      color: Colors.red,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    side: const BorderSide(color: Colors.red, width: 1.5),
                    backgroundColor: Colors.red.withValues(alpha: 0.05),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                  ),
                ),
              ),
              CommonSpaces.h12,
            ],

            // Submit Button
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _validateAndSubmit,
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : Icon(
                        _editingMessage != null
                            ? Icons.check_circle_outline_rounded
                            : Icons.schedule_send_rounded,
                        size: 20,
                      ),
                label: Text(
                  _isSubmitting
                      ? (_uploadStatusText.isNotEmpty
                          ? _uploadStatusText
                          : 'Processing...')
                      : (_editingMessage != null
                          ? 'Update Scheduled Message'
                          : 'Confirm & Schedule'),
                  style: context.titleMedium.copyWith(
                    color: context.colors.textLight,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.primary,
                  foregroundColor: context.colors.textLight,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(25),
                  ),
                  elevation: 2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUploadProgressCard(BuildContext context) {
    final isDark = context.colors.isDark;
    final fileName = _attachedFileName ?? (_attachedFile != null ? _attachedFile!.path.split('/').last : '');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: context.colors.primary.withValues(alpha: 0.4),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: context.colors.primary.withValues(alpha: 0.12),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: context.colors.primary.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.cloud_upload_rounded,
                  color: context.colors.primary,
                  size: 20,
                ),
              ),
              CommonSpaces.w10,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _uploadStatusText.isNotEmpty
                          ? _uploadStatusText
                          : 'Uploading ${_selectedType.name}...',
                      style: context.bodyMedium.copyWith(
                        fontWeight: FontWeight.bold,
                        color: context.colors.textPrimary,
                        fontSize: 14,
                      ),
                    ),
                    if (fileName.isNotEmpty)
                      Text(
                        _attachedFileSize != null && _attachedFileSize! > 0
                            ? '$fileName • ${_formatFileSize(_attachedFileSize!)}'
                            : fileName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.bodySmall.copyWith(
                          color: context.colors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: context.colors.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$_uploadPercentage%',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
              CommonSpaces.w8,
              GestureDetector(
                onTap: _cancelUpload,
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.close_rounded,
                    color: Colors.red,
                    size: 18,
                  ),
                ),
              ),
            ],
          ),
          CommonSpaces.h10,
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: _uploadProgress > 0 ? _uploadProgress : null,
              minHeight: 8,
              backgroundColor: context.colors.primary.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation<Color>(context.colors.primary),
            ),
          ),
          CommonSpaces.h8,
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Uploading in progress...',
                style: context.bodySmall.copyWith(
                  color: context.colors.textSecondary,
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                ),
              ),
              InkWell(
                onTap: _cancelUpload,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.cancel_outlined, size: 14, color: Colors.red),
                      CommonSpaces.w4,
                      Text(
                        'Cancel',
                        style: context.bodySmall.copyWith(
                          color: Colors.red,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAttachmentPickerAndPreview(BuildContext context) {
    final isDark = context.colors.isDark;
    final hasAttachment = _attachedFile != null || (_attachedFileName != null && _attachedFileName!.isNotEmpty);

    if (!hasAttachment) {
      IconData pickerIcon;
      String pickerTitle;
      String pickerHint;
      Color pickerColor;

      switch (_selectedType) {
        case ScheduledMessageType.image:
          pickerIcon = CommonIcons.gallery;
          pickerTitle = 'Choose Image to Schedule';
          pickerHint = 'Supports JPG, PNG, WEBP, GIF (< 100 MB)';
          pickerColor = const Color(0xFF2196F3);
          break;
        case ScheduledMessageType.video:
          pickerIcon = Icons.videocam_rounded;
          pickerTitle = 'Choose Video to Schedule';
          pickerHint = 'Supports MP4, MOV, WEBM, MKV (< 1 GB)';
          pickerColor = Colors.red;
          break;
        case ScheduledMessageType.audio:
          pickerIcon = CommonIcons.audio;
          pickerTitle = 'Choose Audio to Schedule';
          pickerHint = 'Supports MP3, M4A, WAV, AAC, OGG (< 100 MB)';
          pickerColor = const Color(0xFF9C27B0);
          break;
        case ScheduledMessageType.document:
          pickerIcon = Icons.insert_drive_file_rounded;
          pickerTitle = 'Choose File to Schedule';
          pickerHint = 'Supports PDF, DOC, ZIP, TXT, all formats (< 100 MB)';
          pickerColor = const Color(0xFFFF9800);
          break;
        default:
          pickerIcon = Icons.attach_file_rounded;
          pickerTitle = 'Choose File/Media to Schedule';
          pickerHint = 'Video (< 1 GB), Files/Audio (< 100 MB)';
          pickerColor = context.colors.primary;
      }

      return InkWell(
        onTap: _pickAttachment,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          decoration: BoxDecoration(
            color: context.colors.lightBackground,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: pickerColor.withValues(alpha: 0.35),
              style: BorderStyle.solid,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: pickerColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(pickerIcon, color: pickerColor, size: 24),
              ),
              CommonSpaces.w12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pickerTitle,
                      style: context.bodyMedium.copyWith(
                        fontWeight: FontWeight.bold,
                        color: context.colors.textPrimary,
                      ),
                    ),
                    CommonSpaces.h2,
                    Text(
                      pickerHint,
                      style: context.bodySmall.copyWith(
                        color: context.colors.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: pickerColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Select',
                  style: TextStyle(
                    color: pickerColor,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final fileName = _attachedFileName ?? (_attachedFile != null ? _attachedFile!.path.split('/').last : '');
    final fileSizeFormatted = _attachedFileSize != null && _attachedFileSize! > 0
        ? _formatFileSize(_attachedFileSize!)
        : (_editingMessage != null && _editingMessage!.fileSize > 0 ? _formatFileSize(_editingMessage!.fileSize) : '');

    // 1. Image Preview Card
    if (_selectedType == ScheduledMessageType.image) {
      final hasLocalFile = _attachedFile != null && _attachedFile!.existsSync();
      final resolvedUrl = _editingMessage?.fileKey != null ? _resolveMediaUrl(_editingMessage!.fileKey) : null;

      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            GestureDetector(
              onTap: () {
                final viewUrl = hasLocalFile ? _attachedFile!.path : (resolvedUrl ?? '');
                if (viewUrl.isNotEmpty) {
                  InAppViewer.show(
                    context,
                    url: viewUrl,
                    fileName: fileName.isNotEmpty ? fileName : 'Image',
                    type: 'image',
                    mediaId: _editingMessage?.mediaId,
                  );
                }
              },
              child: Stack(
                children: [
                  SizedBox(
                    height: 180,
                    width: double.infinity,
                    child: hasLocalFile
                        ? Image.file(
                            _attachedFile!,
                            fit: BoxFit.cover,
                            errorBuilder: (c, o, s) => _buildMediaFallback(
                              context,
                              Icons.broken_image_rounded,
                              'Image preview error',
                            ),
                          )
                        : (resolvedUrl != null && resolvedUrl.isNotEmpty
                            ? Image.network(
                                resolvedUrl,
                                fit: BoxFit.cover,
                                errorBuilder: (c, o, s) => _buildMediaFallback(
                                  context,
                                  Icons.image_rounded,
                                  fileName.isNotEmpty ? fileName : 'Attached Image',
                                ),
                              )
                            : _buildMediaFallback(
                                context,
                                Icons.image_rounded,
                                fileName.isNotEmpty ? fileName : 'Attached Image',
                              )),
                  ),
                  // Top Overlay Badges
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(Icons.zoom_in_rounded, color: Colors.white, size: 14),
                          SizedBox(width: 4),
                          Text(
                            'Tap to preview',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Remove Button (Top Right)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: GestureDetector(
                      onTap: () => setState(() {
                        _attachedFile = null;
                        _attachedFileName = null;
                        _attachedFileSize = null;
                      }),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.7),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Bottom Info & Change Button Row
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: context.colors.lightBackground,
              child: Row(
                children: [
                  Icon(Icons.photo_outlined, size: 16, color: context.colors.primary),
                  CommonSpaces.w8,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fileName.isNotEmpty ? fileName : 'Attached Image',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.bodySmall.copyWith(
                            color: context.colors.textPrimary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (fileSizeFormatted.isNotEmpty)
                          Text(
                            fileSizeFormatted,
                            style: context.bodySmall.copyWith(
                              color: context.colors.textHint,
                              fontSize: 10.5,
                            ),
                          ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _pickAttachment,
                    icon: const Icon(Icons.edit_rounded, size: 14),
                    label: const Text('Change', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    style: TextButton.styleFrom(
                      foregroundColor: context.colors.primary,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // 2. Video Preview Card
    if (_selectedType == ScheduledMessageType.video) {
      final hasLocalFile = _attachedFile != null && _attachedFile!.existsSync();
      final resolvedUrl = _editingMessage?.fileKey != null ? _resolveMediaUrl(_editingMessage!.fileKey) : null;

      return Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            GestureDetector(
              onTap: () {
                final viewUrl = hasLocalFile ? _attachedFile!.path : (resolvedUrl ?? '');
                if (viewUrl.isNotEmpty) {
                  InAppViewer.show(
                    context,
                    url: viewUrl,
                    fileName: fileName.isNotEmpty ? fileName : 'Video',
                    type: 'video',
                    mediaId: _editingMessage?.mediaId,
                  );
                }
              },
              child: Container(
                height: 150,
                width: double.infinity,
                color: const Color(0xFF0F172A),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Icon(Icons.videocam_rounded, color: Colors.white24, size: 64),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.redAccent,
                            blurRadius: 12,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                      child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 30),
                    ),
                    // Top Left Badge
                    Positioned(
                      top: 10,
                      left: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.play_circle_outline_rounded, color: Colors.white, size: 14),
                            SizedBox(width: 4),
                            Text(
                              'Tap to preview video',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Remove Button (Top Right)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: GestureDetector(
                        onTap: () => setState(() {
                          _attachedFile = null;
                          _attachedFileName = null;
                          _attachedFileSize = null;
                        }),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.7),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // Bottom Info & Change Button Row
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: context.colors.lightBackground,
              child: Row(
                children: [
                  const Icon(Icons.videocam_outlined, size: 16, color: Colors.red),
                  CommonSpaces.w8,
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          fileName.isNotEmpty ? fileName : 'Attached Video',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.bodySmall.copyWith(
                            color: context.colors.textPrimary,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        if (fileSizeFormatted.isNotEmpty)
                          Text(
                            fileSizeFormatted,
                            style: context.bodySmall.copyWith(
                              color: context.colors.textHint,
                              fontSize: 10.5,
                            ),
                          ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _pickAttachment,
                    icon: const Icon(Icons.edit_rounded, size: 14),
                    label: const Text('Change', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.red,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      minimumSize: Size.zero,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // 3. Document Preview Card
    if (_selectedType == ScheduledMessageType.document) {
      final hasLocalFile = _attachedFile != null && _attachedFile!.existsSync();
      final resolvedUrl = _editingMessage?.fileKey != null ? _resolveMediaUrl(_editingMessage!.fileKey) : null;
      final ext = fileName.contains('.') ? fileName.split('.').last.toUpperCase() : 'DOC';

      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFF9800).withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFFF9800).withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            GestureDetector(
              onTap: () {
                final viewUrl = hasLocalFile ? _attachedFile!.path : (resolvedUrl ?? '');
                if (viewUrl.isNotEmpty) {
                  final detectedType = _detectTypeFromFileName(fileName, 'file');
                  InAppViewer.show(
                    context,
                    url: viewUrl,
                    fileName: fileName.isNotEmpty ? fileName : 'Document',
                    type: detectedType,
                    mediaId: _editingMessage?.mediaId,
                  );
                }
              },
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: const BoxDecoration(
                  color: Color(0xFFFF9800),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.description_rounded, color: Colors.white, size: 22),
              ),
            ),
            CommonSpaces.w12,
            Expanded(
              child: GestureDetector(
                onTap: () {
                  final viewUrl = hasLocalFile ? _attachedFile!.path : (resolvedUrl ?? '');
                  if (viewUrl.isNotEmpty) {
                    final detectedType = _detectTypeFromFileName(fileName, 'file');
                    InAppViewer.show(
                      context,
                      url: viewUrl,
                      fileName: fileName.isNotEmpty ? fileName : 'Document',
                      type: detectedType,
                      mediaId: _editingMessage?.mediaId,
                    );
                  }
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF9800).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            ext,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFE65100),
                            ),
                          ),
                        ),
                        CommonSpaces.w6,
                        Expanded(
                          child: Text(
                            fileName.isNotEmpty ? fileName : 'Attached Document',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.bodyMedium.copyWith(
                              fontWeight: FontWeight.bold,
                              color: context.colors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    CommonSpaces.h4,
                    Text(
                      fileSizeFormatted.isNotEmpty
                          ? '$fileSizeFormatted • Tap to preview'
                          : 'Tap to preview document',
                      style: context.bodySmall.copyWith(
                        color: context.colors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.edit_rounded, color: Color(0xFFFF9800), size: 20),
              tooltip: 'Change Document',
              onPressed: _pickAttachment,
            ),
            IconButton(
              icon: Icon(Icons.close_rounded, color: context.colors.error, size: 20),
              tooltip: 'Remove',
              onPressed: () => setState(() {
                _attachedFile = null;
                _attachedFileName = null;
                _attachedFileSize = null;
              }),
            ),
          ],
        ),
      );
    }

    // 4. Audio Preview Card
    if (_selectedType == ScheduledMessageType.audio) {
      final hasLocalFile = _attachedFile != null && _attachedFile!.existsSync();
      final resolvedUrl = _editingMessage?.fileKey != null ? _resolveMediaUrl(_editingMessage!.fileKey) : null;

      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFF9C27B0).withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF9C27B0).withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            GestureDetector(
              onTap: () {
                final viewUrl = hasLocalFile ? _attachedFile!.path : (resolvedUrl ?? '');
                if (viewUrl.isNotEmpty) {
                  final detectedType = _detectTypeFromFileName(fileName, 'audio');
                  InAppViewer.show(
                    context,
                    url: viewUrl,
                    fileName: fileName.isNotEmpty ? fileName : 'Audio',
                    type: detectedType,
                    mediaId: _editingMessage?.mediaId,
                  );
                }
              },
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: const BoxDecoration(
                  color: Color(0xFF9C27B0),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.audiotrack_rounded, color: Colors.white, size: 22),
              ),
            ),
            CommonSpaces.w12,
            Expanded(
              child: GestureDetector(
                onTap: () {
                  final viewUrl = hasLocalFile ? _attachedFile!.path : (resolvedUrl ?? '');
                  if (viewUrl.isNotEmpty) {
                    final detectedType = _detectTypeFromFileName(fileName, 'audio');
                    InAppViewer.show(
                      context,
                      url: viewUrl,
                      fileName: fileName.isNotEmpty ? fileName : 'Audio',
                      type: detectedType,
                      mediaId: _editingMessage?.mediaId,
                    );
                  }
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fileName.isNotEmpty ? fileName : 'Attached Audio',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.bodyMedium.copyWith(
                        fontWeight: FontWeight.bold,
                        color: context.colors.textPrimary,
                      ),
                    ),
                    CommonSpaces.h4,
                    Text(
                      fileSizeFormatted.isNotEmpty
                          ? '$fileSizeFormatted • Tap to play audio'
                          : 'Tap to play audio preview',
                      style: context.bodySmall.copyWith(
                        color: context.colors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.edit_rounded, color: Color(0xFF9C27B0), size: 20),
              tooltip: 'Change Audio',
              onPressed: _pickAttachment,
            ),
            IconButton(
              icon: Icon(Icons.close_rounded, color: context.colors.error, size: 20),
              tooltip: 'Remove',
              onPressed: () => setState(() {
                _attachedFile = null;
                _attachedFileName = null;
                _attachedFileSize = null;
              }),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildScheduledListTab(BuildContext context) {
    if (_isLoadingList) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: context.colors.primary),
              CommonSpaces.h12,
              Text(
                'Loading scheduled messages...',
                style: context.bodySmall.copyWith(color: context.colors.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    if (_listErrorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(CommonIcons.warning, color: context.colors.error, size: 36),
              CommonSpaces.h12,
              Text(_listErrorMessage!,
                  style: context.bodyMedium.copyWith(color: context.colors.error)),
              CommonSpaces.h16,
              ElevatedButton.icon(
                onPressed: _fetchScheduledMessages,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Retry'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.primary,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_scheduledMessages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: context.colors.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.schedule_send_rounded,
                    size: 32, color: context.colors.primary),
              ),
              CommonSpaces.h16,
              Text(
                'No Scheduled Messages',
                style: context.titleMedium.copyWith(
                  fontWeight: FontWeight.bold,
                  color: context.colors.textPrimary,
                ),
              ),
              CommonSpaces.h8,
              Text(
                'Messages scheduled for this chat will appear here. You can edit or cancel them anytime before delivery.',
                textAlign: TextAlign.center,
                style: context.bodySmall.copyWith(
                  color: context.colors.textSecondary,
                  height: 1.4,
                ),
              ),
              CommonSpaces.h20,
              ElevatedButton.icon(
                onPressed: () => _tabController.animateTo(0),
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Schedule a Message'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: context.colors.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _fetchScheduledMessages,
      color: context.colors.primary,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        itemCount: _scheduledMessages.length,
        separatorBuilder: (ctx, idx) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final msg = _scheduledMessages[index];
          return _buildScheduledItemCard(context, msg);
        },
      ),
    );
  }

  String? _resolveMediaUrl(String? path) {
    if (path == null || path.trim().isEmpty) return null;
    String url = path.trim();

    if (url.contains('minio')) {
      try {
        final serverUri = Uri.parse(CommonEndpoints.baseUrl);
        final host = serverUri.host;
        if (host.isNotEmpty) {
          url = url.replaceAll('minio', host);
        }
      } catch (_) {}
    }

    return SecureAttachmentService.resolveFullUrl(url);
  }

  String _formatFileSize(int bytes) {
    if (bytes <= 0) return '';
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Widget _buildMediaPreview(BuildContext context, ScheduledMessageModel msg) {
    final isDark = context.colors.isDark;
    final normType = msg.normalizedType;
    final localPath = _findLocalFileForScheduledMessage(msg);
    final rawPath = msg.fileKey?.isNotEmpty == true
        ? msg.fileKey
        : (msg.thumbnail?.isNotEmpty == true
            ? msg.thumbnail
            : (msg.rawContent['fileKey'] ??
                    msg.rawContent['file_key'] ??
                    msg.rawContent['url'] ??
                    msg.rawContent['mediaUrl'] ??
                    msg.rawContent['media_url'] ??
                    msg.rawContent['path'] ??
                    msg.rawContent['filePath'] ??
                    msg.rawContent['file_path'])
                ?.toString());
    final resolvedUrl = _resolveMediaUrl(rawPath);
    final fileName = msg.fileName?.isNotEmpty == true
        ? msg.fileName!
        : (rawPath != null && rawPath.isNotEmpty ? rawPath.split('/').last : '');
    final isLocal = localPath != null && File(localPath).existsSync();
    final effectiveUrl = isLocal ? localPath : (resolvedUrl ?? rawPath ?? '');
    final mediaId = msg.mediaId ??
        SecureAttachmentService.findMediaId(msg.fileKey) ??
        SecureAttachmentService.findMediaId(fileName);

    // 1. Image Preview
    if (normType == 'image') {
      return GestureDetector(
        onTap: effectiveUrl.isNotEmpty
            ? () => InAppViewer.show(
                  context,
                  url: effectiveUrl,
                  fileName: fileName.isNotEmpty ? fileName : 'Image',
                  type: 'image',
                  mediaId: mediaId,
                )
            : null,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (effectiveUrl.isNotEmpty)
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(13)),
                  child: SizedBox(
                    height: 180,
                    width: double.infinity,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        isLocal
                            ? Image.file(
                                File(localPath),
                                fit: BoxFit.cover,
                                errorBuilder: (c, o, s) => _buildMediaFallback(
                                    context, Icons.broken_image_rounded, 'Image Preview Unavailable'),
                              )
                            : CachedNetworkImage(
                                imageUrl: effectiveUrl,
                                fit: BoxFit.cover,
                                placeholder: (context, url) => Container(
                                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                  child: const Center(
                                    child: SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    ),
                                  ),
                                ),
                                errorWidget: (context, url, error) => Image.network(
                                  effectiveUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (ctx, url, err) => _buildMediaFallback(
                                      context, Icons.image_rounded, fileName.isNotEmpty ? fileName : 'Image Attachment'),
                                ),
                              ),
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Icon(Icons.zoom_in_rounded, color: Colors.white, size: 14),
                                SizedBox(width: 4),
                                Text(
                                  'Tap to view preview',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                _buildMediaFallback(context, Icons.image_rounded, fileName.isNotEmpty ? fileName : 'Attached Image'),
              if (fileName.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Row(
                    children: [
                      Icon(Icons.photo_outlined, size: 14, color: context.colors.textSecondary),
                      CommonSpaces.w6,
                      Expanded(
                        child: Text(
                          fileName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.bodySmall.copyWith(
                            color: context.colors.textSecondary,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      if (msg.fileSize > 0)
                        Text(
                          _formatFileSize(msg.fileSize),
                          style: context.bodySmall.copyWith(
                            color: context.colors.textHint,
                            fontSize: 10,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    // 2. Audio Preview
    if (normType == 'audio') {
      return GestureDetector(
        onTap: effectiveUrl.isNotEmpty
            ? () {
                final detectedType = _detectTypeFromFileName(fileName, 'audio');
                InAppViewer.show(
                  context,
                  url: effectiveUrl,
                  fileName: fileName.isNotEmpty ? fileName : 'Audio',
                  type: detectedType,
                  mediaId: mediaId,
                );
              }
            : null,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF9C27B0).withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF9C27B0).withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: const BoxDecoration(
                  color: Color(0xFF9C27B0),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.audiotrack_rounded, color: Colors.white, size: 22),
              ),
              CommonSpaces.w12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fileName.isNotEmpty ? fileName : 'Audio / Voice Note',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.bodyMedium.copyWith(
                        fontWeight: FontWeight.w600,
                        color: context.colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        const Icon(Icons.play_circle_outline_rounded, size: 14, color: Color(0xFF9C27B0)),
                        CommonSpaces.w4,
                        Expanded(
                          child: Text(
                            msg.fileSize > 0
                                ? '${_formatFileSize(msg.fileSize)} • Tap to play audio'
                                : 'Tap to play audio preview',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.bodySmall.copyWith(
                              color: context.colors.textSecondary,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (effectiveUrl.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF9C27B0).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.play_arrow_rounded, color: Color(0xFF9C27B0), size: 18),
                      SizedBox(width: 2),
                      Text(
                        'Play',
                        style: TextStyle(
                          color: Color(0xFF9C27B0),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }

    // 3. Video Preview
    if (normType == 'video') {
      return GestureDetector(
        onTap: effectiveUrl.isNotEmpty
            ? () => InAppViewer.show(
                  context,
                  url: effectiveUrl,
                  fileName: fileName.isNotEmpty ? fileName : 'Video',
                  type: 'video',
                  mediaId: mediaId,
                )
            : null,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 160,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? [const Color(0xFF0F172A), const Color(0xFF1E293B)]
                        : [const Color(0xFF1E293B), const Color(0xFF334155)],
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Icon(Icons.videocam_rounded, color: Colors.white24, size: 64),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.red.shade600,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.red.withValues(alpha: 0.5),
                            blurRadius: 16,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 32),
                    ),
                    Positioned(
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.play_circle_outline_rounded, color: Colors.white, size: 14),
                            SizedBox(width: 4),
                            Text(
                              'Tap to play video',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (isLocal)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'Ready to Play',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.videocam_outlined, size: 15, color: Colors.red),
                    CommonSpaces.w6,
                    Expanded(
                      child: Text(
                        fileName.isNotEmpty ? fileName : 'Video File',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.bodySmall.copyWith(
                          color: context.colors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    if (msg.fileSize > 0)
                      Text(
                        _formatFileSize(msg.fileSize),
                        style: context.bodySmall.copyWith(
                          color: context.colors.textHint,
                          fontSize: 10,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    // 4. Document / Generic Attachment Preview
    if (normType == 'document' || msg.fileName != null || msg.fileKey != null || rawPath != null) {
      final ext = fileName.contains('.') ? fileName.split('.').last.toUpperCase() : 'DOC';

      return GestureDetector(
        onTap: effectiveUrl.isNotEmpty
            ? () {
                final detectedType = _detectTypeFromFileName(fileName, 'file');
                InAppViewer.show(
                  context,
                  url: effectiveUrl,
                  fileName: fileName.isNotEmpty ? fileName : 'Document',
                  type: detectedType,
                  mediaId: mediaId,
                );
              }
            : null,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFFF9800).withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFFF9800).withValues(alpha: 0.25)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: const BoxDecoration(
                  color: Color(0xFFFF9800),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.description_rounded, color: Colors.white, size: 22),
              ),
              CommonSpaces.w12,
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFF9800).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            ext,
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFE65100),
                            ),
                          ),
                        ),
                        CommonSpaces.w6,
                        Expanded(
                          child: Text(
                            fileName.isNotEmpty ? fileName : 'Attached Document',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.bodyMedium.copyWith(
                              fontWeight: FontWeight.w600,
                              color: context.colors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      msg.fileSize > 0
                          ? '${_formatFileSize(msg.fileSize)} • Tap to view document'
                          : 'Tap to view document preview',
                      style: context.bodySmall.copyWith(
                        color: context.colors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (effectiveUrl.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF9800).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.open_in_new_rounded, color: Color(0xFFFF9800), size: 16),
                      SizedBox(width: 4),
                      Text(
                        'View',
                        style: TextStyle(
                          color: Color(0xFFFF9800),
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  Widget _buildMediaFallback(BuildContext context, IconData icon, String label) {
    final isDark = context.colors.isDark;
    return Container(
      height: 80,
      width: double.infinity,
      color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: context.colors.textSecondary, size: 24),
          CommonSpaces.w8,
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.bodySmall.copyWith(color: context.colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScheduledItemCard(BuildContext context, ScheduledMessageModel msg) {
    final isDark = context.colors.isDark;
    final normType = msg.normalizedType;
    IconData typeIcon;
    Color typeColor;

    if (normType == 'image') {
      typeIcon = CommonIcons.gallery;
      typeColor = const Color(0xFF2196F3);
    } else if (normType == 'document') {
      typeIcon = CommonIcons.document;
      typeColor = const Color(0xFFFF9800);
    } else if (normType == 'audio') {
      typeIcon = CommonIcons.audio;
      typeColor = const Color(0xFF9C27B0);
    } else if (normType == 'video') {
      typeIcon = Icons.videocam_rounded;
      typeColor = Colors.red;
    } else {
      typeIcon = CommonIcons.textFields;
      typeColor = context.colors.primary;
    }

    final localPath = _findLocalFileForScheduledMessage(msg);
    final rawPath = msg.fileKey?.isNotEmpty == true
        ? msg.fileKey
        : (msg.thumbnail?.isNotEmpty == true
            ? msg.thumbnail
            : (msg.rawContent['fileKey'] ??
                    msg.rawContent['file_key'] ??
                    msg.rawContent['url'] ??
                    msg.rawContent['mediaUrl'] ??
                    msg.rawContent['media_url'] ??
                    msg.rawContent['path'] ??
                    msg.rawContent['filePath'] ??
                    msg.rawContent['file_path'])
                ?.toString());
    final resolvedUrl = _resolveMediaUrl(rawPath);
    final fileName = msg.fileName?.isNotEmpty == true
        ? msg.fileName!
        : (rawPath != null && rawPath.isNotEmpty ? rawPath.split('/').last : '');
    final hasMedia = msg.hasMedia;
    final isLocal = localPath != null && File(localPath).existsSync();
    final effectiveUrl = isLocal ? localPath : (resolvedUrl ?? rawPath ?? '');
    final mediaId = msg.mediaId ??
        SecureAttachmentService.findMediaId(msg.fileKey) ??
        SecureAttachmentService.findMediaId(fileName);

    return Container(
      decoration: BoxDecoration(
        color: isDark ? context.colors.cardBackground : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Row 1: Type icon and Pending Status badge
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(typeIcon, color: typeColor, size: 18),
              ),
              CommonSpaces.w8,
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF4CAF50).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Pending',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF4CAF50),
                  ),
                ),
              ),
            ],
          ),
          CommonSpaces.h10,

          // Message Text Content (if present)
          if (msg.text.isNotEmpty) ...[
            Text(
              msg.text,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: context.bodyMedium.copyWith(
                color: context.colors.textPrimary,
                fontWeight: FontWeight.w500,
                fontSize: 15,
              ),
            ),
            CommonSpaces.h10,
          ],

          // Rich Media Preview (Image / Audio / Document / Video)
          if (hasMedia) ...[
            _buildMediaPreview(context, msg),
          ],

          const Divider(height: 14),

          // Scheduled Date & Time row
          Row(
            children: [
              Icon(Icons.access_time_rounded,
                  size: 15, color: context.colors.primary),
              CommonSpaces.w6,
              Expanded(
                child: Text(
                  _formatItemDateTime(msg.scheduledAt),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: context.colors.primary,
                  ),
                ),
              ),
            ],
          ),
          CommonSpaces.h12,

          // Bottom Action Buttons: [Preview] (if media) + [Edit / Reschedule] + [Delete]
          Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (hasMedia && effectiveUrl.isNotEmpty) ...[
                  OutlinedButton.icon(
                    onPressed: () {
                      final detectedType = _detectTypeFromFileName(fileName, normType == 'document' ? 'file' : normType);
                      InAppViewer.show(
                        context,
                        url: effectiveUrl,
                        fileName: fileName.isNotEmpty ? fileName : normType,
                        type: detectedType,
                        mediaId: mediaId,
                      );
                    },
                    icon: const Icon(Icons.visibility_outlined, size: 14, color: Color(0xFF2196F3)),
                    label: const Text(
                      'Preview',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF2196F3),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF2196F3),
                      side: BorderSide(color: const Color(0xFF2196F3).withValues(alpha: 0.5)),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      minimumSize: Size.zero,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
                OutlinedButton.icon(
                  onPressed: () => _startEditing(msg),
                  icon: Icon(Icons.edit_outlined, size: 14, color: context.colors.primary),
                  label: Text(
                    'Edit / Reschedule',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: context.colors.primary,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: context.colors.primary,
                    side: BorderSide(color: context.colors.primary.withValues(alpha: 0.5)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    minimumSize: Size.zero,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _confirmCancelScheduledMessage(msg),
                  icon: const Icon(Icons.delete_outline_rounded, size: 14, color: Color(0xFFE53935)),
                  label: const Text(
                    'Delete',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFE53935),
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFE53935),
                    side: const BorderSide(color: Color(0xFFFFCDD2)),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    minimumSize: Size.zero,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeChip(
      ScheduledMessageType type, String label, IconData icon) {
    final isSelected = _selectedType == type;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _selectedType = type;
            _attachedFile = null;
            _attachedFileName = null;
            _errorMessage = null;
          });
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
          decoration: BoxDecoration(
            color: isSelected
                ? context.colors.primary
                : context.colors.lightBackground,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected
                  ? context.colors.primary
                  : context.colors.textHint.withValues(alpha: 0.2),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: isSelected
                    ? context.colors.textLight
                    : context.colors.textSecondary,
              ),
              CommonSpaces.h4,
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: context.bodySmall.copyWith(
                  color: isSelected
                      ? context.colors.textLight
                      : context.colors.textSecondary,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSpinPicker({
    required String label,
    required int value,
    required int min,
    required int max,
    required ValueChanged<int> onChanged,
  }) {
    return Column(
      children: [
        Text(
          label,
          style: context.bodySmall.copyWith(
            color: context.colors.textHint,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              children: [
                InkWell(
                  onTap: () {
                    int next = value + 1;
                    if (next > max) next = min;
                    onChanged(next);
                  },
                  child: Icon(Icons.arrow_drop_up_rounded,
                      color: context.colors.textPrimary),
                ),
                Container(
                  width: 38,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: context.colors.scaffoldBackground,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    value.toString().padLeft(2, '0'),
                    style: context.titleMedium.copyWith(
                      color: context.colors.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontFamily: CommonFonts.primaryFont,
                    ),
                  ),
                ),
                InkWell(
                  onTap: () {
                    int prev = value - 1;
                    if (prev < min) prev = max;
                    onChanged(prev);
                  },
                  child: Icon(Icons.arrow_drop_down_rounded,
                      color: context.colors.textPrimary),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
