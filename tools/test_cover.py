import pathlib
import struct
import unittest

COVER = pathlib.Path(__file__).resolve().parent.parent / "marketing" / "cover.png"


class CoverTest(unittest.TestCase):
    def test_cover_is_a_png_of_the_recommended_store_size(self):
        data = COVER.read_bytes()
        self.assertEqual(data[:8], b"\x89PNG\r\n\x1a\n")
        self.assertEqual(struct.unpack(">II", data[16:24]), (630, 500))


if __name__ == "__main__":
    unittest.main()
