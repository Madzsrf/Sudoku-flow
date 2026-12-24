Copy lib/main.dart and pubspec.yaml into your existing Flutter project, replacing those files. Then run in the project folder:
flutter pub get
flutter analyze
flutter run
To build an APK:
flutter build apk --release
APK: build/app/outputs/flutter-apk/app-release.apk

This is an offline starter release. Puzzle levels use clue-removal targets, not a human-solving difficulty rating. Hints reveal a correct cell; auto notes calculate candidates. Scores and progress are stored locally. No online services or ads.
