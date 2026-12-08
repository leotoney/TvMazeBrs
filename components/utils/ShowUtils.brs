' ============================================================================
' ShowUtils.brs - data processing shared by the screens.
'
' Included with <script uri="pkg:/components/utils/ShowUtils.brs"/>. Every
' component that includes this file gets its own copy of these functions in
' its own scope (SceneGraph components do not share globals).
'
' Input data is the normalised show AA produced by ApiTask:
'   { id, title, genres[], ratingText, year, network, posterUrl }
' ============================================================================

' ----------------------------------------------------------------------------
' Genre rows (Home RowList)
'
' One row per genre, sorted A-Z; a show with several genres appears in each
' of their rows. Shows without a genre go to a last "Other" row. Each row
' and its items carry a `cardStyle` field (see CardStyles.brs), so the row
' can be sized and each ShowCard can lay itself out.
' Rows are updated in place so the RowList keeps the viewer's focus.
' ----------------------------------------------------------------------------

function OtherGenre() as String
    return "Other"
end function

' Adds `shows` to the genre rows under `root`, creating and inserting new
' genre rows in sorted position. Returns true if any row was inserted.
' Shows are grouped by genre first so each row gets one AppendChildren
' call: every change to live RowList content makes the RowList update.
function AddShowsToGenreRows(root as Object, shows as Object) as Boolean
    byGenre = {}
    byGenre.SetModeCaseSensitive()
    order = []
    for each show in shows
        genres = show.genres
        if genres.Count() = 0 then genres = [OtherGenre()]
        for each genre in genres
            if not byGenre.DoesExist(genre)
                byGenre[genre] = []
                order.Push(genre)
            end if
            byGenre[genre].Push(show)
        end for
    end for

    inserted = false
    for each genre in order
        row = FindGenreRow(root, genre)
        if row = invalid
            row = CreateGenreRow(genre)
            root.InsertChild(row, GenreRowPosition(root, genre))
            inserted = true
        end if
        items = []
        for each show in byGenre[genre]
            item = CreateShowNode(show)
            item.AddFields({ cardStyle: row.cardStyle })
            items.Push(item)
        end for
        row.AppendChildren(items)
    end for
    return inserted
end function

function CreateGenreRow(genre as String) as Object
    row = CreateObject("roSGNode", "ContentNode")
    row.id = genre
    row.title = genre
    row.AddFields({ cardStyle: GenreCardStyle(genre) })
    return row
end function

function FindGenreRow(root as Object, genre as String) as Dynamic
    for i = 0 to root.GetChildCount() - 1
        row = root.GetChild(i)
        if row.id = genre then return row
    end for
    return invalid
end function

' Index at which `genre` keeps the rows sorted (case-insensitive); "Other"
' always goes last.
function GenreRowPosition(root as Object, genre as String) as Integer
    count = root.GetChildCount()
    if genre = OtherGenre() then return count
    key = LCase(genre)
    for i = 0 to count - 1
        other = root.GetChild(i).id
        if other = OtherGenre() or LCase(other) > key then return i
    end for
    return count
end function

' ----------------------------------------------------------------------------
' Genre list (Home MarkupList)
'
' MarkupList content is flat: root -> one child per item, handed to
' GenreListItem through itemContent. Order: Search, All Shows, then one entry
' per genre row (same order as the rows). Item ids are the row ids, so an
' entry finds its row with FindChildIndexById.
' ----------------------------------------------------------------------------

' Special ids for the entries that are not genre rows.
function GenreAllId() as String
    return "__all__"
end function

function GenreSearchId() as String
    return "__search__"
end function

function BuildGenreContent(rowsRoot as Object, activeId as String) as Object
    root = CreateObject("roSGNode", "ContentNode")
    AddGenreItem(root, GenreSearchId(), "Search", "action", activeId)
    AddGenreItem(root, GenreAllId(), "All Shows", "nav", activeId)
    for i = 0 to rowsRoot.GetChildCount() - 1
        genre = rowsRoot.GetChild(i).id
        AddGenreItem(root, genre, genre, "genre", activeId)
    end for
    return root
end function

sub AddGenreItem(root as Object, id as String, title as String, kind as String, activeId as String)
    item = root.CreateChild("ContentNode")
    item.id = id
    item.title = title
    ' Custom fields are added with addFields; the item component reads them.
    item.AddFields({ isActive: (id = activeId), itemKind: kind })
end sub

' Flags the item whose id = activeId; GenreListItem observes isActive.
sub SetActiveGenre(root as Object, activeId as String)
    if root = invalid then return
    for i = 0 to root.GetChildCount() - 1
        item = root.GetChild(i)
        item.isActive = (item.id = activeId)
    end for
end sub

function FindChildIndexById(root as Object, id as String) as Integer
    if root = invalid then return -1
    for i = 0 to root.GetChildCount() - 1
        if root.GetChild(i).id = id then return i
    end for
    return -1
end function

' ----------------------------------------------------------------------------
' RowList content (show posters)
'
' RowList content is two levels deep:
'   root ContentNode
'     row ContentNode (title = row label)
'       item ContentNode (one per poster, handed to ShowCard.itemContent)
' ----------------------------------------------------------------------------

function CreateShowNode(show as Object) as Object
    node = CreateObject("roSGNode", "ContentNode")
    rating = "Not rated"
    if show.ratingText <> "" then rating = "Rating " + show.ratingText + " / 10"
    details = show.year
    if show.network <> ""
        if details <> "" then details = details + "  ·  "
        details = details + show.network
    end if
    ' Standard ContentNode meta-data fields - no addFields needed.
    node.SetFields({
        id: show.id
        title: show.title
        HDPosterUrl: show.posterUrl
        FHDPosterUrl: show.posterUrl
        ShortDescriptionLine1: rating
        ShortDescriptionLine2: details
    })
    ' Custom field: decides which screen opens when the item is selected.
    ' Every TVMaze /shows and /search/shows result is a series.
    mediaType = "series"
    if show.DoesExist("mediaType") and show.mediaType <> invalid then mediaType = show.mediaType
    node.AddFields({ mediaType: mediaType })
    return node
end function

function BuildShowRows(shows as Object, rowSize as Integer, label as String) as Object
    root = CreateObject("roSGNode", "ContentNode")
    AppendShowsToRows(root, shows, rowSize, label)
    return root
end function

' Appends shows to existing RowList content in place: fills the last partial
' row first, then adds new rows. Mutating the content (rather than replacing
' it) keeps the RowList's current focus position when a new page arrives.
sub AppendShowsToRows(root as Object, shows as Object, rowSize as Integer, label as String)
    row = invalid
    rowIndex = root.GetChildCount() - 1
    if rowIndex >= 0
        last = root.GetChild(rowIndex)
        if last.GetChildCount() < rowSize then row = last
    end if

    for each show in shows
        if row = invalid
            row = root.CreateChild("ContentNode")
            rowIndex = root.GetChildCount() - 1
        end if
        row.AppendChild(CreateShowNode(show))
        if row.GetChildCount() >= rowSize
            SetRowTitle(row, rowIndex, rowSize, label)
            row = invalid
        end if
    end for
    if row <> invalid then SetRowTitle(row, rowIndex, rowSize, label)
end sub

sub SetRowTitle(row as Object, rowIndex as Integer, rowSize as Integer, label as String)
    first = rowIndex * rowSize + 1
    last = first + row.GetChildCount() - 1
    row.title = label + "  " + first.ToStr() + " - " + last.ToStr()
end sub

function CountRowItems(root as Object) as Integer
    if root = invalid then return 0
    total = 0
    for i = 0 to root.GetChildCount() - 1
        total = total + root.GetChild(i).GetChildCount()
    end for
    return total
end function

' ----------------------------------------------------------------------------
' Selection routing
'
' A selected content item is either a series or an episode, read from its
' `mediaType` field. Returns the navigationRequest to set on the screen, or
' invalid when there is nothing to open.
' ----------------------------------------------------------------------------

function MediaTypeOf(item as Dynamic) as String
    if item = invalid then return ""
    if not item.HasField("mediaType") then return ""
    value = item.mediaType
    if value = invalid then return ""
    return LCase(value)
end function

function BuildSelectionRequest(item as Dynamic) as Dynamic
    mediaType = MediaTypeOf(item)
    if mediaType = "series"
        return {
            action: "push"
            screen: "SeriesScreen"
            params: { showId: item.id, title: item.title, posterUrl: item.HDPosterUrl }
        }
    else if mediaType = "episode"
        seriesTitle = ""
        if item.HasField("seriesTitle") then seriesTitle = item.seriesTitle
        return {
            action: "push"
            screen: "VideoScreen"
            params: { episodeId: item.id, title: item.title, seriesTitle: seriesTitle, details: item.ShortDescriptionLine1 }
        }
    end if
    print "[Selection] unknown media type: "; mediaType
    return invalid
end function

' RowList rowItemSelected = [rowIndex, itemIndex] -> the item ContentNode.
function GetRowItem(root as Dynamic, position as Dynamic) as Dynamic
    if root = invalid or type(position) <> "roArray" or position.Count() < 2 then return invalid
    row = root.GetChild(position[0])
    if row = invalid then return invalid
    return row.GetChild(position[1])
end function
