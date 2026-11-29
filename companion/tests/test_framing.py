from taca_companion.framing import LineSplitter


def test_partial_line_waits_for_newline():
    s = LineSplitter()
    assert s.feed(b'{"a":') == []
    assert s.feed(b"1}\n") == ['{"a":1}']


def test_many_lines_in_one_read_and_crlf_and_blank_lines():
    s = LineSplitter()
    assert s.feed(b"one\ntwo\r\n\nthree\nfo") == ["one", "two", "three"]
    assert s.feed(b"ur\n") == ["four"]


def test_multibyte_character_split_across_reads():
    s = LineSplitter()
    data = "café \U0001F69C\n".encode("utf-8")
    out = []
    for i in range(len(data)):
        out += s.feed(data[i : i + 1])
    assert out == ["café \U0001F69C"]


def test_invalid_bytes_do_not_raise():
    assert LineSplitter().feed(b"a\xffb\n") == ["a�b"]
