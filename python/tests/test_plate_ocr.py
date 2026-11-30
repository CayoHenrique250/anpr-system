import unittest
from unittest.mock import patch

import numpy as np

from plate_ocr import normalize, preprocess_original, preprocess_contrast, recognize_plate


class FakeRecognitionResult:
    def __init__(self, text: str, score: float):
        self.json = {"res": {"rec_text": text, "rec_score": score}}


class FakeRecognizer:
    def __init__(self, outputs):
        self.outputs = list(outputs)
        self.calls = 0

    def predict(self, input, batch_size=1):
        self.calls += 1
        return [self.outputs.pop(0)]


class PlateOCRTests(unittest.TestCase):
    def test_normalizes_mercosur_plate(self):
        self.assertEqual(normalize("abc1d23"), "ABC1D23")

    def test_normalizes_legacy_plate(self):
        self.assertEqual(normalize("abc1234"), "ABC1234")

    def test_corrects_common_ocr_confusions(self):
        self.assertEqual(normalize("ABC1D2B"), "ABC1D28")

    def test_extracts_plate_with_country_label(self):
        self.assertEqual(normalize("BRASIL ABC1D23"), "ABC1D23")

    def test_rejects_short_text(self):
        self.assertIsNone(normalize("AB12"))

    def test_preprocessing_preserves_three_channels(self):
        image = np.zeros((50, 180, 3), dtype=np.uint8)
        self.assertEqual(preprocess_original(image).shape[2], 3)
        self.assertEqual(preprocess_contrast(image).shape[2], 3)
        self.assertGreaterEqual(preprocess_original(image).shape[1], 360)

    def test_clear_result_uses_one_ocr_attempt(self):
        fake = FakeRecognizer([FakeRecognitionResult("ABC1D23", 0.99)])
        with patch("plate_ocr._get_recognizer", return_value=fake):
            result = recognize_plate(np.zeros((60, 240, 3), dtype=np.uint8))

        self.assertEqual(result["text"], "ABC1D23")
        self.assertTrue(result["valid"])
        self.assertFalse(result["ambiguous"])
        self.assertEqual(result["attempts"], 1)
        self.assertEqual(fake.calls, 1)

    def test_uncertain_result_retries_and_agreement_is_recorded(self):
        fake = FakeRecognizer([
            FakeRecognitionResult("ABC1D23", 0.91),
            FakeRecognitionResult("ABC1D23", 0.94),
        ])
        with patch("plate_ocr._get_recognizer", return_value=fake):
            result = recognize_plate(np.zeros((60, 240, 3), dtype=np.uint8))

        self.assertEqual(result["text"], "ABC1D23")
        self.assertFalse(result["ambiguous"])
        self.assertEqual(result["attempts"], 2)
        self.assertTrue(result["needs_confirmation"])

    def test_conflicting_valid_reads_require_confirmation(self):
        fake = FakeRecognizer([
            FakeRecognitionResult("ABC1D23", 0.92),
            FakeRecognitionResult("ABC1D28", 0.97),
        ])
        with patch("plate_ocr._get_recognizer", return_value=fake):
            result = recognize_plate(np.zeros((60, 240, 3), dtype=np.uint8))

        self.assertEqual(result["text"], "ABC1D28")
        self.assertTrue(result["ambiguous"])
        self.assertTrue(result["needs_confirmation"])
        self.assertEqual(result["alternatives"], ["ABC1D23", "ABC1D28"])


if __name__ == "__main__":
    unittest.main()
