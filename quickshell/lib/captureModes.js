// lib/captureModes.js
// The capture overlay's four modes as the HUD shows them (components/capture/CaptureHud.qml, CaptureModeStrip.qml):
// key, label, Nerd Font glyph. Keep the order in step with CaptureService.modes (keys 1–4).
.pragma library

var list = [
    { mode: "shot",   key: "1", label: "Screenshot", glyph: String.fromCodePoint(0xF0100) }, // nf-md-camera
    { mode: "text",   key: "2", label: "Text",       glyph: String.fromCodePoint(0xF113D) }, // nf-md-text_recognition
    { mode: "color",  key: "3", label: "Color",      glyph: String.fromCodePoint(0xF020A) }, // nf-md-eyedropper
    { mode: "record", key: "4", label: "Record",     glyph: String.fromCodePoint(0xF044B) }  // nf-md-record_rec
]

function info(mode) {
    return list.find(m => m.mode === mode) ?? list[1]
}

// Other glyphs the HUD and the recording pill use
var glyphs = {
    oneLine:  String.fromCodePoint(0xF0BDF), // nf-md-wrap_disabled
    monitor:  String.fromCodePoint(0xF0379), // nf-md-monitor
    window:   String.fromCodePoint(0xF08C6), // nf-md-application
    audio:    String.fromCodePoint(0xF057E), // nf-md-volume_high
    audioOff: String.fromCodePoint(0xF0581), // nf-md-volume_off
    mic:      String.fromCodePoint(0xF036C), // nf-md-microphone
    micOff:   String.fromCodePoint(0xF036D), // nf-md-microphone_off
    gif:      String.fromCodePoint(0xF0D78), // nf-md-file_gif_box
    stop:     String.fromCodePoint(0xF04DB)  // nf-md-stop
}
