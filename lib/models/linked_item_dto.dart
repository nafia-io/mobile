class LinkedItemDto {
  final String externalId;
  final bool syncing;
  final List<Map<String, dynamic>> accounts;

  const LinkedItemDto({
    required this.externalId,
    required this.syncing,
    required this.accounts,
  });

  factory LinkedItemDto.fromJson(Map<String, dynamic> json) => LinkedItemDto(
    externalId: json['externalId'] as String,
    syncing: json['syncing'] as bool,
    accounts: (json['accounts'] as List<dynamic>)
        .map((e) => e as Map<String, dynamic>)
        .toList(),
  );
}
