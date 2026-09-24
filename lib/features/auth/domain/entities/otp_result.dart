import 'auth_user.dart';

sealed class OtpResult {
  const OtpResult();
}

class OtpSession extends OtpResult {
  final AuthUser user;
  const OtpSession(this.user);
}

class OtpCompleteProfile extends OtpResult {
  final String registrationToken;
  const OtpCompleteProfile(this.registrationToken);
}
