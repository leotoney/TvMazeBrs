' ============================================================================
' SeriesScreen.brs - series page controller (render thread).
'
' Flow:
'   onScreenShown(push, { showId, title, posterUrl })
'     -> title + small poster at once
'     -> ApiTask { type: "series" } -> large poster, details, summary, seasons
'   season focused (LabelList itemFocused)
'     -> cached episodes shown at once, otherwise after a short debounce
'     -> ApiTask { type: "episodes", seasonId } -> episode MarkupList
'
' State:
'   m.seasons         normalised seasons, same order as the LabelList
'   m.focusedSeason   index of the season whose episodes are shown
'   m.episodeCache    seasonId -> episode array (successful loads only)
'   m.lastFocus       "seasons" or "episodes"
' ============================================================================

sub init()
    m.poster = m.top.FindNode("poster")
    m.title = m.top.FindNode("title")
    m.details = m.top.FindNode("details")
    m.summary = m.top.FindNode("summary")
    m.seasonsHeading = m.top.FindNode("seasonsHeading")
    m.seasonList = m.top.FindNode("seasonList")
    m.statusLabel = m.top.FindNode("statusLabel")
    m.episodesHeading = m.top.FindNode("episodesHeading")
    m.episodeList = m.top.FindNode("episodeList")
    m.episodeStatus = m.top.FindNode("episodeStatus")
    m.seasonDebounce = m.top.FindNode("seasonDebounce")

    ApplyThemeColors([
        ["posterFrame", "bgPlaceholder"]
        ["title", "textPrimary"]
        ["details", "accentMeta"]
        ["summary", "textSecondary"]
        ["seasonsHeading", "textTertiary"]
        ["seasonList", "textSecondary"]
        ["statusLabel", "textSecondary"]
        ["episodesHeading", "textTertiary"]
        ["episodeStatus", "textSecondary"]
    ])
    colors = Theme()
    m.seasonList.focusedColor = colors.textPrimary
    m.seasonList.focusBitmapBlendColor = colors.focusAccent
    m.seasonList.focusFootprintBlendColor = colors.focusFootprint
    m.episodeList.focusBitmapBlendColor = colors.focusAccent
    ' No footprint: it would cover the episode thumbnails.
    m.episodeList.focusFootprintBlendColor = colors.focusNone

    m.showId = ""
    m.seasons = []
    m.focusedSeason = -1
    m.episodeCache = {}
    m.lastFocus = "seasons"
    m.seriesTask = invalid
    m.episodesTask = invalid

    m.seasonList.ObserveField("itemFocused", "onSeasonFocused")
    m.episodeList.ObserveField("itemSelected", "onEpisodeSelected")
    m.seasonDebounce.ObserveField("fire", "loadFocusedSeason")
end sub

' ----------------------------------------------------------------------------
' Screen contract
' ----------------------------------------------------------------------------

function onScreenShown(event as Object) as Boolean
    if event.reason = "push" then loadSeries(event.params)
    restoreFocus()
    return true
end function

function onScreenHidden(event as Object) as Boolean
    if event.reason = "removed"
        ' Tasks finish on their own threads; just stop listening.
        m.seasonDebounce.control = "stop"
        m.seriesTask = dropTask(m.seriesTask)
        m.episodesTask = dropTask(m.episodesTask)
    end if
    return true
end function

function dropTask(task as Dynamic) as Dynamic
    if task <> invalid then task.UnobserveField("response")
    return invalid
end function

' Until the season list has items the screen itself holds focus, so Back
' still reaches the NavigationController.
sub restoreFocus()
    if m.lastFocus = "episodes" and hasEpisodes()
        m.episodeList.SetFocus(true)
    else if hasSeasons()
        m.lastFocus = "seasons"
        m.seasonList.SetFocus(true)
    else
        m.top.SetFocus(true)
    end if
end sub

' ----------------------------------------------------------------------------
' Series details and seasons
' ----------------------------------------------------------------------------

sub loadSeries(params as Object)
    m.showId = TextOf(params.showId)
    m.title.text = TextOf(params.title)
    setPoster(TextOf(params.posterUrl))

    if m.showId = ""
        showStatus("This series can't be opened.")
        return
    end if

    showStatus("Loading seasons...")
    m.seriesTask = CreateObject("roSGNode", "ApiTask")
    m.seriesTask.ObserveField("response", "onSeriesResponse")
    m.seriesTask.request = { type: "series", showId: m.showId }
    m.seriesTask.control = "RUN"
end sub

sub onSeriesResponse(event as Object)
    response = event.GetData()
    m.seriesTask = invalid
    if response.showId <> m.showId then return

    if response.ok <> true
        showStatus("Couldn't load this series." + Chr(10) + response.error)
        return
    end if

    show = response.show
    m.title.text = show.title
    if show.posterLargeUrl <> "" then setPoster(show.posterLargeUrl)
    m.details.text = buildDetails(show)
    m.summary.text = show.summary

    showSeasons(response.seasons)
    restoreFocus()
end sub

sub setPoster(url as String)
    if url = ""
        m.poster.uri = "pkg:/images/placeholder.png"
    else
        m.poster.uri = url
    end if
end sub

' "Rating 8.7 / 10  ·  2013  ·  CBS  ·  Ended  ·  Drama, Sci-Fi"
function buildDetails(show as Object) as String
    parts = []
    if show.ratingText <> "" then parts.Push("Rating " + show.ratingText + " / 10")
    if show.year <> "" then parts.Push(show.year)
    if show.network <> "" then parts.Push(show.network)
    if show.status <> "" then parts.Push(show.status)
    if show.genres.Count() > 0 then parts.Push(show.genres.Join(", "))
    return parts.Join("  ·  ")
end function

sub showSeasons(seasons as Object)
    if seasons = invalid or seasons.Count() = 0
        m.seasons = []
        m.seasonList.content = invalid
        m.seasonList.visible = false
        m.episodesHeading.text = ""
        showStatus("No seasons available for this series yet.")
        return
    end if

    m.seasons = seasons
    ' LabelList content is flat: root -> one ContentNode per row (title).
    root = CreateObject("roSGNode", "ContentNode")
    for each season in seasons
        item = root.CreateChild("ContentNode")
        item.id = season.id
        item.title = seasonLabel(season)
        item.AddFields({ mediaType: "season", seasonNumber: season.number })
    end for

    m.seasonsHeading.text = "Seasons (" + seasons.Count().ToStr() + ")"
    m.seasonList.content = root
    m.seasonList.visible = true
    m.statusLabel.visible = false

    ' Setting content does not reliably fire itemFocused, so show the first
    ' season's episodes directly.
    focusSeason(0, true)
end sub

' "Season 1  ·  13 eps". The list is narrow; years go in the episode heading.
function seasonLabel(season as Object) as String
    label = "Season " + season.number.ToStr()
    if season.episodeCount > 0
        label = label + "  ·  " + season.episodeCount.ToStr() + " eps"
    end if
    return label
end function

function hasSeasons() as Boolean
    content = m.seasonList.content
    return m.seasonList.visible and content <> invalid and content.GetChildCount() > 0
end function

sub showStatus(text as String)
    m.statusLabel.text = text
    m.statusLabel.visible = true
end sub

' ----------------------------------------------------------------------------
' Episodes of the focused season
' ----------------------------------------------------------------------------

sub onSeasonFocused()
    focusSeason(m.seasonList.itemFocused, false)
end sub

' Shows the season's episodes: from the cache at once, otherwise after the
' debounce (or immediately when `now`), so scrolling through seasons does not
' send a request for every season passed.
sub focusSeason(index as Integer, now as Boolean)
    if index < 0 or index >= m.seasons.Count() then return
    if index = m.focusedSeason then return
    m.focusedSeason = index
    season = m.seasons[index]
    m.episodesHeading.text = episodesHeading(season, -1)

    cached = m.episodeCache.Lookup(season.id)
    if cached <> invalid
        m.seasonDebounce.control = "stop"
        showEpisodes(season, cached)
        return
    end if

    m.episodeList.content = invalid
    showEpisodeStatus("Loading episodes...")
    m.seasonDebounce.control = "stop"
    if now
        loadFocusedSeason()
    else
        m.seasonDebounce.control = "start"
    end if
end sub

sub loadFocusedSeason()
    if m.focusedSeason < 0 then return
    season = m.seasons[m.focusedSeason]
    if m.episodeCache.DoesExist(season.id) then return

    ' Only the latest season matters; an older response would be ignored anyway.
    m.episodesTask = dropTask(m.episodesTask)
    m.episodesTask = CreateObject("roSGNode", "ApiTask")
    m.episodesTask.ObserveField("response", "onEpisodesResponse")
    m.episodesTask.request = { type: "episodes", seasonId: season.id }
    m.episodesTask.control = "RUN"
end sub

sub onEpisodesResponse(event as Object)
    response = event.GetData()
    m.episodesTask = invalid
    if m.focusedSeason < 0 then return
    season = m.seasons[m.focusedSeason]
    if response.seasonId <> season.id then return

    if response.ok <> true
        showEpisodeStatus("Couldn't load episodes." + Chr(10) + response.error)
        return
    end if

    m.episodeCache[season.id] = response.episodes
    showEpisodes(season, response.episodes)
end sub

sub showEpisodes(season as Object, episodes as Object)
    m.episodesHeading.text = episodesHeading(season, episodes.Count())
    if episodes.Count() = 0
        m.episodeList.content = invalid
        showEpisodeStatus("No episodes listed for this season yet.")
        return
    end if

    ' MarkupList content is flat: root -> one ContentNode per episode,
    ' handed to EpisodeListItem through itemContent.
    root = CreateObject("roSGNode", "ContentNode")
    for each episode in episodes
        item = root.CreateChild("ContentNode")
        item.SetFields({
            id: episode.id
            title: episodeTitle(episode)
            HDPosterUrl: episode.imageUrl
            FHDPosterUrl: episode.imageUrl
            ShortDescriptionLine1: episodeDetails(episode)
            Description: episode.summary
        })
        item.AddFields({
            mediaType: episode.mediaType
            seasonNumber: episode.season
            episodeNumber: episode.number
            seriesTitle: m.title.text
        })
    end for
    m.episodeList.content = root
    m.episodeStatus.visible = false
end sub

' "Season 1  ·  13 episodes  ·  2013 - 2014" (count left out while loading).
function episodesHeading(season as Object, count as Integer) as String
    parts = ["Season " + season.number.ToStr()]
    if season.name <> "" and season.name <> season.number.ToStr() then parts[0] = parts[0] + ": " + season.name
    if count = 1
        parts.Push("1 episode")
    else if count > 1
        parts.Push(count.ToStr() + " episodes")
    end if
    years = season.startYear
    if season.endYear <> "" and season.endYear <> season.startYear then years = years + " - " + season.endYear
    if years <> "" then parts.Push(years)
    return parts.Join("  ·  ")
end function

' "3. The Fire" or "Special: Behind the Scenes".
function episodeTitle(episode as Object) as String
    if episode.number > 0 then return episode.number.ToStr() + ". " + episode.title
    return "Special: " + episode.title
end function

' "S1 E3  ·  2013-07-08  ·  43 min"
function episodeDetails(episode as Object) as String
    parts = []
    if episode.number > 0
        parts.Push("S" + episode.season.ToStr() + " E" + episode.number.ToStr())
    else
        parts.Push("S" + episode.season.ToStr() + " Special")
    end if
    if episode.airdate <> "" then parts.Push(episode.airdate)
    if episode.runtime > 0 then parts.Push(episode.runtime.ToStr() + " min")
    return parts.Join("  ·  ")
end function

function hasEpisodes() as Boolean
    content = m.episodeList.content
    return content <> invalid and content.GetChildCount() > 0
end function

sub showEpisodeStatus(text as String)
    m.episodeStatus.text = text
    m.episodeStatus.visible = true
end sub

' OK on an episode: routed by its mediaType ("episode") to VideoScreen.
' Coming back resumes here with focus on the same episode.
sub onEpisodeSelected()
    item = m.episodeList.content.GetChild(m.episodeList.itemSelected)
    request = BuildSelectionRequest(item)
    if request <> invalid then m.top.navigationRequest = request
end sub

' ----------------------------------------------------------------------------
' Remote keys
' ----------------------------------------------------------------------------

' LabelList and MarkupList consume Up/Down; Left/Right and Back reach us.
function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false

    if key = "right" and m.seasonList.HasFocus()
        if hasEpisodes()
            m.lastFocus = "episodes"
            m.episodeList.SetFocus(true)
        end if
        return true
    end if

    if (key = "left" or key = "back") and m.episodeList.HasFocus()
        m.lastFocus = "seasons"
        m.seasonList.SetFocus(true)
        return true
    end if

    ' Back on the season list is not handled: the controller pops this screen.
    return false
end function

function TextOf(value as Dynamic) as String
    t = type(value)
    if t = "String" or t = "roString" then return value
    return ""
end function
