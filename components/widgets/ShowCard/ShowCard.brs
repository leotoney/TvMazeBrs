' ShowCard.brs - renders one poster in a RowList.

sub init()
    m.poster = m.top.FindNode("poster")
    m.title = m.top.FindNode("title")
    m.rating = m.top.FindNode("rating")
    m.focusRing = m.top.FindNode("focusRing")
    m.frame = m.top.FindNode("frame")
    m.styleName = ""

    m.theme = Theme() ' cached: updateFocus runs on every focus change
    m.frame.color = m.theme.bgPlaceholder
    m.title.color = m.theme.textSecondary
    m.rating.color = m.theme.accentMeta
end sub

' Sizes and places every child for a card style. RowList recycles cards
' between rows, so a card can change style; it only re-lays out on a change.
sub applyStyle(styleName as Dynamic)
    style = CardStyle(styleName)
    if style.name = m.styleName then return
    m.styleName = style.name

    w = style.posterSize[0]
    h = style.posterSize[1]
    m.frame.width = w
    m.frame.height = h
    ' loadWidth/loadHeight decode the image at display size; set them before
    ' the uri so the image is not decoded twice.
    m.poster.width = w
    m.poster.height = h
    m.poster.loadWidth = w
    m.poster.loadHeight = h
    m.focusRing.width = w + 12
    m.focusRing.height = h + 12

    titleY = h + 19
    m.title.translation = [6, titleY]
    m.title.width = w
    m.title.height = style.titleSize + 8
    m.title.font = MakeFont("font:BoldSystemFontFile", style.titleSize)

    m.rating.translation = [6, titleY + style.titleSize + 8]
    m.rating.width = w
    m.rating.height = style.ratingSize + 6
    m.rating.font = MakeFont("font:SystemFontFile", style.ratingSize)
end sub

function MakeFont(uri as String, size as Integer) as Object
    font = CreateObject("roSGNode", "Font")
    font.uri = uri
    font.size = size
    return font
end function

sub onItemContentChanged()
    content = m.top.itemContent
    if content = invalid then return

    styleName = invalid
    if content.HasField("cardStyle") then styleName = content.cardStyle
    applyStyle(styleName)

    ' Shows without an image get the bundled placeholder directly instead of
    ' an empty URI (an empty Poster would show nothing at all).
    if content.HDPosterUrl <> ""
        m.poster.uri = content.HDPosterUrl
    else
        m.poster.uri = "pkg:/images/placeholder.png"
    end if

    m.title.text = content.title
    m.rating.text = content.ShortDescriptionLine1
    if content.ShortDescriptionLine1 = "Not rated"
        m.rating.color = m.theme.textDisabled
    else
        m.rating.color = m.theme.accentMeta
    end if
end sub

' Show the ring and brighten the title on the one focused card.
'   focusPercent    - focus of this card WITHIN its row. Every row remembers
'                     its own focused card, so it stays 1 after you move to
'                     another row.
'   rowFocusPercent - focus of this card's ROW; drops to 0 on row change.
'   rowListHasFocus - false when focus moved out of the RowList entirely.
' Only the product of all three identifies the card the viewer is on.
sub updateFocus()
    amount = 0.0
    if m.top.rowListHasFocus = true then amount = m.top.focusPercent * m.top.rowFocusPercent
    m.focusRing.opacity = amount

    if amount > 0.5
        m.title.color = m.theme.textPrimary
    else
        m.title.color = m.theme.textSecondary
    end if
end sub
