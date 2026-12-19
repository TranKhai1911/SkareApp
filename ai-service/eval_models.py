from pathlib import Path
from ultralytics import YOLO

DATASET_SKIN_DIR = r"D:\Projects\DACN\Dữ Liệu Train AI\dataset_skin_type"
DATASET_ACNE_DIR = r"D:\Projects\DACN\Dữ Liệu Train AI\dataset_acne_level"

IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}


def find_model_file(keyword: str) -> Path | None:
    models_dir = Path("models")
    if not models_dir.exists():
        return None
    for f in sorted(models_dir.glob("*.pt")):
        if keyword.lower() in f.stem.lower():
            return f
    return None


def resolve_val_dir(dataset_path: Path) -> Path | None:
    for folder_name in ("val", "valid", "test"):
        candidate = dataset_path / folder_name
        if candidate.exists():
            return candidate
    return None


def evaluate_task(name: str, title: str, keyword: str, dataset_dir_str: str):
    print("=" * 68)
    print(f"ĐANG ĐÁNH GIÁ: {title}")
    print("=" * 68)

    model_path = find_model_file(keyword)
    if model_path is None or not model_path.exists():
        existing = [f.name for f in Path("models").glob("*.pt")] if Path("models").exists() else []
        print(f"[LỖI] Không tìm thấy file model chứa '{keyword}' trong models/.")
        print(f"      Các file .pt hiện có trong models/: {existing}\n")
        return

    dataset_path = Path(dataset_dir_str)
    train_dir = dataset_path / "train"
    val_dir = resolve_val_dir(dataset_path)

    if val_dir is None:
        print(f"[LỖI] Không tìm thấy thư mục val/valid bên trong: {dataset_path}\n")
        return

    print(f"Model sử dụng : {model_path}")
    print(f"Thư mục Val   : {val_dir}")
    model = YOLO(str(model_path))

    train_count = sum(1 for p in train_dir.rglob("*") if p.suffix.lower() in IMAGE_EXTS) if train_dir.exists() else 0
    val_files = [p for p in val_dir.rglob("*") if p.suffix.lower() in IMAGE_EXTS]
    val_count = len(val_files)
    total_dataset = train_count + val_count

    if total_dataset > 0:
        print(
            f"Tổng dữ liệu  : {total_dataset} ảnh | "
            f"Train: {train_count} ({train_count / total_dataset * 100:.1f}%) | "
            f"Val: {val_count} ({val_count / total_dataset * 100:.1f}%)"
        )

    yolo_top1 = None
    try:
        split_name = "val" if val_dir.name == "val" else "test"
        metrics = model.val(
            data=str(dataset_path),
            split=split_name,
            project="runs_eval",
            name=name,
            exist_ok=True,
            verbose=False,
        )
        yolo_top1 = float(metrics.top1) * 100
    except Exception:
        pass

    total_correct = 0
    class_stats = {}

    for img_path in val_files:
        true_label = img_path.parent.name
        class_stats.setdefault(true_label, {"correct": 0, "total": 0})
        class_stats[true_label]["total"] += 1

        res = model.predict(source=str(img_path), verbose=False)[0]
        pred_idx = int(res.probs.top1)
        pred_label = res.names[pred_idx]

        if pred_label == true_label:
            total_correct += 1
            class_stats[true_label]["correct"] += 1

    print("\n--- KẾT QUẢ DỰ ĐOÁN TRỰC TIẾP TRÊN TẬP 20% VALIDATION ---")
    for label, stat in sorted(class_stats.items()):
        acc = (stat["correct"] / stat["total"] * 100) if stat["total"] > 0 else 0
        print(f"  • Nhãn {label:<12}: Đúng {stat['correct']:>3}/{stat['total']:<3} ảnh  -->  {acc:.2f}%")

    overall_acc = (total_correct / val_count * 100) if val_count > 0 else 0

    print("-" * 68)
    print(f"Độ chính xác tổng thể (Predict trực tiếp Val 20%): {total_correct}/{val_count} = {overall_acc:.2f}%")
    if yolo_top1 is not None:
        print(f"Chỉ số YOLOv8 Top-1 Accuracy                     : {yolo_top1:.2f}%")
    print(f"Biểu đồ ma trận nhầm lẫn đã lưu tại              : runs_eval/{name}/\n")


if __name__ == "__main__":
    evaluate_task("skin_type", "PHÂN LOẠI LOẠI DA (SKIN TYPE)", "skin", DATASET_SKIN_DIR)
    evaluate_task("acne_level", "ĐÁNH GIÁ CẤP ĐỘ MỤN (ACNE LEVEL)", "acne", DATASET_ACNE_DIR)