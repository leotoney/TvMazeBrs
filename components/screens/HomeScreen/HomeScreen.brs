' ============================================================================
' HomeScreen.brs - Home screen controller (render thread).
'
' Shows every loaded show in genre rows (see "Genre rows" in ShowUtils.brs),
' with a genre list on the left that mirrors the rows and jumps to them.
' Pages of /shows are loaded one at a time: the first on launch, the next
' when the viewer nears the end of any row. Each page is added to the rows
' in place, so the RowList keeps the viewer's position.
'
' State kept in `m` (survives while the node exists, so returning from
' another screen restores everything):
'   m.activeGenreId  genre list entry marked with the amber bar
'   m.nextPage       next TVMaze /shows page to request
'   m.lastFocus      "genres" or "rows" - restored when a covering screen closes
' ============================================================================

sub init()
    m.genreList = m.top.FindNode("genreList")
    m.rows = m.top.FindNode("rows")
    m.statusLabel = m.top.FindNode("statusLabel")

    ApplyThemeColors([
        ["navPanel", "bgPanel"]
        ["brand", "textPrimary"]
        ["brandSub", "textTertiary"]
        ["statusLabel", "textSecondary"]
    ])
    m.rows.rowLabelColor = Theme().textPrimary

    m.LOAD_MORE_WITHIN = 6 ' load the next page this many posters before a row ends

    m.activeGenreId = GenreAllId()
    m.nextPage = 0
    m.hasMorePages = true
    m.isLoading = false
    m.lastError = ""
    m.lastFocus = "genres"
    m.showsTask = invalid

    ' Row headings: a Font node so the size can be set (fixed-size system
    ' font names ignore size).
    rowFont = CreateObject("roSGNode", "Font")
    rowFont.uri = "font:BoldSystemFontFile"
    rowFont.size = 30
    m.rows.rowLabelFont = rowFont
    m.rows.content = CreateObject("roSGNode", "ContentNode")

    ' itemSelected fires when OK is pressed on a MarkupList item.
    m.genreList.ObserveField("itemSelected", "onGenreSelected")
    ' rowItemFocused / rowItemSelected = [rowIndex, itemIndex]
    m.rows.ObserveField("rowItemFocused", "onShowFocused")
    m.rows.ObserveField("rowItemSelected", "onShowSelected")

    ' Search and All Shows are available at once; genres are added as their
    ' rows arrive. Search is row 0, so start on All Shows.
    m.genreList.content = BuildGenreContent(m.rows.content, m.activeGenreId)
    m.genreList.jumpToItem = FindChildIndexById(m.genreList.content, GenreAllId())

    showStatus("Loading shows from TVMaze...")
    loadNextPage()
end sub

' ----------------------------------------------------------------------------
' Loading pages (ApiTask)
' ----------------------------------------------------------------------------

sub loadNextPage()
    if m.isLoading or not m.hasMorePages then return
    m.isLoading = true
    m.lastError = ""

    ' A fresh Task per request: its thread exits after runRequest returns.
    m.showsTask = CreateObject("roSGNode", "ApiTask")
    m.showsTask.ObserveField("response", "onShowsResponse")
    m.showsTask.request = { type: "shows", page: m.nextPage }
    m.showsTask.control = "RUN"
end sub

sub onShowsResponse(event as Object)
    response = event.GetData()
    m.showsTask = invalid
    m.isLoading = false

    if response.ok <> true
        if response.status = 404
            ' TVMaze answers 404 past the last page of the index.
            m.hasMorePages = false
        else
            m.lastError = response.error
        end if
        if not hasShows() and m.lastError <> ""
            showStatus("Couldn't load shows." + Chr(10) + m.lastError + Chr(10) + "Select All Shows to try again.")
        end if
        return
    end if

    m.nextPage = m.nextPage + 1
    if addShows(response.shows) then refreshGenreList()

    if hasShows()
        m.statusLabel.visible = false
        if not m.top.contentReady then m.top.contentReady = true
    else
        showStatus("No shows found.")
    end if
end sub

' ----------------------------------------------------------------------------
' Genre rows (RowList)
' ----------------------------------------------------------------------------

' Adds a page of shows to the rows. Returns true if new genre rows were added.
function addShows(shows as Object) as Boolean
    if shows.Count() = 0 then return false

    ' First page: build the rows off screen and hand them over in one step.
    ' Every change to live RowList content makes the RowList update.
    if not hasShows()
        root = CreateObject("roSGNode", "ContentNode")
        AddShowsToGenreRows(root, shows)
        applyRowStyles(root)
        m.rows.content = root
        return true
    end if

    root = m.rows.content

    ' Remember which genre row has focus: inserting a new genre above it
    ' shifts its index.
    focusedGenre = ""
    focusedItem = 0
    focusedRow = -1
    focused = m.rows.rowItemFocused
    if type(focused) = "roArray" and focused.Count() = 2 and focused[0] >= 0 and focused[0] < root.GetChildCount()
        focusedRow = focused[0]
        focusedItem = focused[1]
        focusedGenre = root.GetChild(focusedRow).id
    end if

    inserted = AddShowsToGenreRows(root, shows)
    applyRowStyles(root)

    if inserted and focusedGenre <> ""
        index = FindChildIndexById(root, focusedGenre)
        if index >= 0 and index <> focusedRow then m.rows.jumpToRowItem = [index, focusedItem]
    end if
    return inserted
end function

' RowList takes per-row sizes as arrays indexed by row; they must be updated
' whenever rows are added.
sub applyRowStyles(root as Object)
    heights = []
    itemSizes = []
    spacings = []
    for i = 0 to root.GetChildCount() - 1
        style = CardStyle(root.GetChild(i).cardStyle)
        heights.Push(style.cardSize[1])
        itemSizes.Push(style.cardSize)
        spacings.Push([style.spacing, 0])
    end for
    m.rows.rowHeights = heights
    m.rows.rowItemSize = itemSizes
    m.rows.rowItemSpacing = spacings
end sub

' Loads the next page when the focused poster is near the end of its row.
' Scrolling the rows does not change the genre list's selection.
sub onShowFocused()
    focused = m.rows.rowItemFocused
    if type(focused) <> "roArray" or focused.Count() < 2 then return
    row = m.rows.content.GetChild(focused[0])
    if row = invalid then return

    if focused[1] >= row.GetChildCount() - m.LOAD_MORE_WITHIN then loadNextPage()
end sub

' OK on a poster: open the series page (or whatever its media type needs).
sub onShowSelected()
    item = GetRowItem(m.rows.content, m.rows.rowItemSelected)
    request = BuildSelectionRequest(item)
    if request = invalid then return
    m.lastFocus = "rows"
    m.top.navigationRequest = request
end sub

function hasShows() as Boolean
    return m.rows.content.GetChildCount() > 0
end function

sub showStatus(text as String)
    m.statusLabel.text = text
    m.statusLabel.visible = true
end sub

' ----------------------------------------------------------------------------
' Genre list (MarkupList)
' ----------------------------------------------------------------------------

' Rebuilds the list after new genre rows were added.
sub refreshGenreList()
    ' Replacing MarkupList content resets its focus to item 0 (Search), so
    ' remember the focused entry by id and jump back to it afterwards.
    focusedId = GenreAllId()
    current = m.genreList.content
    if current <> invalid and m.genreList.itemFocused >= 0 and m.genreList.itemFocused < current.GetChildCount()
        focusedId = current.GetChild(m.genreList.itemFocused).id
    end if

    m.genreList.content = BuildGenreContent(m.rows.content, m.activeGenreId)

    index = FindChildIndexById(m.genreList.content, focusedId)
    if index > 0 then m.genreList.jumpToItem = index
end sub

sub markActiveGenre(genreId as String)
    if genreId = m.activeGenreId then return
    m.activeGenreId = genreId
    SetActiveGenre(m.genreList.content, genreId)
end sub

sub onGenreSelected()
    item = m.genreList.content.GetChild(m.genreList.itemSelected)
    if item = invalid then return

    if item.id = GenreSearchId()
        m.lastFocus = "genres"
        ' The NavigationController observes this field and pushes Search.
        m.top.navigationRequest = { action: "push", screen: "SearchScreen" }
        return
    end if

    if not hasShows()
        ' Retry path after a failed first load.
        if not m.isLoading
            showStatus("Loading shows from TVMaze...")
            loadNextPage()
        end if
        return
    end if

    ' All Shows goes to the first row; a genre goes to its own row.
    ' jumpToItem keeps the poster each row last had focused.
    rowIndex = 0
    if item.id <> GenreAllId() then rowIndex = FindChildIndexById(m.rows.content, item.id)
    if rowIndex < 0 then return
    m.rows.jumpToItem = rowIndex
    focusRows()
    ' The amber bar marks the selected entry (All Shows or the genre).
    markActiveGenre(item.id)
end sub

' ----------------------------------------------------------------------------
' Focus & remote keys
' ----------------------------------------------------------------------------

' NavigationController: called at launch (reason "push") and when a covering
' screen closes (reason "resume"). This screen stayed alive underneath, so
' its rows and scroll position are unchanged; only focus is restored.
function onScreenShown(event as Object) as Boolean
    restoreFocus()
    return true
end function

function onScreenHidden(event as Object) as Boolean
    return true
end function

sub restoreFocus()
    if m.lastFocus = "rows" and hasShows()
        focusRows()
    else
        m.lastFocus = "genres"
        m.genreList.SetFocus(true)
    end if
end sub

sub focusRows()
    m.lastFocus = "rows"
    m.rows.SetFocus(true)
end sub

' onKeyEvent receives keys the focused child did not consume. MarkupList
' consumes Up/Down; RowList consumes Up/Down between rows and Left/Right
' inside a row (except Left on the first poster).
function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false

    if key = "right" and m.genreList.HasFocus()
        if hasShows() then focusRows()
        return true
    end if

    if (key = "left" or key = "back") and m.rows.HasFocus()
        m.lastFocus = "genres"
        m.genreList.SetFocus(true)
        return true
    end if

    ' Back on the genre list is not handled: it bubbles to the Scene, the
    ' screen closes and the channel exits.
    return false
end function
