class NordicDfuCoordinator {
  NordicDfuCoordinator._();

  static bool _inProgress = false;

  static bool get inProgress => _inProgress;

  static void markStarted() {
    _inProgress = true;
  }

  static void markFinished() {
    _inProgress = false;
  }
}
