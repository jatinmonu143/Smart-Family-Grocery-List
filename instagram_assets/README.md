# Smart Family Grocery List · Instagram campaign

**Android prelaunch • 48 original layouts • 33 scheduled publications • English master**

[Open the gallery](preview/index.html) or [review the contact sheet](preview/overview.jpg). The gallery works offline when the whole folder is kept together. Select any graphic to see its full PNG, validation result, dimensions, file size, caption, hashtags and accessibility description. The clipboard button copies the complete post caption, including hashtags. Carousel viewers also offer slide-specific copy, slide thumbnails and arrow keys. The profile grid shows the 28 feed, square, Reel and carousel cover posts in reverse publishing order. Stories appear under their own filter.

## Posting files

| Folder | PNGs | Output |
|---|---:|---|
| [Feed](feed_posts/) | 15 | 1080 × 1350, 4:5 |
| [Square](square_posts/) | 5 | 1080 × 1080, 1:1 |
| [Discover the app](carousels/discover_app/) | 6 | 1080 × 1350, 4:5 |
| [How it works](carousels/how_it_works/) | 6 | 1080 × 1350, 4:5 |
| [Why you need it](carousels/why_you_need_it/) | 6 | 1080 × 1350, 4:5 |
| [Stories](stories/) | 5 | 1080 × 1920, 9:16 |
| [Reel covers](reel_covers/) | 5 | 1080 × 1920, 9:16 |

Use [the publishing calendar](marketing/content_calendar.csv) for five suggested slots per week over seven weeks, with the last week partially filled. It is a relative plan with no assumed launch date. [Captions](marketing/captions.md) include the publishing sequence. The JSON files provide [post copy](marketing/captions.json), [carousel captions](marketing/carousel_captions.json), [hashtags](marketing/hashtags.json) and [individual alt text](marketing/alt_text.json). Upload each six-slide campaign in filename order, using one combined caption and separate accessibility text. Reel PNGs are covers for videos. No content has been posted or scheduled.

The India storefront returned HTTP 404 for the declared package on 30 December 2026. The app's public availability could not be confirmed. The launch and download slots therefore invite people to follow for updates. No Play badge, QR code, assumed URL, ratings or install totals are included. When the store listing becomes public, verify the package, region and publisher, replace prelaunch content and review Google's [brand resources](https://developer.android.com/distribute/marketing-tools/brand-guidelines) before adding a store badge. This prelaunch renderer stops if the store URL or publication status is changed without revisiting its copy logic.

## Product and visual identity

[The application analysis](brand_assets/app_analysis.json) records the Android package, theme colors, icon, sources and screenshot hashes. The app helps households plan separate shopping trips, assign errands, check quantities and prices, and see the effect of saved expenses on a monthly budget. Its Flutter Material 3 theme uses Android system sans-serif text, emerald #16803C, mint #DCFCE7 and teal #0F766E. The campaign pairs those colors and the actual app icon with citrus, butter and terracotta accents. The type system uses Bricolage Grotesque, DM Sans, Fraunces Italic and Noto Sans Devanagari. Bundled fonts include their open licenses.

The [illustration prompts](generated_illustrations/prompts.md) document the three original transparent PNGs made using built-in imagegen. The grocery sheet supplies nine cutouts. The two additional illustrations show a shopping trolley and a market scene. HTML and CSS set the composition and phone shells. SVG supplies line icons and accent marks. Playwright exports at native resolution. Pillow handles cutouts, the texture tile, thumbnails, proofs and file validation. Regeneration uses the saved originals and does not need a generation service, credentials or a paid API.

## Screens and privacy

Eight 1080 × 1920 Android screenshots were freshly captured using the project's isolated demo APK and a disposable API 35 emulator. The fictional Rao family fixture uses INR, no login and no real household data. Seven screens matched the existing Google Play captures byte for byte. Only the time-of-day greeting differed on the dashboard. Local lists work without a sign-in. The campaign does not promise that linked data remains local, that a live Supabase service is deployed, or that all files are encrypted. See [capture metadata](raw_screenshots/capture.json) and [reviewed source hashes](brand_assets/reviewed_captures.json).

## Rebuild on macOS

Run from the Flutter project root with Node.js 20+, npm, Python 3.10+ and Chrome installed. Set CHROME_PATH for a different local Chromium executable. The command reuses the existing Play graphics tools or installs missing Pillow and Playwright Core dependencies under the project's build folder. The included raw images are sufficient for normal exports. The complete editable ZIP can be extracted to a new directory for rendering without a Flutter SDK.

```bash
./generate_instagram_assets.sh
open instagram_assets/preview/index.html
```

- `./generate_instagram_assets.sh --proof-locales` renders and packages Hindi and Hinglish alongside the default English edition. It leaves the extra proof PNGs in `build/ig/proof-hi` and `build/ig/proof-hinglish`.
- `IG_LANGUAGE=hi ./generate_instagram_assets.sh` or `IG_LANGUAGE=hinglish ./generate_instagram_assets.sh` replaces the working PNGs and gallery with that language. Rerun the default command to restore English. The source UI remains English, matching the real app. Translated layouts, captions and calls to action are maintained in [marketing/locales](marketing/locales/).
- `./generate_instagram_assets.sh --validate-only` rechecks the current outputs using the last render's geometry in `build/ig` and rebuilds the gallery and archives.
- `./generate_instagram_assets.sh --capture` also rebuilds and captures the demo in a disposable AVD using the original Flutter project, `play_store_assets/scripts`, Flutter, Java, Android platform tools and the API 35 Google Play ARM64 image. It leaves existing user devices and Play assets alone. New variations in dates, demo values or greetings change the source hashes. Inspect any flagged capture before accepting its hash from `brand_assets/app_analysis.json` into `brand_assets/reviewed_captures.json` and rerunning. Keep real device images out of the workflow.

The [archives](../instagram_packages/) separate posting files from the source package. Keep the full editable folder together for the offline gallery. The render command writes local files only.

## Editing layouts

Edit [config.json](config.json) for identity, features, palette, fonts, screenshots, language, availability, campaign order, titles, headlines, subtitles, calls to action and captions. A vertical bar marks a deliberate headline line break. The named theme arrays contain two gradient colors, body ink, accent ink and a decorative shape color.

[The artboard](design_templates/post.html), [styles](design_templates/post.css) and [layout components](design_templates/templates.js) are shared across formats. The launch uses scene, feature highlights use side or sideR, the phone component is shared across stage, cover, problem and duo, and benefits use receipt or steps. Promo highlights the app icon. The carousel wrapper adds slide numbers and a progress indicator. Story and cover positioning protects the central content from overlays. Reuse with another Flutter app by replacing app details, licensed artwork, source screenshots, copy, content-specific feature checks and the fixture adapter. The default set and QA counts reflect this 48-image brief.

## Quality review

See [validation results](validation_report.json), [square Reel proof](preview/reels-square.jpg) and [3:4 Reel proof](preview/reels-portrait.jpg). The checks cover the 48 promotional PNGs only. The report measures text contrast against the gradient endpoints and records native browser geometry, device ratios, file sizes and SHA-256 hashes. Full-frame layout checks cover brand, copy, CTA and phone bounds. Decorative fruit intentionally extends beyond the upper and lower edges of some vertical compositions. The Story layout reserves at least 238 px above and 290 px below key material. Reel headlines stay inside a centered square. Preview real profile crops before publishing, especially for square posts.

Visual review covered the contact sheets, all slide sequences, phone images and vertical previews. Check the wording and framing again after editing. The gallery test exercises category filters, profile view, search, carousel navigation, copied text and downloads at 1440 and 390 px. Its clipboard test uses an in-memory substitute.
