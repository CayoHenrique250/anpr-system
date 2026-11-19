# Detector de Placas Automotivas (YOLO)

Módulo responsável por **localizar a placa de um veículo em uma fotografia** e recortar sua região. Ele **não lê os caracteres**: essa etapa é feita pelo módulo de OCR, que recebe as coordenadas e o recorte produzidos aqui.

- **Tecnologia:** Python, Ultralytics YOLO11, OpenCV
- **Treinamento:** Google Colab (GPU Tesla T4), com transferência de aprendizado a partir do modelo pré-treinado `yolo11n.pt`
- **Classe detectada:** `placa` (classe única)

---

## Conteúdo da pasta

```
detector/
├── best.pt            # pesos treinados do modelo (≈ 5,5 MB)
├── predict.py         # classe PlateDetector e função detect_plate
├── requirements.txt   # dependências Python
├── class_names.txt    # nomes das classes (placa)
└── README.md          # este arquivo
```

---

## Instalação

Requer Python 3.9 ou superior.

```bash
# 1. criar e ativar o ambiente virtual (recomendado)
python -m venv .venv

# Windows
.venv\Scripts\activate
# Linux / macOS
source .venv/bin/activate

# 2. instalar as dependências
pip install -r detector/requirements.txt
```

---

## Como usar

### Pela linha de comando

Execute a partir da pasta que contém `detector/` (no projeto, a pasta `python/`):

```bash
python detector/predict.py caminho/da/foto.jpg
python detector/predict.py caminho/da/foto.jpg --confidence 0.4
python detector/predict.py caminho/da/foto.jpg --imgsz 1280
```

| Opção | Padrão | Descrição |
|---|---|---|
| `--confidence` | `0.25` | Confiança mínima para aceitar uma detecção (0 a 1) |
| `--imgsz` | `640` | Tamanho da imagem na inferência. Use `1280` quando a placa ocupar poucos pixels (veículo distante) |

Saída esperada:

```
Placa detectada!
Coordenadas: {'x1': 288, 'y1': 244, 'x2': 371, 'y2': 274}
Confiança: 90.31%
Recorte salvo em: .../detector/placa_recortada.jpg
```

Se nenhuma placa for encontrada, imprime `Nenhuma placa encontrada.`

### Como função Python (integração com outros módulos)

```python
from detector.predict import detect_plate

resultado = detect_plate("foto.jpg")

if resultado is None:
    print("Nenhuma placa encontrada")
else:
    print(resultado["coordinates"])   # {'x1': ..., 'y1': ..., 'x2': ..., 'y2': ...}
    print(resultado["confidence"])    # 0.90
    recorte = resultado["crop"]       # imagem da placa (array NumPy BGR), pronta para o OCR
```

`detect_plate` devolve **somente a placa de maior confiança** ou `None`. Ela carrega o modelo a cada chamada; em uma API ou em processamento de várias imagens, prefira criar o detector uma única vez:

```python
from detector.predict import PlateDetector

detector = PlateDetector(confidence=0.25, imgsz=640)   # carrega o modelo uma vez

placas = detector.detect("foto.jpg")        # todas as placas, da maior para a menor confiança
melhor = detector.detect_one("foto.jpg")    # só a melhor, ou None
```

A imagem pode ser um **caminho** (`str` ou `Path`) ou um **array NumPy** (por exemplo, o resultado de `cv2.imread`).

### Formato do retorno

`detect()` retorna uma lista (vazia se não houver placa) em que cada item é um dicionário:

| Campo | Tipo | Descrição |
|---|---|---|
| `coordinates` | `dict` | `x1`, `y1` (canto superior esquerdo) e `x2`, `y2` (canto inferior direito), em pixels |
| `confidence` | `float` | Confiança da detecção, de 0 a 1 |
| `class_id` | `int` | Índice da classe (`0`) |
| `class_name` | `str` | Nome da classe (`placa`) |
| `crop` | `numpy.ndarray` | Recorte da placa na imagem original (formato BGR do OpenCV) |

`detect_one()` e `detect_plate()` retornam um desses dicionários, ou `None`.

### Erros possíveis

| Exceção | Quando acontece |
|---|---|
| `FileNotFoundError` | O arquivo `best.pt` não foi encontrado |
| `ValueError` | A imagem não pôde ser aberta ou está vazia |
| `TypeError` | A imagem não é um caminho nem um array NumPy |

---

## Dataset

| Item | Valor |
|---|---|
| Fonte | Roboflow, projeto **placas-veiculos-brasil** (versão 1), exportado no formato YOLOv8 |
| Link | https://app.roboflow.com/anna-clara-lins/placas-veiculos-brasil-4mclw/1 |
| Licença | **CC BY 4.0** (uso permitido com atribuição) |
| Imagens de treino | 1.545 (1.770 placas anotadas) |
| Imagens de validação | 444 (500 placas anotadas) |
| Imagens de teste | 218 (232 placas anotadas) |
| Total | 2.207 imagens |
| Classes | 1 (`placa`) |
| Verificação das anotações | nenhuma anotação inválida e nenhuma imagem sem arquivo de anotação |

Formato das anotações (YOLO): `classe x_centro y_centro largura altura`, com valores normalizados entre 0 e 1.

Estrutura utilizada no treinamento:

```
dataset/
├── train/{images,labels}/
├── valid/{images,labels}/
└── test/{images,labels}/
```

---

## Treinamento

O treinamento está documentado no notebook `Treinamento_Detector_Placas.ipynb` (Google Colab).

| Item | Valor |
|---|---|
| Modelo base | YOLO11n (`yolo11n.pt`) |
| Épocas | 100 (com `patience=20`) |
| Tamanho da imagem | 640 × 640 |
| Batch size | 16 |
| GPU | Tesla T4 |
| Tempo de treino | cerca de 53 minutos |
| Aumento de dados | rotação de até 5°, translação 0,1, escala 0,3, ajustes de cor, mosaic 0,5; sem espelhamento (para não inverter a placa) |

Etapas realizadas:

1. Instalação das bibliotecas
2. Importação do dataset e verificação das anotações
3. Configuração dos caminhos das imagens (`data_detector.yaml`)
4. Treinamento com transferência de aprendizado
5. Avaliação no conjunto de teste
6. Teste com imagens fora do treinamento
7. Salvamento do melhor modelo (`best.pt`)

---

## Resultados

### Métricas no conjunto de teste

218 imagens que não participaram do treinamento:

| Métrica | Valor |
|---|---|
| Precisão | 0,978 |
| Recall | 0,974 |
| mAP@0.5 | 0,992 |
| mAP@0.5:0.95 | 0,886 |
| Tempo de inferência | cerca de 4 ms por imagem (GPU T4) |

### Testes qualitativos por cenário

Fotos fora do dataset, com confiança mínima de 0,25:

| Cenário | `imgsz=640` (padrão) | `imgsz=1280` |
|---|---|---|
| Placa de frente, boa luz | Detectada, 90,3% | _não testado_ |
| Placa antiga | Detectada, 88,2% | _não testado_ |
| Imagem borrada | Detectada, 87,1% | _não testado_ |
| Placa inclinada | Detectada, 91,2% | _não testado_ |
| Placa parcialmente obstruída | Detectada, 91,3% | _não testado_ |
| Baixa iluminação | Detectada, 78,3% (2 caixas; _confirmar se a segunda é placa real_) | _não testado_ |
| Veículo distante (foto 1) | **Não detectada** | Detectada (1 placa, caixa conferida na placa) |
| Veículo distante (foto 2) | **Não detectada** | Detectada (1 placa, caixa conferida na placa) |
| Placa padrão Mercosul | _preencher_ | _preencher_ |

Os testes qualitativos usaram poucas fotos e servem como indicação de comportamento; as métricas oficiais são as do conjunto de teste acima.

Imagens de exemplo com a caixa desenhada: _inserir 3 a 5 imagens aqui_.

---

## Limitações conhecidas

- **Placas muito pequenas na imagem (veículo distante):** com a configuração padrão (`imgsz=640`) o modelo não detectou a placa em duas fotos de veículos distantes. Com `--imgsz 1280` a placa foi encontrada nas duas. O custo é um tempo de inferência maior: cerca de 200 a 270 ms por imagem em CPU (Intel Core i5 de 11ª geração), contra um valor menor em 640.
- **Baixa iluminação:** a confiança é menor (78% contra cerca de 90% em condições boas).
- _Acrescentar aqui o resultado da placa Mercosul e a confirmação da segunda caixa na foto de baixa iluminação, se for um falso positivo._
- O modelo foi treinado com placas brasileiras; outros padrões podem não ser reconhecidos.
- Fotos tiradas em condições muito diferentes das do dataset podem ter desempenho menor que as métricas acima.

---

## Integração com o restante do sistema

```
Foto do veículo (app Flutter)
        ↓
Detector de placas (este módulo)  →  coordenadas e recorte da placa
        ↓
OCR (pasta ocr/)                  →  texto da placa
        ↓
API (pasta api/)                  →  resposta ao aplicativo
```

Este módulo entrega ao OCR o campo `crop` (imagem da placa) e, se necessário, as `coordinates` para localizar a placa na foto original.

---

## Problemas comuns

| Erro | Causa provável | Solução |
|---|---|---|
| `FileNotFoundError: Modelo não encontrado` | `best.pt` ausente da pasta `detector/` | Copie o `best.pt` treinado para `detector/` |
| `is not a loadable checkpoint` | `best.pt` vazio ou corrompido (0 bytes) | Baixe o `best.pt` do Colab novamente e confira o tamanho (≈ 5,5 MB) |
| `ModuleNotFoundError: ultralytics` | Dependências não instaladas ou ambiente virtual inativo | Ative o `.venv` e rode `pip install -r detector/requirements.txt` |
| `Nenhuma placa encontrada` | Placa pequena na imagem ou confiança alta demais | Use `--imgsz 1280` e/ou reduza `--confidence` (ex.: `0.15`) |
| `ImportError` ao fazer `from detector.predict import ...` | Script rodado fora da pasta `python/` | Execute a partir da pasta que contém `detector/` |

---

## Licença e créditos

- Biblioteca e modelo base: [Ultralytics YOLO](https://docs.ultralytics.com/)
- Dataset: _placas-veiculos-brasil_ (Roboflow), licença [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), disponível em https://app.roboflow.com/anna-clara-lins/placas-veiculos-brasil-4mclw/1

Autor(a): _seu nome_