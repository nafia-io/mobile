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

class StripePaymentIntentSession {
  final String paymentIntentClientSecret;
  final String paymentIntentId;

  const StripePaymentIntentSession({
    required this.paymentIntentClientSecret,
    required this.paymentIntentId,
  });

  factory StripePaymentIntentSession.fromJson(Map<String, dynamic> json) =>
      StripePaymentIntentSession(
        paymentIntentClientSecret: json['paymentIntentClientSecret'] as String,
        paymentIntentId: json['paymentIntentId'] as String,
      );
}
