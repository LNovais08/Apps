# flet-firebase-messaging

Local Android Flet service used by the Agendamentos app to register its current
Firebase Cloud Messaging (FCM) token and report foreground notifications.

## Requirements

- Flet 1.0.5 or later
- Android app configured with Firebase; enable the Anonymous sign-in provider
- A public HTTPS URL for the Agendamentos API

The service sends the FID (as a stable installation identifier), current FCM
token, and Firebase anonymous ID token to `POST /devices`. FCM token refreshes
update the existing installation's token. It does not embed or send the API's
administrative key.

## Development

From `Sistemas_Python/Agendamentos`, install the local package:

```powershell
pip install -e extensions/flet_firebase_messaging
```

The Dart implementation must be compiled into a custom Flet client. For Android,
use `flet debug android -d <device-id>` or build an APK with `flet build apk`.
The standard client used by a plain `flet run` does not include this extension.

The app's integration example is in `app.py`; activate it with
`FirebaseMessaging.register("https://your-api.example.com")`.
