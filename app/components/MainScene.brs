' The screen is drawn from source/layout.json: frames, texts, pills and cameras.
sub init()
    m.canvas = m.top.findNode("canvas")
    m.player = m.top.findNode("player")
    m.video = m.top.findNode("video")
    m.videoStatus = m.top.findNode("videoStatus")
    m.videoStatus.font = makeFont(36)
    m.video.setCertificatesFile("common:/certs/ca-bundle.crt")
    m.video.initClientCertificates()
    m.video.observeField("state", "onVideoState")
    m.values = {}
    m.config = ParseJson(ReadAsciiFile("pkg:/source/config.json"))
    m.askedForVideo = false
    ' Video that Home Assistant opens when someone rings closes itself.
    m.ringTimer = m.top.createChild("Timer")
    m.ringTimer.duration = 90
    m.ringTimer.observeField("fire", "closePlayer")
    m.voiceTimer = m.top.createChild("Timer")
    m.voiceTimer.duration = 12
    m.voiceTimer.observeField("fire", "clearVoice")
    m.focusIndex = 0
    m.stars = m.top.findNode("stars")
    m.idleTimer = m.top.findNode("idleTimer")
    m.idleTimer.observeField("fire", "onIdle")
    m.idleTimer.control = "start"
    build()
    showFocus()

    m.task = CreateObject("roSGNode", "HaTask")
    m.task.ids = m.ids
    m.task.observeField("info", "onInfo")
    m.task.observeField("doorbellPicture", "onDoorbellPicture")
    m.task.observeField("message", "onMessage")
    m.task.observeField("needToken", "askToken")
    m.task.control = "run"
    m.top.setFocus(true)
end sub

function makeFont(size as integer) as object
    font = CreateObject("roSGNode", "Font")
    font.uri = "pkg:/fonts/Antonio.ttf"
    font.size = size
    return font
end function

function rgb(hex as string) as string
    return "0x" + Mid(hex, 2) + "FF"
end function

function addImage(name as string, x as integer, y as integer, color as string) as object
    node = m.canvas.createChild("Poster")
    node.uri = "pkg:/images/" + name + ".png"
    node.translation = [x, y]
    node.blendColor = rgb(color)
    return node
end function

function addLabel(text as string, x as integer, y as integer, w as integer, size as integer, color as string) as object
    node = m.canvas.createChild("Label")
    node.text = text
    node.font = makeFont(size)
    node.width = w
    node.color = rgb(color)
    node.translation = [x, y]
    return node
end function

sub build()
    layout = ParseJson(ReadAsciiFile("pkg:/source/layout.json"))
    m.ids = []
    m.texts = {}
    m.targets = []
    m.cameras = {}
    for each f in layout.frames
        addImage(f.image, f.x, f.y, f.color)
    end for
    for each t in layout.texts
        label = addLabel(t.text, t.x, t.y, t.w, t.size, t.color)
        label.horizAlign = t.align
        if t.lines > 1 then
            label.wrap = true
            label.maxLines = t.lines
            label.lineSpacing = 0
        end if
        if t.key <> "" then
            m.texts[t.key] = label
            if Instr(1, t.key, ".") > 0 then m.ids.push(t.key)
        end if
    end for
    m.message = addLabel("", 652, 1036, 1200, 24, "#E7885F")
    m.mapKey = ""
    m.map = invalid
    area = layout.map
    if area <> invalid then
        back = m.canvas.createChild("Rectangle")
        back.translation = [area.x, area.y]
        back.width = area.w
        back.height = area.h
        back.color = "0x1A1420FF"
        m.mapNote = addLabel("NO LOCATIONS RIGHT NOW", area.x, area.y + 78, area.w, 24, "#77668A")
        m.mapNote.horizAlign = "center"
        m.map = m.canvas.createChild("Group")
        m.map.translation = [area.x, area.y]
        m.map.clippingRect = [0, 0, area.w, area.h]
        credit = addLabel("USGS The National Map", area.x, area.y + area.h - 22, area.w - 6, 14, "#FFCC99")
        credit.horizAlign = "right"
    end if
    for each c in layout.cameras
        ring = m.canvas.createChild("Rectangle")
        ring.translation = [c.x - 6, c.y - 6]
        ring.width = c.w + 12
        ring.height = c.h + 12
        back = m.canvas.createChild("Rectangle")
        back.translation = [c.x, c.y]
        back.width = c.w
        back.height = c.h
        back.color = "0x1A1420FF"
        none = addLabel("NO PICTURE", c.x, c.y + 125, c.w, 26, "#77668A")
        none.horizAlign = "center"
        picture = m.canvas.createChild("Poster")
        picture.translation = [c.x, c.y]
        picture.width = c.w
        picture.height = c.h
        picture.loadDisplayMode = "scaleToFit"
        m.cameras[c.kind] = picture
        m.targets.push({ x: c.x, y: c.y, w: c.w, h: c.h, ring: ring, camera: c.kind })
    end for
    first = m.targets.count()
    for each p in layout.pills
        ring = addImage("ring", p.x - 6, p.y - 6, "#FFFFFF")
        shape = addImage("pill", p.x, p.y, p.color)
        label = addLabel(p.name, p.x, p.y, p.w, 27, "#000000")
        label.height = p.h
        label.horizAlign = "center"
        label.vertAlign = "center"
        m.targets.push({ x: p.x, y: p.y, w: p.w, h: p.h, ring: ring, pill: p, shape: shape, label: label })
        if p.id <> invalid then m.ids.push(p.id)
    end for
    m.focusIndex = first
    for i = first to m.targets.count() - 1
        if m.targets[i].pill.voice = true then m.focusIndex = i
    end for
    paintPills()
end sub

sub paintPills()
    for each t in m.targets
        if t.pill <> invalid and t.pill.id <> invalid then
            state = m.values[t.pill.id]
            if state = "on" or state = "open" then
                t.shape.blendColor = rgb(t.pill.color)
                t.label.color = "0x000000FF"
            else
                t.shape.blendColor = "0x3A2D55FF"
                if state = "off" or state = "closed" then t.label.color = "0xFFCC99FF" else t.label.color = "0x77668AFF"
            end if
        end if
    end for
end sub

function doorText(state as dynamic) as string
    if state = "on" or state = "open" then return "OPEN"
    if state = "off" or state = "closed" then return "CLOSED"
    if state = "locked" or state = "unlocked" or state = "opening" or state = "closing" then return UCase(state)
    return "UNKNOWN"
end function

function isOpen(state as dynamic) as boolean
    return state = "on" or state = "open" or state = "opening" or state = "closing" or state = "unlocked"
end function

sub onInfo()
    info = m.task.info
    for i = 0 to m.ids.count() - 1
        m.values[m.ids[i]] = info.v[i]
    end for
    for each key in m.texts
        if Instr(1, key, ".") > 0 then
            m.texts[key].text = doorText(m.values[key])
            if isOpen(m.values[key]) then m.texts[key].color = "0xFF9900FF" else m.texts[key].color = "0xCC99CCFF"
        else if key = "playing" then
            m.texts[key].text = info.playing.join(Chr(10))
        else if info[key] <> invalid then
            m.texts[key].text = info[key]
        end if
    end for
    drawMap(info.map)
    paintPills()
end sub

' Home Assistant works out which map tiles to show and where; see state.jinja.
sub drawMap(data as dynamic)
    if m.map = invalid or type(data) <> "roAssociativeArray" then return
    key = FormatJson(data)
    if key = m.mapKey then return
    m.mapKey = key
    m.map.removeChildrenIndex(m.map.getChildCount(), 0)
    m.mapNote.visible = (data.pins.count() = 0)
    for each t in data.tiles
        tile = m.map.createChild("Poster")
        tile.width = 256
        tile.height = 256
        tile.translation = [t[1], t[2]]
        tile.uri = "https://basemap.nationalmap.gov/arcgis/rest/services/USGSImageryOnly/MapServer/tile/" + t[0]
    end for
    for each p in data.pins
        pin = m.map.createChild("Poster")
        pin.uri = "pkg:/images/pin.png"
        pin.translation = [p[1] - 19, p[2] - 19]
        letter = m.map.createChild("Label")
        letter.text = p[0]
        letter.font = makeFont(20)
        letter.color = "0xFF9900FF"
        letter.width = 38
        letter.height = 38
        letter.horizAlign = "center"
        letter.vertAlign = "center"
        letter.translation = [p[1] - 19, p[2] - 19]
    end for
end sub

sub onDoorbellPicture()
    if m.cameras.doorbell <> invalid then m.cameras.doorbell.uri = m.task.doorbellPicture
end sub

sub onMessage()
    m.message.text = m.task.message
    if m.player.visible and m.video.state <> "playing" and m.task.message <> "" then m.videoStatus.text = m.task.message
end sub

sub showFocus()
    for i = 0 to m.targets.count() - 1
        m.targets[i].ring.visible = (i = m.focusIndex)
    end for
end sub

' Moves to the nearest target in the pressed direction.
sub move(key as string)
    a = m.targets[m.focusIndex]
    ax = a.x + a.w / 2
    ay = a.y + a.h / 2
    best = -1
    bestScore = 1000000
    for i = 0 to m.targets.count() - 1
        b = m.targets[i]
        dx = b.x + b.w / 2 - ax
        dy = b.y + b.h / 2 - ay
        if key = "left" or key = "right" then
            along = dx
            across = Abs(dy)
        else
            along = dy
            across = Abs(dx)
        end if
        if key = "left" or key = "up" then along = -along
        if along > 10 and i <> m.focusIndex then
            score = along + 3 * across
            if score < bestScore then
                bestScore = score
                best = i
            end if
        end if
    end for
    if best >= 0 then m.focusIndex = best
    showFocus()
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    restartIdle()
    if m.stars.running then
        m.stars.running = false
        return true
    end if
    if m.player.visible then
        if key = "back" then closePlayer()
        return true
    end if
    if key = "OK" then
        activate(m.targets[m.focusIndex])
        return true
    else if key = "left" or key = "right" or key = "up" or key = "down" then
        move(key)
        return true
    else if key = "options" then
        m.stars.running = true
        return true
    end if
    return false
end function

sub restartIdle()
    m.idleTimer.control = "stop"
    m.idleTimer.control = "start"
end sub

' After three minutes without a key press, show the starscape unless a camera or dialog is open.
sub onIdle()
    if m.player.visible or m.top.dialog <> invalid then
        restartIdle()
    else
        m.stars.running = true
    end if
end sub

sub activate(t as object)
    if t.camera = "doorbell" then
        openPlayer("OPENING THE CAMERA...")
        m.askedForVideo = true
        call("camera/play_stream", { entity_id: m.config.camera, media_player: m.config.roku, format: "hls" })
    else if t.pill.voice = true then
        startVoice()
    else
        call(t.pill.service, t.pill.data)
    end if
end sub

' OK is still held down here; the Roku closes the microphone when it is let go.
sub startVoice()
    if m.voice <> invalid and m.voice.state = "run" then return
    m.voiceTimer.control = "stop"
    m.voice = CreateObject("roSGNode", "VoiceTask")
    m.voice.observeField("status", "onVoiceStatus")
    m.voice.observeField("action", "onVoiceAction")
    m.voice.control = "run"
end sub

sub onVoiceStatus()
    m.message.text = m.voice.status
    m.voiceTimer.control = "stop"
    m.voiceTimer.control = "start"
end sub

sub clearVoice()
    m.message.text = m.task.message
end sub

sub onVoiceAction()
    for each t in m.targets
        if t.pill <> invalid then name = t.pill.name else name = UCase(t.camera)
        if name = m.voice.action then
            activate(t)
            return
        end if
    end for
end sub

sub call(service as string, data as object)
    m.task.command = { service: service, data: data }
end sub

sub askToken()
    dialog = CreateObject("roSGNode", "StandardKeyboardDialog")
    dialog.title = "Connect to Home Assistant"
    dialog.message = ["Enter a long-lived access token."]
    dialog.textEditBox.maxTextLength = 400
    dialog.buttons = ["Save"]
    dialog.observeField("buttonSelected", "onToken")
    m.top.dialog = dialog
end sub

sub onToken()
    text = m.top.dialog.text
    if text = "" then return
    m.top.dialog.close = true
    m.top.setFocus(true)
    m.task.command = { token: text }
end sub

sub openPlayer(text as string)
    m.videoStatus.visible = true
    m.videoStatus.text = text
    m.player.visible = true
end sub

sub onStreamUrl()
    m.stars.running = false
    m.video.control = "stop"
    openPlayer("CONNECTING TO THE CAMERA...")
    content = CreateObject("roSGNode", "ContentNode")
    content.url = m.top.streamUrl
    content.streamFormat = "hls"
    content.live = true
    m.video.content = content
    m.video.control = "play"
    m.ringTimer.control = "stop"
    if not m.askedForVideo then m.ringTimer.control = "start"
    m.askedForVideo = false
end sub

sub onVideoState()
    if m.video.state = "playing" then
        m.videoStatus.visible = false
    else if m.video.state = "error" then
        m.videoStatus.visible = true
        m.videoStatus.text = "VIDEO ERROR " + m.video.errorCode.toStr() + ". PRESS BACK."
    end if
end sub

sub closePlayer()
    m.ringTimer.control = "stop"
    m.askedForVideo = false
    m.video.control = "stop"
    m.player.visible = false
    m.top.setFocus(true)
    restartIdle()
end sub
