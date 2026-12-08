' ============================================================================
' main.brs - channel entry point.
'
' The main BrightScript thread only owns the roSGScreen and its message loop.
' All UI work happens on the SceneGraph render thread (components/*.brs) and
' all network work happens on Task threads (components/ApiTask.brs).
' ============================================================================

sub Main(args as Dynamic)
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.SetMessagePort(port)

    ' CreateScene instantiates components/MainScene.xml, which builds the
    ' Home and Search screens as children.
    screen.CreateScene("MainScene")
    screen.Show()

    ' Keep the channel alive until the scene is closed. An unhandled Back
    ' key press on the Home screen closes the scene and exits the channel.
    while true
        msg = Wait(0, port)
        if type(msg) = "roSGScreenEvent"
            if msg.IsScreenClosed() then return
        end if
    end while
end sub
