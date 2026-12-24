/// The capture screen's background sync: run after a save, on launch, and
/// whenever the app gains or loses focus.
part of 'capture_screen.dart';

extension _CaptureAutoSync on _CaptureScreenState {
  /// Background sync, then an image reconcile over the notes it produced.
  /// The reconcile runs even when sync is skipped (unconfigured, offline):
  /// images have their own login and must still upload and prefetch.
  ///
  /// A call during a running pass is queued, not dropped: that pass may have
  /// exported the log before the note this call is about was saved.
  Future<void> _autoSync() async {
    if (_autoSyncing) {
      _autoSyncAgain = true;
      return;
    }
    _autoSyncing = true;
    try {
      do {
        _autoSyncAgain = false;
        await _autoSyncPass();
      } while (_autoSyncAgain && mounted);
    } finally {
      _autoSyncing = false;
    }
    await _reconcileImages();
  }

  /// Best-effort background sync: no snackbar, skips when unconfigured. Every
  /// failure, a stuck request included, lands in the status line so drift
  /// can't go unnoticed for days.
  Future<void> _autoSyncPass() async {
    final settings = _settings;
    if (siteApp || settings == null) return;
    final sent = _live.marks;
    try {
      // The limit covers the sign-in too: it runs under the same guard.
      final outcome = await _runIfConfigured(
        settings,
      ).timeout(CaptureScreen.autoSyncTimeout);
      if (outcome == null) return;
      if (outcome.ok) {
        _adoptReconciledSettings(outcome.reconciled);
        // Only a full pass that reached Firebase replaces the live entries.
        if (outcome.uploaded) await _live.settle(sent);
        // The first pass on a new device is what stores the key live needs.
        if (mounted && _inForeground) _live.start();
      }
      _logEvent(
        'sync_result',
        params: {
          'ok': outcome.ok,
          'auto': true,
          if (outcome.ok) 'detail': outcome.detail,
        },
      );
    } on Object catch (e) {
      // The runner reports its own exceptions; this is a stuck pass, or a
      // sign-in that threw before the runner started.
      await _syncStatus.record(ok: false, detail: '$e', live: mounted);
      _logEvent('sync_result', params: {'ok': false, 'auto': true});
    }
  }

  /// Sends the saved note by itself first: the full pass is megabytes, and
  /// packing them would hold the note back.
  Future<void> _syncSaved() async {
    await _live.flush().timeout(CaptureScreen.liveLimit, onTimeout: () {});
    if (mounted) await _autoSync();
  }

  bool get _inForeground =>
      WidgetsBinding.instance.lifecycleState != AppLifecycleState.paused;

  /// One sync run, or null when no backend is connected.
  Future<CaptureSyncOutcome?> _runIfConfigured(SyncSettings settings) async {
    // Either backend counts. `isConfigured` means "has a GitHub token", so
    // gating on it alone silently skips every sync on a device connected only
    // to Firebase -- and once the mirror is retired that is every device.
    if (!settings.isConfigured && await openFirebase() == null) return null;
    return await _runner.run(
      settings: settings,
      appSettings: widget.appSettings.value,
      live: () => mounted,
    );
  }
}
