import 'package:flutter/foundation.dart';

import '../models/usuario.dart';

/// Estado de sesión: el usuario autenticado (null = mostrar login).
class Session extends ChangeNotifier {
  Usuario? _user;
  Usuario? get user => _user;
  bool get loggedIn => _user != null;

  void setUser(Usuario? u) {
    _user = u;
    notifyListeners();
  }
}
