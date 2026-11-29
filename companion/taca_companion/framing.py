"""Cut a byte stream into newline-delimited UTF-8 lines."""

import codecs


class LineSplitter:
    """Collects bytes as they arrive and returns each complete line as text.

    A line, or one multi-byte character, may be split across reads. Empty lines are dropped.
    """

    def __init__(self):
        self._decoder = codecs.getincrementaldecoder("utf-8")(errors="replace")
        self._pending = ""

    def feed(self, data):
        self._pending += self._decoder.decode(data)
        *lines, self._pending = self._pending.split("\n")
        return [line for line in (raw.rstrip("\r") for raw in lines) if line]
