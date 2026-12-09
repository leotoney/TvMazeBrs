' ============================================================================
' Theme.brs - the channel's color palette. THE ONLY PLACE COLORS ARE DEFINED.
'
' Change a value here and sideload: every screen and widget picks it up.
' Components include this file and read colors with Theme().<key>; none of
' them contains a 0xRRGGBBAA literal of its own. Values are 0xRRGGBBAA.
' Which key to use where: .claude/skills/roku-ui-colors/SKILL.md.
' ============================================================================

function Theme() as Object
    return {
        ' Backgrounds
        bgScreen: "0x0B0E14FF"        ' Scene background
        bgPanel: "0x121722FF"         ' side panels (Home nav panel)
        bgPlaceholder: "0x1C2230FF"   ' frame behind a loading poster/thumbnail
        bgVideo: "0x000000FF"         ' full-screen video

        ' Focus
        focusAccent: "0x2F6BFFFF"     ' focus pill of every list
        focusFootprint: "0x262C3AFF"  ' focus pill of a list that lost focus
        focusNone: "0x00000000"       ' no footprint (lists whose rows hold images)

        ' Text
        textPrimary: "0xFFFFFFFF"     ' focused text, titles, headings, row labels
        textSecondary: "0xC9CED8FF"   ' unfocused item text, body, status messages
        textTertiary: "0x8A93A6FF"    ' subtitles, hints, section headings
        textDisabled: "0x6B7385FF"    ' missing data ("No image", "Not rated")
        textFocusedBody: "0xE1E5EEFF" ' description of a focused list item

        ' Accents
        accentMeta: "0xFFFFFFFF"    ' ratings, details/air-date lines, active-genre bar
        accentAction: "0x8FB4FFFF"    ' action entries (Search in the genre list)
    }
end function

' Sets the `color` field of child nodes from theme keys, e.g.
'   ApplyThemeColors([["brand", "textPrimary"], ["brandSub", "textTertiary"]])
' Pairs, not an AA: node ids are case-sensitive and AA literal keys are not.
sub ApplyThemeColors(pairs as Object)
    colors = Theme()
    for each pair in pairs
        node = m.top.FindNode(pair[0])
        if node <> invalid then node.color = colors[pair[1]]
    end for
end sub
