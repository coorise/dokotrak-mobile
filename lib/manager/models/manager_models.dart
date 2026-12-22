class CustomerWorkspace {
  final String id;
  final String name;
  final String customerName;
  final String description;
  final int createdAt;
  final int updatedAt;
  final int? lastExportedAt;
  final int catalogCount;
  final int instrumentCount;
  final int fileCount;
  final int ragChunkCount;

  const CustomerWorkspace({
    required this.id,
    required this.name,
    required this.customerName,
    this.description = '',
    required this.createdAt,
    required this.updatedAt,
    this.lastExportedAt,
    this.catalogCount = 0,
    this.instrumentCount = 0,
    this.fileCount = 0,
    this.ragChunkCount = 0,
  });

  CustomerWorkspace copyWith({
    String? name,
    String? customerName,
    String? description,
    int? updatedAt,
    int? lastExportedAt,
    int? catalogCount,
    int? instrumentCount,
    int? fileCount,
    int? ragChunkCount,
  }) =>
      CustomerWorkspace(
        id: id,
        name: name ?? this.name,
        customerName: customerName ?? this.customerName,
        description: description ?? this.description,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        lastExportedAt: lastExportedAt ?? this.lastExportedAt,
        catalogCount: catalogCount ?? this.catalogCount,
        instrumentCount: instrumentCount ?? this.instrumentCount,
        fileCount: fileCount ?? this.fileCount,
        ragChunkCount: ragChunkCount ?? this.ragChunkCount,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'customerName': customerName,
        'description': description,
        'createdAt': createdAt,
        'updatedAt': updatedAt,
        'lastExportedAt': lastExportedAt,
        'catalogCount': catalogCount,
        'instrumentCount': instrumentCount,
        'fileCount': fileCount,
        'ragChunkCount': ragChunkCount,
      };

  factory CustomerWorkspace.fromJson(Map<String, dynamic> j) =>
      CustomerWorkspace(
        id: '${j['id'] ?? ''}',
        name: '${j['name'] ?? 'Untitled Workspace'}',
        customerName: '${j['customerName'] ?? 'Customer'}',
        description: '${j['description'] ?? ''}',
        createdAt: (j['createdAt'] as num?)?.toInt() ?? 0,
        updatedAt: (j['updatedAt'] as num?)?.toInt() ?? 0,
        lastExportedAt: (j['lastExportedAt'] as num?)?.toInt(),
        catalogCount: (j['catalogCount'] as num?)?.toInt() ?? 0,
        instrumentCount: (j['instrumentCount'] as num?)?.toInt() ?? 0,
        fileCount: (j['fileCount'] as num?)?.toInt() ?? 0,
        ragChunkCount: (j['ragChunkCount'] as num?)?.toInt() ?? 0,
      );
}

class ManagedLicenseRecord {
  final String id;
  final String key;
  final String customerName;
  final String? workspaceId;
  final String? workspaceName;
  final bool isPerpetual;
  final int? expiresAtMs;
  final int issuedAtMs;
  final String status; // 'active' | 'revoked'
  final String notes;

  const ManagedLicenseRecord({
    required this.id,
    required this.key,
    required this.customerName,
    this.workspaceId,
    this.workspaceName,
    required this.isPerpetual,
    this.expiresAtMs,
    required this.issuedAtMs,
    this.status = 'active',
    this.notes = '',
  });

  bool get isExpired {
    if (isPerpetual || expiresAtMs == null) return false;
    return DateTime.now().toUtc().millisecondsSinceEpoch > expiresAtMs!;
  }

  String get effectiveStatus {
    if (status == 'revoked') return 'revoked';
    if (isExpired) return 'expired';
    return 'active';
  }

  ManagedLicenseRecord copyWith({
    String? customerName,
    String? workspaceId,
    String? workspaceName,
    String? status,
    String? notes,
  }) =>
      ManagedLicenseRecord(
        id: id,
        key: key,
        customerName: customerName ?? this.customerName,
        workspaceId: workspaceId ?? this.workspaceId,
        workspaceName: workspaceName ?? this.workspaceName,
        isPerpetual: isPerpetual,
        expiresAtMs: expiresAtMs,
        issuedAtMs: issuedAtMs,
        status: status ?? this.status,
        notes: notes ?? this.notes,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'key': key,
        'customerName': customerName,
        'workspaceId': workspaceId,
        'workspaceName': workspaceName,
        'isPerpetual': isPerpetual,
        'expiresAtMs': expiresAtMs,
        'issuedAtMs': issuedAtMs,
        'status': status,
        'notes': notes,
      };

  factory ManagedLicenseRecord.fromJson(Map<String, dynamic> j) =>
      ManagedLicenseRecord(
        id: '${j['id'] ?? ''}',
        key: '${j['key'] ?? ''}',
        customerName: '${j['customerName'] ?? ''}',
        workspaceId: j['workspaceId'] as String?,
        workspaceName: j['workspaceName'] as String?,
        isPerpetual: j['isPerpetual'] == true,
        expiresAtMs: (j['expiresAtMs'] as num?)?.toInt(),
        issuedAtMs: (j['issuedAtMs'] as num?)?.toInt() ?? 0,
        status: '${j['status'] ?? 'active'}',
        notes: '${j['notes'] ?? ''}',
      );
}
