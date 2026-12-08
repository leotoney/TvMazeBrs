' EpisodeListItem.brs - renders one episode row of the series page.

sub init()
    m.thumbnail = m.top.FindNode("thumbnail")
    m.noImage = m.top.FindNode("noImage")
    m.title = m.top.FindNode("title")
    m.details = m.top.FindNode("details")
    m.description = m.top.FindNode("description")
end sub

' MarkupList recycles items while scrolling, so every field is set each time.
sub onItemContentChanged()
    content = m.top.itemContent
    if content = invalid then return

    ' Episode stills are 16:9; the portrait show placeholder would distort,
    ' so a missing image shows a "No image" label on the frame instead.
    m.thumbnail.uri = content.HDPosterUrl
    m.noImage.visible = (content.HDPosterUrl = "")

    m.title.text = content.title
    m.details.text = content.ShortDescriptionLine1
    if content.Description <> ""
        m.description.text = content.Description
    else
        m.description.text = "No description available."
    end if
end sub

sub updateFocus()
    if m.top.focusPercent > 0.5
        m.title.color = "0xFFFFFFFF"
        m.description.color = "0xE1E5EEFF"
    else
        m.title.color = "0xC9CED8FF"
        m.description.color = "0x8A93A6FF"
    end if
end sub
