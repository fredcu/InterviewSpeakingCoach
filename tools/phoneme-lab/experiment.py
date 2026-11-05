#!/usr/bin/env python3
"""Offline M0/M2/M3 comparison on speechocean762."""

from __future__ import annotations

import argparse
import json
import math
import random
import statistics
import tarfile
import threading
import time
from shutil import copyfileobj
from pathlib import Path

import numpy as np
import psutil
import soundfile as sf
import torch
import torchaudio
from huggingface_hub import hf_hub_download
from transformers import Wav2Vec2FeatureExtractor, Wav2Vec2ForCTC


MODEL_ID = "facebook/wav2vec2-lv-60-espeak-cv-ft"
MODEL_REVISION = "ae45363bf3413b374fecd9dc8bc1df0e24c3b7f4"
SEED = 20261106
PHONE_CUTOFFS = (1.0, 1.5)
CONFUSIONS = {
    "θ/s": {"θ": "s", "s": "θ"},
    "θ/t": {"θ": "t", "t": "θ"},
    "ð/d": {"ð": "d", "d": "ð"},
    "ð/z": {"ð": "z", "z": "ð"},
    "v/w": {"v": "w", "w": "v"},
    "r/l": {"ɹ": "l", "l": "ɹ"},
    "ʃ/s": {"ʃ": "s", "s": "ʃ"},
    "n/l": {"n": "l", "l": "n"},
    "iː/ɪ": {"iː": "ɪ", "ɪ": "iː"},
}
VOWEL_IPA = {"ɑ", "ɑː", "æ", "ə", "ʌ", "ɔ", "ɔː", "aʊ", "aɪ", "ɛ", "ɚ", "eɪ", "ɪ", "iː", "oʊ", "ɔɪ", "ʊ", "uː"}
SPECIAL_IDS = {0, 1, 2, 3}


def self_check() -> None:
    assert collapse_ctc([5, 5, 0, 5, 6, 6, 0]) == [5, 5, 6]
    assert edit_alignment([1, 2, 3], [1, 4, 3]) == [("match", 0, 0), ("sub", 1, 1), ("match", 2, 2)]
    assert binary_metrics([True, False], [True, True])["fp"] == 1
    emissions = torch.log_softmax(torch.tensor([[[0.0, 3.0, 0.0], [3.0, 0.0, 0.0], [0.0, 3.0, 0.0], [0.0, 0.0, 3.0]]]), -1)
    aligned, scores = torchaudio.functional.forced_align(
        emissions, torch.tensor([[1, 1]]), input_lengths=torch.tensor([4]), target_lengths=torch.tensor([2]), blank=0
    )
    assert aligned.shape == scores.shape == (1, 4)
    assert aligned.tolist() == [[1, 0, 1, 1]]


def collapse_ctc(ids: list[int], blank: int = 0) -> list[int]:
    out: list[int] = []
    previous = None
    for token in ids:
        if token != previous and token != blank:
            out.append(token)
        previous = token
    return out


def edit_alignment(ref: list[int], hyp: list[int]) -> list[tuple[str, int | None, int | None]]:
    rows, cols = len(ref) + 1, len(hyp) + 1
    dp = [[0] * cols for _ in range(rows)]
    for i in range(rows):
        dp[i][0] = i
    for j in range(cols):
        dp[0][j] = j
    for i in range(1, rows):
        for j in range(1, cols):
            dp[i][j] = min(
                dp[i - 1][j - 1] + (ref[i - 1] != hyp[j - 1]),
                dp[i - 1][j] + 1,
                dp[i][j - 1] + 1,
            )
    ops: list[tuple[str, int | None, int | None]] = []
    i, j = len(ref), len(hyp)
    while i or j:
        if i and j and dp[i][j] == dp[i - 1][j - 1] + (ref[i - 1] != hyp[j - 1]):
            ops.append(("match" if ref[i - 1] == hyp[j - 1] else "sub", i - 1, j - 1))
            i -= 1
            j -= 1
        elif i and dp[i][j] == dp[i - 1][j] + 1:
            ops.append(("del", i - 1, None))
            i -= 1
        else:
            ops.append(("ins", None, j - 1))
            j -= 1
    return list(reversed(ops))


def binary_metrics(gold: list[bool], pred: list[bool]) -> dict:
    assert len(gold) == len(pred)
    tp = sum(g and p for g, p in zip(gold, pred))
    fp = sum((not g) and p for g, p in zip(gold, pred))
    fn = sum(g and (not p) for g, p in zip(gold, pred))
    tn = sum((not g) and (not p) for g, p in zip(gold, pred))
    precision = tp / (tp + fp) if tp + fp else 0.0
    recall = tp / (tp + fn) if tp + fn else 0.0
    return {
        "n": len(gold), "tp": tp, "fp": fp, "fn": fn, "tn": tn,
        "precision": precision, "recall": recall,
        "f1": (2 * precision * recall / (precision + recall)) if precision + recall else 0.0,
        "normal_fpr": fp / (fp + tn) if fp + tn else 0.0,
    }


def calibrate(values: list[float], gold_errors: list[bool], *, predict_below: bool) -> dict:
    assert len(values) == len(gold_errors) and values
    candidates = sorted(set(values))
    if predict_below:
        candidates = [math.nextafter(candidates[0], -math.inf), *candidates, math.nextafter(candidates[-1], math.inf)]
    else:
        candidates = [math.nextafter(candidates[0], -math.inf), *candidates, math.nextafter(candidates[-1], math.inf)]
    eligible = [i for i, error in enumerate(gold_errors) if not error]
    best = None
    for threshold in candidates:
        pred = [(value < threshold if predict_below else value > threshold) for value in values]
        fpr = sum(pred[i] for i in eligible) / len(eligible) if eligible else 0.0
        recall = sum(p and g for p, g in zip(pred, gold_errors)) / max(1, sum(gold_errors))
        if fpr <= 0.10 + 1e-12:
            rank = (recall, -fpr, threshold if predict_below else -threshold)
            if best is None or rank > best[0]:
                best = (rank, threshold, fpr, recall)
    if best is None:
        raise RuntimeError("校准集中找不到满足正常音素误报率 ≤10% 的阈值")
    return {"threshold": best[1], "calibration_normal_fpr": best[2], "calibration_recall": best[3]}


def load_phone_map(path: Path, vocab: dict[str, int]) -> dict[str, tuple[str, int]]:
    mapping = {}
    for line in path.read_text(encoding="utf-8").splitlines()[1:]:
        if not line:
            continue
        arpabet, ipa = line.split("\t")
        if ipa not in vocab:
            raise ValueError(f"ARPAbet 映射 {arpabet} → {ipa} 不在模型词表中")
        mapping[arpabet] = (ipa, vocab[ipa])
    return mapping


def safe_extract(archive: Path, target: Path) -> None:
    target.mkdir(parents=True, exist_ok=True)
    if any(target.iterdir()):
        raise RuntimeError(f"解压目标目录必须为空：{target}")
    root = target.resolve()
    extracted_bytes = 0
    with tarfile.open(archive, "r:gz") as source:
        for member in source:
            relative = Path(member.name)
            if relative.is_absolute() or ".." in relative.parts or not (member.isdir() or member.isfile()):
                raise RuntimeError(f"拒绝不安全的 tar 成员：{member.name}")
            output = (root / relative).resolve()
            if output != root and root not in output.parents:
                raise RuntimeError(f"tar 成员越界：{member.name}")
            if member.isdir():
                output.mkdir(parents=True, exist_ok=True)
                continue
            extracted_bytes += member.size
            if extracted_bytes > 2_000_000_000:
                raise RuntimeError("归档展开超过 2 GB 安全上限")
            output.parent.mkdir(parents=True, exist_ok=True)
            stream = source.extractfile(member)
            if stream is None:
                raise RuntimeError(f"无法读取 tar 成员：{member.name}")
            with stream, output.open("xb") as destination:
                copyfileobj(stream, destination)


def read_records(data_root: Path) -> dict[str, list[dict]]:
    score_path = data_root / "resource/scores.json"
    scores = json.loads(score_path.read_text(encoding="utf-8"))
    audio = {p.stem: p for p in (data_root / "WAVE").rglob("*") if p.is_file() and p.suffix.lower() == ".wav"}
    result: dict[str, list[dict]] = {}
    for split in ("train", "test"):
        split_path = data_root / split / "wav.scp"
        ids = [line.split(maxsplit=1)[0] for line in split_path.read_text(encoding="utf-8").splitlines() if line.strip()]
        records = []
        for utterance_id in ids:
            item = scores[utterance_id]
            words = []
            for word in item["words"]:
                phones = word["phones"].split() if isinstance(word["phones"], str) else word["phones"]
                ratings = [float(value) for value in word["phones-accuracy"]]
                if len(phones) != len(ratings):
                    raise ValueError(f"{utterance_id}: phones 与 phones-accuracy 长度不一致")
                words.append({"text": word["text"], "phones": phones, "ratings": ratings})
            if utterance_id not in audio:
                raise FileNotFoundError(f"找不到音频 {utterance_id}.WAV")
            records.append({"id": utterance_id, "text": item["text"], "words": words, "audio": str(audio[utterance_id])})
        result[split] = sorted(records, key=lambda row: row["id"])
    return result


def flatten(record: dict, phone_map: dict[str, tuple[str, int]]) -> tuple[list[int], list[str], list[float], list[int], list[tuple[int, int]]]:
    ids, ipa, scores, word_index, spans = [], [], [], [], []
    for wi, word in enumerate(record["words"]):
        start = len(ids)
        for phone, score in zip(word["phones"], word["ratings"]):
            if phone not in phone_map:
                raise ValueError(f"{record['id']}: 缺少 ARPAbet 映射 {phone}")
            symbol, token_id = phone_map[phone]
            ipa.append(symbol)
            ids.append(token_id)
            scores.append(score)
            word_index.append(wi)
        spans.append((start, len(ids)))
    return ids, ipa, scores, word_index, spans


def prepare_audio(record: dict, extractor: Wav2Vec2FeatureExtractor, model: Wav2Vec2ForCTC, device: torch.device) -> tuple[torch.Tensor, float, int]:
    started = time.perf_counter()
    wave, sample_rate = sf.read(record["audio"], dtype="float32", always_2d=True)
    if sample_rate != 16000:
        raise ValueError(f"{record['id']}: 预期 16 kHz，实际 {sample_rate} Hz")
    mono = wave.mean(axis=1)
    inputs = extractor(mono, sampling_rate=sample_rate, return_tensors="pt").input_values.to(device)
    with torch.inference_mode():
        logits = model(inputs).logits.squeeze(0).float()
        emissions = torch.log_softmax(logits, dim=-1).cpu().contiguous()
    return emissions, time.perf_counter() - started, len(record["words"])


def forced_alignment(emissions: torch.Tensor, target_ids: list[int]) -> tuple[list[int], torch.Tensor, float]:
    target = torch.tensor([target_ids], dtype=torch.long)
    aligned, path_scores = torchaudio.functional.forced_align(
        emissions.unsqueeze(0), target,
        input_lengths=torch.tensor([emissions.shape[0]], dtype=torch.long),
        target_lengths=torch.tensor([len(target_ids)], dtype=torch.long), blank=0,
    )
    return aligned[0].tolist(), path_scores[0], float(path_scores.sum().item())


def gop_scores(emissions: torch.Tensor, aligned: list[int], path_scores: torch.Tensor, target_ids: list[int]) -> list[float]:
    runs: list[tuple[int, list[int]]] = []
    for frame, token_id in enumerate(aligned):
        if token_id == 0:
            continue
        if runs and runs[-1][0] == token_id and runs[-1][1][-1] == frame - 1:
            runs[-1][1].append(frame)
        else:
            runs.append((token_id, [frame]))
    if len(runs) != len(target_ids) or [token for token, _ in runs] != target_ids:
        raise RuntimeError(f"CTC 对齐片段与参考长度不一致：runs={len(runs)}, refs={len(target_ids)}")
    phone_ids = [i for i in range(emissions.shape[1]) if i not in SPECIAL_IDS]
    output = []
    for token_id, frames in runs:
        frame_ids = torch.tensor(frames, dtype=torch.long)
        reference_logp = emissions[frame_ids, token_id].mean().item()
        competitors = [i for i in phone_ids if i != token_id]
        competing_logp = emissions[frame_ids][:, competitors].max(dim=1).values.mean().item()
        output.append(reference_logp - competing_logp)
    return output


def m0_decisions_fixed(ref_ids: list[int], hyp_ids: list[int], word_index: list[int], word_count: int) -> tuple[list[bool], list[bool]]:
    phone_bad = [False] * len(ref_ids)
    last_ref = None
    for op, ri, _ in edit_alignment(ref_ids, hyp_ids):
        if op in ("sub", "del") and ri is not None:
            phone_bad[ri] = True
            last_ref = ri
        elif op == "match" and ri is not None:
            last_ref = ri
        elif op == "ins":
            assign = last_ref if last_ref is not None else (0 if phone_bad else None)
            if assign is not None:
                phone_bad[assign] = True
    word_bad = [False] * word_count
    for i, bad in enumerate(phone_bad):
        if bad:
            word_bad[word_index[i]] = True
    return phone_bad, word_bad


def m3_scores(emissions: torch.Tensor, ref_ids: list[int], ipa: list[str], spans: list[tuple[int, int]], vocab: dict[str, int], base_log_likelihood: float) -> tuple[list[dict[str, float]], float]:
    by_phone: list[dict[str, float]] = [dict() for _ in ref_ids]
    final_consonants = {end - 1 for start, end in spans if end > start and ipa[end - 1] not in VOWEL_IPA}
    start = time.perf_counter()
    for index, symbol in enumerate(ipa):
        alternatives = []
        for category, pairs in CONFUSIONS.items():
            if symbol in pairs:
                alternatives.append((category, pairs[symbol]))
        if index in final_consonants:
            alternatives.append(("词尾辅音漏读", None))
        for category, alternative in alternatives:
            alt_ids = list(ref_ids)
            if alternative is None:
                alt_ids.pop(index)
            else:
                if alternative not in vocab:
                    raise ValueError(f"混淆音素 {alternative} 不在模型词表中")
                alt_ids[index] = vocab[alternative]
            if not alt_ids:
                continue
            _, _, alt_likelihood = forced_alignment(emissions, alt_ids)
            by_phone[index][category] = (alt_likelihood - base_log_likelihood) / emissions.shape[0]
    return by_phone, time.perf_counter() - start


def thresholded(values: list[float | None], threshold: float, *, below: bool) -> list[bool]:
    return [False if value is None else (value < threshold if below else value > threshold) for value in values]


def summarize_method(gold: list[bool], pred: list[bool], selectors: list[bool] | None = None) -> dict:
    if selectors is not None:
        gold = [x for x, keep in zip(gold, selectors) if keep]
        pred = [x for x, keep in zip(pred, selectors) if keep]
    return binary_metrics(gold, pred)


def memory_monitor() -> tuple[threading.Event, threading.Thread, dict]:
    stop = threading.Event()
    peak = {"bytes": psutil.Process().memory_info().rss}
    def observe() -> None:
        process = psutil.Process()
        while not stop.wait(0.1):
            peak["bytes"] = max(peak["bytes"], process.memory_info().rss)
    thread = threading.Thread(target=observe, daemon=True)
    thread.start()
    return stop, thread, peak


def choose_examples(rows: list[dict]) -> list[dict]:
    buckets = {"好": [], "中": [], "差": []}
    for row in rows:
        ratings = row["phone_ratings"]
        errors = sum(score < 1.0 for score in ratings)
        if errors == 0:
            buckets["好"].append(row)
        elif errors <= 3:
            buckets["中"].append(row)
        else:
            buckets["差"].append(row)
    rng = random.Random(SEED + 1000)
    examples = []
    for label, count in (("好", 3), ("中", 4), ("差", 3)):
        bucket = sorted(buckets[label], key=lambda row: row["id"])
        chosen = rng.sample(bucket, min(count, len(bucket))) if bucket else []
        for row in chosen:
            row["human_group"] = label
            examples.append(row)
    return examples


def run(args: argparse.Namespace) -> None:
    work = args.work
    results_dir = work / "results"
    results_dir.mkdir(parents=True, exist_ok=True)
    data_root = args.data
    records = read_records(data_root)
    rng = random.Random(SEED)
    calibration = rng.sample(records["train"], args.calibration_count)
    test = rng.sample(records["test"], args.test_count)
    ids_path = results_dir / "split-ids.json"
    ids_path.write_text(json.dumps({"seed": SEED, "calibration": [r["id"] for r in calibration], "test": [r["id"] for r in test]}, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    vocab_path = Path(hf_hub_download(MODEL_ID, "vocab.json", revision=MODEL_REVISION))
    vocab = json.loads(vocab_path.read_text(encoding="utf-8"))
    phone_map = load_phone_map(Path(__file__).with_name("arpabet_ipa.tsv"), vocab)
    torch.set_num_threads(min(4, torch.get_num_threads()))
    stop, monitor, peak = memory_monitor()
    load_start = time.perf_counter()
    extractor = Wav2Vec2FeatureExtractor.from_pretrained(MODEL_ID, revision=MODEL_REVISION, trust_remote_code=False)
    model = Wav2Vec2ForCTC.from_pretrained(MODEL_ID, revision=MODEL_REVISION, trust_remote_code=False)
    device = torch.device("mps" if torch.backends.mps.is_available() else "cpu")
    model.to(device).eval()
    cold_load = time.perf_counter() - load_start
    calibration_values: dict[str, list[float]] = {"m2": [], "m3": []}
    calibration_errors = {cutoff: [] for cutoff in PHONE_CUTOFFS}
    calibration_m3_samples = []
    for index, record in enumerate(calibration, 1):
        ref_ids, ipa, ratings, _, spans = flatten(record, phone_map)
        emissions, _, _ = prepare_audio(record, extractor, model, device)
        aligned, path_scores, base_ll = forced_alignment(emissions, ref_ids)
        calibration_values["m2"].extend(gop_scores(emissions, aligned, path_scores, ref_ids))
        m3, _ = m3_scores(emissions, ref_ids, ipa, spans, vocab, base_ll)
        calibration_m3_samples.append((m3, ratings))
        for cutoff in PHONE_CUTOFFS:
            calibration_errors[cutoff].extend(score < cutoff for score in ratings)
        if index % 50 == 0 or index == len(calibration):
            print(f"calibration {index}/{len(calibration)}", flush=True)
    m2_thresholds, m3_thresholds = {}, {}
    for cutoff in PHONE_CUTOFFS:
        gold = calibration_errors[cutoff]
        m2_thresholds[str(cutoff)] = calibrate(calibration_values["m2"], gold, predict_below=True)
    m3_values_by_cutoff: dict[float, list[float]] = {cutoff: [] for cutoff in PHONE_CUTOFFS}
    m3_errors_by_cutoff: dict[float, list[bool]] = {cutoff: [] for cutoff in PHONE_CUTOFFS}
    for m3, ratings in calibration_m3_samples:
        for i, scores in enumerate(m3):
            if scores:
                for cutoff in PHONE_CUTOFFS:
                    m3_values_by_cutoff[cutoff].append(max(scores.values()))
                    m3_errors_by_cutoff[cutoff].append(ratings[i] < cutoff)
    for cutoff in PHONE_CUTOFFS:
        m3_thresholds[str(cutoff)] = calibrate(m3_values_by_cutoff[cutoff], m3_errors_by_cutoff[cutoff], predict_below=False)

    test_rows = []
    speed = {"M0": [], "M2": [], "M3": []}
    for index, record in enumerate(test, 1):
        ref_ids, ipa, ratings, word_index, spans = flatten(record, phone_map)
        emissions, common_time, word_count = prepare_audio(record, extractor, model, device)
        greedy = collapse_ctc(emissions.argmax(dim=-1).tolist())
        m0_start = time.perf_counter()
        m0_phone_bad, m0_word_bad = m0_decisions_fixed(ref_ids, greedy, word_index, word_count)
        m0_time = time.perf_counter() - m0_start
        align_start = time.perf_counter()
        aligned, path_scores, base_ll = forced_alignment(emissions, ref_ids)
        alignment_time = time.perf_counter() - align_start
        gop_start = time.perf_counter()
        gop = gop_scores(emissions, aligned, path_scores, ref_ids)
        gop_time = time.perf_counter() - gop_start
        m2_time = alignment_time + gop_time
        m3, m3_time = m3_scores(emissions, ref_ids, ipa, spans, vocab, base_ll)
        best_m3 = [max(scores.values()) if scores else None for scores in m3]
        coverage = [value is not None for value in best_m3]
        speed["M0"].append({"words": word_count, "seconds": common_time + m0_time})
        speed["M2"].append({"words": word_count, "seconds": common_time + m2_time})
        speed["M3"].append({"words": word_count, "seconds": common_time + alignment_time + m3_time})
        test_rows.append({
            "id": record["id"], "text": record["text"], "word_texts": [w["text"] for w in record["words"]],
            "phone_ratings": ratings, "phone_ipa": ipa, "word_index": word_index,
            "m0_phone": m0_phone_bad, "m0_word": m0_word_bad, "m2_gop": gop,
            "m3_category_scores": m3, "m3_best": best_m3, "m3_covered": coverage,
            "word_count": word_count, "seconds": {"common": common_time, "m0": m0_time, "m2": m2_time, "m3": alignment_time + m3_time},
        })
        if index % 25 == 0 or index == len(test):
            print(f"test {index}/{len(test)}", flush=True)

    summary = {"seed": SEED, "model": MODEL_ID, "model_revision": MODEL_REVISION, "device": str(device), "cold_model_load_seconds": cold_load,
               "peak_process_rss_bytes": peak["bytes"], "thresholds": {"M2": m2_thresholds, "M3": m3_thresholds}, "metrics": {}}
    for cutoff in PHONE_CUTOFFS:
        key = str(cutoff)
        phone_gold, word_gold = [], []
        phone_m0, phone_m2, phone_m3, phone_covered = [], [], [], []
        word_m0, word_m2 = [], []
        for row in test_rows:
            phone_gold.extend(score < cutoff for score in row["phone_ratings"])
            m2bad = thresholded(row["m2_gop"], m2_thresholds[key]["threshold"], below=True)
            m3bad = thresholded(row["m3_best"], m3_thresholds[key]["threshold"], below=False)
            phone_m0.extend(row["m0_phone"])
            phone_m2.extend(m2bad)
            phone_m3.extend(m3bad)
            phone_covered.extend(row["m3_covered"])
            for wi, word in enumerate(row["word_texts"]):
                ids = [i for i, index in enumerate(row["word_index"]) if index == wi]
                word_gold.append(any(row["phone_ratings"][i] < cutoff for i in ids))
                word_m0.append(any(row["m0_phone"][i] for i in ids))
                word_m2.append(any(m2bad[i] for i in ids))
        m3_phone_indices = [i for i, covered in enumerate(phone_covered) if covered]
        m3_phone_errors = sum(phone_gold[i] for i in m3_phone_indices)
        all_phone_errors = sum(phone_gold)
        word_m3_gold = []
        word_m3_pred = []
        word_m3_select = []
        for row in test_rows:
            for wi, _ in enumerate(row["word_texts"]):
                ids = [i for i, index in enumerate(row["word_index"]) if index == wi]
                select = any(row["m3_covered"][i] for i in ids)
                word_m3_select.append(select)
                word_m3_gold.append(any(row["phone_ratings"][i] < cutoff and row["m3_covered"][i] for i in ids))
                word_m3_pred.append(any(row["m3_best"][i] is not None and row["m3_best"][i] > m3_thresholds[key]["threshold"] for i in ids))
        summary["metrics"][key] = {
            "phone": {
                "M0": binary_metrics(phone_gold, phone_m0),
                "M2": binary_metrics(phone_gold, phone_m2),
                "M3_covered_positions": binary_metrics([phone_gold[i] for i in m3_phone_indices], [phone_m3[i] for i in m3_phone_indices]),
                "M3_phone_error_coverage": m3_phone_errors / all_phone_errors if all_phone_errors else 0.0,
                "M3_covered_positions_n": len(m3_phone_indices),
            },
            "word": {
                "M0": binary_metrics(word_gold, word_m0),
                "M2": binary_metrics(word_gold, word_m2),
                "M3_covered_words": summarize_method(word_m3_gold, word_m3_pred, word_m3_select),
                "M3_word_error_coverage": sum(word_m3_gold) / max(1, sum(word_gold)),
            },
        }
    summary["confusion_types"] = {}
    for cutoff in PHONE_CUTOFFS:
        key = str(cutoff)
        type_metrics = {}
        for category in [*CONFUSIONS, "词尾辅音漏读"]:
            gold, pred = [], []
            threshold = m3_thresholds[key]["threshold"]
            for row in test_rows:
                for i, scores in enumerate(row["m3_category_scores"]):
                    if category in scores:
                        gold.append(row["phone_ratings"][i] < cutoff)
                        pred.append(scores[category] > threshold)
            type_metrics[category] = binary_metrics(gold, pred)
        summary["confusion_types"][key] = type_metrics
    for method in speed:
        method_summary = {}
        for group, predicate in (("≤10 词", lambda n: n <= 10), ("11–30 词", lambda n: 11 <= n <= 30)):
            values = [row["seconds"] for row in speed[method] if predicate(row["words"])]
            method_summary[group] = {
                "n": len(values), "mean_seconds": statistics.mean(values) if values else None,
                "p95_seconds": float(np.percentile(values, 95)) if values else None,
            }
        summary.setdefault("speed", {})[method] = method_summary
    summary["examples"] = choose_examples(test_rows)
    summary_path = results_dir / "experiment-results.json"
    summary_path.write_text(json.dumps(summary, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    stop.set()
    monitor.join()
    print(f"saved {summary_path}", flush=True)
    print(json.dumps({"cold_model_load_seconds": cold_load, "peak_process_rss_bytes": peak["bytes"], "metrics": summary["metrics"], "speed": summary["speed"]}, ensure_ascii=False, indent=2), flush=True)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--work", type=Path, default=Path.home() / "Project-work/isc-PH-1")
    parser.add_argument("--data", type=Path, default=Path.home() / "Project-work/isc-PH-1/data/extracted/speechocean762")
    parser.add_argument("--extract", action="store_true", help="将批准的数据集归档安全解压到 work/data/extracted/")
    parser.add_argument("--archive", type=Path, default=Path.home() / "Project-work/isc-PH-1/data/archive/speechocean762.tar.gz")
    parser.add_argument("--calibration-count", type=int, default=500)
    parser.add_argument("--test-count", type=int, default=1000)
    args = parser.parse_args()
    self_check()
    if args.extract:
        safe_extract(args.archive, args.work / "data/extracted")
        print(f"extracted safely to {args.work / 'data/extracted'}", flush=True)
        return
    run(args)


if __name__ == "__main__":
    main()
