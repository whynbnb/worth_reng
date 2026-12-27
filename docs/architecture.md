# Architecture & Data Model

English | [简体中文](architecture.zh-CN.md)

## Code map

```
lib/
├── main.dart                    Entry: open database, initialize AppState, splash screen
├── data/
│   ├── database.dart            Drift tables (schema v1), migration, settings helpers
│   ├── item_repository.dart     All queries and statistics
│   └── demo_data.dart           Demo library + generated placeholder images
├── models/
│   ├── categories.dart          Built-in 12 categories (icon/color), default names
│   ├── book_info.dart           Book meta fields: author, publisher, ISBN, pub year
│   └── figure_info.dart         Figure meta fields: IP, character, type, maker
├── services/
│   ├── image_service.dart       Camera/gallery picking, resize + JPEG encoding
│   └── llm_service.dart         Vision LLM calls, test image, prompt builder, JSON parsing
├── state/app_state.dart         Global state (ChangeNotifier): libraries + current library
├── pages/                       Home, item edit (with AI scan UI), detail, stats, settings
├── widgets/                     Library sidebar, library settings, category manager,
│                                item card, image viewer
└── utils/                       Responsive breakpoints, date/money formatting
```

Layering: UI (pages/widgets) → state (AppState) → data access (ItemRepository) → Drift database. Services encapsulate image processing and LLM calls.

## Database (schema v1)

Six tables:

| Table | Purpose | Key notes |
|---|---|---|
| `Libraries` | Logical workspace | `isDemo`, `defaultCategoryId` (SET NULL on category delete), `singleCategory` |
| `Categories` | Per-library categories | `libraryId` CASCADE on library delete; `metaType` = `book` / `figure` / null; delete is RESTRICTed while items reference it |
| `Items` | Physical items | `originalPrice`, `price`, `lowestPrice` (all nullable); `purchaseDate`, `discardDate`, `stillInUse`; `extra` JSON map for meta-type fields |
| `ItemImages` | Images as BLOBs | Full image (≤1600px, JPEG q85) + thumb (≤320px, JPEG q70); free-form `tag`, `caption`, `takenAt`; CASCADE on item delete |
| `AppSettings` | Key-value store | `current_library_id` |
| `LlmConfigs` | App-wide LLM profiles | `name`, `baseUrl`, `apiKey`, `model`, `isActive` |

Migration strategy: `onUpgrade` calls `createAll()` (no back-compat; old database files must be deleted on schema changes). Foreign keys are enabled on open.

## Core flows

### Startup
- First launch creates the demo library (`isDemo = true`), its own category copies, and 8 sample items with programmatically generated JPEG placeholders.
- Restores the last selected library; if none exists, creates an empty "我的库".
- Startup screen is shown until `AppState.init()` completes.

### Libraries & categories
- New libraries start completely empty: no demo data, no preset categories.
- Library settings: rename, default category, single-category mode (hides category selection in the editor).
- Category manager: add/rename/delete, bind a category to a meta type, or fill in missing default categories.
- Deleting a library cascades its items, images and categories; a new empty library is created if it was the last one.

### Item editing
- Meta-type fields (book/figure) appear based on the selected category's `metaType` (or existing `extra` keys).
- Saving merges meta fields into `extra`, keeping unknown keys.
- Images are saved with `replaceImages`: existing rows for the item are deleted and re-inserted in order (IDs change, content and annotations are kept).

### AI quick entry
- Camera or multi-select images are staged in batches; users can keep adding or start scanning.
- Images are sent as base64 data URLs to the active LLM profile; `baseUrl` is normalized to `/v1/chat/completions`.
- Prompt is generated per meta type (book fields only, figure fields only, or generic) and asks for strict JSON: `name`, `brand`, `category`, `original_price`, `price`, `summary`, `details`.
- Parser strips markdown fences, extracts the outer `{...}`, and falls back to plain-text summary on invalid JSON.
- Applying results fills name/brand/prices, matches meta fields by keyword, matches a category by name, and appends details + summary to notes.

### Images
- `ImageService` downscales to 1600px (quality 85) and 320px (quality 70) in Dart via the `image` package; both BLOBs are stored in SQLite.
- List cards load the first thumbnail via `firstThumb`; detail/edit pages load all images for the item.

### Statistics
- Overview aggregates count and price sum grouped by `stillInUse` for the current library.
- Category breakdown joins items with categories, grouped by `categoryId`, sorted by count.

## Testing

- `test/database_test.dart` — CRUD, cascade deletes, status transitions, stats/library isolation, per-library categories, empty libraries, category delete restriction, filters, demo library, library settings, meta types, book/figure `extra`.
- `test/llm_test.dart` — URL normalization, meta-type prompts, tolerant JSON parsing, LLM profile activation/switching/deletion fallback.
- `test/widget_test.dart` — formatting helpers and category list.

## Implementation notes

- Local-only: no backend. The only outbound traffic is the LLM call to the user-configured endpoint.
- Schema upgrades are destructive by design; handle with care.
- Custom categories get an icon/color derived from a hash of their name.
- `uuid` is declared as a dependency but currently unused.
