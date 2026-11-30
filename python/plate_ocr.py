"""Recognition-only OCR helpers for Brazilian vehicle license plates.

YOLO has already localized the plate, so this module only recognizes the
characters in the cropped region. It runs one fast pass by default and retries
with a contrast-enhanced image only when the first result is weak or invalid.
"""

from __future__ import annotations

import json
import os
import re
from threading import Lock
from typing import Any

import cv2
import numpy as np

LEGACY = re.compile(r"^[A-Z]{3}[0-9]{4}$")
MERCOSUR = re.compile(r"^[A-Z]{3}[0-9][A-Z][0-9]{2}$")

TO_DIGIT = {
    "O": "0",
    "I": "1",
    "Z": "2",
    "S": "5",
    "B": "8",
    "G": "6",
    "Q": "0",
}
TO_LETTER = {value: key for key, value in TO_DIGIT.items() if key != "Q"}

# A second OCR inference is deliberately reserved for uncertain results to
# avoid doubling latency for clear plates during continuous scanning.
OCR_RETRY_THRESHOLD = float(os.getenv("ANPR_OCR_RETRY_THRESHOLD", "0.95"))
AUTO_CONFIRMATION_THRESHOLD = float(os.getenv("ANPR_OCR_AUTO_THRESHOLD", "0.95"))

_recognizer: Any | None = None
_recognizer_lock = Lock()


class OCRDependencyError(RuntimeError):
    """Raised when PaddleOCR/PaddlePaddle is unavailable."""


def _get_recognizer() -> Any:
    """Initialize one recognition-only model and reuse it across requests."""
    global _recognizer

    if _recognizer is not None:
        return _recognizer

    with _recognizer_lock:
        if _recognizer is not None:
            return _recognizer

        try:
            from paddleocr import TextRecognition
        except Exception as error:
            raise OCRDependencyError(
                "PaddleOCR TextRecognition is unavailable. Install the pinned "
                "dependencies from api/requirements.txt."
            ) from error

        model_name = os.getenv("ANPR_OCR_MODEL", "PP-OCRv6_medium_rec")

        try:
            _recognizer = TextRecognition(
                model_name=model_name,
                device=os.getenv("ANPR_OCR_DEVICE", "cpu"),
            )
        except Exception as error:
            raise OCRDependencyError(
                f"Could not initialize PaddleOCR model '{model_name}': {error}"
            ) from error

    return _recognizer


def _resize_for_ocr(image: np.ndarray) -> np.ndarray:
    """Keep a readable plate size without creating unnecessarily huge inputs."""
    if image is None or not isinstance(image, np.ndarray) or image.size == 0:
        raise ValueError("The plate crop is empty or invalid.")

    height, width = image.shape[:2]
    if width <= 0 or height <= 0:
        raise ValueError("The plate crop has invalid dimensions.")

    if width < 360:
        scale = 360 / width
        image = cv2.resize(
            image,
            None,
            fx=scale,
            fy=scale,
            interpolation=cv2.INTER_CUBIC,
        )
    elif width > 1600:
        scale = 1600 / width
        image = cv2.resize(
            image,
            None,
            fx=scale,
            fy=scale,
            interpolation=cv2.INTER_AREA,
        )

    return image


def preprocess_original(image: np.ndarray) -> np.ndarray:
    """First pass: preserve the original plate colors and character edges."""
    return _resize_for_ocr(image.copy())


def preprocess_contrast(image: np.ndarray) -> np.ndarray:
    """Fallback pass: improve contrast and gently sharpen difficult crops."""
    resized = _resize_for_ocr(image.copy())
    gray = cv2.cvtColor(resized, cv2.COLOR_BGR2GRAY)
    clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
    enhanced = clahe.apply(gray)
    blurred = cv2.GaussianBlur(enhanced, (0, 0), sigmaX=1.0)
    sharpened = cv2.addWeighted(enhanced, 1.25, blurred, -0.25, 0)
    return cv2.cvtColor(sharpened, cv2.COLOR_GRAY2BGR)


def normalize(raw: str) -> str | None:
    """Normalize OCR text against both Brazilian plate patterns.

    PaddleOCR may read small labels around the registration as well. Search
    seven-character windows and correct only common letter/digit confusions at
    positions where the Brazilian plate format defines the character class.
    """
    text = re.sub(r"[^A-Z0-9]", "", raw.upper())
    if len(text) < 7:
        return None

    candidates: list[tuple[str, int, int]] = []

    for start in range(len(text) - 6):
        window = text[start : start + 7]
        for mercosur_format in (True, False):
            characters = list(window)

            for index in range(7):
                wants_letter = index < 3 or (index == 4 and mercosur_format)
                if wants_letter and characters[index].isdigit():
                    characters[index] = TO_LETTER.get(
                        characters[index], characters[index]
                    )
                elif not wants_letter and characters[index].isalpha():
                    characters[index] = TO_DIGIT.get(
                        characters[index], characters[index]
                    )

            candidate = "".join(characters)
            if LEGACY.fullmatch(candidate) or MERCOSUR.fullmatch(candidate):
                changes = sum(
                    left != right for left, right in zip(window, candidate)
                )
                candidates.append((candidate, changes, start))

    if not candidates:
        return None

    candidates.sort(key=lambda item: (item[1], item[2]))
    return candidates[0][0]


def _read_result(output: Any) -> tuple[str, float] | None:
    """Extract rec_text and rec_score from PaddleX OCRResult outputs."""
    payload: Any = getattr(output, "json", None)
    if callable(payload):
        payload = payload()

    if payload is None and isinstance(output, dict):
        payload = output

    if isinstance(payload, str):
        try:
            payload = json.loads(payload)
        except json.JSONDecodeError:
            return None

    if not isinstance(payload, dict):
        return None

    result = payload.get("res", payload)
    if not isinstance(result, dict):
        return None

    text = result.get("rec_text", "")
    score = result.get("rec_score", 0.0)

    if isinstance(text, list):
        text = text[0] if text else ""
    if isinstance(score, list):
        score = score[0] if score else 0.0

    try:
        return str(text).strip(), float(score)
    except (TypeError, ValueError):
        return None


def _predict(image: np.ndarray) -> tuple[str, float]:
    recognizer = _get_recognizer()
    outputs = recognizer.predict(input=image, batch_size=1)

    for output in outputs or []:
        parsed = _read_result(output)
        if parsed and parsed[0]:
            return parsed

    return "", 0.0


def warmup_ocr() -> None:
    """Load the OCR model during API startup rather than on the first request."""
    dummy = np.zeros((72, 360, 3), dtype=np.uint8)
    _predict(dummy)


def recognize_plate(plate_crop: np.ndarray) -> dict[str, Any]:
    """Recognize a YOLO-cropped plate, retrying only uncertain readings."""
    first_raw, first_score = _predict(preprocess_original(plate_crop))
    first_normalized = normalize(first_raw) if first_raw else None

    attempts = [
        {
            "raw": first_raw,
            "normalized": first_normalized,
            "confidence": max(0.0, min(float(first_score), 1.0)),
            "preprocessing": "original",
        }
    ]

    # Clear, valid predictions use one model call. Weak or malformed readings
    # get one independent contrast-enhanced retry.
    if (
        first_normalized is None
        or first_score < OCR_RETRY_THRESHOLD
    ):
        second_raw, second_score = _predict(preprocess_contrast(plate_crop))
        second_normalized = normalize(second_raw) if second_raw else None
        attempts.append(
            {
                "raw": second_raw,
                "normalized": second_normalized,
                "confidence": max(0.0, min(float(second_score), 1.0)),
                "preprocessing": "contrast",
            }
        )

    valid_attempts = [item for item in attempts if item["normalized"]]
    if valid_attempts:
        valid_attempts.sort(key=lambda item: item["confidence"], reverse=True)
        best = valid_attempts[0]
        distinct_readings = {item["normalized"] for item in valid_attempts}
        ambiguous = len(distinct_readings) > 1
        text = str(best["normalized"])
        confidence = float(best["confidence"])
        valid = True
    else:
        best = max(attempts, key=lambda item: item["confidence"])
        text = re.sub(r"[^A-Z0-9]", "", str(best["raw"]).upper())
        confidence = float(best["confidence"])
        valid = False
        ambiguous = False

    needs_confirmation = (
        not valid
        or ambiguous
        or confidence < AUTO_CONFIRMATION_THRESHOLD
    )

    return {
        "text": text,
        "raw_text": str(best["raw"]),
        "confidence": round(confidence, 4),
        "valid": valid,
        "ambiguous": ambiguous,
        "needs_confirmation": needs_confirmation,
        "attempts": len(attempts),
        "preprocessing": best["preprocessing"],
        "alternatives": sorted(
            {str(item["normalized"]) for item in valid_attempts}
        ),
    }


if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(
        description="Recognize a Brazilian vehicle license plate crop."
    )
    parser.add_argument("image", help="Path to a cropped license plate image")
    args = parser.parse_args()

    image = cv2.imread(args.image)
    if image is None:
        raise SystemExit(f"Could not read image: {args.image}")

    print(recognize_plate(image))
