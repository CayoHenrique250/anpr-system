from pathlib import Path
from typing import Union

import cv2
import numpy as np
from ultralytics import YOLO

BASE_DIR = Path(__file__).resolve().parent

MODEL_PATH = BASE_DIR / "best.pt"


class PlateDetector:
    """
    Detector de placas automotivas utilizando YOLO.

    Recebe uma imagem, localiza as placas e retorna:
    - Coordenadas da placa;
    - Confiança da detecção;
    - Recorte da placa.
    """

    def __init__(
        self,
        model_path: Union[str, Path] = MODEL_PATH,
        confidence: float = 0.25,
        imgsz: int = 640
    ):
        self.model_path = Path(model_path)
        self.confidence = confidence
        self.imgsz = imgsz

        if not self.model_path.exists():
            raise FileNotFoundError(
                f"Modelo não encontrado: {self.model_path}"
            )

        self.model = YOLO(str(self.model_path))

    def detect(
        self,
        image: Union[str, Path, np.ndarray],
        imgsz: int | None = None,
    ) -> list[dict]:

        # Carregar imagem
        if isinstance(image, (str, Path)):
            original = cv2.imread(str(image))

            if original is None:
                raise ValueError(
                    f"Não foi possível carregar a imagem: {image}"
                )
        elif isinstance(image, np.ndarray):
            original = image.copy()

            if original.size == 0:
                raise ValueError("A imagem recebida está vazia.")

        else:
            raise TypeError(
                "A imagem deve ser um caminho ou um array NumPy."
            )

        # Executar detecção
        results = self.model.predict(
            source=original,
            conf=self.confidence,
            imgsz=imgsz or self.imgsz,
            verbose=False
        )

        detections = []
        height, width = original.shape[:2]

        for box in results[0].boxes:

            # Obter coordenadas
            x1, y1, x2, y2 = box.xyxy[0].tolist()

            # Ajustar coordenadas aos limites da imagem
            x1 = max(0, min(int(x1), width))
            y1 = max(0, min(int(y1), height))
            x2 = max(0, min(int(x2), width))
            y2 = max(0, min(int(y2), height))

            if x2 <= x1 or y2 <= y1:
                continue

            box_width = x2 - x1
            box_height = y2 - y1
            pad_x = max(2, int(box_width * 0.04))
            pad_y = max(2, int(box_height * 0.10))

            crop_x1 = max(0, x1 - pad_x)
            crop_y1 = max(0, y1 - pad_y)
            crop_x2 = min(width, x2 + pad_x)
            crop_y2 = min(height, y2 + pad_y)

            crop = original[crop_y1:crop_y2, crop_x1:crop_x2].copy()

            detections.append({
                "coordinates": {
                    "x1": x1,
                    "y1": y1,
                    "x2": x2,
                    "y2": y2
                },
                "confidence": float(box.conf[0]),
                "class_id": int(box.cls[0]),
                "class_name": self.model.names[int(box.cls[0])],
                "crop": crop
            })

        # Ordenar pela maior confiança
        detections.sort(
            key=lambda item: item["confidence"],
            reverse=True
        )

        return detections

    def detect_one(
        self,
        image: Union[str, Path, np.ndarray]
    ):
        """
        Retorna somente a placa com maior confiança.
        Retorna None se nenhuma placa for encontrada.
        """
        detections = self.detect(image)

        if not detections:
            return None

        return detections[0]


def detect_plate(image, confidence=0.25, imgsz=640):
    """
    Função simplificada para integração com outros módulos.

    Use imgsz=1280 para fotos em que a placa ocupa poucos pixels
    (veículo distante).
    """
    detector = PlateDetector(confidence=confidence, imgsz=imgsz)
    return detector.detect_one(image)


if __name__ == "__main__":

    import argparse

    parser = argparse.ArgumentParser(
        description="Detector de placas automotivas com YOLO"
    )

    parser.add_argument(
        "image",
        help="Caminho da imagem que será analisada"
    )

    parser.add_argument(
        "--confidence",
        type=float,
        default=0.25,
        help="Confiança mínima da detecção"
    )

    parser.add_argument(
        "--imgsz",
        type=int,
        default=640,
        help="Tamanho da imagem na inferência (use 1280 para placas distantes)"
    )

    args = parser.parse_args()

    detector = PlateDetector(
        confidence=args.confidence,
        imgsz=args.imgsz
    )

    result = detector.detect_one(args.image)

    if result is None:
        print("Nenhuma placa encontrada.")
    else:
        print("Placa detectada!")
        print("Coordenadas:", result["coordinates"])
        print(f"Confiança: {result['confidence']:.2%}")

        output_path = BASE_DIR / "placa_recortada.jpg"

        cv2.imwrite(
            str(output_path),
            result["crop"]
        )

        print("Recorte salvo em:", output_path)