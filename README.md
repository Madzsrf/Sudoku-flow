# Sudoku Flow — Premium update

This update keeps the existing Sudoku puzzle generator and offline save format, and adds a home-first experience with a cleaner gameplay screen.

## What's included

- **Home screen:** Start a new puzzle or resume the unfinished one saved on this device.
- **Records:** Games started/completed, win rate, lifetime score, high score, current and longest streaks, mistakes, hints, total time in completed games, and best times by difficulty.
- **Live scoring:** Correct entries earn points immediately. Completing a row, column, or 3×3 box adds a one-time bonus. Mistakes and hints cost points; a speed bonus is added on completion.
- **Minimal number pad:** Two rows in the exact order `1 2 3 4 5` and `6 7 8 9 X`. The round **X** key erases the selected cell.
- **In-game settings panel:** Undo, Notes mode, Hint, Auto-fill notes, pause/resume, highlighting, timer, mistake checking, haptics, and animation preferences are inside the gear/settings panel. The gameplay screen itself only shows the board, status, settings and number pad.
- **Completion effects:** Rows, columns and 3×3 boxes pulse when solved; the completed puzzle gets a trophy/confetti celebration.
- **Theme studio and unlimited presets:** Customize the six theme colors and save as many named presets as you like. Apply, rename, or delete presets.
- **Offline persistence:** Current puzzle, score, stats, preferences and presets are saved locally.

## Install this update into the existing Windows project

1. Make a backup of your current `sudoku_flow` folder.
2. Extract this ZIP **into the existing project folder**:
   `D:\madz\apps\Simple Sudoku\sudoku_flow`
   Allow files to be overwritten. The archive intentionally does not contain `android/local.properties`, so your local Flutter/Android SDK paths stay intact.
3. Open PowerShell in the project folder and run:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\rebuild_windows.ps1
   ```

4. The release APK will be created at:

   `build\app\outputs\flutter-apk\app-release.apk`

Close Android Studio first, then run the script. It stops Gradle, removes only generated build/cache folders (`build`, `.dart_tool`, and `android/.gradle`), sets `PUB_CACHE` to a project-local `.pub-cache` folder on the same drive, fetches dependencies, and builds the release APK. The original archive showed your project on `D:` while the default Pub cache was under `C:\Users\...`; this cross-drive layout is a known trigger for the exact Kotlin cache-closing error. Using a same-drive Pub cache addresses that likely cause. It does not delete your source code or your app's on-device saved game data.

## Manual build

```powershell
flutter clean
cd android
.\gradlew.bat --stop
cd ..
Remove-Item -Recurse -Force .\android\.gradle -ErrorAction SilentlyContinue
flutter pub get
flutter build apk --release
```

## Notes

- The Android application ID remains `com.example.sudoku_flow`; this is important for updating the currently installed app without changing its local app data.
- Dart Pub documents `PUB_CACHE` as the supported way to choose the package-cache directory. This script sets it only for this build session; it does not permanently change Windows environment settings.
- This source update has been prepared from the project you uploaded. I could not run a Windows Flutter/Android release build in this environment, so run the supplied build script on your PC and share the first error block if Gradle still fails.
