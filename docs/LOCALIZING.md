# Translating OpenNotch

OpenNotch ships in English, Spanish, French, German, Brazilian Portuguese, Italian, Japanese and Simplified
Chinese. The translations were written by an AI model and have not been reviewed by native speakers, so
corrections are very welcome, and so are new languages.

## How it works

Every string in the app is an English phrase. That phrase is the key: `Resources/Localization/<code>.lproj/Localizable.strings`
maps it to the translation, and a phrase with no entry simply shows in English. There is nothing to compile
besides running `scripts/build.sh`, which copies the folders into the app.

```
"Open or close the notch" = "Abrir o cerrar el notch";
```

Placeholders (`%@` text, `%d` number, `%%` a literal percent sign) must appear in the translation. When the
order differs, number them: `"Copied %d of %d to %@" = "%2$d 件中 %1$d 件を %3$@ にコピーしました";`.

## Fix or extend a language

1. Open `Resources/Localization/<code>.lproj/Localizable.strings` and edit the right-hand side.
2. See what is still missing: `python3 scripts/extract-strings.py --check <code>`.
3. Add the missing lines, run `plutil -lint` on the file, then `bash scripts/build.sh` and open the app.
   To preview a language without changing your Mac's: `dist/OpenNotch.app/Contents/MacOS/OpenNotch --capture-ui build-logs/ui-xx -AppleLanguages "(xx)"`
   renders every screen into PNGs.

## Add a new language

1. Copy an existing folder to `Resources/Localization/<code>.lproj` (use Apple's codes: `nl`, `ko`, `pt-BR`, `zh-Hans`).
2. Translate the values.
3. Add the code to `CFBundleLocalizations` in `Resources/Info.plist` and to `AppLanguage.supported` in
   `Sources/NotchCore/Localization.swift` (the name is shown in the language picker, in that language).

## Adding strings in code

Use plain literals in SwiftUI (`Text("Hello")`, `Button("Save")`, `.help("...")`), which are looked up
automatically. For a `String` value use `loc("...")`, and for values `loc("Moved %d items", count)`.
Never put a name the user typed (a track, a note, a device) through `loc`. Run `scripts/extract-strings.py` to list
every key the extractor finds.
