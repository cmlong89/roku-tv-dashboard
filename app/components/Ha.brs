' Shared by HaTask and VoiceTask: the connection to Home Assistant.
sub connect()
    m.config = ParseJson(ReadAsciiFile("pkg:/source/config.json"))
    m.baseUrl = m.config.url
    m.section = CreateObject("roRegistrySection", "auth")
    m.token = m.section.read("token")
end sub

function transfer(path as string) as object
    x = CreateObject("roUrlTransfer")
    x.SetCertificatesFile("common:/certs/ca-bundle.crt")
    x.InitClientCertificates()
    x.SetUrl(m.baseUrl + path)
    x.AddHeader("Authorization", "Bearer " + m.token)
    x.AddHeader("Content-Type", "application/json")
    return x
end function

' Posts text, or the file at tmp:/ if speech describes a recording.
function send(path as string, body as string, speech = "" as string) as object
    x = transfer(path)
    port = CreateObject("roMessagePort")
    x.SetMessagePort(port)
    x.RetainBodyOnError(true)
    if speech <> "" then
        x.AddHeader("X-Speech-Content", speech)
        started = x.AsyncPostFromFile(body)
    else
        started = x.AsyncPostFromString(body)
    end if
    if not started then return { code: -1, body: "" }
    msg = wait(15000, port)
    if type(msg) <> "roUrlEvent" then
        x.AsyncCancel()
        return { code: -2, body: "" }
    end if
    return { code: msg.GetResponseCode(), body: msg.GetString() }
end function
