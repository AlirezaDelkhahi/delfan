class DelfanException implements Exception {
  const DelfanException(this.message);

  final String message;

  @override
  String toString() => 'DelfanException: $message';
}

class DelfanNetworkException extends DelfanException {
  const DelfanNetworkException(super.message);

  @override
  String toString() => 'DelfanNetworkException: $message';
}

class DelfanApiException extends DelfanException {
  const DelfanApiException(super.message);

  @override
  String toString() => 'DelfanApiException: $message';
}

class DelfanAuthException extends DelfanException {
  const DelfanAuthException(super.message);

  @override
  String toString() => 'DelfanAuthException: $message';
}

class VpnBlockedException extends DelfanApiException {
  const VpnBlockedException({
    required this.allowValue,
    String? message,
  }) : super(
         message ??
             'Access blocked by server (allow=$allowValue). Please disable your VPN/proxy and retry.',
       );

  final String allowValue;
}

class VipRequiredException extends DelfanAuthException {
  const VipRequiredException([
    super.message = 'This link requires an active VIP subscription.',
  ]);
}

class DisabledLinkException extends DelfanApiException {
  const DisabledLinkException({
    required this.flag,
    required this.mode,
    String? message,
  }) : super(
         message ??
             "Playback mode '$mode' is disabled for this link (flag=$flag).",
       );

  final String flag;
  final String mode;
}
