#!/usr/bin/env python3
"""Warm stdio JSONL worker for Zenzai-style Japanese conversion."""

from __future__ import annotations

import argparse
import json
import re
import sys
from typing import Any

ZENZ_BOS = "\uee02"  # \uEE02: left context starts
ZENZ_SEP = "\uee00"  # \uEE00: conversion target starts
ZENZ_EOS = "\uee01"  # \uEE01: conversion target ends

MOCK_CANDIDATES: dict[str, list[str]] = {
    "もち": ["餅", "持ち", "もち"],
    "きょう": ["今日", "京", "きょう"],
    "きょうは": ["今日は", "きょうは"],
    "にほんご": ["日本語", "にほんご"],
    "かんじ": ["漢字", "感じ", "かんじ"],
    "です": ["です", "デス"],
    "こんにちは": ["こんにちは", "今日は"],
    "ありがとう": ["ありがとう", "有難う"],
    "わたし": ["私", "わたし"],
    "おはよう": ["おはよう", "おはようございます"],
    "でんわ": ["電話", "でんわ"],
    "じかん": ["時間", "じかん"],
}


def hiragana_to_katakana(text: str) -> str:
    """Convert hiragana code points in *text* to katakana (U+3041..U+3096)."""
    out: list[str] = []
    for ch in text:
        cp = ord(ch)
        if 0x3041 <= cp <= 0x3096:
            out.append(chr(cp + 0x60))
        else:
            out.append(ch)
    return "".join(out)


def katakana_to_hiragana(text: str) -> str:
    out: list[str] = []
    for ch in text:
        cp = ord(ch)
        if 0x30A1 <= cp <= 0x30F6:
            out.append(chr(cp - 0x60))
        else:
            out.append(ch)
    return "".join(out)


def parse_payload(payload: str) -> dict[str, str]:
    """Parse the structured payload emitted by f4ah6o/ime/ja.

    Accepted forms:
      * a bare Zenzai prompt beginning with U+EE02;
      * key=value lines (reading=, katakana=, left_context=, hint=, prompt=);
      * a JSON object with the same keys.
    """
    text = payload.strip()
    if text.startswith("{"):
        try:
            obj = json.loads(text)
            if isinstance(obj, dict):
                return {str(k): str(v) for k, v in obj.items()}
        except (ValueError, TypeError):
            pass
    if text.startswith(ZENZ_BOS):
        match = re.match(
            r"\uee02(.*?)\uee00(.*?)\uee01", text, flags=re.DOTALL
        )
        fields: dict[str, str] = {"prompt": text}
        if match:
            fields["left_context"] = match.group(1)
            fields["katakana"] = match.group(2)
            fields["reading"] = katakana_to_hiragana(match.group(2))
        return fields
    fields: dict[str, str] = {}
    for raw_line in text.splitlines():
        if "=" not in raw_line:
            continue
        key, value = raw_line.split("=", 1)
        key = key.strip()
        if key:
            fields[key] = value.strip()
    return fields


def build_prompt(fields: dict[str, str]) -> str:
    prompt = fields.get("prompt", "")
    if prompt.startswith(ZENZ_BOS):
        return prompt
    reading = fields.get("reading", "")
    katakana = fields.get("katakana", "") or hiragana_to_katakana(reading)
    left_context = fields.get("left_context", "")
    return f"{ZENZ_BOS}{left_context}{ZENZ_SEP}{katakana}{ZENZ_EOS}"


def split_candidates(text: str) -> str:
    """Normalize model output into the framework's pipe-separated candidates."""
    cleaned = text.replace(ZENZ_EOS, "").replace(ZENZ_BOS, "").replace(ZENZ_SEP, "")
    parts: list[str] = []
    for line in cleaned.replace("|", "\n").splitlines():
        item = line.strip()
        if item and item not in parts:
            parts.append(item)
    return "|".join(parts)


def mock_result(tag: str, payload: str) -> str:
    if tag in ("ping", "health"):
        return "pong"
    fields = parse_payload(payload)
    prompt = build_prompt(fields)
    # Prefer the explicit structured reading; fall back to a bare Zenzai prompt.
    reading = fields.get("reading", "")
    katakana = fields.get("katakana", "")
    if not reading and katakana:
        reading = katakana_to_hiragana(katakana)
    if not reading:
        match = re.match(
            r"\uee02(.*?)\uee00(.*?)\uee01", prompt, flags=re.DOTALL
        )
        if match:
            reading = katakana_to_hiragana(match.group(2))
    candidates = MOCK_CANDIDATES.get(reading)
    if not candidates and fields.get("hint"):
        for hint_item in fields["hint"].split("|"):
            item = hint_item.strip()
            if item:
                return item
    if not candidates:
        candidates = [reading if reading else payload.strip()[:64] or ""]
    return "|".join(c for c in candidates if c)


class InferenceEngine:
    """Lazily loaded offline llama-cpp-python inference for Zenzai GGUF."""

    def __init__(self, args: argparse.Namespace) -> None:
        self.args = args
        self._model: Any = None
        self.model_path: str | None = None

    def _load(self) -> Any:
        if self._model is not None:
            return self._model
        try:
            from llama_cpp import Llama  # type: ignore
        except ImportError as exc:  # pragma: no cover - depends on host env
            raise RuntimeError(
                "llama-cpp-python is not installed. Install it with "
                "`pip install llama-cpp-python`, pass --model <gguf>, or use --mock."
            ) from exc
        model_path = self.args.model
        if not model_path:
            try:
                from huggingface_hub import HfApi, hf_hub_download  # type: ignore
            except ImportError as exc:  # pragma: no cover
                raise RuntimeError(
                    "huggingface_hub is required to download the model; install it "
                    "or pass --model <local.gguf>."
                ) from exc
            filename = self.args.filename
            if not filename:
                files = HfApi().list_repo_files(self.args.repo_id)
                ggufs = [f for f in files if f.lower().endswith(".gguf")]
                if not ggufs:
                    raise RuntimeError(
                        f"No GGUF files found in HuggingFace repo {self.args.repo_id!r}"
                    )
                preferred = [f for f in ggufs if "q4_k_m" in f.lower()]
                filename = (preferred or ggufs)[0]
            model_path = hf_hub_download(
                repo_id=self.args.repo_id, filename=filename
            )
        self.model_path = model_path
        self._model = Llama(
            model_path=model_path,
            n_ctx=self.args.n_ctx,
            verbose=False,
            logits_all=False,
        )
        return self._model

    def run(self, fields: dict[str, str]) -> str:
        model = self._load()
        prompt = build_prompt(fields)
        result = model(
            prompt,
            max_tokens=self.args.max_tokens,
            temperature=self.args.temperature,
            top_p=self.args.top_p,
            stop=[ZENZ_EOS, "\n"],
            echo=False,
        )
        choices = result.get("choices") if isinstance(result, dict) else None
        text = ""
        if choices:
            choice = choices[0]
            if isinstance(choice, dict):
                text = str(choice.get("text", ""))
        candidates = split_candidates(text)
        if not candidates:
            reading = fields.get("reading", "")
            candidates = reading
        return candidates


def handle_request(engine: InferenceEngine | None, mock: bool, tag: str, payload: str) -> str:
    if mock:
        return mock_result(tag, payload)
    if engine is None:
        raise RuntimeError("inference engine is not initialized")
    if tag in ("ping", "health"):
        return "pong"
    return engine.run(parse_payload(payload))


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Warm stdio JSONL worker for Zenzai (zenz-v3.5-xsmall) conversion."
    )
    parser.add_argument(
        "--mock",
        action="store_true",
        help="Return deterministic mock candidates without loading a model.",
    )
    parser.add_argument(
        "--model",
        default="",
        help="Path to a local GGUF file (default: download from --repo-id).",
    )
    parser.add_argument(
        "--repo-id",
        default="Miwa-Keita/zenz-v3.5-xsmall",
        help="HuggingFace repository id for the GGUF model.",
    )
    parser.add_argument(
        "--filename",
        default="",
        help="GGUF filename inside --repo-id (default: choose a Q4_K_M GGUF).",
    )
    parser.add_argument("--n-ctx", type=int, default=1024, dest="n_ctx")
    parser.add_argument("--max-tokens", type=int, default=32, dest="max_tokens")
    parser.add_argument("--temperature", type=float, default=0.0)
    parser.add_argument("--top-p", type=float, default=0.9, dest="top_p")
    return parser.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    try:
        sys.stdin.reconfigure(encoding="utf-8", errors="replace")
        sys.stdout.reconfigure(encoding="utf-8", errors="replace", line_buffering=True)
    except (AttributeError, ValueError):
        pass
    engine: InferenceEngine | None = None
    if not args.mock:
        engine = InferenceEngine(args)
        try:
            engine._load()
        except Exception as exc:  # fail fast with a useful message
            print(f"zenz_worker_example: {exc}", file=sys.stderr)
            return 2
    for raw_line in sys.stdin:
        line = raw_line.strip()
        if not line:
            continue
        try:
            request = json.loads(line)
        except ValueError as exc:
            print(
                json.dumps({"error": f"invalid JSON: {exc}"}, ensure_ascii=False),
                flush=True,
            )
            continue
        if not isinstance(request, dict):
            print(
                json.dumps({"error": "request must be a JSON object"}, ensure_ascii=False),
                flush=True,
            )
            continue
        tag = str(request.get("tag", ""))
        payload = request.get("payload", "")
        if not isinstance(payload, str):
            payload = json.dumps(payload, ensure_ascii=False)
        try:
            result = handle_request(engine, args.mock, tag, payload)
            response = {"result": result}
        except Exception as exc:  # keep the warm worker alive for later requests
            response = {"error": str(exc)}
        print(json.dumps(response, ensure_ascii=False), flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
