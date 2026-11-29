# The long-lived speech host. Fixed text: nothing the mod sends is ever placed in this script.
# Each request is one line on stdin: "<rate> <volume> <base64 of the UTF-8 text>".
# The answer is one line on stdout: "done", or "error" when the request could not be spoken.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Speech
$voice = New-Object System.Speech.Synthesis.SpeechSynthesizer
if ($env:TACA_SPEECH_NULL -eq '1') { $voice.SetOutputToNull() }
[Console]::Out.WriteLine('ready')
while ($true) {
    $line = [Console]::In.ReadLine()
    if ($null -eq $line) { break }
    try {
        $parts = $line.Split(' ')
        $voice.Rate = [int]$parts[0]
        $voice.Volume = [int]$parts[1]
        $voice.Speak([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($parts[2])))
        [Console]::Out.WriteLine('done')
    } catch {
        [Console]::Out.WriteLine('error')
    }
}
