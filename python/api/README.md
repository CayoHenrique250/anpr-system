# ANPR FastAPI

FastAPI service for Brazilian vehicle license plate detection and OCR.

## Requirements

- 64-bit Python supported by PaddlePaddle (the current PaddlePaddle Windows installation guide lists Python 3.9–3.13).
- The project detector weights at `python/detector/best.pt`.
- PaddlePaddle 3.x and PaddleOCR 3.x.

## Setup (Windows PowerShell)

Run these commands from the repository's `python` directory:

```powershell
py -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip

# Install the CPU build of PaddlePaddle from the official package index.
python -m pip install "paddlepaddle>=3.0,<4" -i https://www.paddlepaddle.org.cn/packages/stable/cpu/

# Install the API, YOLO, OCR and other project dependencies.
python -m pip install -r api\requirements.txt
```

If PowerShell blocks activation, run this only for the current terminal and activate again:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
.\.venv\Scripts\Activate.ps1
```

## Run the API

Still from the `python` directory:

```powershell
python -m uvicorn api.main:app --host 0.0.0.0 --port 8000 --reload
```

Open the API documentation on the computer:

- Swagger UI: `http://127.0.0.1:8000/docs`
- Health check: `http://127.0.0.1:8000/health`

The health response includes `paddlepaddle_available`, `paddleocr_available`, and `recognition_ready`. The API attempts to import both packages, so `recognition_ready` is `true` only when both imports succeed in the active Python environment. This check does not download or initialize OCR model weights; the first recognition request can still take longer.

For a physical Android device on the same Wi-Fi network, use the computer's LAN IPv4 address, for example `http://192.168.1.25:8000`.

The first OCR request may take longer because PaddleOCR downloads its pretrained models and initializes the inference pipeline. Later requests reuse the loaded engine.

## Recognition endpoint

`POST /v1/recognitions`

Content type: `multipart/form-data`

Field:

- `image`: JPEG, PNG, or WebP image (maximum 15 MB).

### Successful response

```json
{
  "status": "success",
  "recognition_stage": "detection_and_ocr",
  "image_width": 1920,
  "image_height": 1080,
  "detections": [
    {
      "plate": "ABC1D23",
      "confidence": 0.9632,
      "detection_confidence": 0.9412,
      "ocr_confidence": 0.9632,
      "valid_format": true,
      "needs_confirmation": false,
      "is_placeholder": false,
      "bbox": {
        "x": 0.32,
        "y": 0.58,
        "width": 0.21,
        "height": 0.08
      }
    }
  ]
}
```

Bounding-box coordinates are normalized against the original uploaded image dimensions. `x` and `y` identify the top-left corner; `width` and `height` represent the box size. These values are used by Flutter to draw the green outline around detected plates only.

`needs_confirmation` is true when OCR did not produce a valid Brazilian plate format or its confidence is below the backend's automatic-confirmation threshold (0.90). Flutter must allow manual correction before saving these readings.

### No plate found

```json
{
  "status": "no_plate",
  "recognition_stage": "detection_and_ocr",
  "detections": []
}
```

### Error responses

- `400`: empty or unreadable image.
- `413`: image exceeds 15 MB.
- `415`: file is not JPEG, PNG, or WebP.
- `503`: PaddleOCR/PaddlePaddle is unavailable or could not be initialized.
- `500`: unexpected detection or recognition failure.

## OCR implementation

The service imports `python/plate_ocr.py`. PaddleOCR is initialized lazily on the first detected plate and then reused. The OCR adapter supports PaddleOCR 3.x `predict()` results and the older 2.x `ocr()` result format.

The OCR normalizer checks both Brazilian formats. It also searches seven-character windows in the OCR output so that surrounding text such as the small `BRASIL` country label does not automatically invalidate an otherwise readable plate:

- Legacy: `ABC1234`
- Mercosur: `ABC1D23`

It applies position-aware corrections for common letter/digit confusions, then validates the resulting format. A correction is not a guarantee that the plate is correct; lower-confidence and invalid readings require manual review.

## Run OCR unit tests

From the `python` directory:

```powershell
python -m unittest discover -s tests -v
```

These tests cover normalization (including OCR text surrounding the plate), preprocessing, and the two supported PaddleOCR result structures. They do not download the OCR model or run live inference.
