class StripeSetupSession {
  final String setupIntentClientSecret;
  final String setupIntentId;

  const StripeSetupSession({
    required this.setupIntentClientSecret,
    required this.setupIntentId,
  });

  factory StripeSetupSession.fromJson(Map<String, dynamic> json) =>
      StripeSetupSession(
        setupIntentClientSecret: json['setupIntentClientSecret'] as String,
        setupIntentId: json['setupIntentId'] as String,
      );
}
