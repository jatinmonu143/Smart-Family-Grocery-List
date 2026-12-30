# Smart Family Grocery List · Google Play graphics

The [English (India) listing](listing/en-IN/listing.md) includes the app name, descriptions and initial release notes. Keep the [ASO keyword plan](listing/en-IN/keywords.md) for internal reference.

Open [the gallery](preview/index.html) in a browser. It works offline. Select an image to see its dimensions, file size, accessibility description and original PNG. Use **Compare original** to place a phone screenshot next to the promotional version. Arrow keys move between images. Escape closes the viewer.

## Upload the listing

The Android application ID is `com.smartfamily.grocerylist`. Use this English-language set for the India market. The demo household, stores and spending are fictional. The app calculates the displayed totals in Indian rupees.

Extract [the upload archive](../build/play-store/Smart-Family-Grocery-List-upload.zip) and select its individual PNGs in the corresponding Play Console fields. The ZIP itself is for transport. Keep the numbered order within each device type. Copy descriptions from [alt_text.json](alt_text.json) or the gallery.

| Listing field | Folder | Files | Pixels | Format |
| --- | --- | ---: | --- | --- |
| App icon | [app_icon](app_icon/) | 1 | 512 × 512 | 32-bit RGBA |
| Feature graphic | [feature_graphic](feature_graphic/) | 1 | 1024 × 500 | 24-bit RGB |
| Phone | [screenshots/phone](screenshots/phone/) | 8 | 1080 × 1920 | 24-bit RGB |
| 7-inch tablet | [tablet/7_inch](tablet/7_inch/) | 8 | 1224 × 2176 | 24-bit RGB |
| 10-inch tablet | [tablet/10_inch](tablet/10_inch/) | 8 | 1440 × 2560 | 24-bit RGB |

The [eight raw phone captures](screenshots/raw/) are references for editing. They are excluded from the upload ZIP. The [complete asset archive](../build/play-store/Smart-Family-Grocery-List-play-store-assets.zip) also contains these originals, editable sources, scripts, the report and the gallery. Extract the whole folder to keep the preview links intact. To regenerate, place the folder in the matching Flutter project. Both archives are rebuilt under `build/play-store/` and can be cleared by `flutter clean`.

## Visual direction

The app uses Material 3 with a green primary color (`#16803C`), mint surfaces, teal accents, Android system type and Material icons. Home, Lists, Budget, Family and More lead to the app’s detail screens. The series covers the dashboard, shopping lists, shopping mode, quick add, family profiles, monthly budget, reports and reminders. Family shows local profiles. The listing makes no promise about hosted collaboration.

The store icon uses the original white basket, leaf and checkmark from `assets/images/brand.png`. The green field extends to all edges for Play’s corner treatment. The Android launcher and production screens are unchanged. The phone series uses Montserrat, Newsreader Italic, original produce illustrations and full 9:16 captures. A white rounded border frames each image. There are no additional captions on tablet screens.

Edit the [copy and colors](design_source/campaign.json), [illustration paths](design_source/artwork.py), [layout and export code](scripts/render.py) or [gallery template](design_source/gallery.html). The three device JSON files record native dimensions, AVD profiles and logical viewports. [layout.json](design_source/layout.json) records each promotional text box and screenshot position.

## Regenerate on macOS

From the Flutter project root, run one command.

```sh
./play_store_assets/regenerate.sh
```

The complete run builds an isolated app, boots three disposable emulators sequentially, captures 24 screens, creates the artwork, verifies the results and rebuilds the preview and archives. It replaces generated files. The date, greeting, reminder schedule and chart months follow the emulator clock.

- The verified environment used Apple silicon, Flutter 3.50.0, Dart 3.14, the Android SDK with command-line tools, platform-tools, emulator and the API 35 Google Play ARM64 system image. Set `ANDROID_HOME` if the SDK is outside `~/Library/Android/sdk`. Keep `flutter` and `python3` on PATH.
- Use Python 3.11 or later with venv. The script installs Pillow 13.0.0 into `build/play-tools/python`. Flutter dependencies must be available in the local package cache. On a fresh checkout, run `flutter pub get` once. The first Gradle build may also need network access.
- This Mac uses the installed variable font files `Montserrat-VariableFont_wght.ttf` and `Newsreader-Italic-VariableFont_opsz,wght.ttf` under `~/Library/Fonts`. Other Macs can use the built-in Avenir Next and Georgia Italic fallbacks. Check the gallery if the typefaces change.
- To reuse approved captures, run `./play_store_assets/regenerate.sh --render-only`. To inspect existing images and rebuild the report, gallery and archives, run `./play_store_assets/regenerate.sh --validate-only`.

### Capture isolation

[scripts/build_capture.py](scripts/build_capture.py) stages a temporary copy of the application with the ID `com.smartfamily.grocerylist.playcapture`. The debug-only [Dart entry point](scripts/capture.dart) creates a unique SQLite database and runs the regular GroceryApp, repository, router and screens. It skips live services and notification scheduling. Demo code is outside the production entry point and asset bundle.

[scripts/devices.py](scripts/devices.py) creates new virtual devices under the project’s build folder with Nexus 5X, Nexus 7 (2013) and Nexus 10 hardware profiles. They use custom 9:16 displays. The phone uses Android display densities of 360 and 376 dpi for different routes. Tablets render independently at 612 and 768 logical pixels wide. The script checks the emulator identity and foreground window before screen capture, hides system bars, captures via ADB and closes its temporary devices. No personal device, existing AVD data, Supabase credentials or production database is required. Some scrolling pages naturally continue below the viewport.

## Verification and review

[validation_report.json](validation_report.json) contains the checks, SHA-256 digests, file sizes and per-image status. Validation covers PNG type, transparency, resolution, count, aspect ratio, maximum size, nonblank content, duplicate images, descriptive text length, promotional text area, headline contrast, and a pixel comparison of each framed phone image with its captured source outside the rounded corners.

The current set was inspected as a series for text clearance, genuine content, readable captions, unsupported claims, debug overlays and visible private information. Review new captures again before publishing. Technical validation cannot guarantee Google Play approval. No upload or publication is performed by these scripts.

The checks follow [Google Play preview asset guidance](https://support.google.com/googleplay/android-developer/answer/9866151?hl=en) and the [Google Play icon specification](https://developer.android.com/distribute/google-play/resources/icon-design-specifications).
