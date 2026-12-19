import io
import os
import urllib.request
from typing import Optional
from fastapi import FastAPI, File, Form, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
import mediapipe as mp
from mediapipe.tasks import python as mp_python
from mediapipe.tasks.python import vision as mp_vision
import numpy as np
from PIL import Image
from ultralytics import YOLO

app = FastAPI(title="SkareApp AI Skin Analysis Service", version="2.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

# Đường dẫn tuyệt đối tới thư mục models
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
MODELS_DIR = os.path.join(BASE_DIR, "models")
os.makedirs(MODELS_DIR, exist_ok=True)

SKIN_MODEL_PATH = os.path.join(MODELS_DIR, "best_skin.pt")
ACNE_MODEL_PATH = os.path.join(MODELS_DIR, "best_acne.pt")
FACE_MODEL_PATH = os.path.join(MODELS_DIR, "blaze_face_short_range.tflite")

# Tự động tải model nhận diện khuôn mặt BlazeFace của Google nếu chưa có
if not os.path.exists(FACE_MODEL_PATH):
  print("Đang tải model nhận diện khuôn mặt MediaPipe BlazeFace...")
  urllib.request.urlretrieve(
      "https://storage.googleapis.com/mediapipe-models/face_detector/blaze_face_short_range/float16/1/blaze_face_short_range.tflite",
      FACE_MODEL_PATH,
  )

# Khởi tạo MediaPipe FaceDetector (API mới cho Python 3.12)
base_options = mp_python.BaseOptions(model_asset_path=FACE_MODEL_PATH)
face_options = mp_vision.FaceDetectorOptions(
    base_options=base_options, min_detection_confidence=0.5
)
face_detector = mp_vision.FaceDetector.create_from_options(face_options)

# Nạp 2 Models phân loại da & mụn vào RAM
try:
  skin_model = YOLO(SKIN_MODEL_PATH)
  acne_model = YOLO(ACNE_MODEL_PATH)
  print("Hoàn tất nạp 2 Models best_skin.pt và best_acne.pt vào Ram !!!")
except Exception as e:
  print(f"Lỗi nạp model: {e}")
  raise RuntimeError("Không tìm thấy file model nào trong thư mục models/ !!!")

VALID_ANGLES = {"front", "left", "right"}
ANGLE_LABELS_VI = {
    "front": "Chính diện",
    "left": "Góc Trái",
    "right": "Góc Phải",
}
ANGLE_REGIONS_VI = {
    "front": "Chính diện (Vùng chữ T: Trán, Mũi, Cằm)",
    "left": "Góc Trái (Vùng má trái & thái dương trái)",
    "right": "Góc Phải (Vùng má phải & thái dương phải)",
}
ANGLE_WEIGHTS = {
    "front": 0.50,
    "left": 0.25,
    "right": 0.25,
}
ACNE_SEVERITY_RANK = {
    "Level_0": 0,
    "Level_1": 1,
    "Level_2": 2,
}


def normalize_angle(angle: Optional[str]) -> str:
  cleaned = (angle or "front").strip().lower()
  if cleaned not in VALID_ANGLES:
    raise HTTPException(
        status_code=400,
        detail="Tham số angle không hợp lệ. Chỉ chấp nhận: front, left, right.",
    )
  return cleaned


async def read_upload_as_rgb(file: UploadFile, angle_label: str) -> Image.Image:
  if not file.content_type or not file.content_type.startswith("image/"):
    raise HTTPException(
        status_code=400,
        detail=f"File ({angle_label}) tải lên bắt buộc phải là hình ảnh.",
    )

  try:
    image_bytes = await file.read()
    return Image.open(io.BytesIO(image_bytes)).convert("RGB")
  except Exception:
    raise HTTPException(
        status_code=400,
        detail=f"Không thể đọc dữ liệu ảnh ({angle_label}), file có thể bị hỏng.",
    )


def center_crop_image(img_np: np.ndarray, ratio: float = 0.75) -> Image.Image:
  img_h, img_w = img_np.shape[:2]
  crop_w = max(1, int(img_w * ratio))
  crop_h = max(1, int(img_h * ratio))
  x1 = max(0, (img_w - crop_w) // 2)
  y1 = max(0, (img_h - crop_h) // 2)
  x2 = min(img_w, x1 + crop_w)
  y2 = min(img_h, y1 + crop_h)
  return Image.fromarray(img_np[y1:y2, x1:x2])


def detect_and_crop_face(
    pil_image: Image.Image, angle: str = "front"
) -> tuple[Image.Image, str]:
  # Chuẩn hóa chiều rộng ảnh về 640px để App và API client cho kết quả đồng nhất
  orig_w, orig_h = pil_image.size
  target_w = 640
  if orig_w != target_w and orig_w > 0:
    scale = target_w / float(orig_w)
    pil_image = pil_image.resize(
        (target_w, max(1, int(orig_h * scale))), Image.Resampling.LANCZOS
    )

  img_np = np.ascontiguousarray(np.array(pil_image))
  img_h, img_w = img_np.shape[:2]

  mp_image = mp.Image(image_format=mp.ImageFormat.SRGB, data=img_np)
  results = face_detector.detect(mp_image)

  if not results.detections:
    if angle in ("left", "right"):
      # Góc nghiêng có thể bị khuất 1 phần mắt/mũi -> fallback cắt vùng trung tâm 75%
      return center_crop_image(img_np, ratio=0.75), "center_crop_75"
    raise HTTPException(
        status_code=400,
        detail=(
            "Không tìm thấy khuôn mặt trong ảnh. Vui lòng chụp chính diện và"
            " đủ sáng."
        ),
    )

  # Chọn khuôn mặt lớn nhất trong khung hình
  best_det = max(
      results.detections,
      key=lambda d: d.bounding_box.width * d.bounding_box.height,
  )
  bbox = best_det.bounding_box

  x = max(0, int(bbox.origin_x))
  y = max(0, int(bbox.origin_y))
  w = min(img_w - x, int(bbox.width))
  h = min(img_h - y, int(bbox.height))

  # Nới nhẹ khung cắt để lấy đủ trán, hai má và cằm
  pad_top = int(h * 0.18)
  pad_bottom = int(h * 0.08)
  pad_side = int(w * 0.08)

  x1 = max(0, x - pad_side)
  y1 = max(0, y - pad_top)
  x2 = min(img_w, x + w + pad_side)
  y2 = min(img_h, y + h + pad_bottom)

  cropped_np = img_np[y1:y2, x1:x2]
  return Image.fromarray(cropped_np), "mediapipe_face"


def run_single_angle_inference(raw_image: Image.Image, angle: str = "front") -> dict:
  face_image, crop_method = detect_and_crop_face(raw_image, angle=angle)

  # 1. Dự đoán Loại da (Dry / Normal / Oily)
  skin_results = skin_model.predict(face_image, verbose=False)[0]
  skin_top_idx = int(skin_results.probs.top1)
  skin_label = skin_results.names[skin_top_idx]
  skin_conf = round(float(skin_results.probs.top1conf) * 100, 2)
  skin_probs = {
      skin_results.names[i]: round(float(prob) * 100, 2)
      for i, prob in enumerate(skin_results.probs.data)
  }

  # 2. Dự đoán Mức độ mụn (Level_0 / Level_1 / Level_2)
  acne_results = acne_model.predict(face_image, verbose=False)[0]
  acne_top_idx = int(acne_results.probs.top1)
  acne_label = acne_results.names[acne_top_idx]
  acne_conf = round(float(acne_results.probs.top1conf) * 100, 2)
  acne_probs = {
      acne_results.names[i]: round(float(prob) * 100, 2)
      for i, prob in enumerate(acne_results.probs.data)
  }

  return {
      "angle": angle,
      "angle_vi": ANGLE_LABELS_VI.get(angle, angle),
      "region_vi": ANGLE_REGIONS_VI.get(angle, angle),
      "crop_method": crop_method,
      "skin_type": {
          "label": skin_label,
          "confidence": skin_conf,
          "details": skin_probs,
      },
      "acne_level": {
          "label": acne_label,
          "confidence": acne_conf,
          "details": acne_probs,
      },
  }


def aggregate_multiview_results(angle_results: dict[str, dict]) -> dict:
  # 1. Mức độ mụn: Max-Severity (mức độ nặng nhất trong các góc chụp)
  def severity_of(item: dict) -> int:
    label = item["acne_level"]["label"]
    return ACNE_SEVERITY_RANK.get(label, 0)

  max_severity = max(severity_of(res) for res in angle_results.values())
  worst_angles = [
      ang for ang, res in angle_results.items() if severity_of(res) == max_severity
  ]

  # Chọn góc đại diện cho mức độ nặng nhất (ưu tiên góc có confidence cao nhất trong nhóm nặng nhất)
  worst_angle = max(
      worst_angles,
      key=lambda ang: angle_results[ang]["acne_level"]["confidence"],
  )
  worst_acne_res = angle_results[worst_angle]["acne_level"]
  acne_label = worst_acne_res["label"]
  acne_conf = round(
      sum(angle_results[ang]["acne_level"]["confidence"] for ang in worst_angles)
      / len(worst_angles),
      2,
  )

  worst_regions_text = ", ".join(
      ANGLE_REGIONS_VI.get(ang, ang) for ang in worst_angles
  )

  # 2. Loại da: Weighted Voting (trọng số front: 0.5, left: 0.25, right: 0.25)
  total_weight = sum(ANGLE_WEIGHTS[ang] for ang in angle_results.keys())
  skin_classes = set()
  for res in angle_results.values():
    skin_classes.update(res["skin_type"]["details"].keys())

  weighted_skin_probs = {}
  for cls in sorted(skin_classes):
    score = 0.0
    for ang, res in angle_results.items():
      norm_w = ANGLE_WEIGHTS[ang] / total_weight
      score += norm_w * float(res["skin_type"]["details"].get(cls, 0.0))
    weighted_skin_probs[cls] = round(score, 2)

  # Chọn nhãn có điểm weighted cao nhất (ưu tiên front nếu hòa điểm)
  front_label = angle_results.get("front", {}).get("skin_type", {}).get("label")
  skin_label = max(
      weighted_skin_probs.keys(),
      key=lambda cls: (weighted_skin_probs[cls], 1 if cls == front_label else 0),
  )
  skin_conf = weighted_skin_probs[skin_label]

  # 3. Kiểm tra sự khác biệt vùng chữ T (front) vs hai bên má (left/right)
  left_label = angle_results.get("left", {}).get("skin_type", {}).get("label")
  right_label = angle_results.get("right", {}).get("skin_type", {}).get("label")
  cheek_labels = [lbl for lbl in (left_label, right_label) if lbl is not None]

  is_tzone_oily_cheeks_dry = front_label == "Oily" and any(
      lbl == "Dry" for lbl in cheek_labels
  )
  combination_note = None
  if is_tzone_oily_cheeks_dry:
    dry_sides = []
    if left_label == "Dry":
      dry_sides.append("Má Trái")
    if right_label == "Dry":
      dry_sides.append("Má Phải")
    combination_note = (
        f"Vùng chữ T (Chính diện) tiết dầu (Oily) trong khi {' & '.join(dry_sides)}"
        " có xu hướng khô thiếu ẩm (Dry)."
    )

  if max_severity == 0:
    acne_area_text = "Toàn mặt thông thoáng, chưa ghi nhận mụn viêm ở cả 3 góc chụp"
  else:
    acne_area_text = f"Mức mụn nặng nhất tại: {worst_regions_text}"

  sensitive_area = (
      f"{combination_note} • {acne_area_text}"
      if combination_note
      else acne_area_text
  )

  overall_confidence = round((skin_conf + acne_conf) / 2.0, 2)

  return {
      "skin_type": {
          "label": skin_label,
          "confidence": skin_conf,
          "details": weighted_skin_probs,
      },
      "acne_level": {
          "label": acne_label,
          "confidence": acne_conf,
          "details": worst_acne_res["details"],
      },
      "confidence": overall_confidence,
      "sensitive_area": sensitive_area,
      "worst_acne_angle": worst_angle,
      "worst_acne_angles": worst_angles,
      "worst_acne_region": worst_regions_text,
      "is_combination_tzone_oily_cheeks_dry": is_tzone_oily_cheeks_dry,
      "combination_note": combination_note,
      "angle_breakdown": angle_results,
  }


@app.get("/")
def root():
  return {
      "message": "SkareApp AI Service đang hoạt động. Truy cập /docs để test."
  }


@app.get("/health")
def health_check():
  return {"status": "ok", "models_loaded": ["best_skin.pt", "best_acne.pt"]}


@app.post("/analyze")
async def analyze_skin(
    file: UploadFile = File(...),
    angle: str = Form("front"),
):
  norm_angle = normalize_angle(angle)
  raw_image = await read_upload_as_rgb(file, ANGLE_LABELS_VI.get(norm_angle, norm_angle))
  result = run_single_angle_inference(raw_image, angle=norm_angle)

  return {
      "success": True,
      "scan_mode": "single",
      "angle": norm_angle,
      "crop_method": result["crop_method"],
      "analysis": {
          "skin_type": result["skin_type"],
          "acne_level": result["acne_level"],
      },
  }


@app.post("/analyze-multiview")
async def analyze_skin_multiview(
    front: Optional[UploadFile] = File(None),
    left: Optional[UploadFile] = File(None),
    right: Optional[UploadFile] = File(None),
):
  uploaded = {}
  if front is not None and front.filename:
    uploaded["front"] = front
  if left is not None and left.filename:
    uploaded["left"] = left
  if right is not None and right.filename:
    uploaded["right"] = right

  if "front" not in uploaded and len(uploaded) < 2:
    raise HTTPException(
        status_code=400,
        detail=(
            "Quét đa góc yêu cầu ít nhất ảnh Chính diện (front) hoặc tối thiểu 2"
            " góc ảnh trở lên."
        ),
    )

  angle_results = {}
  for ang in ("front", "left", "right"):
    if ang in uploaded:
      raw_img = await read_upload_as_rgb(uploaded[ang], ANGLE_LABELS_VI[ang])
      angle_results[ang] = run_single_angle_inference(raw_img, angle=ang)

  aggregated = aggregate_multiview_results(angle_results)
  return {
      "success": True,
      "scan_mode": "multiview",
      "angles_analyzed": list(angle_results.keys()),
      "analysis": aggregated,
  }
