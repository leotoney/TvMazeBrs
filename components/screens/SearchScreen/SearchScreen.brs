' ============================================================================
' SearchScreen.brs - Search screen controller (render thread).
'
' Flow: keyboard.text changes -> debounce Timer -> ApiTask { type: "search" }
'       -> response -> BuildShowRows -> results RowList.
' Every request carries an increasing requestId so a slow, older response can
' never overwrite the results of a newer query.
' ============================================================================

sub init()
    m.keyboard = m.top.FindNode("keyboard")
    m.results = m.top.FindNode("results")
    m.resultsSubtitle = m.top.FindNode("resultsSubtitle")
    m.statusLabel = m.top.FindNode("statusLabel")
    m.debounce = m.top.FindNode("debounce")

    ApplyThemeColors([
        ["heading", "textPrimary"]
        ["hint", "textTertiary"]
        ["resultsTitle", "textPrimary"]
        ["resultsSubtitle", "textTertiary"]
        ["statusLabel", "textSecondary"]
    ])

    m.RESULTS_PER_ROW = 6 ' TVMaze search returns up to 10 matches
    m.MIN_QUERY_LENGTH = 2

    ' The results area is narrower than on Home.
    m.results.itemSize = [1220, 300]

    m.keyboard.textEditBox.hintText = "Show name"
    m.keyboard.ObserveField("text", "onTextChanged")
    m.debounce.ObserveField("fire", "onDebounceFired")
    m.results.ObserveField("rowItemSelected", "onResultSelected")

    m.lastQuery = ""
    m.requestId = 0
    m.searchTask = invalid
    showStatus("Start typing to search TVMaze.")
end sub

' NavigationController: "push" opens a new, empty Search; "resume" returns
' from a series page, so focus goes back to the results.
function onScreenShown(event as Object) as Boolean
    if event.reason = "resume" and hasResults()
        m.results.SetFocus(true)
    else
        m.keyboard.SetFocus(true)
    end if
    return true
end function

' NavigationController: Back was pressed and this screen is being removed.
function onScreenHidden(event as Object) as Boolean
    m.debounce.control = "stop"
    return true
end function

' ----------------------------------------------------------------------------
' Searching
' ----------------------------------------------------------------------------

sub onTextChanged()
    ' Restart the timer on every key press.
    m.debounce.control = "stop"
    m.debounce.control = "start"
end sub

sub onDebounceFired()
    query = m.keyboard.text.Trim()
    if query = m.lastQuery then return
    m.lastQuery = query

    if Len(query) < m.MIN_QUERY_LENGTH
        m.requestId = m.requestId + 1 ' invalidate any in-flight request
        m.results.content = invalid
        m.resultsSubtitle.text = ""
        if Len(query) = 0
            showStatus("Start typing to search TVMaze.")
        else
            showStatus("Type at least " + m.MIN_QUERY_LENGTH.ToStr() + " characters.")
        end if
        return
    end if

    startSearch(query)
end sub

sub startSearch(query as String)
    m.requestId = m.requestId + 1
    m.resultsSubtitle.text = ""
    m.results.content = invalid
    showStatus("Searching for " + Chr(34) + query + Chr(34) + "...")

    m.searchTask = CreateObject("roSGNode", "ApiTask")
    m.searchTask.ObserveField("response", "onSearchResponse")
    m.searchTask.request = { type: "search", query: query, requestId: m.requestId }
    m.searchTask.control = "RUN"
end sub

sub onSearchResponse(event as Object)
    response = event.GetData()
    ' Ignore responses for queries the viewer has already typed past.
    if response.requestId <> m.requestId then return
    m.searchTask = invalid

    quoted = Chr(34) + response.query + Chr(34)
    if response.ok <> true
        m.results.content = invalid
        showStatus("Search failed." + Chr(10) + response.error)
        return
    end if

    shows = response.shows
    if shows.Count() = 0
        m.results.content = invalid
        m.resultsSubtitle.text = ""
        showStatus("No shows found for " + quoted + ".")
        return
    end if

    m.results.content = BuildShowRows(shows, m.RESULTS_PER_ROW, "Matches")
    m.resultsSubtitle.text = shows.Count().ToStr() + " results for " + quoted
    m.statusLabel.visible = false
end sub

' OK on a result: open the series page (or whatever its media type needs).
sub onResultSelected()
    item = GetRowItem(m.results.content, m.results.rowItemSelected)
    request = BuildSelectionRequest(item)
    if request <> invalid then m.top.navigationRequest = request
end sub

function hasResults() as Boolean
    return CountRowItems(m.results.content) > 0
end function

sub showStatus(text as String)
    m.statusLabel.text = text
    m.statusLabel.visible = true
end sub

' ----------------------------------------------------------------------------
' Remote keys
' ----------------------------------------------------------------------------

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false

    ' The keyboard consumes arrows while it can move inside its grid; at its
    ' right or bottom edge the key reaches us and we jump to the results.
    if (key = "right" or key = "down") and m.keyboard.IsInFocusChain()
        if hasResults() then m.results.SetFocus(true)
        return true
    end if

    ' Left on the first poster / Up on the first row goes back to typing.
    if (key = "left" or key = "up") and m.results.HasFocus()
        m.keyboard.SetFocus(true)
        return true
    end if

    return false
end function
