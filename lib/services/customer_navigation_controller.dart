import 'package:flutter/widgets.dart';

/// Tells the existing navigation shell to select Services. It does not create
/// another MainNavigation/AuthGate or change provider availability.
class CustomerNavigationController extends ChangeNotifier {
  static final instance = CustomerNavigationController();

  void showServices() => notifyListeners();

  void returnToServices(BuildContext context) {
    showServices();
    Navigator.of(context).popUntil((route) => route.isFirst);
  }
}
