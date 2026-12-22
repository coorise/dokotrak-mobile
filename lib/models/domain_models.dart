import 'dart:convert';

class Catalog {
  final String id;
  final String name;
  final String description;
  final String? parentId;
  final String? imagePath;
  final Map<String, String> fields;
  final int createdAt;
  final int updatedAt;

  const Catalog({
    required this.id,
    required this.name,
    this.description = '',
    this.parentId,
    this.imagePath,
    this.fields = const {},
    required this.createdAt,
    required this.updatedAt,
  });

  Catalog copyWith({
    String? name,
    String? description,
    String? parentId,
    bool clearParent = false,
    String? imagePath,
    Map<String, String>? fields,
    int? updatedAt,
  }) {
    return Catalog(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      parentId: clearParent ? null : (parentId ?? this.parentId),
      imagePath: imagePath ?? this.imagePath,
      fields: fields ?? this.fields,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'name': name,
        'description': description,
        'parent_id': parentId ?? '',
        'image_path': imagePath ?? '',
        'fields_json': jsonEncode(fields),
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory Catalog.fromDbMap(Map<String, dynamic> map) {
    Map<String, String> parsedFields = {};
    final rawFields = map['fields_json'] as String? ?? '{}';
    try {
      final decoded = jsonDecode(rawFields);
      if (decoded is Map) {
        parsedFields = decoded.map((k, v) => MapEntry('$k', '$v'));
      }
    } catch (_) {}
    final pid = map['parent_id'] as String?;
    final img = map['image_path'] as String?;
    return Catalog(
      id: '${map['id'] ?? ''}',
      name: '${map['name'] ?? ''}',
      description: '${map['description'] ?? ''}',
      parentId: (pid != null && pid.isNotEmpty) ? pid : null,
      imagePath: (img != null && img.isNotEmpty) ? img : null,
      fields: parsedFields,
      createdAt: (map['created_at'] as num?)?.toInt() ?? 0,
      updatedAt: (map['updated_at'] as num?)?.toInt() ?? 0,
    );
  }
}

class Instrument {
  final String id;
  final String name;
  final String description;
  final String catalogId;
  final String? bannerImagePath;
  final List<String> imagePaths;
  final List<String> fileIds;
  final Map<String, String> fields;
  final int? indexedAt;
  final int createdAt;
  final int updatedAt;

  const Instrument({
    required this.id,
    required this.name,
    this.description = '',
    required this.catalogId,
    this.bannerImagePath,
    this.imagePaths = const [],
    this.fileIds = const [],
    this.fields = const {},
    this.indexedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  String get tag => fields['TAG'] ?? fields['Tag'] ?? name;

  Instrument copyWith({
    String? name,
    String? description,
    String? catalogId,
    String? bannerImagePath,
    List<String>? imagePaths,
    List<String>? fileIds,
    Map<String, String>? fields,
    int? indexedAt,
    int? updatedAt,
  }) {
    return Instrument(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      catalogId: catalogId ?? this.catalogId,
      bannerImagePath: bannerImagePath ?? this.bannerImagePath,
      imagePaths: imagePaths ?? this.imagePaths,
      fileIds: fileIds ?? this.fileIds,
      fields: fields ?? this.fields,
      indexedAt: indexedAt ?? this.indexedAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'name': name,
        'description': description,
        'catalog_id': catalogId,
        'banner_image_path': bannerImagePath ?? '',
        'images_json': jsonEncode(imagePaths),
        'files_json': jsonEncode(fileIds),
        'fields_json': jsonEncode(fields),
        'indexed_at': indexedAt ?? 0,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory Instrument.fromDbMap(Map<String, dynamic> map) {
    List<String> parseList(String? raw) {
      try {
        final d = jsonDecode(raw ?? '[]');
        if (d is List) return d.map((e) => '$e').toList();
      } catch (_) {}
      return [];
    }

    Map<String, String> parseMap(String? raw) {
      try {
        final d = jsonDecode(raw ?? '{}');
        if (d is Map) return d.map((k, v) => MapEntry('$k', '$v'));
      } catch (_) {}
      return {};
    }

    final banner = map['banner_image_path'] as String?;
    final idxAt = (map['indexed_at'] as num?)?.toInt() ?? 0;

    return Instrument(
      id: '${map['id'] ?? ''}',
      name: '${map['name'] ?? ''}',
      description: '${map['description'] ?? ''}',
      catalogId: '${map['catalog_id'] ?? ''}',
      bannerImagePath: (banner != null && banner.isNotEmpty) ? banner : null,
      imagePaths: parseList(map['images_json'] as String?),
      fileIds: parseList(map['files_json'] as String?),
      fields: parseMap(map['fields_json'] as String?),
      indexedAt: idxAt > 0 ? idxAt : null,
      createdAt: (map['created_at'] as num?)?.toInt() ?? 0,
      updatedAt: (map['updated_at'] as num?)?.toInt() ?? 0,
    );
  }

  /// Build a rich certified text summary for RAG & Agent context injection.
  String toCertifiedCard({String? catalogName}) {
    final sb = StringBuffer();
    sb.writeln('Instrument: $name');
    if (catalogName != null && catalogName.isNotEmpty) {
      sb.writeln('Catalog: $catalogName');
    }
    if (description.isNotEmpty) {
      sb.writeln('Description: $description');
    }
    if (fields.isNotEmpty) {
      sb.writeln('Specifications:');
      for (final entry in fields.entries) {
        sb.writeln('  - ${entry.key}: ${entry.value}');
      }
    }
    return sb.toString().trim();
  }
}

class StoredFile {
  final String id;
  final String name;
  final String originalName;
  final String ext;
  final int size;
  final String localPath;
  final String? instrumentId;
  final bool isIndexed;
  final int chunkCount;
  final int createdAt;

  const StoredFile({
    required this.id,
    required this.name,
    required this.originalName,
    required this.ext,
    required this.size,
    required this.localPath,
    this.instrumentId,
    this.isIndexed = false,
    this.chunkCount = 0,
    required this.createdAt,
  });

  StoredFile copyWith({
    String? name,
    String? localPath,
    String? instrumentId,
    bool? isIndexed,
    int? chunkCount,
  }) {
    return StoredFile(
      id: id,
      name: name ?? this.name,
      originalName: originalName,
      ext: ext,
      size: size,
      localPath: localPath ?? this.localPath,
      instrumentId: instrumentId ?? this.instrumentId,
      isIndexed: isIndexed ?? this.isIndexed,
      chunkCount: chunkCount ?? this.chunkCount,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'name': name,
        'original_name': originalName,
        'ext': ext,
        'size': size,
        'local_path': localPath,
        'instrument_id': instrumentId ?? '',
        'is_indexed': isIndexed ? 1 : 0,
        'chunk_count': chunkCount,
        'created_at': createdAt,
      };

  factory StoredFile.fromDbMap(Map<String, dynamic> map) {
    final instId = map['instrument_id'] as String?;
    return StoredFile(
      id: '${map['id'] ?? ''}',
      name: '${map['name'] ?? ''}',
      originalName: '${map['original_name'] ?? ''}',
      ext: '${map['ext'] ?? ''}',
      size: (map['size'] as num?)?.toInt() ?? 0,
      localPath: '${map['local_path'] ?? ''}',
      instrumentId: (instId != null && instId.isNotEmpty) ? instId : null,
      isIndexed: ((map['is_indexed'] as num?)?.toInt() ?? 0) == 1,
      chunkCount: (map['chunk_count'] as num?)?.toInt() ?? 0,
      createdAt: (map['created_at'] as num?)?.toInt() ?? 0,
    );
  }
}

class RagCitation {
  final String sourceName;
  final String section;
  final String snippet;
  final double score;
  final String? instrumentId;
  final String? fileId;

  const RagCitation({
    required this.sourceName,
    required this.section,
    required this.snippet,
    required this.score,
    this.instrumentId,
    this.fileId,
  });

  Map<String, dynamic> toJson() => {
        'sourceName': sourceName,
        'section': section,
        'snippet': snippet,
        'score': score,
        'instrumentId': instrumentId,
        'fileId': fileId,
      };

  factory RagCitation.fromJson(Map<String, dynamic> json) => RagCitation(
        sourceName: '${json['sourceName'] ?? ''}',
        section: '${json['section'] ?? ''}',
        snippet: '${json['snippet'] ?? ''}',
        score: (json['score'] as num?)?.toDouble() ?? 0.0,
        instrumentId: json['instrumentId'] as String?,
        fileId: json['fileId'] as String?,
      );
}

class ToolCallRecord {
  final String name;
  final String summary;
  final bool success;

  const ToolCallRecord({
    required this.name,
    required this.summary,
    this.success = true,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'summary': summary,
        'success': success,
      };

  factory ToolCallRecord.fromJson(Map<String, dynamic> json) => ToolCallRecord(
        name: '${json['name'] ?? ''}',
        summary: '${json['summary'] ?? ''}',
        success: json['success'] as bool? ?? true,
      );
}

class ChatConversation {
  final String id;
  final String title;
  final bool isPinned;
  final String mode; // 'auto', 'db', 'docs'
  final int createdAt;
  final int updatedAt;

  const ChatConversation({
    required this.id,
    required this.title,
    this.isPinned = false,
    this.mode = 'auto',
    required this.createdAt,
    required this.updatedAt,
  });

  ChatConversation copyWith({
    String? title,
    bool? isPinned,
    String? mode,
    int? updatedAt,
  }) {
    return ChatConversation(
      id: id,
      title: title ?? this.title,
      isPinned: isPinned ?? this.isPinned,
      mode: mode ?? this.mode,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now().millisecondsSinceEpoch,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'title': title,
        'is_pinned': isPinned ? 1 : 0,
        'mode': mode,
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory ChatConversation.fromDbMap(Map<String, dynamic> map) =>
      ChatConversation(
        id: '${map['id'] ?? ''}',
        title: '${map['title'] ?? 'New Chat'}',
        isPinned: ((map['is_pinned'] as num?)?.toInt() ?? 0) == 1,
        mode: '${map['mode'] ?? 'auto'}',
        createdAt: (map['created_at'] as num?)?.toInt() ?? 0,
        updatedAt: (map['updated_at'] as num?)?.toInt() ?? 0,
      );
}

class ChatMessage {
  final String id;
  final String conversationId;
  final String role; // 'user' | 'assistant'
  final String content;
  final String? thinking;
  final List<String> imagePaths;
  final List<RagCitation> citations;
  final List<ToolCallRecord> toolCalls;
  final int tokenCount;
  final int elapsedMs;
  final int createdAt;

  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    this.thinking,
    this.imagePaths = const [],
    this.citations = const [],
    this.toolCalls = const [],
    this.tokenCount = 0,
    this.elapsedMs = 0,
    required this.createdAt,
  });

  static int estimateTokens(String text) {
    if (text.trim().isEmpty) return 0;
    return (text.trim().length / 4).ceil();
  }

  ChatMessage copyWith({
    String? content,
    String? thinking,
    List<String>? imagePaths,
    List<RagCitation>? citations,
    List<ToolCallRecord>? toolCalls,
    int? tokenCount,
    int? elapsedMs,
  }) {
    return ChatMessage(
      id: id,
      conversationId: conversationId,
      role: role,
      content: content ?? this.content,
      thinking: thinking ?? this.thinking,
      imagePaths: imagePaths ?? this.imagePaths,
      citations: citations ?? this.citations,
      toolCalls: toolCalls ?? this.toolCalls,
      tokenCount: tokenCount ?? this.tokenCount,
      elapsedMs: elapsedMs ?? this.elapsedMs,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toDbMap() => {
        'id': id,
        'conversation_id': conversationId,
        'role': role,
        'content': content,
        'thinking': thinking ?? '',
        'images_json': jsonEncode(imagePaths),
        'citations_json': jsonEncode(citations.map((c) => c.toJson()).toList()),
        'tools_json': jsonEncode(toolCalls.map((t) => t.toJson()).toList()),
        'token_count': tokenCount,
        'elapsed_ms': elapsedMs,
        'created_at': createdAt,
      };

  factory ChatMessage.fromDbMap(Map<String, dynamic> map) {
    List<String> imgs = [];
    List<RagCitation> cites = [];
    List<ToolCallRecord> tools = [];
    try {
      final d = jsonDecode(map['images_json'] as String? ?? '[]');
      if (d is List) imgs = d.map((e) => '$e').toList();
    } catch (_) {}
    try {
      final d = jsonDecode(map['citations_json'] as String? ?? '[]');
      if (d is List) {
        cites = d
            .whereType<Map<String, dynamic>>()
            .map(RagCitation.fromJson)
            .toList();
      }
    } catch (_) {}
    try {
      final d = jsonDecode(map['tools_json'] as String? ?? '[]');
      if (d is List) {
        tools = d
            .whereType<Map<String, dynamic>>()
            .map(ToolCallRecord.fromJson)
            .toList();
      }
    } catch (_) {}
    final th = map['thinking'] as String?;
    final contentStr = '${map['content'] ?? ''}';
    final tok = (map['token_count'] as num?)?.toInt() ?? 0;
    return ChatMessage(
      id: '${map['id'] ?? ''}',
      conversationId: '${map['conversation_id'] ?? ''}',
      role: '${map['role'] ?? 'user'}',
      content: contentStr,
      thinking: (th != null && th.isNotEmpty) ? th : null,
      imagePaths: imgs,
      citations: cites,
      toolCalls: tools,
      tokenCount: tok > 0 ? tok : estimateTokens(contentStr),
      elapsedMs: (map['elapsed_ms'] as num?)?.toInt() ?? 0,
      createdAt: (map['created_at'] as num?)?.toInt() ?? 0,
    );
  }
}

class UserProfile {
  final String name;
  final String roleTitle;
  final String organization;
  final String? avatarPath;

  const UserProfile({
    this.name = 'Engineer',
    this.roleTitle = 'Instrumentation & Automation',
    this.organization = 'IAUTEC Local',
    this.avatarPath,
  });

  UserProfile copyWith({
    String? name,
    String? roleTitle,
    String? organization,
    String? avatarPath,
  }) {
    return UserProfile(
      name: name ?? this.name,
      roleTitle: roleTitle ?? this.roleTitle,
      organization: organization ?? this.organization,
      avatarPath: avatarPath ?? this.avatarPath,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'roleTitle': roleTitle,
        'organization': organization,
        'avatarPath': avatarPath,
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        name: '${json['name'] ?? 'Engineer'}',
        roleTitle: '${json['roleTitle'] ?? 'Instrumentation & Automation'}',
        organization: '${json['organization'] ?? 'IAUTEC Local'}',
        avatarPath: json['avatarPath'] as String?,
      );
}
