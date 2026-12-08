' ============================================================================
' ApiTask.brs - runs on a Task thread.
'
' Responsibilities (API side only, no UI):
'   * build TVMaze URLs
'   * perform HTTPS GETs with roUrlTransfer (with a timeout)
'   * ParseJson the body
'   * normalise raw TVMaze show objects into small, null-safe AAs so the UI
'     thread never has to defend against missing JSON properties
' ============================================================================

sub init()
    ' The function the Task thread executes when control = "RUN".
    m.top.functionName = "runRequest"
end sub

function TvMazeBaseUrl() as String
    return "https://api.tvmaze.com"
end function

function RequestTimeoutMs() as Integer
    return 15000
end function

sub runRequest()
    request = m.top.request
    if request = invalid then request = {}

    kind = SafeString(request.type, "")
    response = { type: kind, ok: false, status: 0, error: "", shows: [] }

    if kind = "shows"
        ' GET /shows?page=N - the full show index, ~250 shows per page.
        page = 0
        if IsNumber(request.page) then page = Int(request.page)
        response.page = page
        result = HttpGetJson(TvMazeBaseUrl() + "/shows?page=" + page.ToStr())
        CopyResult(result, response)
        if result.ok then response.shows = NormalizeShowList(result.json)

    else if kind = "search"
        ' GET /search/shows?q=QUERY - returns [{ score, show }, ...]
        query = SafeString(request.query, "")
        response.query = query
        response.requestId = request.requestId
        encoder = CreateObject("roUrlTransfer")
        result = HttpGetJson(TvMazeBaseUrl() + "/search/shows?q=" + encoder.Escape(query))
        CopyResult(result, response)
        if result.ok then response.shows = NormalizeSearchResults(result.json)

    else if kind = "series"
        ' GET /shows/ID?embed=seasons - one show's details plus its seasons.
        showId = SafeString(request.showId, "")
        response.showId = showId
        if showId = ""
            response.error = "No show id given."
        else
            encoder = CreateObject("roUrlTransfer")
            result = HttpGetJson(TvMazeBaseUrl() + "/shows/" + encoder.Escape(showId) + "?embed=seasons")
            CopyResult(result, response)
            if result.ok
                response.show = NormalizeShowDetails(result.json)
                response.seasons = NormalizeSeasons(result.json)
                if response.show = invalid
                    response.ok = false
                    response.error = "TVMaze returned an unexpected show."
                end if
            end if
        end if

    else if kind = "episodes"
        ' GET /seasons/ID/episodes - every episode of one season.
        seasonId = SafeString(request.seasonId, "")
        response.seasonId = seasonId
        response.episodes = []
        if seasonId = ""
            response.error = "No season id given."
        else
            encoder = CreateObject("roUrlTransfer")
            result = HttpGetJson(TvMazeBaseUrl() + "/seasons/" + encoder.Escape(seasonId) + "/episodes")
            CopyResult(result, response)
            if result.ok then response.episodes = NormalizeEpisodes(result.json)
        end if

    else
        response.error = "Unknown request type: " + kind
    end if

    ' Setting an interface field from the Task thread fires the observer
    ' callback on the render thread of whoever observes it.
    m.top.response = response
end sub

sub CopyResult(result as Object, response as Object)
    response.ok = result.ok
    response.status = result.status
    response.error = result.error
end sub

' ----------------------------------------------------------------------------
' HTTP
' ----------------------------------------------------------------------------

' Performs an HTTPS GET and parses JSON. Never throws; always returns
' { ok, status, error, json }.
function HttpGetJson(url as String) as Object
    result = { ok: false, status: 0, error: "", json: invalid }

    port = CreateObject("roMessagePort")
    xfer = CreateObject("roUrlTransfer")
    xfer.SetMessagePort(port)
    xfer.SetUrl(url)
    ' HTTPS needs a CA bundle; Roku ships one at common:/certs/ca-bundle.crt.
    xfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
    xfer.InitClientCertificates()
    xfer.AddHeader("Accept", "application/json")
    xfer.EnableEncodings(true)
    xfer.RetainBodyOnError(true)

    ' Async + Wait lets us enforce a timeout and read the HTTP status code,
    ' which the synchronous GetToString() does not expose.
    if not xfer.AsyncGetToString()
        result.error = "Could not start the request."
        return result
    end if

    timer = CreateObject("roTimespan")
    while true
        remaining = RequestTimeoutMs() - timer.TotalMilliseconds()
        if remaining <= 0
            xfer.AsyncCancel()
            result.error = "The request timed out."
            return result
        end if

        msg = Wait(remaining, port)
        if type(msg) = "roUrlEvent"
            if msg.GetInt() = 1 ' 1 = transfer complete
                code = msg.GetResponseCode()
                result.status = code
                if code = 200
                    json = ParseJson(msg.GetString())
                    if json = invalid
                        result.error = "TVMaze returned invalid JSON."
                    else
                        result.json = json
                        result.ok = true
                    end if
                else if code < 0
                    ' Negative codes are network (cURL) errors, e.g. no connection.
                    result.error = "Network error: " + msg.GetFailureReason()
                else
                    result.error = "TVMaze returned HTTP " + code.ToStr() + "."
                end if
                return result
            end if
        end if
    end while
    return result
end function

' ----------------------------------------------------------------------------
' JSON normalisation - every property access is null/type safe.
' ParseJson maps JSON null to `invalid`, so raw.image can be invalid,
' raw.rating.average can be invalid, etc.
' ----------------------------------------------------------------------------

function NormalizeShowList(json as Dynamic) as Object
    shows = []
    if not IsArray(json) then return shows
    for each raw in json
        show = NormalizeShow(raw)
        if show <> invalid then shows.Push(show)
    end for
    return shows
end function

function NormalizeSearchResults(json as Dynamic) as Object
    shows = []
    if not IsArray(json) then return shows
    for each hit in json
        if IsAA(hit)
            show = NormalizeShow(hit.show)
            if show <> invalid then shows.Push(show)
        end if
    end for
    return shows
end function

' Converts a raw TVMaze show into:
' { id, title, genres[], ratingText, year, network, posterUrl }
function NormalizeShow(raw as Dynamic) as Dynamic
    if not IsAA(raw) then return invalid
    if not IsNumber(raw.id) then return invalid

    genres = []
    if IsArray(raw.genres)
        for each genre in raw.genres
            name = SafeString(genre, "")
            if name <> "" then genres.Push(name)
        end for
    end if

    ratingText = ""
    if IsAA(raw.rating)
        if IsNumber(raw.rating.average) then ratingText = FormatRating(raw.rating.average)
    end if

    posterUrl = ""
    if IsAA(raw.image)
        posterUrl = SafeString(raw.image.medium, "")
        if posterUrl = "" then posterUrl = SafeString(raw.image.original, "")
    end if
    posterUrl = SecureUrl(posterUrl)

    year = ""
    premiered = SafeString(raw.premiered, "")
    if Len(premiered) >= 4 then year = Left(premiered, 4)

    network = ""
    if IsAA(raw.network)
        network = SafeString(raw.network.name, "")
    end if
    if network = "" and IsAA(raw.webChannel)
        network = SafeString(raw.webChannel.name, "")
    end if

    return {
        id: Int(raw.id).ToStr()
        title: SafeString(raw.name, "Untitled")
        genres: genres
        ratingText: ratingText
        year: year
        network: network
        posterUrl: posterUrl
    }
end function

' NormalizeShow plus the fields only the series page needs:
' { ...NormalizeShow, mediaType: "series", summary, status, posterLargeUrl }
function NormalizeShowDetails(raw as Dynamic) as Dynamic
    show = NormalizeShow(raw)
    if show = invalid then return invalid

    show.mediaType = "series"
    show.summary = StripHtml(SafeString(raw.summary, ""))
    show.status = SafeString(raw.status, "")

    ' The original image is large; the Poster decodes it at display size.
    show.posterLargeUrl = show.posterUrl
    if IsAA(raw.image)
        original = SecureUrl(SafeString(raw.image.original, ""))
        if original <> "" then show.posterLargeUrl = original
    end if
    return show
end function

' Reads raw._embedded.seasons into [{ id, number, name, episodeCount, startYear, endYear }].
' episodeCount is 0 when TVMaze does not know it yet.
function NormalizeSeasons(raw as Dynamic) as Object
    seasons = []
    if not IsAA(raw) then return seasons
    ' Bracket access: "_embedded" is not a valid BrightScript identifier.
    embedded = raw["_embedded"]
    if not IsAA(embedded) then return seasons
    if not IsArray(embedded.seasons) then return seasons

    for each item in embedded.seasons
        if IsAA(item) and IsNumber(item.id)
            number = 0
            if IsNumber(item.number) then number = Int(item.number)
            episodeCount = 0
            if IsNumber(item.episodeOrder) then episodeCount = Int(item.episodeOrder)
            seasons.Push({
                id: Int(item.id).ToStr()
                number: number
                name: SafeString(item.name, "")
                episodeCount: episodeCount
                startYear: YearOf(item.premiereDate)
                endYear: YearOf(item.endDate)
            })
        end if
    end for
    return seasons
end function

' [{ id, mediaType: "episode", season, number, title, airdate, runtime, summary, imageUrl }]
' number is 0 for specials (TVMaze gives them no number); runtime is minutes, 0 if unknown.
function NormalizeEpisodes(json as Dynamic) as Object
    episodes = []
    if not IsArray(json) then return episodes
    for each raw in json
        if IsAA(raw) and IsNumber(raw.id)
            season = 0
            if IsNumber(raw.season) then season = Int(raw.season)
            number = 0
            if IsNumber(raw.number) then number = Int(raw.number)
            runtime = 0
            if IsNumber(raw.runtime) then runtime = Int(raw.runtime)
            imageUrl = ""
            if IsAA(raw.image) then imageUrl = SecureUrl(SafeString(raw.image.medium, ""))
            episodes.Push({
                id: Int(raw.id).ToStr()
                mediaType: "episode"
                season: season
                number: number
                title: SafeString(raw.name, "Untitled")
                airdate: SafeString(raw.airdate, "")
                runtime: runtime
                summary: StripHtml(SafeString(raw.summary, ""))
                imageUrl: imageUrl
            })
        end if
    end for
    return episodes
end function

' "2013-06-24" -> "2013"; anything else -> "".
function YearOf(value as Dynamic) as String
    text = SafeString(value, "")
    if Len(text) >= 4 then return Left(text, 4)
    return ""
end function

' TVMaze image URLs are sometimes plain http; Roku needs https here.
function SecureUrl(url as String) as String
    if Left(url, 7) = "http://" then return "https://" + Mid(url, 8)
    return url
end function

' TVMaze summaries are HTML ("<p>A <b>show</b> about...</p>").
' Removes tags and decodes the common entities.
function StripHtml(html as String) as String
    tags = CreateObject("roRegex", "<[^>]*>", "")
    text = tags.ReplaceAll(html, "")
    text = text.Replace("&nbsp;", " ").Replace("&quot;", Chr(34)).Replace("&#39;", "'")
    text = text.Replace("&lt;", "<").Replace("&gt;", ">").Replace("&amp;", "&")
    return text.Trim()
end function

' 8 -> "8.0", 7.85 -> "7.9" (works for Integer, Float and Double).
function FormatRating(value as Dynamic) as String
    scaled = Int(value * 10 + 0.5)
    return (scaled \ 10).ToStr() + "." + (scaled mod 10).ToStr()
end function

function SafeString(value as Dynamic, fallback as String) as String
    t = type(value)
    if t = "String" or t = "roString" then return value
    return fallback
end function

' type() is safe on every value, including invalid (JSON null).
function IsNumber(value as Dynamic) as Boolean
    t = type(value)
    return t = "Integer" or t = "roInteger" or t = "roInt" or t = "Float" or t = "roFloat" or t = "Double" or t = "roDouble" or t = "LongInteger" or t = "roLongInteger"
end function

function IsAA(value as Dynamic) as Boolean
    return type(value) = "roAssociativeArray"
end function

function IsArray(value as Dynamic) as Boolean
    return type(value) = "roArray"
end function
