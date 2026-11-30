# Python Recognition Backend

This directory contains the YOLO license plate detector, image preprocessing/OCR module, and FastAPI application.

## Main components

- `detector/`: YOLO plate detector and trained model used by the API.
- `plate_ocr.py`: plate-crop preprocessing, PaddleOCR inference, and Brazilian plate normalization.
- `api/`: FastAPI application and API-specific setup documentation.
- `exemplos/`: sample images used for local tests.
- `resultados_testes/`: generated outputs from detector experiments.

## Start here

Follow [`api/README.md`](api/README.md) to create the virtual environment, install dependencies, and start the API.

## Run OCR unit tests

From this directory, with the virtual environment activated:

```powershell
python -m unittest discover -s tests -v
```

The unit tests validate preprocessing, format normalization (including surrounding text), and PaddleOCR 2.x/3.x result parsing without downloading OCR models.
