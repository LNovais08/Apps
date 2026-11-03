# FirebaseMessaging

`FirebaseMessaging` is a Flet service. Its `register(api_url)` method requests
notification permission, signs in anonymously to Firebase, and registers the
Firebase Installation ID (FID) with the API.

Event handlers:

- `on_registered`: the API accepted the device registration.
- `on_error`: permission, Firebase, or API registration failed.
- `on_notification`: a push notification arrived while the app was in the foreground.
