// lib/qrContent.js
// What a QR code holds, for the text extractor (services/ui/capture/CaptureService.qml, components/capture/): its
// kind, what the preview shows, what a click copies and what a right click opens.
.pragma library

// Nerd Font glyphs (Material Design range)
var glyphs = {
    link:  String.fromCodePoint(0xF0337), // nf-md-link
    wifi:  String.fromCodePoint(0xF05A9), // nf-md-wifi
    mail:  String.fromCodePoint(0xF01EE), // nf-md-email
    phone: String.fromCodePoint(0xF03F2), // nf-md-phone
    key:   String.fromCodePoint(0xF0306), // nf-md-key
    card:  String.fromCodePoint(0xF0B2E), // nf-md-card_account_details
    text:  String.fromCodePoint(0xF0432)  // nf-md-qrcode
}

// { kind, label, glyph, title, detail, copy, sensitive, open, copied }
//   title/detail: the preview's two lines. For links, title is the host and detail the whole URL.
//   copy: what a click copies (Wi-Fi: the password); sensitive: keep it out of cliphist.
//   open: what a right click opens ("" when nothing); copied: the notification's title.
function describe(data) {
    let s = String(data)

    let url = s.match(/^(https?:\/\/)([^\/?#]+)(.*)$/i)
    if (url)
        return { kind: "link", label: "Link", glyph: glyphs.link, title: url[2], detail: s, copy: s,
                 sensitive: false, open: s, copied: "Copied link" }

    if (/^WIFI:/i.test(s)) {
        let f = _fields(s.slice(5))
        // No T field but a password still means a secured network (T is optional in practice)
        let security = /^nopass$/i.test(f.T ?? "") || (!f.T && !f.P) ? "Open network"
                     : f.T ? f.T.toUpperCase() : "Secured"
        return { kind: "wifi", label: "Wi-Fi", glyph: glyphs.wifi, title: f.S || "Wi-Fi network",
                 detail: f.P ? `${security} · click copies the password` : security, copy: f.P || f.S || "",
                 sensitive: !!f.P, open: "", copied: f.P ? "Copied Wi-Fi password" : "Copied network name" }
    }

    let mail = s.match(/^mailto:([^?]+)/i)
    if (mail)
        return { kind: "mail", label: "Email", glyph: glyphs.mail, title: decodeURIComponent(mail[1]), detail: s,
                 copy: decodeURIComponent(mail[1]), sensitive: false, open: s, copied: "Copied email address" }

    let tel = s.match(/^tel:(.+)$/i)
    if (tel)
        return { kind: "phone", label: "Phone", glyph: glyphs.phone, title: tel[1], detail: s, copy: tel[1],
                 sensitive: false, open: "", copied: "Copied phone number" }

    let otp = s.match(/^otpauth:\/\/(\w+)\/([^?]*)/i)
    if (otp)
        return { kind: "otp", label: "2FA secret", glyph: glyphs.key, title: decodeURIComponent(otp[2]) || "Account",
                 detail: `${otp[1].toUpperCase()} · copied out of the clipboard history`, copy: s, sensitive: true,
                 open: "", copied: "Copied 2FA secret" }

    if (/^BEGIN:VCARD/i.test(s)) {
        let name = s.match(/^FN[^:]*:(.*)$/im)?.[1] ?? "Contact"
        return { kind: "contact", label: "Contact", glyph: glyphs.card, title: name.trim(), detail: "vCard",
                 copy: s, sensitive: false, open: "", copied: "Copied contact" }
    }

    let lines = s.split("\n")
    return { kind: "text", label: "Text", glyph: glyphs.text, title: lines[0],
             detail: lines.length > 1 ? `${lines.length} lines` : `${s.length} characters`, copy: s,
             sensitive: false, open: "", copied: "Copied QR code" }
}

// "T:WPA;S:name;P:pass;;" -> { T, S, P }, with \; \, \: \\ unescaped.
function _fields(body) {
    let out = {}, key = "", val = "", inVal = false
    for (let i = 0; i < body.length; i++) {
        let c = body[i]
        if (c === "\\" && i + 1 < body.length) { (inVal ? (val += body[++i]) : (key += body[++i])); continue }
        if (!inVal && c === ":") { inVal = true; continue }
        if (c === ";") { if (key) out[key.toUpperCase()] = val; key = ""; val = ""; inVal = false; continue }
        inVal ? (val += c) : (key += c)
    }
    if (key) out[key.toUpperCase()] = val
    return out
}
