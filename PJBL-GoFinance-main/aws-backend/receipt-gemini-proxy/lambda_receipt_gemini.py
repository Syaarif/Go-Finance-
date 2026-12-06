import json
import os
import urllib.error
import urllib.request

GEMINI_MODELS = [
    "gemini-2.5-flash",
    "gemini-2.5-flash-lite",
    "gemini-2.0-flash",
]


def handle_analyze_receipt(body: dict):
    """
    Handler untuk route POST /receipts/analyze di Lambda gofinance-api.
    Simpan GEMINI_API_KEY di Lambda Environment Variables (tidak pernah di APK).
    """
    api_key = os.environ.get("GEMINI_API_KEY", "").strip()
    if not api_key:
        return 500, {"error": "GEMINI_API_KEY belum diset di Lambda environment."}

    image_b64 = body.get("image_base64", "")
    mime_type = body.get("mime_type", "image/jpeg")
    prompt = body.get("prompt", "Ekstrak merchant, amount, date, category sebagai JSON.")

    if not image_b64:
        return 400, {"error": "image_base64 wajib diisi."}

    payload = json.dumps({
        "contents": [{
            "parts": [
                {"text": prompt},
                {"inline_data": {"mime_type": mime_type, "data": image_b64}},
            ]
        }],
        "generationConfig": {
            "temperature": 0.1,
            "responseMimeType": "application/json",
        },
    }).encode("utf-8")

    last_err = "Gagal menghubungi Gemini API"
    for model in GEMINI_MODELS:
        url = (
            f"https://generativelanguage.googleapis.com/v1beta/models/"
            f"{model}:generateContent?key={api_key}"
        )
        req = urllib.request.Request(
            url,
            data=payload,
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=15) as resp:
                return 200, json.loads(resp.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            last_err = f"{model} HTTP {e.code}"
            if e.code in (429, 500, 502, 503):
                continue
            break
        except Exception as e:
            last_err = str(e)
            continue

    return 502, {"error": last_err}
