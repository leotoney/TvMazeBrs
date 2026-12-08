' ============================================================================
' CardStyles.brs - poster card styles for RowList rows.
'
' Included by ShowCard (to lay itself out) and HomeScreen (to size each row).
' To add a style: add an entry to CardStyles(), then map genres to it in
' GenreCardStyle(). Everything else (row heights, item sizes, card layout)
' is derived from these numbers.
'
'   cardSize    [w, h] of one RowList item; the RowList clips anything outside it
'   posterSize  [w, h] of the poster; the card adds a 6px margin for the focus ring
'   spacing     horizontal gap between cards in the row
'   titleSize   font size of the title under the poster
'   ratingSize  font size of the rating line
' ============================================================================

function CardStyles() as Object
    return {
        default: {
            name: "default"
            cardSize: [172, 300]
            posterSize: [160, 225]
            spacing: 14
            titleSize: 20
            ratingSize: 18
        }
        ' Double the default card in both directions.
        large: {
            name: "large"
            cardSize: [344, 600]
            posterSize: [320, 450]
            spacing: 24
            titleSize: 30
            ratingSize: 24
        }
    }
end function

' Returns the named style, or the default one for an unknown or empty name.
function CardStyle(name as Dynamic) as Object
    styles = CardStyles()
    style = invalid
    if type(name) = "String" or type(name) = "roString" then style = styles.Lookup(name)
    if style = invalid then style = styles.default
    return style
end function

' Which style a genre row uses. TVMaze calls the kids genre "Children".
function GenreCardStyle(genre as String) as String
    ' AA keys are case-insensitive, so "Family" and "family" both match.
    large = { children: true, kids: true, family: true, fantasy: true, comedy: true }
    if large.DoesExist(genre) then return "large"
    return "default"
end function
