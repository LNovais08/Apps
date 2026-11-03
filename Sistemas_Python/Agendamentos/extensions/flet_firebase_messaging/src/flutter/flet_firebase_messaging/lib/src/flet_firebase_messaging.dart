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
  StreamSubscription<fcm.RemoteMessage>? _messageSubscription;
  String? _apiUrl;
  String? _registeredFid;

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

    final fid = await FirebaseInstallations.instance.getId();
    await _registerFid(fid);
    _listenForUpdates();
  }

  Future<void> _registerFid(String fid) async {
    if (fid == _registeredFid) {
      return;
    }

    final apiUrl = _apiUrl;
    if (apiUrl == null) {
      return;
    }

    final user = FirebaseAuth.instance.currentUser ??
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
          body: jsonEncode({"fid": fid}),
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        "A API recusou o cadastro do dispositivo "
        "(${response.statusCode}): ${response.body}",
      );
    }

    _registeredFid = fid;
    control.triggerEvent("registered", {"fid": fid});
  }

  void _listenForUpdates() {
    _messageSubscription ??= fcm.FirebaseMessaging.onMessage.listen(
      (message) {
        control.triggerEvent("notification", {
          "title": message.notification?.title,
          "body": message.notification?.body,
        });
      },
      onError: (Object error) => _emitError(error),
    );

    _installationSubscription ??=
        FirebaseInstallations.instance.onIdChange.listen(
      (fid) {
        unawaited(
          _registerFid(fid).catchError((Object error) {
            _emitError(error);
          }),
        );
      },
      onError: (Object error) => _emitError(error),
    );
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
    super.dispose();
  }
}
