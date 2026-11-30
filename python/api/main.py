from __future__ import annotations

import base64
import importlib
import json
import logging
import os
import time
from threading import Lock

import cv2
import numpy as np
from fastapi import FastAPI, File, Form, HTTPException, Query, UploadFile
from starlette.concurrency import run_in_threadpool

try:
    from detector.predict import PlateDetector
except ModuleNotFoundError as error:
    if error.name != "detector":
        raise
    from python.detector.predict import PlateDetector

try:
    from plate_ocr import OCRDependencyError, recognize_plate, warmup_ocr
except ModuleNotFoundError as error:
    if error.name != "plate_ocr":
        raise
    from python.plate_ocr import OCRDependencyError, recognize_plate, warmup_ocr

logging.basicConfig(level=logging.INFO)
logger = logging.getLogger("anpr.api")

app = FastAPI(title="ANPR API", version="0.4.0")

ALLOWED_TYPES = {"image/jpeg", "image/png", "image/webp"}
MAX_IMAGE_BYTES = 15 * 1024 * 1024
AUTO_CONFIRMATION_THRESHOLD = float(os.getenv("ANPR_OCR_AUTO_THRESHOLD", "0.95"))
FAST_IMGSZ = int(os.getenv("ANPR_FAST_IMGSZ", "640"))
QUALITY_IMGSZ = int(os.getenv("ANPR_QUALITY_IMGSZ", "960"))

detector = PlateDetector(confidence=0.25, imgsz=QUALITY_IMGSZ)
recognition_lock = Lock()



def _decode_image(contents: bytes) -> np.ndarray:
    if not contents:
        raise HTTPException(status_code=400, detail="The uploaded image is empty.")
    decoded = cv2.imdecode(np.frombuffer(contents, np.uint8), cv2.IMREAD_COLOR)
    if decoded is None:
        raise HTTPException(status_code=400, detail="Could not decode the uploaded image.")
    return decoded


def _normalized_bbox(coordinates: dict, width: int, height: int) -> dict:
    return {
        "x": round(float(coordinates["x1"]) / width, 6),
        "y": round(float(coordinates["y1"]) / height, 6),
        "width": round(float(coordinates["x2"] - coordinates["x1"]) / width, 6),
        "height": round(float(coordinates["y2"] - coordinates["y1"]) / height, 6),
    }


def _detect_only(image: np.ndarray, imgsz: int) -> dict:
    started = time.perf_counter()
    height, width = image.shape[:2]
    detection_started = time.perf_counter()
    plates = detector.detect(image, imgsz=imgsz)
    detection_ms = (time.perf_counter() - detection_started) * 1000

    detections = []
    for index, item in enumerate(plates):
        detections.append({
            "candidate_index": index,
            "detection_confidence": round(float(item["confidence"]), 4),
            "bbox": _normalized_bbox(item["coordinates"], width, height),
        })

    total_ms = (time.perf_counter() - started) * 1000
    return {
        "status": "success" if detections else "no_plate",
        "recognition_stage": "detection_only",
        "message": "Plate detection completed. OCR was intentionally deferred.",
        "profile": "fast" if imgsz == FAST_IMGSZ else "quality",
        "image_width": width,
        "image_height": height,
        "detections": detections,
        "timings_ms": {
            "detection": round(detection_ms, 1),
            "total": round(total_ms, 1),
        },
    }


def _crop_from_bbox(image: np.ndarray, bbox: dict) -> np.ndarray:
    height, width = image.shape[:2]
    try:
        x = float(bbox["x"])
        y = float(bbox["y"])
        box_width = float(bbox["width"])
        box_height = float(bbox["height"])
    except (KeyError, TypeError, ValueError) as error:
        raise ValueError("Invalid bounding box fields.") from error

    values = (x, y, box_width, box_height)
    if (
        not all(np.isfinite(value) for value in values)
        or x < 0 or y < 0
        or box_width <= 0 or box_height <= 0
        or x > 1 or y > 1
        or box_width > 1 or box_height > 1
        or x + box_width > 1.001
        or y + box_height > 1.001
    ):
        raise ValueError("Bounding box must contain normalized image coordinates.")

    x1 = max(0, min(width - 1, int(round(x * width))))
    y1 = max(0, min(height - 1, int(round(y * height))))
    x2 = max(x1 + 1, min(width, int(round((x + box_width) * width))))
    y2 = max(y1 + 1, min(height, int(round((y + box_height) * height))))

    pad_x = max(2, int((x2 - x1) * 0.04))
    pad_y = max(2, int((y2 - y1) * 0.10))
    crop_x1 = max(0, x1 - pad_x)
    crop_y1 = max(0, y1 - pad_y)
    crop_x2 = min(width, x2 + pad_x)
    crop_y2 = min(height, y2 + pad_y)
    crop = image[crop_y1:crop_y2, crop_x1:crop_x2].copy()
    if crop.size == 0:
        raise ValueError("The bounding box produced an empty crop.")
    return crop


def _ocr_candidates_serialized(image: np.ndarray, candidates: list[dict]) -> dict:
    started = time.perf_counter()
    height, width = image.shape[:2]
    outputs = []
    ocr_total_ms = 0.0

    for candidate in candidates:
        candidate_index = candidate.get("candidate_index")
        bbox = candidate.get("bbox")
        detection_confidence = float(candidate.get("detection_confidence", 0.0))
        ocr_error = False
        crop_bytes = None
        try:
            crop = _crop_from_bbox(image, bbox)
            ocr_started = time.perf_counter()
            result = recognize_plate(crop)
            ocr_total_ms += (time.perf_counter() - ocr_started) * 1000
            encoded_ok, encoded = cv2.imencode(
                ".jpg", crop, [int(cv2.IMWRITE_JPEG_QUALITY), 92]
            )
            if encoded_ok:
                crop_bytes = base64.b64encode(encoded.tobytes()).decode("ascii")
        except OCRDependencyError:
            raise
        except Exception:
            logger.exception("OCR failed for candidate %s", candidate_index)
            ocr_error = True
            result = {"text": "", "confidence": 0.0, "valid": False, "needs_confirmation": True}

        text = result.get("text") or ""
        confidence = float(result.get("confidence") or 0.0)
        valid_format = bool(result.get("valid"))
        ambiguous = bool(result.get("ambiguous", False))
        needs_confirmation = (
            ocr_error
            or not valid_format
            or ambiguous
            or bool(result.get("needs_confirmation", False))
            or confidence < AUTO_CONFIRMATION_THRESHOLD
        )
        outputs.append({
            "candidate_index": candidate_index,
            "plate": text,
            "confidence": round(confidence, 4),
            "detection_confidence": round(detection_confidence, 4),
            "ocr_confidence": round(confidence, 4),
            "valid_format": valid_format,
            "needs_confirmation": needs_confirmation,
            "is_placeholder": False,
            "ocr_error": ocr_error,
            "ocr_ambiguous": ambiguous,
            "ocr_alternatives": result.get("alternatives", []),
            "bbox": bbox,
            "plate_crop_base64": crop_bytes,
        })

    return {
        "status": "success",
        "recognition_stage": "ocr_batch",
        "message": "Deferred OCR processing completed.",
        "image_width": width,
        "image_height": height,
        "detections": outputs,
        "timings_ms": {
            "ocr": round(ocr_total_ms, 1),
            "total": round((time.perf_counter() - started) * 1000, 1),
        },
    }

def _recognize_image(image: np.ndarray, imgsz: int) -> dict:
    started = time.perf_counter()
    height, width = image.shape[:2]

    detection_started = time.perf_counter()
    plates = detector.detect(image, imgsz=imgsz)
    detection_ms = (time.perf_counter() - detection_started) * 1000

    if not plates:
        total_ms = (time.perf_counter() - started) * 1000
        return {
            "status": "no_plate",
            "recognition_stage": "detection_and_ocr",
            "message": "No license plate was detected.",
            "profile": "fast" if imgsz == FAST_IMGSZ else "quality",
            "image_width": width,
            "image_height": height,
            "detections": [],
            "timings_ms": {
                "detection": round(detection_ms, 1),
                "ocr": 0.0,
                "total": round(total_ms, 1),
            },
        }

    detections = []
    ocr_total_ms = 0.0

    for detected_plate in plates:
        coordinates = detected_plate["coordinates"]
        crop = detected_plate["crop"]
        ocr_error = False

        ocr_started = time.perf_counter()
        try:
            ocr_result = recognize_plate(crop)
        except OCRDependencyError:
            raise
        except Exception:
            logger.exception("OCR failed for one detected plate crop")
            ocr_error = True
            ocr_result = {"text": "", "confidence": 0.0, "valid": False}
        ocr_total_ms += (time.perf_counter() - ocr_started) * 1000

        ocr_text = ocr_result.get("text") or ""
        ocr_confidence = float(ocr_result.get("confidence") or 0.0)
        valid_format = bool(ocr_result.get("valid"))
        ocr_ambiguous = bool(ocr_result.get("ambiguous", False))
        needs_confirmation = (
            ocr_error
            or not valid_format
            or ocr_ambiguous
            or bool(ocr_result.get("needs_confirmation", False))
            or ocr_confidence < AUTO_CONFIRMATION_THRESHOLD
        )

        detections.append(
            {
                "plate": ocr_text,
                "confidence": round(ocr_confidence, 4),
                "detection_confidence": round(float(detected_plate["confidence"]), 4),
                "ocr_confidence": round(ocr_confidence, 4),
                "valid_format": valid_format,
                "needs_confirmation": needs_confirmation,
                "is_placeholder": False,
                "ocr_error": ocr_error,
                "ocr_ambiguous": ocr_ambiguous,
                "ocr_attempts": int(ocr_result.get("attempts", 0) or 0),
                "ocr_preprocessing": ocr_result.get("preprocessing"),
                "ocr_alternatives": ocr_result.get("alternatives", []),
                "bbox": {
                    "x": round(coordinates["x1"] / width, 6),
                    "y": round(coordinates["y1"] / height, 6),
                    "width": round((coordinates["x2"] - coordinates["x1"]) / width, 6),
                    "height": round((coordinates["y2"] - coordinates["y1"]) / height, 6),
                },
            }
        )

    total_ms = (time.perf_counter() - started) * 1000
    return {
        "status": "success",
        "recognition_stage": "detection_and_ocr",
        "message": "License plate detection and OCR completed.",
        "image_width": width,
        "image_height": height,
        "profile": "fast" if imgsz == FAST_IMGSZ else "quality",
        "detections": detections,
        "timings_ms": {
            "detection": round(detection_ms, 1),
            "ocr": round(ocr_total_ms, 1),
            "total": round(total_ms, 1),
        },
    }


def _recognize_image_serialized(image: np.ndarray, imgsz: int) -> dict:
   
    with recognition_lock:
        return _recognize_image(image, imgsz)


@app.on_event("startup")
def warmup_models() -> None:
    
    if os.getenv("ANPR_WARMUP_ON_STARTUP", "true").lower() in {"0", "false", "no"}:
        logger.info("Model warm-up disabled by ANPR_WARMUP_ON_STARTUP")
        return

    started = time.perf_counter()
    try:
        warmup_ocr()
        dummy = np.zeros((480, 640, 3), dtype=np.uint8)
        detector.detect(dummy, imgsz=FAST_IMGSZ)
        logger.info("ANPR model warm-up completed in %.1f seconds", time.perf_counter() - started)
    except Exception:
       
        logger.exception("ANPR model warm-up failed")


@app.get("/health")
def health():
    paddle_available = False
    paddleocr_available = False
    dependency_error = None

    try:
        paddle_module = importlib.import_module("paddle")
        paddleocr_module = importlib.import_module("paddleocr")
        paddle_available = paddle_module is not None
        paddleocr_available = paddleocr_module is not None
    except Exception as error:
        dependency_error = str(error)
        logger.warning("OCR dependencies are not ready: %s", error)

    available = paddle_available and paddleocr_available
    return {
        "status": "ok",
        "service": "anpr-api",
        "paddlepaddle_available": paddle_available,
        "paddleocr_available": paddleocr_available,
        "detection_ready": detector is not None,
        "ocr_dependencies_available": available,
        "recognition_ready": available,
        "fast_imgsz": FAST_IMGSZ,
        "quality_imgsz": QUALITY_IMGSZ,
        "ocr_model": os.getenv("ANPR_OCR_MODEL", "PP-OCRv6_medium_rec"),
        "ocr_dependency_error": dependency_error,
    }


@app.post("/v1/detections")
async def detect_only(
    image: UploadFile = File(...),
    profile: str = Query("fast", pattern="^(fast|quality)$"),
):
   
    if image.content_type not in ALLOWED_TYPES:
        raise HTTPException(status_code=415, detail="Only JPEG, PNG, and WebP images are supported.")

    request_started = time.perf_counter()
    contents = await image.read(MAX_IMAGE_BYTES + 1)
    if len(contents) > MAX_IMAGE_BYTES:
        raise HTTPException(status_code=413, detail="Image is too large. Maximum size is 15 MB.")
    decoded_image = _decode_image(contents)
    selected_imgsz = FAST_IMGSZ if profile == "fast" else QUALITY_IMGSZ

    try:
        result = await run_in_threadpool(
            lambda: _detect_only_serialized(decoded_image, selected_imgsz)
        )
        result.setdefault("timings_ms", {})["request_total"] = round(
            (time.perf_counter() - request_started) * 1000, 1
        )
        return result
    except Exception as error:
        logger.exception("Plate detection failed")
        raise HTTPException(status_code=500, detail="An error occurred during plate detection.") from error


def _detect_only_serialized(image: np.ndarray, imgsz: int) -> dict:
    with recognition_lock:
        return _detect_only(image, imgsz)


@app.post("/v1/recognitions/ocr-batch")
async def recognize_candidates(
    image: UploadFile = File(...),
    candidates: str = Form(...),
):
   
    if image.content_type not in ALLOWED_TYPES:
        raise HTTPException(status_code=415, detail="Only JPEG, PNG, and WebP images are supported.")

    try:
        candidate_items = json.loads(candidates)
    except json.JSONDecodeError as error:
        raise HTTPException(status_code=400, detail="The candidates field must contain valid JSON.") from error

    if not isinstance(candidate_items, list) or not candidate_items:
        raise HTTPException(status_code=400, detail="At least one candidate is required.")
    if len(candidate_items) > 30:
        raise HTTPException(status_code=413, detail="A maximum of 30 candidates can be processed per image.")
    if not all(isinstance(item, dict) for item in candidate_items):
        raise HTTPException(status_code=400, detail="Each candidate must be a JSON object.")

    request_started = time.perf_counter()
    contents = await image.read(MAX_IMAGE_BYTES + 1)
    if len(contents) > MAX_IMAGE_BYTES:
        raise HTTPException(status_code=413, detail="Image is too large. Maximum size is 15 MB.")
    decoded_image = _decode_image(contents)

    try:
        result = await run_in_threadpool(
            lambda: _ocr_candidates_locked(decoded_image, candidate_items)
        )
        result.setdefault("timings_ms", {})["request_total"] = round(
            (time.perf_counter() - request_started) * 1000, 1
        )
        return result
    except OCRDependencyError as error:
        logger.exception("PaddleOCR is unavailable")
        raise HTTPException(status_code=503, detail=str(error)) from error
    except Exception as error:
        logger.exception("Deferred OCR processing failed")
        raise HTTPException(status_code=500, detail="An error occurred during deferred OCR processing.") from error


def _ocr_candidates_locked(image: np.ndarray, candidates: list[dict]) -> dict:
    with recognition_lock:
        return _ocr_candidates_serialized(image, candidates)

@app.post("/v1/recognitions")
async def recognize(
    image: UploadFile = File(...),
    profile: str = Query("quality", pattern="^(fast|quality)$"),
):
    if image.content_type not in ALLOWED_TYPES:
        raise HTTPException(status_code=415, detail="Only JPEG, PNG, and WebP images are supported.")

    request_started = time.perf_counter()
    contents = await image.read(MAX_IMAGE_BYTES + 1)
    if len(contents) > MAX_IMAGE_BYTES:
        raise HTTPException(status_code=413, detail="Image is too large. Maximum size is 15 MB.")
    if not contents:
        raise HTTPException(status_code=400, detail="The uploaded image is empty.")

    decode_started = time.perf_counter()
    decoded_image = cv2.imdecode(np.frombuffer(contents, np.uint8), cv2.IMREAD_COLOR)
    decode_ms = (time.perf_counter() - decode_started) * 1000
    if decoded_image is None:
        raise HTTPException(status_code=400, detail="Could not decode the uploaded image.")

    selected_imgsz = FAST_IMGSZ if profile == "fast" else QUALITY_IMGSZ

    try:
        result = await run_in_threadpool(
            _recognize_image_serialized,
            decoded_image,
            selected_imgsz,
        )
        result.setdefault("timings_ms", {})["decode"] = round(decode_ms, 1)
        result["timings_ms"]["request_total"] = round((time.perf_counter() - request_started) * 1000, 1)
        logger.info(
            "Recognition complete profile=%s bytes=%s timings_ms=%s",
            profile,
            len(contents),
            result["timings_ms"],
        )
        return result
    except OCRDependencyError as error:
        logger.exception("PaddleOCR is unavailable")
        raise HTTPException(status_code=503, detail=str(error)) from error
    except HTTPException:
        raise
    except Exception as error:
        logger.exception("Recognition failed")
        raise HTTPException(
            status_code=500,
            detail="An error occurred while detecting or recognizing the plate.",
        ) from error
