sub init()
    m.top.functionName = "runLoop"
end sub

sub runLoop()
    connect()
    m.lastPicture = ""
    m.pictureCount = 0
    m.forecast = {}
    m.forecastWait = 0
    m.events = []
    m.eventsWait = 0
    m.eventsNote = "LOADING"
    m.holdMessage = 0
    m.template = ReadAsciiFile("pkg:/source/state.jinja").replace("__IDS__", FormatJson(m.top.ids))

    port = CreateObject("roMessagePort")
    m.top.observeField("command", port)
    if m.token = "" then m.top.needToken = true
    delay = 1
    while true
        msg = wait(delay, port)
        delay = m.top.pollMs
        if type(msg) = "roSGNodeEvent" then
            handle(msg.getData())
            delay = 700
        else if m.token <> "" then
            poll()
        end if
    end while
end sub

sub handle(cmd as object)
    if cmd.token <> invalid then
        m.token = cmd.token.trim()
        m.section.write("token", m.token)
        m.section.flush()
        m.top.message = "CONNECTING..."
        return
    end if
    if m.token = "" then
        m.top.needToken = true
        return
    end if
    r = request("/api/services/" + cmd.service, cmd.data)
    if r.code > 0 and r.code <> 200 and r.code <> 401 then
        m.top.message = "HOME ASSISTANT COULD NOT DO THAT (" + r.code.toStr() + ")"
        m.holdMessage = 2
    end if
end sub

sub poll()
    r = request("/api/template", { template: m.template, variables: { events: m.events, events_note: m.eventsNote } })
    if r.code <> 200 then
        if r.code <> 401 then m.top.message = "CAN'T REACH HOME ASSISTANT (" + r.code.toStr() + ")"
        return
    end if
    info = ParseJson(r.body)
    if type(info) <> "roAssociativeArray" then return
    updateEvents(info.calendars)
    updateForecast()
    info.append(m.forecast)
    m.top.info = info
    if m.holdMessage > 0 then m.holdMessage-- else m.top.message = ""

    if m.config.picture <> "" and info.picture <> m.lastPicture and info.picture <> "unknown" and info.picture <> "unavailable" then
        path = download(m.config.picture)
        if path <> "" then
            m.lastPicture = info.picture
            m.top.doorbellPicture = path
        end if
    end if
end sub

' Fetches the next two weeks of calendar events about every five minutes, sooner after a failure.
' state.jinja sorts them and words the dates, so finished events drop off between fetches.
sub updateEvents(calendars as object)
    m.eventsWait--
    if m.eventsWait > 0 then return
    m.eventsWait = 20
    if calendars.count() = 0 then
        m.events = []
        m.eventsNote = "CALENDARS NOT FOUND"
        return
    end if
    r = request("/api/services/calendar/get_events?return_response", { entity_id: calendars, duration: { days: 14 } })
    data = invalid
    if r.code = 200 then data = ParseJson(r.body)
    if type(data) <> "roAssociativeArray" or type(data.service_response) <> "roAssociativeArray" then
        if m.events.count() = 0 then m.eventsNote = "CALENDAR NOT AVAILABLE"
        return
    end if
    found = []
    for each id in data.service_response
        for each e in data.service_response[id].events
            if found.count() < 100 then found.push([e.start, e["end"], e.summary])
        end for
    end for
    m.events = found
    m.eventsNote = "NOTHING COMING UP"
    m.eventsWait = 100
end sub

' Fetches the daily forecast about every half hour, sooner after a failure.
sub updateForecast()
    if m.config.weather = "" then return
    m.forecastWait--
    if m.forecastWait > 0 then return
    m.forecastWait = 20
    r = request("/api/services/weather/get_forecasts?return_response", { entity_id: m.config.weather, type: "daily" })
    if r.code <> 200 then return
    data = ParseJson(r.body)
    if type(data) <> "roAssociativeArray" or data.service_response = invalid then return
    weather = data.service_response[m.config.weather]
    if weather = invalid or type(weather.forecast) <> "roArray" then return
    last = weather.forecast.count() - 1
    if last > 2 then last = 2
    for i = 0 to last
        day = weather.forecast[i]
        when = CreateObject("roDateTime")
        when.FromISO8601String(Left(day.datetime, 19))
        key = "f" + i.toStr()
        sky = UCase(day.condition).replace("-", " ")
        if sky = "PARTLYCLOUDY" then sky = "PARTLY CLOUDY"
        m.forecast[key + "sky"] = sky
        m.forecast[key + "top"] = UCase(Left(when.GetWeekday(), 3)) + " " + degrees(day.temperature) + " / " + degrees(day.templow)
    end for
    m.forecastWait = 600
end sub

function degrees(value as dynamic) as string
    if value = invalid then return "--"
    return Int(value + 0.5).toStr() + "°"
end function

' Saves a picture to temporary storage and returns its path, or "" if it failed.
function download(path as string) as string
    m.pictureCount++
    file = "tmp:/picture" + m.pictureCount.toStr() + ".jpg"
    x = transfer(path)
    port = CreateObject("roMessagePort")
    x.SetMessagePort(port)
    if not x.AsyncGetToFile(file) then return ""
    msg = wait(12000, port)
    if type(msg) <> "roUrlEvent" then
        x.AsyncCancel()
        return ""
    end if
    if msg.GetResponseCode() <> 200 then return ""
    if m.pictureCount > 12 then DeleteFile("tmp:/picture" + (m.pictureCount - 12).toStr() + ".jpg")
    return file
end function

' Sends JSON to Home Assistant, and asks for a new token if it refuses this one.
function request(path as string, body as object) as object
    r = send(path, FormatJson(body))
    if r.code = 401 then
        m.token = ""
        m.section.delete("token")
        m.section.flush()
        m.top.message = "HOME ASSISTANT DID NOT ACCEPT THE TOKEN"
        m.top.needToken = true
    end if
    return r
end function
