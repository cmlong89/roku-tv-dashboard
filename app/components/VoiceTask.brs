' Records while OK is held, has Home Assistant turn it into text, then carries out the command.
sub init()
    m.top.functionName = "listen"
end sub

sub listen()
    mic = CreateObject("roMicrophone")
    if mic = invalid or not mic.CanRecord() then
        m.top.status = "THIS REMOTE HAS NO MICROPHONE THE APP CAN USE"
        return
    end if
    port = CreateObject("roMessagePort")
    mic.SetMessagePort(port)
    mic.SetPrompt("Say a command, then let go of OK")
    if not mic.StartRecording() then
        m.top.status = "THE MICROPHONE DID NOT OPEN. HOLD OK WHILE YOU TALK."
        return
    end if
    sound = CreateObject("roByteArray")
    rate = 16000
    while true
        msg = wait(20000, port)
        if type(msg) <> "roMicrophoneEvent" or not msg.IsRecordingInfo() then exit while
        info = msg.GetInfo()
        if info.sample_rate <> invalid then rate = info.sample_rate
        if info.sample_data <> invalid then sound.append(info.sample_data)
        if sound.count() > rate * 2 * 15 then exit while
    end while
    mic.StopRecording()
    if sound.count() < rate then
        m.top.status = "HOLD OK WHILE YOU TALK, THEN LET GO"
        return
    end if

    m.top.status = "WORKING ON IT..."
    connect()
    text = transcribe(sound, rate)
    if text = "" then return
    heard = Chr(34) + UCase(text) + Chr(34) + "   "
    words = plain(text)
    action = appAction(words)
    if action <> "" then
        m.top.status = heard + "OPENING " + action
        m.top.action = action
    else if m.config.block_garage and isGarageCommand(words) then
        m.top.status = heard + "THE GARAGE DOOR CAN'T BE OPERATED FROM THE TV"
    else
        m.top.status = heard + ask(text)
    end if
end sub

' Returns the spoken words, or "" after showing what went wrong.
function transcribe(sound as object, rate as integer) as string
    file = "tmp:/voice.wav"
    wav = wavHeader(sound.count(), rate)
    wav.append(sound)
    wav.WriteFile(file)
    about = "format=wav; codec=pcm; sample_rate=" + rate.toStr() + "; bit_rate=16; channel=1; language=en-US"
    r = send("/api/stt/" + m.config.stt, file, about)
    DeleteFile(file)
    data = ParseJson(r.body)
    if r.code <> 200 or type(data) <> "roAssociativeArray" or data.result <> "success" then
        m.top.status = "HOME ASSISTANT COULD NOT LISTEN (" + r.code.toStr() + ")"
        return ""
    end if
    if data.text = invalid or data.text.trim() = "" then
        m.top.status = "DIDN'T CATCH THAT. TRY AGAIN."
        return ""
    end if
    return data.text.trim()
end function

' Uses Home Assistant's built-in commands, which only reach devices exposed to Assist.
function ask(text as string) as string
    r = send("/api/conversation/process", FormatJson({ text: text, language: "en", agent_id: "conversation.home_assistant" }))
    data = ParseJson(r.body)
    if r.code <> 200 or type(data) <> "roAssociativeArray" then return "HOME ASSISTANT DID NOT ANSWER (" + r.code.toStr() + ")"
    speech = data.response.speech
    if speech = invalid or speech.plain = invalid or speech.plain.speech = invalid or speech.plain.speech = "" then return "DONE"
    return UCase(speech.plain.speech)
end function

' Lower case with punctuation removed.
function plain(text as string) as string
    return CreateObject("roRegex", "[^a-z ]", "").ReplaceAll(LCase(text), "").trim()
end function

' Short commands that the app does itself, named after its buttons.
function appAction(words as string) as string
    if words.tokenize(" ").count() > 5 then return ""
    if not CreateObject("roRegex", "^(please )?(open|launch|start|show|go to|watch|put on) ", "").IsMatch(words) then return ""
    for each pair in m.config.voice_words
        if CreateObject("roRegex", pair[0], "").IsMatch(words) then return pair[1]
    end for
    return ""
end function

' Spoken garage commands are refused unless settings.json allows them. Questions are fine.
function isGarageCommand(words as string) as boolean
    if Instr(1, words, "garage") = 0 then return false
    return not CreateObject("roRegex", "^(is|are|was|what|when|which|did|has) ", "").IsMatch(words)
end function

function wavHeader(size as integer, rate as integer) as object
    h = CreateObject("roByteArray")
    h.FromAsciiString("RIFF")
    number(h, size + 36, 4)
    h.append(ascii("WAVEfmt "))
    number(h, 16, 4)
    number(h, 1, 2)
    number(h, 1, 2)
    number(h, rate, 4)
    number(h, rate * 2, 4)
    number(h, 2, 2)
    number(h, 16, 2)
    h.append(ascii("data"))
    number(h, size, 4)
    return h
end function

function ascii(text as string) as object
    b = CreateObject("roByteArray")
    b.FromAsciiString(text)
    return b
end function

' Adds a number, lowest byte first.
sub number(b as object, value as integer, bytes as integer)
    for i = 1 to bytes
        b.push(value mod 256)
        value = value \ 256
    end for
end sub
