import 'package:flutter/foundation.dart';

import '../models/access_credential.dart';

class AccessSession extends ChangeNotifier {
  AccessSession._();
  static final instance = AccessSession._();

  AccessCredential? _credential;

  AccessCredential? get credential => _credential;

  bool get hasCredential {
    final c = _credential;
    return c != null && c.raw.trim().isNotEmpty;
  }

  void setCredential(AccessCredential credential) {
    _credential = credential;
    notifyListeners();
  }

  void clear() {
    _credential = null;
    notifyListeners();
  }
}
