import 'package:flutter/material.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';
import 'pref_service.dart';

/// Centralized service isolating and wrapping all OneSignal SDK interactions.
///
/// Follows the OneSignal Integration specification:
/// - Encapsulates all OneSignal SDK calls (no direct OneSignal calls elsewhere).
/// - Manages user identity (login/logout), email/SMS subscriptions, tags, and logging.
/// - Retains the push subscription observer in application memory.
/// - Validates server-assigned subscription IDs (filtering out 'local-' placeholders).
/// - Displays the required Push Subscription Verification Dialog once, gating permission requests.
class OneSignalService {
  /// OneSignal App ID provided for this application
  static const String appId = '8eaf2597-8ab0-4cc4-9a2b-ac8040d1a021';

  /// Navigation key used to present dialogs from anywhere in the application
  static GlobalKey<NavigatorState>? navigatorKey;

  /// Retained push subscription observer to prevent premature garbage collection
  static OnPushSubscriptionChangeObserver? _subscriptionObserver;

  static bool _isInitialized = false;
  static bool _observerRegistered = false;
  static bool _dialogShown = false;

  /// Whether the service has been initialized
  static bool get isInitialized => _isInitialized;

  // ===========================================================================
  // INITIALIZATION & SUBSCRIPTION OBSERVER
  // ===========================================================================

  /// Initialize OneSignal SDK, set up observers, and sync existing session.
  static Future<void> initialize({GlobalKey<NavigatorState>? navKey}) async {
    if (navKey != null) {
      navigatorKey = navKey;
    }

    if (_isInitialized) return;

    // Configure logging: warn for release, verbose for debug analysis
    OneSignal.Debug.setLogLevel(OSLogLevel.verbose);

    // Initialize OneSignal with App ID
    await OneSignal.initialize(appId);
    _isInitialized = true;

    // Register push subscription observer and evaluate current subscription state
    _setupPushSubscriptionObserver();

    // Register notification display and click event listeners
    OneSignal.Notifications.addForegroundWillDisplayListener((event) {
      debugPrint('[OneSignalService] Push received in foreground: ${event.notification.title} - ${event.notification.body}');
    });

    OneSignal.Notifications.addClickListener((event) {
      debugPrint('[OneSignalService] Push clicked: ${event.notification.title} - ${event.notification.body}');
    });

    // Re-link user identity if user is already logged in
    try {
      final isLoggedIn = await PrefService.isLoggedIn();
      if (isLoggedIn) {
        final userId = await PrefService.getUserId();
        if (userId != null && userId.isNotEmpty && !userId.contains('@')) {
          await login(userId);
        }
      }
    } catch (e) {
      debugPrint('[OneSignalService] Error syncing existing session: $e');
    }
  }

  /// Registers and retains the push subscription observer, checking for a server-assigned ID.
  static void _setupPushSubscriptionObserver() {
    if (_observerRegistered) return;
    _observerRegistered = true;

    // Retain observer callback in a static variable (OneSignal holds observers weakly)
    _subscriptionObserver = (OSPushSubscriptionChangedState state) {
      final newId = state.current.id;
      _evaluateSubscriptionId(newId);
    };

    OneSignal.User.pushSubscription.addObserver(_subscriptionObserver!);

    // Evaluate subscription ID immediately at registration time (in case it is already assigned)
    final immediateId = OneSignal.User.pushSubscription.id;
    _evaluateSubscriptionId(immediateId);
  }

  /// Checks if subscription ID is real and server-assigned (non-empty and not 'local-').
  static bool isServerAssignedId(String? id) {
    if (id == null) return false;
    final trimmed = id.trim();
    if (trimmed.isEmpty) return false;
    if (trimmed.startsWith('local-')) return false;
    return true;
  }

  /// Evaluates subscription ID and triggers the verification dialog if eligible.
  static void _evaluateSubscriptionId(String? subscriptionId) {
    if (!isServerAssignedId(subscriptionId)) {
      return;
    }

    if (_dialogShown) return;

    // Check persistent storage to ensure the verification dialog is shown exactly once
    if (PrefService.isOneSignalVerificationShown()) {
      _dialogShown = true;
      return;
    }

    _dialogShown = true;
    PrefService.setOneSignalVerificationShown(true);

    _showVerificationDialog();
  }

  static int _dialogRetryCount = 0;
  static const int _maxDialogRetries = 10;

  /// Presents the required OneSignal Push Subscription Verification Dialog.
  static void _showVerificationDialog() {
    void tryShow() {
      final context = navigatorKey?.currentContext;
      if (context != null && context.mounted) {
        showAdaptiveDialog(
          context: context,
          barrierDismissible: false,
          builder: (BuildContext dialogContext) {
            return AlertDialog.adaptive(
              title: const Text('Your OneSignal SDK integration is complete!'),
              content: const Text(
                'You can now send Push Notifications & In-App Messages through OneSignal. Tap below to enable push notifications.',
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    requestPushPermission();
                  },
                  child: const Text('Got it'),
                ),
              ],
            );
          },
        );
      } else if (navigatorKey != null && _dialogRetryCount < _maxDialogRetries) {
        _dialogRetryCount++;
        Future.delayed(const Duration(milliseconds: 500), tryShow);
      }
    }

    if (navigatorKey == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => tryShow());
  }

  // ===========================================================================
  // USER IDENTITY (LOGIN / LOGOUT)
  // ===========================================================================

  /// Login user under external ID. Switches user context within OneSignal.
  static Future<void> login(String externalId) async {
    final cleanId = externalId.trim();
    if (cleanId.isEmpty || cleanId.contains('@')) {
      debugPrint('[OneSignalService] Skipped login with invalid UserID: $externalId. External ID must be a valid non-email UserID.');
      return;
    }
    if (!_isInitialized) return;
    try {
      await OneSignal.login(cleanId);
    } catch (e) {
      debugPrint('[OneSignalService] Error logging in: $e');
    }
  }

  /// Logout user from OneSignal. Switches back to an anonymous device-scoped user.
  static Future<void> logout() async {
    if (!_isInitialized) return;
    try {
      await OneSignal.logout();
    } catch (e) {
      debugPrint('[OneSignalService] Error logging out: $e');
    }
  }

  /// Retrieves the current user's external ID (null if anonymous).
  static Future<String?> getExternalId() async {
    return await OneSignal.User.getExternalId();
  }

  /// Retrieves the current user's OneSignal ID.
  static Future<String?> getOnesignalId() async {
    return await OneSignal.User.getOnesignalId();
  }

  // ===========================================================================
  // EMAIL & SMS SUBSCRIPTIONS
  // ===========================================================================

  /// Add an email subscription to the current user.
  static Future<void> addEmail(String email) async {
    try {
      await OneSignal.User.addEmail(email);
    } catch (e) {
      debugPrint('[OneSignalService] Error adding email: $e');
    }
  }

  /// Remove an email subscription from the current user.
  static Future<void> removeEmail(String email) async {
    try {
      await OneSignal.User.removeEmail(email);
    } catch (e) {
      debugPrint('[OneSignalService] Error removing email: $e');
    }
  }

  /// Add an SMS subscription to the current user.
  static Future<void> addSms(String smsNumber) async {
    try {
      await OneSignal.User.addSms(smsNumber);
    } catch (e) {
      debugPrint('[OneSignalService] Error adding SMS: $e');
    }
  }

  /// Remove an SMS subscription from the current user.
  static Future<void> removeSms(String smsNumber) async {
    try {
      await OneSignal.User.removeSms(smsNumber);
    } catch (e) {
      debugPrint('[OneSignalService] Error removing SMS: $e');
    }
  }

  // ===========================================================================
  // USER TAGS
  // ===========================================================================

  /// Add a single tag for targeting and personalization.
  static Future<void> addTag(String key, String value) async {
    try {
      await OneSignal.User.addTagWithKey(key, value);
    } catch (e) {
      debugPrint('[OneSignalService] Error adding tag: $e');
    }
  }

  /// Add multiple tags for targeting and personalization.
  static Future<void> addTags(Map<String, String> tags) async {
    try {
      await OneSignal.User.addTags(tags);
    } catch (e) {
      debugPrint('[OneSignalService] Error adding tags: $e');
    }
  }

  /// Remove a tag by key.
  static Future<void> removeTag(String key) async {
    try {
      await OneSignal.User.removeTag(key);
    } catch (e) {
      debugPrint('[OneSignalService] Error removing tag: $e');
    }
  }

  /// Remove multiple tags by keys.
  static Future<void> removeTags(List<String> keys) async {
    try {
      await OneSignal.User.removeTags(keys);
    } catch (e) {
      debugPrint('[OneSignalService] Error removing tags: $e');
    }
  }

  /// Retrieve all user tags.
  static Future<Map<String, String>> getTags() async {
    try {
      return await OneSignal.User.getTags();
    } catch (e) {
      debugPrint('[OneSignalService] Error fetching tags: $e');
      return {};
    }
  }

  // ===========================================================================
  // PUSH SUBSCRIPTION & NOTIFICATIONS
  // ===========================================================================

  /// Current push subscription ID assigned to this device.
  static String? get pushSubscriptionId => OneSignal.User.pushSubscription.id;

  /// Current device push token.
  static String? get pushSubscriptionToken => OneSignal.User.pushSubscription.token;

  /// Whether device has opted in to receive push notifications.
  static bool? get isSubscribed => OneSignal.User.pushSubscription.optedIn;

  /// Opt in to push notifications.
  static Future<void> optIn() async {
    await OneSignal.User.pushSubscription.optIn();
  }

  /// Opt out from receiving push notifications.
  static Future<void> optOut() async {
    await OneSignal.User.pushSubscription.optOut();
  }

  /// Whether app currently has system-level push notification permission.
  static bool get hasPushPermission => OneSignal.Notifications.permission;

  /// Request push notification permission from the operating system.
  ///
  /// NOTE: As required by the OneSignal guide, this should ONLY be invoked
  /// upon the user tapping "Got it" on the verification dialog.
  static Future<bool> requestPushPermission({bool fallbackToSettings = true}) async {
    try {
      return await OneSignal.Notifications.requestPermission(fallbackToSettings);
    } catch (e) {
      debugPrint('[OneSignalService] Error requesting permission: $e');
      return false;
    }
  }

  // ===========================================================================
  // LOGGING
  // ===========================================================================

  /// Control console logging verbosity.
  static void setLogLevel(OSLogLevel logLevel) {
    OneSignal.Debug.setLogLevel(logLevel);
  }

  /// Control visual alert dialog logging verbosity.
  static void setAlertLevel(OSLogLevel visualLevel) {
    OneSignal.Debug.setAlertLevel(visualLevel);
  }
}
