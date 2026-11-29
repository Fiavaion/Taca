-- English: speech and voice commands. Plain everyday words (D12).

Taca.Strings.add("en", {
    ["speech.board"] = {
        label = "Attention {attention}, working {working}, next {next}",
        speak = "Needs attention: {attention}. Working: {working}. Next up: {next}.",
    },
    ["cmd.voice.heard"] = { label = "Voice answer", speak = "What the voice program heard" },
    ["voice.listening"] = { label = "Listening", speak = "I am listening" },
    ["voice.choose"] = { label = "Which one?", speak = "Which one did you mean?" },
    ["voice.none"] = { label = "Did not catch that", speak = "I did not catch that" },
    ["voice.unavailable"] = { label = "Voice is not working", speak = "Voice is not working now" },
})
