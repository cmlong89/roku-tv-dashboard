sub Main(args as dynamic)
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    input = CreateObject("roInput")
    screen.setMessagePort(port)
    input.setMessagePort(port)
    scene = screen.CreateScene("MainScene")
    screen.show()
    PlayFrom(scene, args)
    while true
        msg = wait(0, port)
        if type(msg) = "roSGScreenEvent" then
            if msg.isScreenClosed() then return
        else if type(msg) = "roInputEvent" then
            PlayFrom(scene, msg.getInfo())
        end if
    end while
end sub

' Home Assistant sends the stream address as "u" (camera.play_stream) or "contentId" (deep link).
sub PlayFrom(scene as object, args as dynamic)
    if type(args) <> "roAssociativeArray" then return
    url = args.u
    if url = invalid then url = args.contentId
    if url <> invalid and url <> "" then scene.streamUrl = url
end sub
