import 'dart:async';
import 'dart:convert';

import 'package:firebase_app_installations/firebase_app_installations.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart' as fcm;
import 'package:flet/flet.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class FirebaseMessagingService extends FletService {
  StreamSubscription<String>? _installationSubscription;
  StreamSubscription<String>? _tokenSubscription;
  StreamSubscription<fcm.RemoteMessage>? _messageSubscription;
  String? _apiUrl;
  String? _registeredFid;
  String? _registeredToken;
  Future<void> _registrationQueue = Future<void>.value();

  FirebaseMessagingService({required super.control});

  @override
  void init() {
    super.init();
    control.addInvokeMethodListener(_invokeMethod);
  }

  Future<dynamic> _invokeMethod(String name, dynamic args) async {
    if (name != "register") {
      throw ArgumentError("Unknown FirebaseMessaging method: $name");
    }

    final apiUrl = args is Map ? args["api_url"] : null;
    if (apiUrl is! String || apiUrl.isEmpty) {
      throw ArgumentError("A URL da API é obrigatória.");
    }

    _apiUrl = apiUrl;
    try {
      await _initializeAndRegister();
    } catch (error) {
      _emitError(error);
      rethrow;
    }
  }

  Future<void> _initializeAndRegister() async {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }

    final permission = await fcm.FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    if (permission.authorizationStatus == fcm.AuthorizationStatus.denied) {
      throw StateError("A permissão para notificações foi negada.");
    }

    _listenForUpdates();
    await _registerDevice();
  }

  Future<void> _registerDevice([String? refreshedToken]) {
    final registration = _registrationQueue
        .catchError((Object _) {})
        .then((_) => _registerDeviceNow(refreshedToken));
    _registrationQueue = registration;
    return registration;
  }

  Future<void> _registerDeviceNow([String? refreshedToken]) async {
    final apiUrl = _apiUrl;
    if (apiUrl == null) {
      return;
    }

    final fid = await FirebaseInstallations.instance.getId();
    final token =
        refreshedToken ?? await fcm.FirebaseMessaging.instance.getToken();
    if (token == null || token.isEmpty) {
      throw StateError(
        "O Firebase não retornou um token FCM para este dispositivo.",
      );
    }
    if (fid == _registeredFid && token == _registeredToken) {
      return;
    }

    final user =
        FirebaseAuth.instance.currentUser ??
        (await FirebaseAuth.instance.signInAnonymously()).user;
    if (user == null) {
      throw StateError("Não foi possível criar a sessão anônima do Firebase.");
    }

    final idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw StateError(
        "Não foi possível obter o token de autenticação Firebase.",
      );
    }

    final response = await http
        .post(
          Uri.parse("$apiUrl/devices"),
          headers: {
            "Authorization": "Bearer $idToken",
            "Content-Type": "application/json",
          },
          body: jsonEncode({"fid": fid, "fcm_token": token}),
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        "A API recusou o cadastro do dispositivo "
        "(${response.statusCode}): ${response.body}",
      );
    }

    _registeredFid = fid;
    _registeredToken = token;
    control.triggerEvent("registered", {"fid": fid});
  }

  void _listenForUpdates() {
    _tokenSubscription ??= fcm.FirebaseMessaging.instance.onTokenRefresh.listen(
      (token) {
        unawaited(
          _registerDevice(token).catchError((Object error) {
            _emitError(error);
          }),
        );
      },
      onError: (Object error) => _emitError(error),
    );

    _messageSubscription ??= fcm.FirebaseMessaging.onMessage.listen((message) {
      control.triggerEvent("notification", {
        "title": message.notification?.title,
        "body": message.notification?.body,
      });
    }, onError: (Object error) => _emitError(error));

    _installationSubscription ??= FirebaseInstallations.instance.onIdChange
        .listen((_) {
          unawaited(
            _registerDevice().catchError((Object error) {
              _emitError(error);
            }),
          );
        }, onError: (Object error) => _emitError(error));
  }

  void _emitError(Object error) {
    debugPrint("FirebaseMessagingService: $error");
    control.triggerEvent("error", {"message": error.toString()});
  }

  @override
  void dispose() {
    control.removeInvokeMethodListener(_invokeMethod);
    unawaited(_messageSubscription?.cancel() ?? Future<void>.value());
    unawaited(_installationSubscription?.cancel() ?? Future<void>.value());
    unawaited(_tokenSubscription?.cancel() ?? Future<void>.value());
    super.dispose();
  }
}
