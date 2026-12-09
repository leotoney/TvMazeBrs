' GenreListItem.brs - renders one entry of the genre MarkupList.

sub init()
    m.label = m.top.FindNode("label")
    m.activeBar = m.top.FindNode("activeBar")
    m.icon = m.top.FindNode("icon")
    m.content = invalid
    m.theme = Theme() ' cached: updateAppearance runs on every focus change
    m.activeBar.color = m.theme.accentMeta
    m.label.color = m.theme.textSecondary
end sub

' MarkupList recycles item components while scrolling, so the same instance
' can be handed different ContentNodes over its lifetime. Stop observing the
' previous one before observing the new one.
sub onItemContentChanged()
    if m.content <> invalid then m.content.UnobserveField("isActive")
    m.content = m.top.itemContent
    if m.content = invalid then return

    m.label.text = m.content.title
    ' Items are recycled, so the icon and label position are set every time.
    hasIcon = (m.content.itemKind = "action")
    m.icon.visible = hasIcon
    if hasIcon
        m.label.translation = [82, 0]
        m.label.width = 280
    else
        m.label.translation = [32, 0]
        m.label.width = 330
    end if
    m.content.ObserveField("isActive", "updateAppearance")
    updateAppearance()
end sub

sub updateAppearance()
    if m.content = invalid then return

    isActive = (m.content.isActive = true)
    kind = m.content.itemKind
    focused = m.top.focusPercent > 0.5

    m.activeBar.visible = isActive
    if isActive
        m.label.font = "font:MediumBoldSystemFont"
    else
        m.label.font = "font:MediumSystemFont"
    end if

    if focused or isActive
        m.label.color = m.theme.textPrimary
    else if kind = "action"
        m.label.color = m.theme.accentAction ' Search stands out as an action
    else
        m.label.color = m.theme.textSecondary
    end if
    m.icon.blendColor = m.label.color
end sub
