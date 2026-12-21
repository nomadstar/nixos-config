import io
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
import detect_hardware as hw


def adapter(vendor, slot, boot=False, chip="0000"):
    return dict(vendor=vendor, pciDevice=chip, pciAddress="0000:" + slot, boot=boot)


def fixture(**changes):
    return dict(dict(arch="x86_64", model="A520I AC", chassis="3", cpu="amd",
                     processor="AMD Ryzen 5 5500", battery=False, backlight=False,
                     mt7921=False, cardReader=False, panels=[], accelerators=[], mounts={},
                     gpus=[adapter("amd", "03:00.0", True, "7590")]), **changes)


def unexpected(question, choices):
    raise AssertionError(question)


class HardwareTests(unittest.TestCase):
    def test_radeon(self):
        h = hw.classify(fixture(), unexpected)
        self.assertTrue(h["gfx1200"])
        self.assertEqual(h["npus"], [])
        self.assertFalse(h["portable"])

    def test_victus(self):
        gpus = [adapter("nvidia", "0a:00.0"), adapter("intel", "00:02.0", True)]
        h = hw.classify(fixture(cpu="intel", processor="12th Gen Intel Core i5-12450H",
                                gpus=gpus, battery=True, chassis="10", panels=["eDP-2"]), unexpected)
        self.assertEqual((h["mode"], h["nvidiaBus"], h["panel"]), ("prime", "PCI:10:0:0", "eDP-2"))
        self.assertTrue(h["portable"])
        self.assertEqual(h["npus"], [])

    def test_npu_catalog(self):
        for model, vendor in [("Intel(R) Core(TM) Ultra 7 155H", "intel"),
                              ("AMD Ryzen AI 9 HX 370 w/ Radeon 890M", "amd"),
                              ("AMD Ryzen 7 8840U with Radeon Graphics", "amd"),
                              ("Intel Core Ultra 7 155HX", None), ("AMD Ryzen 7 8840HS", None)]:
            self.assertEqual(hw.model_npu(model), vendor)

    def test_missing_pci_asks(self):
        f = fixture(processor="AMD Ryzen AI 9 HX 370")
        for reply, expected in [("sí", ["amd"]), ("no", []), ("no sé", [])]:
            self.assertEqual(hw.npu_support(f, lambda q, opts: reply), expected)

    def test_pci_before_driver(self):
        with TemporaryDirectory() as tmp, patch.object(hw, "SYS", Path(tmp)):
            for chip, vendor in [("7d1d", "8086"), ("17f0", "1022"), ("145a", "1022")]:
                p = hw.SYS / "bus/pci/devices" / chip
                p.mkdir(parents=True)
                (p / "device").write_text("0x" + chip)
                (p / "vendor").write_text("0x" + vendor)
            self.assertEqual(hw.npu_support(fixture(accelerators=hw.accelerators()), unexpected),
                             ["amd", "intel"])

    def test_ambiguity(self):
        seen = []
        def answer(question, choices):
            seen.append(question)
            return choices[-1]
        h = hw.classify(fixture(chassis="10", gpus=[], accelerators=[dict(kind=None, device="unknown")]), answer)
        self.assertEqual(len(seen), 3)
        self.assertEqual((h["mode"], h["npus"]), ("básico", []))

    def test_amd_prime_needs_confirmation(self):
        f = fixture(gpus=[adapter("nvidia", "02:00.0"), adapter("amd", "0b:00.0", True)])
        h = hw.classify(f, lambda q, opts: opts[0])
        self.assertEqual((h["mode"], h["amdBus"], h["nvidiaBus"]), ("prime-amd", "PCI:11:0:0", "PCI:2:0:0"))
        self.assertFalse(h["gfx1200"])

    def test_input_retries_and_separates_output(self):
        answers = io.StringIO("0\n99\n2\n")
        with patch("sys.stdin", answers), patch("sys.stderr", io.StringIO()) as prompt:
            self.assertEqual(hw.choose("Modelo", ["A", "B"]), "B")
            self.assertIn("Modelo", prompt.getvalue())

    def test_unknown_accelerator(self):
        f = fixture(accelerators=[dict(kind=None, device="8086:0000")])
        self.assertEqual(hw.npu_support(f, lambda q, opts: opts[-1]), [])

    def test_arch(self):
        with self.assertRaises(ValueError):
            hw.classify(fixture(arch="aarch64"), unexpected)


if __name__ == "__main__":
    unittest.main()
