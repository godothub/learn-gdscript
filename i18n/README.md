# i18n folder - working with translations

The app offers internationalization support using PO (gettext) files.

It's a popular format among translation professionals, and it has native support in Godot.

This folder contains the app's included translations. The app currently ships English source text and Simplified Chinese PO files.

## How translations work in Godot and the app

The engine automatically translates UI nodes, while we need to wrap string literals in calls to the `tr()` function.

Translation resources are registered through the Godot project settings in `project.godot`.

English uses the source strings as the fallback language. Simplified Chinese uses the PO files in `i18n/zh_Hans`.

## Updating translation templates

The gettext translation format comes with two file extensions: POT for translation templates and PO for translations to a specific language. PO files derive from POT files, which allow us to track strings that changed between releases.

The project uses Godot's native translation parser and template generation flow. The `learn_pot_extractor` editor plugin only registers custom Godot translation parsers for lesson BBCode and CSV files, then calls Godot's template generator.

In the Godot editor, use **Project > Tools > i18n Tools > Generate All POT files** to regenerate the template files. Commit updated PO files in this repository when changing the shipped translations.

### Adding a new language to the app

The app is intentionally limited to English and Simplified Chinese. If that changes, add the new PO files to `project.godot` under `internationalization/locale/translations` and extend the supported language list in `TranslationManager.gd`.
