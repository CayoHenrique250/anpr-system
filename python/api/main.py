import cv2
import numpy as np
from fastapi import FastAPI, File, HTTPException, UploadFile
from detector.predict import PlateDetector


app = FastAPI(title="ANPR API", version="0.2.0")

ALLOWED_TYPES = {"image/jpeg", "image/png"}
detector = PlateDetector(confidence=0.25, imgsz=640)

@app.get("/health")
def health():
    return {"status": "ok"}


@app.post("/v1/recognitions")
async def recognize(image: UploadFile = File(...)):
    if image.content_type not in ALLOWED_TYPES:
        raise HTTPException(status_code=415, detail="Only JPEG and PNG images are supported.")

    contents = await image.read()
    img = cv2.imdecode(np.frombuffer(contents, np.uint8), cv2.IMREAD_COLOR)

    if img is None:
        raise HTTPException(status_code=400, detail="Could not read the image.")

    height, width = img.shape[:2]
    plates = detector.detect(img)

    if not plates:
        return {
            "status": "no_plate",
            "recognition_stage": "detection_only",
            "detections": [],
        }

    detections = []
    for plate in plates:
        c = plate["coordinates"]
        detections.append(
            {
                "plate": "ABC1D23",
                "confidence": round(plate["confidence"], 4),
                "detection_confidence": round(plate["confidence"], 4),
                "ocr_confidence": None,
                "valid_format": True,
                "needs_confirmation": True,
                "is_placeholder": True,
                "bbox": {
                    "x": round(c["x1"] / width, 4),
                    "y": round(c["y1"] / height, 4),
                    "width": round((c["x2"] - c["x1"]) / width, 4),
                    "height": round((c["y2"] - c["y1"]) / height, 4),
                },
            }
        )

    return {
        "status": "success",
        "recognition_stage": "detection_only",
        "message": "Plate detection is active; OCR has not been integrated yet.",
        "detections": detections,
    }