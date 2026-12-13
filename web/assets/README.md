# Local dashboard type and icons

Both WOFF2 fonts come from Google Fonts. No requests to Google are needed at runtime.

- [Google Sans Flex](https://fonts.googleapis.com/css2?family=Google+Sans+Flex:opsz,wght@6..144,100..1000&display=swap) uses the Latin subset, weight 100–1000 and optical size 6–144. The SIL Open Font License is in [google-sans-flex-OFL.txt](google-sans-flex-OFL.txt).
- [Material Symbols Rounded](https://github.com/google/material-design-icons) uses the Apache License 2.0 in [material-symbols-LICENSE.txt](material-symbols-LICENSE.txt). The dashboard maps icon keys to font ligatures in [symbols.json](symbols.json). To refresh the subset, sort and deduplicate the ligature values, join them with commas, then append that string to `https://fonts.googleapis.com/css2?family=Material+Symbols+Rounded:opsz,wght,FILL,GRAD@20..48,100..700,0..1,-50..200&display=block&icon_names=` and retrieve the WOFF2 linked in the returned CSS.
