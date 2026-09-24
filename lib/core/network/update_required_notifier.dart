import 'package:flutter/foundation.dart';

// Once this build is rejected, navigation cannot dismiss the update requirement.
final updateRequiredNotifier = ValueNotifier<bool>(false);

bool isAppTokenRejected(int? status, dynamic data) =>
    status == 403 &&
    data is Map &&
    data['error'] == 'FORBIDDEN' &&
    data['message'] == 'Invalid Token';
