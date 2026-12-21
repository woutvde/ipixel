import datetime as dt
import sys
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

try:
    import bleak
except ModuleNotFoundError:
    bleak = types.ModuleType("bleak")

    class BleakClient:
        def __init__(self, *args, **kwargs):
            pass

    bleak.BleakClient = BleakClient
    bleak.BleakScanner = object
    sys.modules["bleak"] = bleak

import ipixel


class ClockModeTest(unittest.IsolatedAsyncioTestCase):
    async def capture_clock_mode(self, h24, style=2, show_date=True):
        device = ipixel.IPixel("00:00:00:00:00:00", verbose=False)
        packets = []

        async def fake_send(data, wait=1.0, response=True):
            packets.append(data)
            return []

        device.send = fake_send
        await device.clock_mode(style=style, h24=h24, show_date=show_date)
        return packets[0]

    async def test_24_hour_clock_uses_documented_selector(self):
        packet = await self.capture_clock_mode(True)
        self.assertEqual(packet[:6], bytes([11, 0, 0x06, 0x01, 2, 1]))
        self.assertEqual(packet[6], 1)

    async def test_12_hour_clock_uses_documented_selector(self):
        packet = await self.capture_clock_mode(False)
        self.assertEqual(packet[:6], bytes([11, 0, 0x06, 0x01, 2, 0]))
        self.assertEqual(packet[6], 1)

    async def test_clock_packet_matches_dart_golden(self):
        class FixedDateTime(dt.datetime):
            @classmethod
            def now(cls, tz=None):
                return cls(2026, 11, 7, 16, 36, 24)

        original = ipixel.datetime.datetime
        ipixel.datetime.datetime = FixedDateTime
        try:
            packet = await self.capture_clock_mode(True, style=1, show_date=False)
        finally:
            ipixel.datetime.datetime = original
        self.assertEqual(packet.hex(" "), "0b 00 06 01 01 01 00 1a 0b 07 06")


if __name__ == "__main__":
    unittest.main()
