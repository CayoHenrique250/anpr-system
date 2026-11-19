from pathlib import Path
import cv2
from python.api.ocr.detector.predict import PlateDetector

PASTA = Path("detector/dataset/images")   # ajuste para a pasta onde estão as fotos
CONFIANCA = 0.25

SAIDA = Path("resultados_testes")
SAIDA.mkdir(exist_ok=True)

detector = PlateDetector(confidence=CONFIANCA)

for caminho in sorted(PASTA.glob("placa_*.jpg")):
    img = cv2.imread(str(caminho))
    deteccoes = detector.detect(img)

    if not deteccoes:
        print(f"{caminho.name}: NÃO detectada")
        continue

    for d in deteccoes:
        c = d["coordinates"]
        cv2.rectangle(img, (c["x1"], c["y1"]), (c["x2"], c["y2"]), (0, 255, 0), 3)

    cv2.imwrite(str(SAIDA / f"{caminho.stem}_resultado.jpg"), img)
    print(f"{caminho.name}: {len(deteccoes)} placa(s), "
          f"melhor confiança {deteccoes[0]['confidence']:.2%}")