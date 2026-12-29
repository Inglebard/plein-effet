# Translating Plein Effet

Each language is one text file. No programming is needed.

## On the handheld

1. Open the game folder, `ports/pleineffet/`.
2. Copy `lang-en.txt` to `lang-xx.txt`, where `xx` is the language code: `lang-de.txt`, `lang-es.txt`, `lang-pt_BR.txt`...
3. Translate the text on the right of each `=`, starting with `language_name`.
4. Start the game: the language is in the menu, `LANGUAGE` row.

An installed file takes priority over the one inside the game, so the same method corrects an existing translation.

## Rules

- Keep the names on the left of `=` as they are.
- Keep the words in braces, such as `{name}` and `{n}`: the game replaces them. They can move within the sentence.
- Save the file as UTF-8.
- A line that is missing or empty is shown in English.
- Texts that are too long are squeezed to fit. Short words read better, above all in the top bar and the telemetry.

## Other alphabets

The game fonts cover the Latin alphabet, including Central European, Turkish and Vietnamese letters. For another alphabet (Cyrillic, Greek, Japanese...), put a `.ttf` font next to the language file and add this line to it:

```
font = my-font.ttf
```

## Sharing a translation

Put the file in `src/` and open a pull request, or attach it to an issue. If it comes with a font, the font must have a free licence: add its text to `ports/pleineffet/pleineffet/licenses/`.

The build checks the names, the words in braces and the encoding. The tests check that the fonts have every character.
