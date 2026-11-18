from fastapi import FastAPI, File, HTTPException, UploadFile

app = FastAPI(title="ANPR API", version="0.1.0")

ALLOWED_TYPES = {"image/jpeg", "image/png"}


@app.get("/health")
def health():
    return {"status": "ok"}


@app.post("/v1/recognitions")
async def recognize(image: UploadFile = File(...)):
    if image.content_type not in ALLOWED_TYPES:
        raise HTTPException(status_code=415, detail="Only JPEG and PNG images are supported.")

    await image.read()  # Mock: image is received but not processed yet

    return {
        "status": "success",
        "detections": [
            {
                "plate": "ABC1D23",
                "confidence": 0.96,
                "valid_format": True,
                "needs_confirmation": False,
                "bbox": {"x": 0.20, "y": 0.40, "width": 0.35, "height": 0.12},
            }
        ],
    }