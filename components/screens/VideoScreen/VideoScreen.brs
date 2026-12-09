' ============================================================================
' VideoScreen.brs - episode player (render thread).
'
' Plays a sample stream for any episode. The Video node draws its own
' buffering and trickplay UI and shows content.title in it.
' ============================================================================

sub init()
    m.video = m.top.FindNode("video")
    m.errorLabel = m.top.FindNode("errorLabel")
    ApplyThemeColors([
        ["background", "bgVideo"]
        ["errorLabel", "textSecondary"]
    ])
    m.video.ObserveField("state", "onVideoStateChanged")
end sub

' Big Buck Bunny, 720p MP4 (Blender Foundation, CC BY 3.0), hosted on archive.org.
' archive.org redirects to a mirror server; the Video node follows redirects.
' Change streamFormat in startPlayback too if you switch to an HLS or DASH URL.
function DemoStreamUrl() as String
    return "https://archive.org/download/BigBuckBunny_124/Content/big_buck_bunny_720p_surround.mp4"
end function

' ----------------------------------------------------------------------------
' Screen contract
' ----------------------------------------------------------------------------

function onScreenShown(event as Object) as Boolean
    if event.reason = "push" then startPlayback(event.params)
    m.video.SetFocus(true)
    return true
end function

function onScreenHidden(event as Object) as Boolean
    if event.reason = "removed" then m.video.control = "stop"
    return true
end function

' ----------------------------------------------------------------------------
' Playback
' ----------------------------------------------------------------------------

sub startPlayback(params as Object)
    content = CreateObject("roSGNode", "ContentNode")
    content.SetFields({
        url: DemoStreamUrl()
        streamFormat: "mp4"
        title: playerTitle(params)
        id: TextOf(params.episodeId)
    })
    m.video.content = content
    m.video.control = "play"
end sub

' "Under the Dome  ·  S1 E3  ·  3. Manhunt" - shown in the trickplay bar.
function playerTitle(params as Object) as String
    parts = []
    seriesTitle = TextOf(params.seriesTitle)
    details = TextOf(params.details)
    title = TextOf(params.title)
    if seriesTitle <> "" then parts.Push(seriesTitle)
    ' details is "S1 E3  ·  2013-07-08  ·  43 min"; keep only the episode code.
    if details <> "" then parts.Push(details.Split("  ·  ")[0])
    if title <> "" then parts.Push(title)
    return parts.Join("  ·  ")
end function

sub onVideoStateChanged()
    state = m.video.state
    if state = "error"
        message = "This video can't be played."
        if m.video.errorMsg <> "" then message = message + Chr(10) + m.video.errorMsg
        m.errorLabel.text = message + Chr(10) + "Press Back to return."
        m.errorLabel.visible = true
    else if state = "playing"
        m.errorLabel.visible = false
    else if state = "finished"
        ' Return to the series page when the episode ends.
        m.top.navigationRequest = { action: "pop" }
    end if
end sub

function TextOf(value as Dynamic) as String
    t = type(value)
    if t = "String" or t = "roString" then return value
    return ""
end function
