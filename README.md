<p align="center">
  <img src="docs/icon.png" width="128" alt="Worth Reng icon" />
</p>

# Worth Reng · 什么值得扔

> Vibe-coded (DeepSeek V4.1 Flash 1214 / OpenCode / HITL)

English | [简体中文](docs/README.zh-CN.md)

A local-first Flutter app for tracking the physical things you buy: what you paid, how long you kept them, and when (or whether) you let them go. Free and open source under the MIT License.

## Features

- **Multiple libraries** — independent workspaces; items, categories and images never leak across libraries
- **Item records** — purchase/discard dates, in-use status, original/bought/lowest prices, brand, notes
- **Photos in SQLite** — multiple images per item with free-form tags, captions and dates
- **Per-library categories** — create, rename, delete (blocked while in use), optional single-category mode and default category
- **Meta types** — bind a category to Book or Figure to unlock type-specific fields (ISBN/author, IP/maker, …)
- **AI quick entry** — send one or many photos to any OpenAI-compatible vision model to auto-fill the form
- **Overview page** — totals, spend, and per-category breakdown
- **Responsive layout** — drawer on narrow screens, persistent sidebar on desktop

## Tech stack

Flutter · Drift (SQLite) · `image` · `image_picker` / `file_picker` · `http`

All data, including LLM API keys, stays in the local database; AI calls go directly to the endpoint you configure.

## Getting started

Requires Flutter with Dart SDK `^3.9.0`.

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # regenerate Drift code
flutter run
```

Run tests:

```bash
flutter test
```

## Docs

- [Architecture & data model](docs/architecture.md) — [中文](docs/architecture.zh-CN.md)
- [中文 README](docs/README.zh-CN.md)

## License

[MIT](LICENSE) © 2026 whynbnb

Upstream repository: [github.com/whynbnb/worth_reng](https://github.com/whynbnb/worth_reng)
