import re
import cv2
import numpy as np
from paddleocr import PaddleOCR

_ocr = PaddleOCR(use_angle_cls=False, lang="en")  # pyright: ignore[reportUnknownVariableType] # carregar uma vez só

# Formatos: antigo AAA1234 | Mercosul AAA1A23
LEGACY = re.compile(r"^[A-Z]{3}[0-9]{4}$")
MERCOSUR = re.compile(r"^[A-Z]{3}[0-9][A-Z][0-9]{2}$")

TO_DIGIT = {"O": "0", "I": "1", "Z": "2", "S": "5", "B": "8", "G": "6", "Q": "0"}
TO_LETTER = {v: k for k, v in TO_DIGIT.items() if k != "Q"}


def preprocess(img: np.ndarray) -> np.ndarray:
    # Aumenta, converte para cinza e melhora o contraste.
    h, w = img.shape[:2]
    if w < 300:  # placas pequenas rendem mal no OCR
        scale = 300 / w
        img = cv2.resize(img, None, fx=scale, fy=scale, interpolation=cv2.INTER_CUBIC)
    gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY)
    clahe = cv2.createCLAHE(clipLimit=2.0, tileGridSize=(8, 8))
    gray = clahe.apply(gray)
    return cv2.cvtColor(gray, cv2.COLOR_GRAY2BGR)  # o OCR espera 3 canais


def normalize(raw: str):
    # Limpa o texto e corrige confusões letra/número por posição.
    text = re.sub(r"[^A-Z0-9]", "", raw.upper())
    if len(text) != 7:
        return None
    best = None
    for fmt_pos5_is_letter in (True, False):  # Mercosul ou antigo
        chars = list(text)
        for i in range(7):
            want_letter = i < 3 or (i == 4 and fmt_pos5_is_letter)
            if want_letter and chars[i].isdigit():
                chars[i] = TO_LETTER.get(chars[i], chars[i])
            elif not want_letter and chars[i].isalpha():
                chars[i] = TO_DIGIT.get(chars[i], chars[i])
        cand = "".join(chars)
        if LEGACY.match(cand) or MERCOSUR.match(cand):
            changes = sum(a != b for a, b in zip(text, cand))
            if best is None or changes < best[1]:
                best = (cand, changes)
    return best[0] if best else None


def recognize_plate(plate_crop: np.ndarray) -> dict:
    result = _ocr.ocr(preprocess(plate_crop), cls=False)
    lines = result[0] if result and result[0] else []
    if not lines:
        return {"text": None, "confidence": 0.0, "valid": False}

    raw = "".join(line[1][0] for line in lines)
    conf = float(np.mean([line[1][1] for line in lines]))
    normalized = normalize(raw)
    return {
        "text": normalized or re.sub(r"[^A-Z0-9]", "", raw.upper()),
        "confidence": round(conf, 3),
        "valid": normalized is not None,
    }


if __name__ == "__main__":
    import sys
    img = cv2.imread(sys.argv[1])
    print(recognize_plate(img))