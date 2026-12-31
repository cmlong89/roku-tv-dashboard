' Star layers grow from the center and fade, as if flying slowly through space.
sub init()
    m.top.visible = false
end sub

sub onRunning()
    m.top.visible = m.top.running
    if m.top.running then
        m.top.findNode("fly").control = "start"
    else
        m.top.findNode("fly").control = "stop"
    end if
end sub
