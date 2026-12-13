# running_raid_frontend

A new Flutter project.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.

## Deploy to Firebase Hosting (HTTPS)

Firebase Hosting provisions HTTPS for the deployed site. From this directory:

1. Install the Firebase CLI and sign in: `npm install -g firebase-tools`, then `firebase login`.
2. Select your Firebase project: `firebase use --add`.
3. Build and deploy the web app:

   ```sh
   flutter build web
   firebase deploy --only hosting
   ```

Open the `web.app` URL printed after deployment on iPhone Safari and allow location
access when prompted. The Hosting configuration also allows geolocation for this
site's own origin.
