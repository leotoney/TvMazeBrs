# TVMaze Explorer (BrightScript / SceneGraph)

A classic Roku SceneGraph channel, with no TypeScript, that browses the public
[TVMaze API](https://www.tvmaze.com/api). The Home screen has a genre
`MarkupList` on the left and a `RowList` with one row per genre on the right. The Search screen pairs a
`MiniKeyboard` with a results `RowList`.

## Structure

```
manifest                      channel metadata, FHD UI, icons, splash
source/main.brs               roSGScreen + message loop, creates MainScene
components/
  MainScene.xml/.brs            root Scene; pushes HomeScreen via the controller, signals AppLaunchComplete
  navigation/
    NavigationController/       screen stack: create by name, push/pop/replace, focus restore, Back key
  screens/                      full-screen views, one folder each
    HomeScreen/                 genre list + one row per genre (A-Z), per-genre card styles, paging
    SearchScreen/               keyboard, debounced search, results, Back to Home
    SeriesScreen/               one series: details on top, seasons and their episodes below
    VideoScreen/                full-screen Video node playing a sample stream for an episode
  widgets/                      reusable UI components, one folder each
    GenreList/                  MarkupList subclass (sizes, focus pill)
    GenreListItem/              MarkupList item: label, "active genre" bar, Search icon
    ShowRow/                    RowList subclass used by Search (3 visible rows, card sizes, row labels)
    ShowCard/                   RowList item: poster (placeholder fallback), focus ring, title, rating; sized by card style
    EpisodeListItem/            series page MarkupList item: thumbnail, title, details, description
  tasks/
    ApiTask.xml/.brs            Task node: roUrlTransfer + ParseJson + JSON normalisation
  utils/
    ShowUtils.brs               genre rows, genre list content, ContentNode builders, selection routing
    CardStyles.brs              card styles ("default", "large") and which genre uses which
    Theme.brs                   color palette: the only place colors are defined
images/                       placeholder, 9-patch focus bitmaps, search icon, channel icons, splash
```

## Data flow

1. `HomeScreen` creates an `ApiTask` with `{ type: "shows", page: N }` and
   sets `control = "RUN"`.
2. On its own thread, `ApiTask` GETs `https://api.tvmaze.com/shows?page=N`, parses the
   JSON, normalises each show into `{ id, title, genres, ratingText, year, network, posterUrl }`
   (null-safe), and writes the result to its `response` field.
3. The `response` observer runs on the render thread. It adds each show to
   the row of every genre it has (`AddShowsToGenreRows` in `ShowUtils.brs`).
   A new genre gets a new row, inserted in A-Z order; shows without a genre go
   to a last "Other" row. Rows are changed in place, so focus is kept. When
   rows are added, the genre list is rebuilt from them: Search, All Shows,
   then the genres in row order.
4. Focusing one of the last 6 posters of any row loads the next page. A 404
   from TVMaze means there are no more pages.
5. Search sends `{ type: "search", query, requestId }` to
   `/search/shows?q=`. Responses whose `requestId` is older than the latest
   query are ignored.

## Card styles

Each genre row uses a card style from `CardStyles.brs`:

| Style | Card (w × h) | Poster | Used for |
|---|---|---|---|
| `default` | 172 × 300 | 160 × 225 | every genre not listed below, and Search results |
| `large` | 344 × 600 | 320 × 450 | Children, Family, Fantasy |

Rows and their items carry a `cardStyle` field. `HomeScreen` sets the
RowList's per-row `rowHeights`, `rowItemSize` and `rowItemSpacing` from it,
and `ShowCard` lays out its poster, focus ring and text from it. To add a
style, add it to `CardStyles()` and map genres to it in `GenreCardStyle()`.

## Selecting a show

Every poster's ContentNode has a custom `mediaType` field, either `series` or
`episode`. TVMaze `/shows` and `/search/shows` results are always `series`.
OK on a poster calls `BuildSelectionRequest` in `ShowUtils.brs`, which reads
`mediaType`:

- `series` pushes `SeriesScreen` with `{ showId, title, posterUrl }`. That
  screen requests `GET /shows/ID?embed=seasons` (ApiTask `{ type: "series" }`)
  and splits the screen in half. The left half has the poster, title,
  details and a 3-line summary, with a `LabelList` of seasons below (or
  "No seasons available"). The right half, from the top, lists the focused
  season's episodes: a `MarkupList` of `EpisodeListItem` rows, each with a
  thumbnail, title, details and a 2-line description.
  Focusing a season loads `GET /seasons/ID/episodes` (ApiTask
  `{ type: "episodes" }`) after a 0.35 s debounce. Loaded seasons are cached
  for the life of the page. Right moves into the episodes; Left or Back
  returns to the seasons. Episodes have `mediaType` = `episode`.
- `episode` (OK on a row of the series page's episode list) pushes
  `VideoScreen` with `{ episodeId, title, seriesTitle, details }`. TVMaze has
  no video, so it plays a sample MP4, Big Buck Bunny from archive.org
  (`DemoStreamUrl()` in `VideoScreen.brs`), using the Video node's built-in trickplay UI. Back, or the
  end of the stream, returns to the series page with focus on that episode.

Back on the series page returns to Home or Search, with focus restored.

## Screen navigation

`NavigationController` owns a stack of screens. Only the top one is visible.
Covered screens stay alive, so Home keeps its rows and scroll position
while Search is open.

- **Opening a screen.** The scene calls `nav.callFunc("pushScreen", { screen: "HomeScreen" })`.
  A screen sets its own field,
  `m.top.navigationRequest = { action: "push" | "pop" | "replace", screen, params }`,
  and the controller acts on it. Requests from covered screens are ignored.
- **What every screen declares.** The `navigationRequest` field, plus `onScreenShown(event)`
  (it must set focus) and `onScreenHidden(event)`. `event.reason` is
  `push`/`resume` or `covered`/`removed`.
- **Back key.** A screen consumes Back only to move focus within itself.
  Otherwise Back reaches the controller, which pops the top screen. On the
  last screen it isn't handled, so the channel exits.
- **Adding a screen.** Create `components/screens/<Name>/`, follow the contract above,
  and push it by name. The controller and `MainScene` need no changes.

## Remote navigation

| Where | Key | Result |
|---|---|---|
| Genre list | Up / Down | move between entries (MarkupList); starts on **All Shows** |
| Genre list | OK | jump to that genre's row (All Shows: first row) and mark it with the amber bar; on **Search**, open the Search screen |
| Genre list | Right | focus the rows |
| Genre list | Back | exit the channel |
| Rows | Left / Right, Up / Down | move within and between genre rows (RowList) |
| Rows | OK | open the series page |
| Rows | Left on first poster, or Back | return to the genre list |
| Search keyboard | Right / Down at its edge | focus the results |
| Search results | Left on first poster / Up on first row | return to the keyboard |
| Search (anywhere) | Back | return Home, with focus restored on **Search** |

## Build and sideload

From VS Code, press F5 (BrightScript Language extension; see `.vscode/launch.json`).

By hand:

1. Enable Developer Mode on the Roku (Home ×3, Up ×2, Right, Left, Right, Left, Right)
   and note its IP address and password.
2. Zip the channel files so that `manifest` is at the root of the zip:
   `manifest`, `source/`, `components/`, `images/`. On Windows (PowerShell):
   `Compress-Archive -Path manifest,source,components,images -DestinationPath tvmaze.zip -Force`
3. Open `http://<roku-ip>` in a browser, sign in as `rokudev`, then upload `tvmaze.zip`
   and click **Install with zip**.
4. To view BrightScript errors and `print` output, open the debug console on port 8085.
