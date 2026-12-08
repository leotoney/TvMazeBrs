' ============================================================================
' NavigationController.brs - screen stack (see NavigationController.xml for
' the public contract).
'
' m.stack holds the screen nodes, bottom (index 0) to top. Every screen in the
' stack is also a child of this Group; only the top one is visible.
' ============================================================================

sub init()
    m.stack = []
end sub

' ----------------------------------------------------------------------------
' Public functions (callFunc)
' ----------------------------------------------------------------------------

' request = { screen: "ComponentName", params: {} }
' Returns the new screen node, or invalid if the component does not exist.
function pushScreen(request as Object) as Dynamic
    screen = createScreen(request)
    if screen = invalid then return invalid

    ' Hide (but keep) the screen being covered so its state is preserved.
    current = topScreen()
    if current <> invalid and current.visible
        current.callFunc("onScreenHidden", { reason: "covered" })
        current.visible = false
    end if

    m.stack.Push(screen)
    m.top.AppendChild(screen)
    updateState()

    screen.callFunc("onScreenShown", { reason: "push", params: paramsOf(request) })
    return screen
end function

' Removes the top screen and shows the one beneath it. Returns false (and
' does nothing) when only one screen is left.
function popScreen(params = invalid as Dynamic) as Boolean
    if m.stack.Count() <= 1 then return false

    removeTopScreen()
    previous = topScreen()
    previous.visible = true
    updateState()

    ' The uncovered screen restores its own focus.
    previous.callFunc("onScreenShown", { reason: "resume", params: {} })
    return true
end function

' Swaps the top screen for a new one (the stack does not grow).
function replaceScreen(request as Object) as Dynamic
    screen = createScreen(request)
    if screen = invalid then return invalid

    if m.stack.Count() > 0 then removeTopScreen()
    m.stack.Push(screen)
    m.top.AppendChild(screen)
    updateState()

    screen.callFunc("onScreenShown", { reason: "push", params: paramsOf(request) })
    return screen
end function

' ----------------------------------------------------------------------------
' Requests coming from screens
' ----------------------------------------------------------------------------

sub onNavigationRequest(event as Object)
    request = event.GetData()
    source = event.GetRoSGNode()
    if type(request) <> "roAssociativeArray" then return

    ' Only the visible (top) screen may navigate; ignore stale requests from
    ' covered screens, e.g. a late network callback.
    top = topScreen()
    if top = invalid or not source.IsSameNode(top)
        print "[NavigationController] ignored request from a covered screen: "; source.subtype()
        return
    end if

    action = request.action
    if action = "push"
        pushScreen(request)
    else if action = "pop" or action = "back"
        popScreen()
    else if action = "replace"
        replaceScreen(request)
    else
        print "[NavigationController] unknown action: "; action
    end if
end sub

' ----------------------------------------------------------------------------
' Back key
' ----------------------------------------------------------------------------

' Receives keys no screen consumed. Back pops; on the last screen it is not
' handled, so the scene closes and the channel exits.
function onKeyEvent(key as String, press as Boolean) as Boolean
    if press and key = "back" then return popScreen()
    return false
end function

' ----------------------------------------------------------------------------
' Helpers
' ----------------------------------------------------------------------------

function createScreen(request as Object) as Dynamic
    name = ""
    if type(request) = "roAssociativeArray"
        t = type(request.screen)
        if t = "roString" or t = "String" then name = request.screen
    end if
    if name = ""
        print "[NavigationController] request needs a screen name"
        return invalid
    end if

    screen = CreateObject("roSGNode", name)
    if screen = invalid
        print "[NavigationController] no component named "; name
        return invalid
    end if

    screen.id = name
    if screen.HasField("navigationRequest")
        screen.ObserveFieldScoped("navigationRequest", "onNavigationRequest")
    end if
    return screen
end function

sub removeTopScreen()
    screen = m.stack.Pop()
    screen.callFunc("onScreenHidden", { reason: "removed" })
    screen.UnobserveFieldScoped("navigationRequest")
    ' Removing the last reference destroys the node and its children.
    m.top.RemoveChild(screen)
end sub

function topScreen() as Dynamic
    if m.stack.Count() = 0 then return invalid
    return m.stack.Peek()
end function

function paramsOf(request as Object) as Object
    if type(request.params) = "roAssociativeArray" then return request.params
    return {}
end function

sub updateState()
    m.top.currentScreen = topScreen()
    m.top.stackSize = m.stack.Count()
end sub
