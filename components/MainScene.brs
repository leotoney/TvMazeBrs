' ============================================================================
' MainScene.brs - app bootstrap: opens the Home screen via the navigation
' controller and signals launch completion.
' ============================================================================

sub init()
    m.top.backgroundUri = ""
    m.top.backgroundColor = Theme().bgScreen

    m.navigation = m.top.FindNode("navigation")

    ' The controller creates HomeScreen, adds it to the stack and calls its
    ' onScreenShown, which puts focus on "All Shows" in the genre list.
    home = m.navigation.callFunc("pushScreen", { screen: "HomeScreen" })
    if home <> invalid then home.ObserveField("contentReady", "onHomeContentReady")
end sub

' Roku certification asks channels to signal when the first screen is usable.
sub onHomeContentReady(event as Object)
    if event.GetData() = true then m.top.signalBeacon("AppLaunchComplete")
end sub
