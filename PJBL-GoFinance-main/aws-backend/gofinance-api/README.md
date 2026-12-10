# Go Finance — backend utama (Lambda `gofinance-api`, Python 3.13)

Ini salinan kode Lambda **`gofinance-api`** yang berjalan di AWS (us-east-1), di belakang API Gateway
`f60yfb7vcj`. **File ini sumber kebenarannya** — kalau mengubah kode lewat console AWS, salin juga ke sini
(dan sebaliknya), supaya perubahan tidak saling menimpa.

## Fitur
User & admin akun, dompet & transaksi, teman & chat pribadi, tabungan bersama, pinjaman (+ sengketa &
pembatalan), scan struk (Gemini), upload bukti (S3), **Grup Organisasi** (kas, pengeluaran + undo),
**RAB live** (izin edit dari Admin Grup, bisa dicabut, finalisasi), **Chat Grup** (+ kartu aktivitas otomatis
& hitungan belum dibaca), **Pusat Bantuan (CS)**, dan **Governance System Admin** (termasuk melihat isi grup
dalam mode hanya-baca).

Tabel database dibuat/di-upgrade **otomatis** oleh fungsi `ensure_user_schema()` — tidak perlu menjalankan SQL manual.

## Deploy setelah mengubah `lambda_function.py`
```powershell
cd aws-backend\gofinance-api
powershell -ExecutionPolicy Bypass -File .\deploy.ps1
```
Atau lewat console: Lambda → `gofinance-api` → Code → tempel isi file → **Deploy**.

## Environment variables (Lambda → Configuration)
| Key | Fungsi |
|---|---|
| `DB_HOST`, `DB_USER`, `DB_PASS`, `DB_NAME` | Koneksi RDS MySQL |
| `S3_BUCKET_NAME` | Bucket foto bukti (`gofinance-proofs-prod`) |
| `GEMINI_API_KEY` | Scan struk |
| `ADMIN_EMAILS` | Email System Admin tambahan, pisahkan koma (selain `admin@gofinance.id`) |

## Rollback
Versi sebelum penambahan Chat Grup & RAB live disimpan sebagai **Version 1** di Lambda
(Lambda → `gofinance-api` → Versions).
