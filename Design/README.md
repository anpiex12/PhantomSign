# Design

`brand-reference.png` is the visual reference for PhantomSign's branding. It was created with an AI image generator; its embedded Content Credentials (C2PA) say so and are kept unchanged.

- **Left:** the app icon artwork (hooded phantom with violet eyes holding an APK file).
- **Right:** the loading-screen layout. The app's loading screen is built in SwiftUI
  (`App/UserInterface/Launch/SplashView.swift`); its text is in English, the default app language.

`Tools/make_brand_assets.py` turns the left half into:

| File | Use |
|---|---|
| `App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png` | App icon: 1024 × 1024, opaque, square. iOS adds the rounded corners. |
| `App/Resources/Assets.xcassets/BrandGlyph.imageset/BrandGlyph.png` | Logo with transparent background: loading screen, Home, Settings, About. |

Run `python Tools/make_brand_assets.py` after changing the reference (needs NumPy and Pillow).

## Attribution

The Android robot shown on the APK file is reproduced or modified from work created
and shared by Google and used according to terms described in the
[Creative Commons 3.0 Attribution License](https://creativecommons.org/licenses/by/3.0/).
