import json
import os
import re
import uuid
import traceback
import urllib.request
import urllib.error
import boto3
from botocore.config import Config
import pymysql
from decimal import Decimal
from datetime import datetime, timedelta

PRIMARY_ADMIN_EMAIL = 'admin@gofinance.id'
# Email admin tambahan (pisahkan koma) di Environment Variables Lambda.
ADMIN_EMAILS = {e.strip().lower() for e in os.environ.get('ADMIN_EMAILS', '').split(',') if e.strip()}
S3_BUCKET_NAME = os.environ.get('S3_BUCKET_NAME', '').strip()
s3_client = boto3.client('s3', config=Config(signature_version='s3v4'))


def decimal_default(obj):
    if isinstance(obj, Decimal):
        return float(obj)
    if isinstance(obj, datetime):
        return obj.strftime('%Y-%m-%d %H:%M:%S')
    if hasattr(obj, 'strftime'):
        return obj.strftime('%Y-%m-%d')
    raise TypeError


def get_db_connection():
    return pymysql.connect(
        host=os.environ['DB_HOST'],
        user=os.environ['DB_USER'],
        password=os.environ['DB_PASS'],
        database=os.environ['DB_NAME'],
        port=3306,
        connect_timeout=5,
        cursorclass=pymysql.cursors.DictCursor
    )


def response(status_code, body):
    return {
        'statusCode': status_code,
        'headers': {
            'Content-Type': 'application/json',
            'Access-Control-Allow-Origin': '*',
            'Access-Control-Allow-Headers': 'Content-Type,Authorization',
            'Access-Control-Allow-Methods': 'OPTIONS,GET,POST,PUT,DELETE'
        },
        'body': json.dumps(body, default=decimal_default)
    }


def sign_get_url(s3_key):
    if not s3_key or not S3_BUCKET_NAME:
        return None
    if str(s3_key).startswith('http://') or str(s3_key).startswith('https://'):
        return str(s3_key)
    try:
        return s3_client.generate_presigned_url(
            'get_object',
            Params={'Bucket': S3_BUCKET_NAME, 'Key': str(s3_key)},
            ExpiresIn=3600
        )
    except Exception:
        return None


def attach_signed_urls(rows, key_map):
    if not rows:
        return rows
    for row in rows:
        for src_col, dst_col in key_map.items():
            if row.get(src_col):
                row[dst_col] = sign_get_url(row[src_col])
            else:
                row[dst_col] = None
    return rows


def handle_presigned_upload(body, db_user_id_str):
    if not S3_BUCKET_NAME:
        return response(500, {'error': 'S3_BUCKET_NAME belum dikonfigurasi di Environment Variables Lambda'})

    folder = re.sub(r'[^a-zA-Z0-9_-]', '', (body.get('folder') or 'general').strip()) or 'general'
    content_type = (body.get('content_type') or 'image/jpeg').strip().lower()

    allowed_mimes = {
        'image/jpeg': 'jpg',
        'image/jpg': 'jpg',
        'image/png': 'png',
        'image/webp': 'webp',
        'application/pdf': 'pdf'
    }
    if content_type not in allowed_mimes:
        return response(400, {'error': f'Tipe file "{content_type}" tidak diizinkan'})

    ext = allowed_mimes[content_type]
    s3_key = f"{folder}/{db_user_id_str}/{uuid.uuid4().hex}.{ext}"

    upload_url = s3_client.generate_presigned_url(
        'put_object',
        Params={
            'Bucket': S3_BUCKET_NAME,
            'Key': s3_key,
            'ContentType': content_type
        },
        ExpiresIn=300
    )
    return response(200, {
        'ok': True,
        'upload_url': upload_url,
        's3_key': s3_key,
        'view_url': sign_get_url(s3_key)
    })


def handle_analyze_receipt(body):
    api_key = os.environ.get('GEMINI_API_KEY', '').strip()
    if not api_key:
        return response(500, {'error': 'GEMINI_API_KEY belum dikonfigurasi di Environment Variables Lambda'})

    image_base64 = (body.get('image_base64') or body.get('image') or '').strip()
    mime_type = (body.get('mime_type') or 'image/jpeg').strip()
    raw_text = (body.get('raw_text') or body.get('ocr_text') or '').strip()

    if not image_base64 and not raw_text:
        return response(400, {'error': 'Payload wajib menyertakan image_base64 atau raw_text'})

    if image_base64.startswith('data:'):
        header, _, b64_data = image_base64.partition(',')
        if ';base64' in header:
            mime_type = header.replace('data:', '').replace(';base64', '')
        image_base64 = b64_data

    today_str = datetime.utcnow().strftime('%Y-%m-%d')
    prompt = f"""
Analisis struk belanja/pembayaran ini dan kembalikan HANYA JSON valid tanpa markdown ```json atau penjelasan tambahan.
Gunakan format persis seperti ini:
{{
  "merchant": "Nama toko atau merchant",
  "total_amount": 0,
  "transaction_date": "YYYY-MM-DD",
  "category": "Makanan & Minuman",
  "note": "Ringasan singkat belanjaan",
  "items": [
    {{
      "name": "Nama item",
      "qty": 1,
      "price": 0
    }}
  ]
}}

Aturan:
- total_amount dan price harus angka murni (integer/float tanpa Rp, titik, atau koma pemisah ribuan).
- Pilih category yang paling sesuai dari: "Makanan & Minuman", "Belanja", "Transportasi", "Tagihan & Utilitas", "Hiburan", "Kesehatan", "Pendidikan", atau "Lainnya".
- Jika tanggal tidak terbaca jelas di struk, gunakan "{today_str}".
"""

    parts = [{'text': prompt}]
    if image_base64:
        parts.append({'inline_data': {'mime_type': mime_type, 'data': image_base64}})
    if raw_text:
        parts.append({'text': f"Teks OCR struk:\n{raw_text}"})

    gemini_url = "[https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=](https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=)" + api_key
    payload = {
        'contents': [{'parts': parts}],
        'generationConfig': {'temperature': 0.1, 'responseMimeType': 'application/json'}
    }

    req = urllib.request.Request(
        gemini_url,
        data=json.dumps(payload).encode('utf-8'),
        headers={'Content-Type': 'application/json'},
        method='POST'
    )

    try:
        with urllib.request.urlopen(req, timeout=25) as resp:
            resp_data = json.loads(resp.read().decode('utf-8'))

        candidates = resp_data.get('candidates') or []
        if not candidates:
            return response(502, {'error': 'Gemini tidak mengembalikan hasil analisis', 'raw': resp_data})

        text_out = candidates[0].get('content', {}).get('parts', [{}])[0].get('text', '').strip()
        text_out = re.sub(r'^```(?:json)?\s*|\s*```$', '', text_out, flags=re.IGNORECASE).strip()
        parsed = json.loads(text_out)

        return response(200, {'status': 'success', 'data': parsed, **parsed})
    except urllib.error.HTTPError as he:
        err_body = he.read().decode('utf-8', errors='ignore')
        return response(he.code, {'error': f'Gemini API HTTP {he.code}', 'details': err_body})
    except Exception as ex:
        return response(500, {'error': f'Gagal memproses struk dengan Gemini: {str(ex)}'})


def get_table_columns(cursor, table_name):
    cursor.execute(f"SHOW COLUMNS FROM `{table_name}`")
    return {row['Field']: row for row in cursor.fetchall()}


def ensure_user_schema(cursor):
    cols = get_table_columns(cursor, 'users')
    if 'cognito_sub' not in cols:
        cursor.execute("ALTER TABLE users ADD COLUMN cognito_sub VARCHAR(100) NULL")
    if 'role' not in cols:
        cursor.execute("ALTER TABLE users ADD COLUMN role VARCHAR(20) DEFAULT 'user'")
    if 'status' not in cols:
        cursor.execute("ALTER TABLE users ADD COLUMN status VARCHAR(20) DEFAULT 'pending'")
    if 'last_login' not in cols:
        cursor.execute("ALTER TABLE users ADD COLUMN last_login DATETIME NULL")

    ddl_statements = [
        """
        CREATE TABLE IF NOT EXISTS friend_requests (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          sender_user_id VARCHAR(128) NOT NULL,
          receiver_user_id VARCHAR(128) NOT NULL,
          status ENUM('pending', 'accepted', 'declined') NOT NULL DEFAULT 'pending',
          created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          UNIQUE KEY uq_friend_req_pair (sender_user_id, receiver_user_id),
          INDEX idx_friend_req_receiver (receiver_user_id, status),
          INDEX idx_friend_req_sender (sender_user_id, status)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS friendships (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          user_a VARCHAR(128) NOT NULL,
          user_b VARCHAR(128) NOT NULL,
          created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          UNIQUE KEY uq_friendship_pair (user_a, user_b),
          INDEX idx_friendship_user_a (user_a),
          INDEX idx_friendship_user_b (user_b)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS chat_messages (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          sender_user_id VARCHAR(128) NOT NULL,
          receiver_user_id VARCHAR(128) NOT NULL,
          message TEXT NOT NULL,
          message_type ENUM('text', 'saving_invite', 'loan_notice') NOT NULL DEFAULT 'text',
          metadata_json JSON NULL,
          is_read TINYINT(1) NOT NULL DEFAULT 0,
          created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          INDEX idx_chat_pair_time (sender_user_id, receiver_user_id, created_at),
          INDEX idx_chat_unread (receiver_user_id, is_read)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS shared_savings (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          title VARCHAR(160) NOT NULL,
          target_amount DECIMAL(15, 2) NOT NULL,
          current_amount DECIMAL(15, 2) NOT NULL DEFAULT 0.00,
          target_date DATE NOT NULL,
          created_by VARCHAR(128) NOT NULL,
          created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          INDEX idx_shared_saving_creator (created_by)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS shared_saving_members (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          shared_saving_id BIGINT UNSIGNED NOT NULL,
          user_id VARCHAR(128) NOT NULL,
          contributed_amount DECIMAL(15, 2) NOT NULL DEFAULT 0.00,
          joined_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          UNIQUE KEY uq_ss_member (shared_saving_id, user_id),
          CONSTRAINT fk_ss_member_saving FOREIGN KEY (shared_saving_id)
            REFERENCES shared_savings(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS shared_saving_contributions (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          shared_saving_id BIGINT UNSIGNED NOT NULL,
          user_id VARCHAR(128) NOT NULL,
          amount DECIMAL(15, 2) NOT NULL,
          note VARCHAR(255) NULL,
          created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          INDEX idx_ss_contrib_saving (shared_saving_id, created_at),
          CONSTRAINT fk_ss_contrib_saving FOREIGN KEY (shared_saving_id)
            REFERENCES shared_savings(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS peer_loans (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          lender_user_id VARCHAR(128) NOT NULL,
          borrower_user_id VARCHAR(128) NOT NULL,
          amount DECIMAL(15, 2) NOT NULL,
          note VARCHAR(255) NULL,
          agreed_days INT NOT NULL,
          due_date DATE NOT NULL,
          referral_code VARCHAR(32) NOT NULL,
          status ENUM('not_yet_paid', 'paid', 'cancelled') NOT NULL DEFAULT 'not_yet_paid',
          paid_at TIMESTAMP NULL,
          dispute_status ENUM('none', 'disputed', 'resolved_by_admin') NOT NULL DEFAULT 'none',
          dispute_reason TEXT NULL,
          dispute_proof_s3_key VARCHAR(255) NULL,
          disputed_at TIMESTAMP NULL,
          resolved_by_admin_id VARCHAR(128) NULL,
          created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          UNIQUE KEY uq_peer_loan_referral (referral_code),
          INDEX idx_peer_loan_lender (lender_user_id, status),
          INDEX idx_peer_loan_borrower (borrower_user_id, status)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS organizations (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          name VARCHAR(160) NOT NULL,
          org_type VARCHAR(80) NOT NULL,
          description TEXT NULL,
          proof_s3_key VARCHAR(255) NOT NULL,
          treasury_balance DECIMAL(15, 2) NOT NULL DEFAULT 0.00,
          status ENUM('pending', 'active', 'rejected', 'suspended') NOT NULL DEFAULT 'pending',
          created_by VARCHAR(128) NOT NULL,
          approved_by VARCHAR(128) NULL,
          approved_at TIMESTAMP NULL,
          rejection_reason VARCHAR(255) NULL,
          created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          INDEX idx_org_status (status),
          INDEX idx_org_creator (created_by)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS organization_members (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          org_id BIGINT UNSIGNED NOT NULL,
          user_id VARCHAR(128) NOT NULL,
          role ENUM('group_admin', 'member') NOT NULL DEFAULT 'member',
          joined_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          UNIQUE KEY uq_org_member (org_id, user_id),
          INDEX idx_org_member_user (user_id),
          CONSTRAINT fk_org_member_org FOREIGN KEY (org_id)
            REFERENCES organizations(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS organization_treasury_logs (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          org_id BIGINT UNSIGNED NOT NULL,
          actor_user_id VARCHAR(128) NOT NULL,
          mutation_type ENUM('deposit', 'expense_out', 'expense_undo_in') NOT NULL,
          amount DECIMAL(15, 2) NOT NULL,
          balance_before DECIMAL(15, 2) NOT NULL,
          balance_after DECIMAL(15, 2) NOT NULL,
          reference_id BIGINT UNSIGNED NULL,
          note VARCHAR(255) NULL,
          created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          INDEX idx_org_tlog_org (org_id, created_at),
          CONSTRAINT fk_org_tlog_org FOREIGN KEY (org_id)
            REFERENCES organizations(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS organization_expenses (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          org_id BIGINT UNSIGNED NOT NULL,
          requester_user_id VARCHAR(128) NOT NULL,
          amount DECIMAL(15, 2) NOT NULL,
          category VARCHAR(80) NOT NULL,
          description TEXT NOT NULL,
          proof_s3_key VARCHAR(255) NOT NULL,
          status ENUM('pending', 'approved', 'rejected', 'undo_pending', 'undone') NOT NULL DEFAULT 'pending',
          reviewed_by VARCHAR(128) NULL,
          reviewed_at TIMESTAMP NULL,
          review_note VARCHAR(255) NULL,
          undo_reason TEXT NULL,
          undo_requested_by VARCHAR(128) NULL,
          undo_approved_by VARCHAR(128) NULL,
          created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          INDEX idx_org_exp_org (org_id, status, created_at),
          CONSTRAINT fk_org_exp_org FOREIGN KEY (org_id)
            REFERENCES organizations(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS organization_rabs (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          org_id BIGINT UNSIGNED NOT NULL,
          event_name VARCHAR(160) NOT NULL,
          event_date DATE NULL,
          description TEXT NULL,
          total_budget DECIMAL(15, 2) NOT NULL DEFAULT 0.00,
          status ENUM('draft', 'finalized') NOT NULL DEFAULT 'draft',
          created_by VARCHAR(128) NOT NULL,
          updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
          created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          INDEX idx_org_rab_org (org_id, created_at),
          CONSTRAINT fk_org_rab_org FOREIGN KEY (org_id)
            REFERENCES organizations(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS organization_rab_items (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          rab_id BIGINT UNSIGNED NOT NULL,
          item_name VARCHAR(160) NOT NULL,
          category VARCHAR(80) NOT NULL DEFAULT 'Operasional',
          qty DECIMAL(10, 2) NOT NULL DEFAULT 1,
          unit VARCHAR(40) NOT NULL DEFAULT 'pcs',
          unit_price DECIMAL(15, 2) NOT NULL DEFAULT 0.00,
          subtotal DECIMAL(15, 2) NOT NULL DEFAULT 0.00,
          notes VARCHAR(255) NULL,
          last_edited_by VARCHAR(128) NULL,
          updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          INDEX idx_rab_item_rab (rab_id),
          CONSTRAINT fk_rab_item_rab FOREIGN KEY (rab_id)
            REFERENCES organization_rabs(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS organization_rab_edit_requests (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          rab_id BIGINT UNSIGNED NOT NULL,
          org_id BIGINT UNSIGNED NOT NULL,
          requester_user_id VARCHAR(128) NOT NULL,
          reason TEXT NOT NULL,
          status ENUM('pending', 'approved', 'rejected', 'consumed', 'revoked') NOT NULL DEFAULT 'pending',
          reviewed_by VARCHAR(128) NULL,
          expires_at DATETIME NULL,
          created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          INDEX idx_rab_edit_req (rab_id, requester_user_id, status),
          CONSTRAINT fk_rab_edit_rab FOREIGN KEY (rab_id)
            REFERENCES organization_rabs(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS cs_tickets (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          user_id VARCHAR(128) NOT NULL,
          category VARCHAR(80) NOT NULL,
          subject VARCHAR(160) NOT NULL,
          description TEXT NOT NULL,
          proof_s3_key VARCHAR(255) NULL,
          status ENUM('open', 'in_progress', 'resolved') NOT NULL DEFAULT 'open',
          resolved_by VARCHAR(128) NULL,
          created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          INDEX idx_cs_ticket_user (user_id, status),
          INDEX idx_cs_ticket_status (status, created_at)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS cs_ticket_messages (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          ticket_id BIGINT UNSIGNED NOT NULL,
          sender_user_id VARCHAR(128) NOT NULL,
          sender_role ENUM('user', 'admin') NOT NULL DEFAULT 'user',
          message TEXT NOT NULL,
          created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          INDEX idx_cs_msg_ticket (ticket_id, created_at),
          CONSTRAINT fk_cs_msg_ticket FOREIGN KEY (ticket_id)
            REFERENCES cs_tickets(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS transaction_cancellations (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          tx_source ENUM('personal_tx', 'peer_loan', 'shared_saving_contrib') NOT NULL,
          reference_id BIGINT UNSIGNED NOT NULL,
          requester_user_id VARCHAR(128) NOT NULL,
          counterparty_user_id VARCHAR(128) NULL,
          counterparty_consent ENUM('not_required', 'pending', 'approved', 'rejected') NOT NULL DEFAULT 'not_required',
          reason TEXT NOT NULL,
          proof_s3_key VARCHAR(255) NOT NULL,
          admin_status ENUM('pending', 'approved', 'rejected') NOT NULL DEFAULT 'pending',
          reviewed_by_admin_id VARCHAR(128) NULL,
          admin_note VARCHAR(255) NULL,
          created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          INDEX idx_tx_cancel_ref (tx_source, reference_id),
          INDEX idx_tx_cancel_admin (admin_status, created_at)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS organization_rab_presence (
          rab_id BIGINT UNSIGNED NOT NULL,
          user_id VARCHAR(128) NOT NULL,
          last_seen_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (rab_id, user_id),
          CONSTRAINT fk_rab_presence_rab FOREIGN KEY (rab_id)
            REFERENCES organization_rabs(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS organization_chat_messages (
          id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
          org_id BIGINT UNSIGNED NOT NULL,
          sender_user_id VARCHAR(128) NULL,
          message VARCHAR(1000) NOT NULL,
          message_type ENUM('text', 'system') NOT NULL DEFAULT 'text',
          metadata_json JSON NULL,
          created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
          PRIMARY KEY (id),
          INDEX idx_org_chat (org_id, id),
          CONSTRAINT fk_org_chat_org FOREIGN KEY (org_id)
            REFERENCES organizations(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """,
        """
        CREATE TABLE IF NOT EXISTS organization_chat_reads (
          org_id BIGINT UNSIGNED NOT NULL,
          user_id VARCHAR(128) NOT NULL,
          last_read_message_id BIGINT UNSIGNED NOT NULL DEFAULT 0,
          updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
          PRIMARY KEY (org_id, user_id),
          CONSTRAINT fk_org_chat_read_org FOREIGN KEY (org_id)
            REFERENCES organizations(id) ON DELETE CASCADE
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
        """
    ]
    for ddl in ddl_statements:
        cursor.execute(ddl)

    # Safe column upgrades for existing tables
    try:
        loan_cols = get_table_columns(cursor, 'peer_loans')
        if 'dispute_status' not in loan_cols:
            cursor.execute("ALTER TABLE peer_loans MODIFY COLUMN status ENUM('not_yet_paid', 'paid', 'cancelled') NOT NULL DEFAULT 'not_yet_paid'")
            cursor.execute("ALTER TABLE peer_loans ADD COLUMN dispute_status ENUM('none', 'disputed', 'resolved_by_admin') NOT NULL DEFAULT 'none'")
            cursor.execute("ALTER TABLE peer_loans ADD COLUMN dispute_reason TEXT NULL")
            cursor.execute("ALTER TABLE peer_loans ADD COLUMN dispute_proof_s3_key VARCHAR(255) NULL")
            cursor.execute("ALTER TABLE peer_loans ADD COLUMN disputed_at TIMESTAMP NULL")
            cursor.execute("ALTER TABLE peer_loans ADD COLUMN resolved_by_admin_id VARCHAR(128) NULL")
    except Exception:
        pass

    try:
        tx_cols = get_table_columns(cursor, 'transactions')
        if 'status' not in tx_cols:
            cursor.execute("ALTER TABLE transactions ADD COLUMN status ENUM('approved', 'cancel_pending', 'cancelled') NOT NULL DEFAULT 'approved'")
    except Exception:
        pass

    # RAB live: nomor versi (sinkron antar editor) & status 'revoked' (izin dicabut Admin Grup).
    try:
        rab_cols = get_table_columns(cursor, 'organization_rabs')
        if 'version' not in rab_cols:
            cursor.execute("ALTER TABLE organization_rabs ADD COLUMN version INT UNSIGNED NOT NULL DEFAULT 1")
    except Exception:
        pass

    try:
        req_cols = get_table_columns(cursor, 'organization_rab_edit_requests')
        if 'revoked' not in str(req_cols.get('status', {}).get('Type', '')):
            cursor.execute(
                "ALTER TABLE organization_rab_edit_requests MODIFY COLUMN status "
                "ENUM('pending', 'approved', 'rejected', 'consumed', 'revoked') NOT NULL DEFAULT 'pending'"
            )
    except Exception:
        pass


def find_user(cursor, sub, email):
    cols = get_table_columns(cursor, 'users')
    if 'cognito_sub' in cols and sub:
        cursor.execute("SELECT * FROM users WHERE cognito_sub = %s", (str(sub),))
        u = cursor.fetchone()
        if u:
            return u
    if 'user_id' in cols and sub:
        cursor.execute("SELECT * FROM users WHERE CAST(user_id AS CHAR) = %s", (str(sub),))
        u = cursor.fetchone()
        if u:
            return u
    if email:
        cursor.execute("SELECT * FROM users WHERE LOWER(email) = %s", (email.strip().lower(),))
        u = cursor.fetchone()
        if u:
            return u
    return None


def fmt_rp(amount):
    try:
        n = int(Decimal(str(amount)).quantize(Decimal('1')))
    except Exception:
        n = 0
    return 'Rp ' + f"{n:,}".replace(',', '.')


def iso_utc(value):
    """Waktu DB (UTC) -> ISO 8601 ber-'Z' agar aplikasi menampilkan jam lokal yang benar."""
    if value is None:
        return None
    if hasattr(value, 'strftime'):
        return value.strftime('%Y-%m-%dT%H:%M:%SZ')
    return str(value)


def user_display_name(cursor, user_id, name_col):
    cursor.execute(
        f"SELECT COALESCE({name_col}, email) AS n FROM users WHERE CAST(user_id AS CHAR) = %s LIMIT 1",
        (str(user_id),)
    )
    row = cursor.fetchone()
    return (row.get('n') if row else None) or 'Anggota'


def post_system_message(cursor, org_id, message, metadata=None):
    """Kartu aktivitas di Chat Grup. Gagal di sini tidak boleh menggagalkan transaksi utama."""
    try:
        cursor.execute("""
            INSERT INTO organization_chat_messages (org_id, sender_user_id, message, message_type, metadata_json)
            VALUES (%s, NULL, %s, 'system', %s)
        """, (org_id, message[:1000], json.dumps(metadata, default=decimal_default) if metadata else None))
    except Exception as e:
        print(f'post_system_message gagal: {e}')


def serialize_chat(m, my_id):
    meta = m.get('metadata_json')
    if isinstance(meta, (bytes, bytearray)):
        meta = meta.decode('utf-8', 'ignore')
    if isinstance(meta, str):
        try:
            meta = json.loads(meta)
        except Exception:
            meta = None
    sender = m.get('sender_user_id')
    return {
        'id': str(m['id']),
        'org_id': str(m['org_id']),
        'sender_user_id': sender,
        'sender_name': m.get('sender_name') or ('Anggota' if sender else 'Sistem'),
        'sender_role': m.get('sender_role'),
        'message': m.get('message') or '',
        'message_type': m.get('message_type') or 'text',
        'metadata': meta or None,
        'is_mine': bool(sender) and str(sender) == my_id,
        'created_at': iso_utc(m.get('created_at')),
    }


def mark_chat_read(cursor, org_id, user_id, last_id):
    cursor.execute("""
        INSERT INTO organization_chat_reads (org_id, user_id, last_read_message_id) VALUES (%s, %s, %s)
        ON DUPLICATE KEY UPDATE last_read_message_id = GREATEST(last_read_message_id, VALUES(last_read_message_id))
    """, (org_id, user_id, last_id))


def rab_can_edit(cursor, rab, role, user_id):
    """Admin Grup selalu boleh; anggota hanya dengan izin 'approved' yang belum dicabut. RAB final terkunci."""
    if rab.get('status') == 'finalized':
        return False
    if role == 'group_admin':
        return True
    if role != 'member':
        return False
    cursor.execute("""
        SELECT id FROM organization_rab_edit_requests
        WHERE rab_id = %s AND requester_user_id = %s AND status = 'approved'
          AND (expires_at IS NULL OR expires_at > NOW())
        LIMIT 1
    """, (rab['id'], user_id))
    return cursor.fetchone() is not None


def rab_touch(cursor, rab_id):
    """Naikkan versi RAB & hitung ulang total setelah ada perubahan baris."""
    cursor.execute("""
        UPDATE organization_rabs
        SET version = version + 1,
            total_budget = (SELECT COALESCE(SUM(subtotal), 0) FROM organization_rab_items WHERE rab_id = %s)
        WHERE id = %s
    """, (rab_id, rab_id))
    cursor.execute("SELECT version FROM organization_rabs WHERE id = %s", (rab_id,))
    return int(cursor.fetchone()['version'])


def serialize_rab(r):
    ev = r.get('event_date')
    return {
        'id': str(r['id']),
        'org_id': str(r['org_id']),
        'event_name': r.get('event_name') or '',
        'event_date': ev.strftime('%Y-%m-%d') if hasattr(ev, 'strftime') else ev,
        'description': r.get('description') or '',
        'status': r.get('status') or 'draft',
        'version': int(r.get('version') or 1),
        'total_budget': float(r.get('total_budget') or 0),
        'created_by_name': r.get('created_by_name') or '',
        'updated_at': iso_utc(r.get('updated_at')),
    }


def serialize_rab_item(i):
    return {
        'id': str(i['id']),
        'item_name': i.get('item_name') or '',
        'category': i.get('category') or '',
        'qty': float(i.get('qty') or 0),
        'unit': i.get('unit') or 'pcs',
        'unit_price': float(i.get('unit_price') or 0),
        'subtotal': float(i.get('subtotal') or 0),
        'notes': i.get('notes') or '',
        'updated_by_name': i.get('editor_name') or '',
        'updated_at': iso_utc(i.get('updated_at')),
    }


TREASURY_TYPE_MAP = {'deposit': 'deposit', 'expense_out': 'expense', 'expense_undo_in': 'undo_refund'}


def resolve_db_user_id(cursor, raw_id):
    if raw_id is None:
        return None
    val = str(raw_id).strip()
    if not val:
        return None
    u = find_user(cursor, val, val if '@' in val else None)
    if u:
        return str(u['user_id'])
    return None


def get_org_membership(cursor, org_id, user_id_str):
    cursor.execute(
        "SELECT * FROM organization_members WHERE org_id = %s AND user_id = %s",
        (org_id, user_id_str)
    )
    return cursor.fetchone()


def insert_user_safe(cursor, sub, email, full_name, role, status, now_str=None):
    cols = get_table_columns(cursor, 'users')
    insert_cols = []
    insert_vals = []

    uid_col = cols.get('user_id', {})
    uid_type = str(uid_col.get('Type', '')).lower()
    is_string_uid = ('char' in uid_type or 'text' in uid_type or 'uuid' in uid_type)

    if 'user_id' in cols and is_string_uid:
        insert_cols.append('user_id')
        insert_vals.append(sub)
    if 'cognito_sub' in cols:
        insert_cols.append('cognito_sub')
        insert_vals.append(sub)
    if 'email' in cols:
        insert_cols.append('email')
        insert_vals.append(email)
    if 'full_name' in cols:
        insert_cols.append('full_name')
        insert_vals.append(full_name)
    elif 'name' in cols:
        insert_cols.append('name')
        insert_vals.append(full_name)
    if 'password_hash' in cols and cols['password_hash']['Null'] == 'NO':
        insert_cols.append('password_hash')
        insert_vals.append('COGNITO_MANAGED')
    elif 'password' in cols and cols['password']['Null'] == 'NO':
        insert_cols.append('password')
        insert_vals.append('COGNITO_MANAGED')
    if 'role' in cols:
        insert_cols.append('role')
        insert_vals.append(role)
    if 'status' in cols:
        insert_cols.append('status')
        insert_vals.append(status)
    if 'last_login' in cols and now_str:
        insert_cols.append('last_login')
        insert_vals.append(now_str)

    placeholders = ', '.join(['%s'] * len(insert_cols))
    cursor.execute(f"INSERT INTO users ({', '.join(insert_cols)}) VALUES ({placeholders})", tuple(insert_vals))

    new_user = find_user(cursor, sub, email)
    if new_user:
        try:
            cursor.execute(
                "INSERT INTO wallets (user_id, wallet_name, wallet_type, balance) VALUES (%s, 'Dompet Tunai', 'cash', 0)",
                (new_user['user_id'],)
            )
        except Exception:
            pass
    return new_user


def lambda_handler(event, context):
    request_context = event.get('requestContext', {})
    http_info = request_context.get('http', {})
    method = http_info.get('method') or event.get('httpMethod', 'GET')
    path = event.get('rawPath') or event.get('path', '/')

    if method == 'OPTIONS':
        return response(200, {'message': 'OK'})

    claims = (
        request_context.get('authorizer', {}).get('jwt', {}).get('claims')
        or request_context.get('authorizer', {}).get('claims')
        or {}
    )
    sub = claims.get('sub')
    email = (claims.get('email') or '').strip().lower()
    full_name = claims.get('name', 'Pengguna GoFinance')

    raw_groups = claims.get('cognito:groups', [])
    if isinstance(raw_groups, str):
        has_admin_group = 'admin' in raw_groups.lower()
    else:
        has_admin_group = 'admin' in [str(g).lower() for g in list(raw_groups)]

    is_admin = has_admin_group or (email == PRIMARY_ADMIN_EMAIL) or (email in ADMIN_EMAILS)

    conn = None
    try:
        conn = get_db_connection()
        with conn.cursor() as cursor:
            ensure_user_schema(cursor)
            conn.commit()

            if path == '/' or path.endswith('/health'):
                cursor.execute("SELECT COUNT(*) AS total_categories FROM categories")
                res = cursor.fetchone()
                return response(200, {
                    'status': 'connected',
                    'message': 'GoFinance API & RDS MySQL terhubung!',
                    'default_categories': res['total_categories']
                })

            if path.endswith('/categories') and method == 'GET':
                cursor.execute("SELECT * FROM categories WHERE user_id IS NULL")
                return response(200, {'data': cursor.fetchall()})

            if not sub:
                return response(401, {'error': 'Unauthorized: Token Cognito tidak ditemukan'})

            body = json.loads(event.get('body') or '{}')
            now_str = datetime.utcnow().strftime('%Y-%m-%d %H:%M:%S')

            db_user = find_user(cursor, sub, email)
            if not db_user:
                assigned_role = 'admin' if is_admin else 'user'
                assigned_status = 'active' if is_admin else 'pending'
                db_user = insert_user_safe(cursor, sub, email or f"{sub}@gofinance.app", full_name, assigned_role, assigned_status, now_str)
                conn.commit()
            else:
                if db_user.get('role') == 'admin':
                    is_admin = True
                if is_admin:
                    cursor.execute(
                        "UPDATE users SET role = 'admin', status = 'active', cognito_sub = %s, last_login = %s WHERE user_id = %s",
                        (sub, now_str, db_user['user_id'])
                    )
                else:
                    cursor.execute(
                        "UPDATE users SET cognito_sub = %s, last_login = %s WHERE user_id = %s",
                        (sub, now_str, db_user['user_id'])
                    )
                conn.commit()

            db_user_id = db_user['user_id']
            db_user_id_str = str(db_user_id)
            my_id_candidates = tuple({x for x in (db_user_id_str, str(sub)) if x})

            u_cols = get_table_columns(cursor, 'users')
            name_col = 'full_name' if 'full_name' in u_cols else ('name' if 'name' in u_cols else 'email')

            # ─── GLOBAL SUPER ADMIN ENDPOINTS ───
            if '/admin' in path:
                if not is_admin:
                    return response(403, {'error': 'Forbidden: Akses hanya untuk Global Admin'})

                if path.endswith('/admin/users') and method == 'GET':
                    created_expr = "u.created_at" if 'created_at' in u_cols else "NULL AS created_at"
                    cursor.execute("SHOW TABLES")
                    existing_tables = {list(row.values())[0] for row in cursor.fetchall()}

                    tx_join = ""
                    tx_select = "0 AS total_transactions, 0 AS total_income, 0 AS total_expense"
                    if 'transactions' in existing_tables:
                        tx_select = """
                            COALESCE(tx.total_transactions, 0) AS total_transactions,
                            COALESCE(tx.total_income, 0) AS total_income,
                            COALESCE(tx.total_expense, 0) AS total_expense
                        """
                        tx_join = """
                            LEFT JOIN (
                                SELECT user_id, COUNT(*) AS total_transactions,
                                       SUM(CASE WHEN type = 'income' THEN amount ELSE 0 END) AS total_income,
                                       SUM(CASE WHEN type = 'expense' THEN amount ELSE 0 END) AS total_expense
                                FROM transactions GROUP BY user_id
                            ) tx ON u.user_id = tx.user_id
                        """

                    wl_join = ""
                    wl_select = "0 AS total_balance, 0 AS total_wallets"
                    if 'wallets' in existing_tables:
                        wl_select = """
                            COALESCE(wl.total_balance, 0) AS total_balance,
                            COALESCE(wl.total_wallets, 0) AS total_wallets
                        """
                        wl_join = """
                            LEFT JOIN (
                                SELECT user_id, COUNT(*) AS total_wallets, SUM(balance) AS total_balance
                                FROM wallets GROUP BY user_id
                            ) wl ON u.user_id = wl.user_id
                        """

                    cursor.execute(f"""
                        SELECT u.user_id, u.email, u.{name_col} AS full_name, u.role, u.status,
                               u.last_login, {created_expr}, {tx_select}, {wl_select}
                        FROM users u {tx_join} {wl_join}
                        WHERE COALESCE(u.role, 'user') != 'admin'
                        ORDER BY FIELD(COALESCE(u.status, 'pending'), 'pending', 'active', 'suspended')
                    """)
                    return response(200, {'data': cursor.fetchall()})

                if path.endswith('/admin/users/action') and method == 'POST':
                    target_user_id = body.get('target_user_id') or body.get('user_id')
                    target_email = (body.get('target_email') or body.get('email') or '').strip().lower()
                    action = (body.get('action') or '').strip().lower()

                    if (not target_user_id and not target_email) or not action:
                        return response(400, {'error': 'target_user_id/target_email dan action wajib diisi'})

                    target_user = find_user(cursor, target_user_id, target_email)
                    if not target_user:
                        return response(404, {'error': 'User tidak ditemukan di database RDS'})

                    db_target_id = target_user['user_id']
                    if action in ('accept', 'activate', 'approve'):
                        cursor.execute("UPDATE users SET status = 'active' WHERE user_id = %s", (db_target_id,))
                        conn.commit()
                        return response(200, {'message': 'Akun user berhasil diaktifkan', 'status': 'active'})
                    elif action in ('suspend', 'deactivate', 'nonaktifkan'):
                        cursor.execute("UPDATE users SET status = 'suspended' WHERE user_id = %s", (db_target_id,))
                        conn.commit()
                        return response(200, {'message': 'Akun user berhasil dinonaktifkan', 'status': 'suspended'})
                    elif action in ('reject', 'delete', 'hapus'):
                        cursor.execute("SET FOREIGN_KEY_CHECKS = 0")
                        cursor.execute("SHOW TABLES")
                        all_tables = [list(r.values())[0] for r in cursor.fetchall()]
                        user_ref_cols = ('user_id', 'sender_user_id', 'receiver_user_id', 'user_a', 'user_b', 'created_by', 'lender_user_id', 'borrower_user_id')
                        for tbl in all_tables:
                            if tbl == 'users':
                                continue
                            try:
                                cols = get_table_columns(cursor, tbl)
                                for col_name in user_ref_cols:
                                    if col_name in cols:
                                        cursor.execute(f"DELETE FROM `{tbl}` WHERE `{col_name}` = %s", (db_target_id,))
                            except Exception:
                                pass
                        cursor.execute("DELETE FROM users WHERE user_id = %s", (db_target_id,))
                        cursor.execute("SET FOREIGN_KEY_CHECKS = 1")
                        conn.commit()
                        return response(200, {'message': 'Akun dan seluruh data user berhasil dihapus permanen'})
                    return response(400, {'error': f'Action "{action}" tidak valid'})

                # Admin Governance Overview (Organizations, Loan Disputes, Tx Cancellations, CS Tickets)
                if path.endswith('/admin/governance/overview') and method == 'GET':
                    cursor.execute(f"""
                        SELECT o.*, COALESCE(u.{name_col}, u.email) AS creator_name, u.email AS creator_email
                        FROM organizations o
                        LEFT JOIN users u ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = o.created_by
                        ORDER BY FIELD(o.status, 'pending', 'active', 'rejected', 'suspended'), o.created_at DESC
                    """)
                    orgs = attach_signed_urls(cursor.fetchall(), {'proof_s3_key': 'proof_url'})

                    cursor.execute(f"""
                        SELECT pl.*,
                               COALESCE(ul.{name_col}, ul.email) AS lender_name,
                               COALESCE(ub.{name_col}, ub.email) AS borrower_name
                        FROM peer_loans pl
                        LEFT JOIN users ul ON (CAST(ul.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = pl.lender_user_id
                        LEFT JOIN users ub ON (CAST(ub.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = pl.borrower_user_id
                        WHERE pl.dispute_status != 'none'
                        ORDER BY FIELD(pl.dispute_status, 'disputed', 'resolved_by_admin'), pl.disputed_at DESC
                    """)
                    disputes = attach_signed_urls(cursor.fetchall(), {'dispute_proof_s3_key': 'dispute_proof_url'})

                    cursor.execute(f"""
                        SELECT tc.*,
                               COALESCE(ur.{name_col}, ur.email) AS requester_name,
                               COALESCE(uc.{name_col}, uc.email) AS counterparty_name
                        FROM transaction_cancellations tc
                        LEFT JOIN users ur ON (CAST(ur.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = tc.requester_user_id
                        LEFT JOIN users uc ON (CAST(uc.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = tc.counterparty_user_id
                        ORDER BY FIELD(tc.admin_status, 'pending', 'approved', 'rejected'), tc.created_at DESC
                    """)
                    cancellations = attach_signed_urls(cursor.fetchall(), {'proof_s3_key': 'proof_url'})

                    cursor.execute(f"""
                        SELECT t.*, COALESCE(u.{name_col}, u.email) AS user_name, u.email AS user_email
                        FROM cs_tickets t
                        LEFT JOIN users u ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = t.user_id
                        ORDER BY FIELD(t.status, 'open', 'in_progress', 'resolved'), t.created_at DESC
                    """)
                    tickets = attach_signed_urls(cursor.fetchall(), {'proof_s3_key': 'proof_url'})

                    return response(200, {
                        'organizations': orgs,
                        'loan_disputes': disputes,
                        'transaction_cancellations': cancellations,
                        'cs_tickets': tickets
                    })

                # Admin Approve/Reject Organization
                if '/admin/organizations/' in path and path.endswith('/approve') and method == 'POST':
                    org_id = path.rstrip('/').split('/')[-2]
                    action = (body.get('action') or 'approve').strip().lower()
                    reason = (body.get('reason') or '').strip()

                    conn.begin()
                    cursor.execute("SELECT * FROM organizations WHERE id = %s FOR UPDATE", (org_id,))
                    org = cursor.fetchone()
                    if not org:
                        conn.rollback()
                        return response(404, {'error': 'Organisasi tidak ditemukan'})
                    if org['status'] != 'pending':
                        conn.rollback()
                        return response(400, {'error': f"Status organisasi sudah {org['status']}"})

                    if action in ('approve', 'accept'):
                        cursor.execute("""
                            UPDATE organizations
                            SET status = 'active', approved_by = %s, approved_at = CURRENT_TIMESTAMP
                            WHERE id = %s
                        """, (db_user_id_str, org_id))
                        cursor.execute("""
                            INSERT INTO organization_members (org_id, user_id, role)
                            VALUES (%s, %s, 'group_admin')
                            ON DUPLICATE KEY UPDATE role = 'group_admin'
                        """, (org_id, org['created_by']))
                        conn.commit()
                        return response(200, {'ok': True, 'status': 'active', 'message': 'Grup organisasi disetujui'})
                    else:
                        cursor.execute("""
                            UPDATE organizations
                            SET status = 'rejected', approved_by = %s, approved_at = CURRENT_TIMESTAMP, rejection_reason = %s
                            WHERE id = %s
                        """, (db_user_id_str, reason or 'Ditolak oleh Admin', org_id))
                        conn.commit()
                        return response(200, {'ok': True, 'status': 'rejected', 'message': 'Pengajuan grup ditolak'})

                # Admin Force-Complete Disputed Peer Loan
                if '/admin/loans/' in path and path.endswith('/force-complete') and method == 'POST':
                    loan_id = path.rstrip('/').split('/')[-2]
                    conn.begin()
                    cursor.execute("SELECT * FROM peer_loans WHERE id = %s FOR UPDATE", (loan_id,))
                    loan = cursor.fetchone()
                    if not loan:
                        conn.rollback()
                        return response(404, {'error': 'Pinjaman tidak ditemukan'})
                    if loan['status'] == 'paid':
                        conn.rollback()
                        return response(400, {'error': 'Pinjaman sudah berstatus lunas'})

                    cursor.execute("""
                        UPDATE peer_loans
                        SET status = 'paid',
                            paid_at = CURRENT_TIMESTAMP,
                            dispute_status = 'resolved_by_admin',
                            resolved_by_admin_id = %s
                        WHERE id = %s
                    """, (db_user_id_str, loan_id))
                    conn.commit()
                    return response(200, {'ok': True, 'status': 'paid', 'message': 'Sengketa pinjaman diselesaikan & ditandai lunas oleh Admin'})

                # Admin Confirm Transaction Cancellation
                if '/admin/transactions/' in path and path.endswith('/confirm-cancel') and method == 'POST':
                    cancel_id = path.rstrip('/').split('/')[-2]
                    action = (body.get('action') or 'approve').strip().lower()
                    admin_note = (body.get('admin_note') or '').strip()

                    conn.begin()
                    cursor.execute("SELECT * FROM transaction_cancellations WHERE id = %s FOR UPDATE", (cancel_id,))
                    req_cancel = cursor.fetchone()
                    if not req_cancel:
                        conn.rollback()
                        return response(404, {'error': 'Pengajuan pembatalan tidak ditemukan'})
                    if req_cancel['admin_status'] != 'pending':
                        conn.rollback()
                        return response(400, {'error': f"Pengajuan sudah berstatus {req_cancel['admin_status']}"})

                    if action in ('approve', 'accept'):
                        if req_cancel['counterparty_consent'] == 'pending':
                            conn.rollback()
                            return response(400, {'error': 'Menunggu persetujuan pihak kedua sebelum dapat dikonfirmasi Admin'})

                        src = req_cancel['tx_source']
                        ref_id = req_cancel['reference_id']

                        if src == 'personal_tx':
                            cursor.execute("SELECT * FROM transactions WHERE transaction_id = %s FOR UPDATE", (ref_id,))
                            tx = cursor.fetchone()
                            if tx and tx.get('status') != 'cancelled':
                                amt = Decimal(str(tx['amount']))
                                if tx['type'] == 'income':
                                    cursor.execute("UPDATE wallets SET balance = balance - %s WHERE wallet_id = %s", (amt, tx['wallet_id']))
                                else:
                                    cursor.execute("UPDATE wallets SET balance = balance + %s WHERE wallet_id = %s", (amt, tx['wallet_id']))
                                cursor.execute("UPDATE transactions SET status = 'cancelled' WHERE transaction_id = %s", (ref_id,))

                        elif src == 'peer_loan':
                            cursor.execute("UPDATE peer_loans SET status = 'cancelled' WHERE id = %s", (ref_id,))

                        cursor.execute("""
                            UPDATE transaction_cancellations
                            SET admin_status = 'approved', reviewed_by_admin_id = %s, admin_note = %s
                            WHERE id = %s
                        """, (db_user_id_str, admin_note or 'Pembatalan disetujui Admin', cancel_id))
                        conn.commit()
                        return response(200, {'ok': True, 'message': 'Pembatalan transaksi dikonfirmasi & saldo disesuaikan'})
                    else:
                        if req_cancel['tx_source'] == 'personal_tx':
                            cursor.execute("UPDATE transactions SET status = 'approved' WHERE transaction_id = %s", (req_cancel['reference_id'],))
                        cursor.execute("""
                            UPDATE transaction_cancellations
                            SET admin_status = 'rejected', reviewed_by_admin_id = %s, admin_note = %s
                            WHERE id = %s
                        """, (db_user_id_str, admin_note or 'Bukti tidak memadai', cancel_id))
                        conn.commit()
                        return response(200, {'ok': True, 'message': 'Pengajuan pembatalan ditolak'})

                # Admin Resolve CS Ticket
                if '/admin/cs-tickets/' in path and path.endswith('/resolve') and method == 'POST':
                    ticket_id = path.rstrip('/').split('/')[-2]
                    cursor.execute("""
                        UPDATE cs_tickets
                        SET status = 'resolved', resolved_by = %s
                        WHERE id = %s
                    """, (db_user_id_str, ticket_id))
                    conn.commit()
                    return response(200, {'ok': True, 'status': 'resolved'})

            # ─── PROFILE & ACTIVE ACCOUNT GUARD ───
            if path.endswith('/me') and method == 'GET':
                return response(200, {
                    'user_id': db_user['user_id'],
                    'cognito_sub': db_user.get('cognito_sub') or sub,
                    'email': db_user['email'],
                    'full_name': db_user.get('full_name') or db_user.get('name') or full_name,
                    'role': 'admin' if is_admin else db_user.get('role', 'user'),
                    'status': 'active' if is_admin else db_user.get('status', 'pending'),
                    'last_login': db_user.get('last_login')
                })

            if not is_admin and db_user.get('status') != 'active':
                return response(403, {
                    'error': 'ACCOUNT_NOT_ACTIVE',
                    'status': db_user.get('status'),
                    'message': 'Akun Anda masih menunggu persetujuan Admin atau sedang dinonaktifkan.'
                })

            # ─── S3 PRESIGNED UPLOAD URL ───
            if path.endswith('/uploads/presigned-url') and method == 'POST':
                return handle_presigned_upload(body, db_user_id_str)

            # ─── SCAN STRUK (GEMINI OCR) ───
            if path.endswith('/receipts/analyze') and method == 'POST':
                return handle_analyze_receipt(body)

            # ─── ORGANIZATIONS, TREASURY, EXPENSES & UNDO ───
            if path == '/organizations' or path.endswith('/organizations'):
                if method == 'GET':
                    cursor.execute(f"""
                        SELECT DISTINCT o.*,
                               COALESCE(om.role, 'group_admin') AS my_role,
                               COALESCE(u.{name_col}, u.email) AS creator_name,
                               u.email AS creator_email,
                               o.rejection_reason AS reject_reason,
                               (SELECT COUNT(*) FROM organization_members m2 WHERE m2.org_id = o.id) AS member_count,
                               (SELECT COALESCE(SUM(l.amount), 0) FROM organization_treasury_logs l
                                 WHERE l.org_id = o.id AND l.mutation_type IN ('deposit', 'expense_undo_in')) AS total_deposit,
                               (SELECT COALESCE(SUM(l.amount), 0) FROM organization_treasury_logs l
                                 WHERE l.org_id = o.id AND l.mutation_type = 'expense_out') AS total_expense,
                               (SELECT COUNT(*) FROM organization_chat_messages c
                                 WHERE c.org_id = o.id
                                   AND (c.sender_user_id IS NULL OR c.sender_user_id <> %s)
                                   AND c.id > COALESCE((SELECT r.last_read_message_id FROM organization_chat_reads r
                                                        WHERE r.org_id = o.id AND r.user_id = %s), 0)
                               ) AS unread_chat_count
                        FROM organizations o
                        LEFT JOIN organization_members om
                          ON om.org_id = o.id AND om.user_id = %s
                        LEFT JOIN users u
                          ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = o.created_by
                        WHERE om.user_id IS NOT NULL OR o.created_by = %s
                        ORDER BY o.created_at DESC
                    """, (db_user_id_str, db_user_id_str, db_user_id_str, db_user_id_str))
                    orgs = attach_signed_urls(cursor.fetchall(), {'proof_s3_key': 'proof_url'})
                    return response(200, {'data': orgs})

                if method == 'POST':
                    name = (body.get('name') or '').strip()
                    org_type = (body.get('org_type') or 'Organisasi').strip()
                    description = (body.get('description') or '').strip()
                    proof_s3_key = (body.get('proof_s3_key') or '').strip()

                    if not name or not proof_s3_key:
                        return response(400, {'error': 'Nama organisasi dan bukti pengajuan wajib diisi'})

                    cursor.execute("""
                        INSERT INTO organizations (name, org_type, description, proof_s3_key, status, created_by)
                        VALUES (%s, %s, %s, %s, 'pending', %s)
                    """, (name, org_type, description, proof_s3_key, db_user_id_str))
                    org_id = cursor.lastrowid
                    conn.commit()
                    return response(201, {
                        'ok': True,
                        'id': org_id,
                        'status': 'pending',
                        'message': 'Pengajuan grup organisasi terkirim dan menunggu persetujuan Admin'
                    })

            if '/organizations/' in path:
                org_parts = path.split('/organizations/')[-1].strip('/').split('/')
                org_id = org_parts[0]
                sub_route = '/'.join(org_parts[1:])

                cursor.execute("SELECT * FROM organizations WHERE id = %s", (org_id,))
                org = cursor.fetchone()
                if not org:
                    return response(404, {'error': 'Grup organisasi tidak ditemukan'})

                membership = get_org_membership(cursor, org_id, db_user_id_str)
                is_creator = (str(org['created_by']) == db_user_id_str)
                if not membership and not is_creator and not is_admin:
                    return response(403, {'error': 'Anda bukan anggota grup organisasi ini'})

                # System Admin yang bukan anggota = mode pengawasan (hanya-baca).
                my_org_role = membership['role'] if membership else ('group_admin' if is_creator else 'system_admin')

                # GET /organizations/{orgId}
                if sub_route == '' and method == 'GET':
                    attach_signed_urls([org], {'proof_s3_key': 'proof_url'})
                    org['my_role'] = my_org_role

                    cursor.execute(f"""
                        SELECT om.id, om.user_id, om.role, om.joined_at,
                               COALESCE(u.{name_col}, u.email) AS full_name, u.email
                        FROM organization_members om
                        LEFT JOIN users u ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = om.user_id
                        WHERE om.org_id = %s
                        ORDER BY FIELD(om.role, 'group_admin', 'member'), om.joined_at ASC
                    """, (org_id,))
                    members = cursor.fetchall()

                    cursor.execute(f"""
                        SELECT tl.*, COALESCE(u.{name_col}, u.email) AS actor_name
                        FROM organization_treasury_logs tl
                        LEFT JOIN users u ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = tl.actor_user_id
                        WHERE tl.org_id = %s
                        ORDER BY tl.created_at DESC
                        LIMIT 50
                    """, (org_id,))
                    logs = cursor.fetchall()
                    for lg in logs:
                        lg['type'] = TREASURY_TYPE_MAP.get(lg.get('mutation_type'), lg.get('mutation_type'))

                    cursor.execute("""
                        SELECT
                          COALESCE(SUM(CASE WHEN mutation_type IN ('deposit', 'expense_undo_in') THEN amount ELSE 0 END), 0) AS total_deposit,
                          COALESCE(SUM(CASE WHEN mutation_type = 'expense_out' THEN amount ELSE 0 END), 0) AS total_expense
                        FROM organization_treasury_logs WHERE org_id = %s
                    """, (org_id,))
                    org.update(cursor.fetchone() or {})
                    org['reject_reason'] = org.get('rejection_reason')
                    org['member_count'] = len(members)

                    return response(200, {
                        'organization': org,
                        'members': members,
                        'treasury_logs': logs
                    })

                # POST /organizations/{orgId}/members
                if sub_route == 'members' and method == 'POST':
                    if my_org_role != 'group_admin':
                        return response(403, {'error': 'Hanya Admin Grup yang dapat menambahkan anggota'})
                    if org['status'] != 'active':
                        return response(400, {'error': 'Grup organisasi belum aktif'})

                    raw_friend = body.get('user_id') or body.get('friend_user_id')
                    member_db_id = resolve_db_user_id(cursor, raw_friend)
                    if not member_db_id:
                        return response(404, {'error': 'User tidak ditemukan'})

                    cursor.execute("""
                        INSERT INTO organization_members (org_id, user_id, role)
                        VALUES (%s, %s, 'member')
                        ON DUPLICATE KEY UPDATE role = role
                    """, (org_id, member_db_id))
                    post_system_message(cursor, org_id,
                        f"{user_display_name(cursor, db_user_id_str, name_col)} menambahkan "
                        f"{user_display_name(cursor, member_db_id, name_col)} ke grup",
                        {'kind': 'member_added'})
                    conn.commit()
                    return response(201, {'ok': True, 'message': 'Anggota berhasil ditambahkan ke grup'})

                # POST /organizations/{orgId}/treasury/deposit (GROUP ADMIN ONLY)
                if sub_route == 'treasury/deposit' and method == 'POST':
                    if my_org_role != 'group_admin':
                        return response(403, {'error': 'Hanya Admin Grup yang dapat mengisi saldo tabungan kas'})
                    if org['status'] != 'active':
                        return response(400, {'error': 'Grup organisasi belum disetujui Admin'})

                    amount = Decimal(str(body.get('amount') or 0))
                    note = (body.get('note') or 'Setoran kas organisasi').strip()
                    if amount <= 0:
                        return response(400, {'error': 'Nominal setoran harus lebih dari 0'})

                    conn.begin()
                    cursor.execute("SELECT treasury_balance FROM organizations WHERE id = %s FOR UPDATE", (org_id,))
                    locked_org = cursor.fetchone()
                    bal_before = Decimal(str(locked_org['treasury_balance']))
                    bal_after = bal_before + amount

                    cursor.execute("UPDATE organizations SET treasury_balance = %s WHERE id = %s", (bal_after, org_id))
                    cursor.execute("""
                        INSERT INTO organization_treasury_logs
                        (org_id, actor_user_id, mutation_type, amount, balance_before, balance_after, note)
                        VALUES (%s, %s, 'deposit', %s, %s, %s, %s)
                    """, (org_id, db_user_id_str, amount, bal_before, bal_after, note))
                    post_system_message(cursor, org_id,
                        f"{user_display_name(cursor, db_user_id_str, name_col)} mengisi saldo kas {fmt_rp(amount)}",
                        {'kind': 'deposit', 'amount': amount})
                    conn.commit()
                    return response(200, {'ok': True, 'treasury_balance': bal_after})

                # GET /organizations/{orgId}/expenses
                if sub_route == 'expenses' and method == 'GET':
                    cursor.execute(f"""
                        SELECT e.*,
                               COALESCE(ur.{name_col}, ur.email) AS requester_name,
                               COALESCE(uv.{name_col}, uv.email) AS reviewer_name
                        FROM organization_expenses e
                        LEFT JOIN users ur ON (CAST(ur.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = e.requester_user_id
                        LEFT JOIN users uv ON (CAST(uv.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = e.reviewed_by
                        WHERE e.org_id = %s
                        ORDER BY e.created_at DESC
                    """, (org_id,))
                    expenses = attach_signed_urls(cursor.fetchall(), {'proof_s3_key': 'proof_url'})
                    return response(200, {'data': expenses})

                # POST /organizations/{orgId}/expenses/request
                if sub_route == 'expenses/request' and method == 'POST':
                    if not membership or org['status'] != 'active':
                        return response(403, {'error': 'Hanya anggota aktif grup yang dapat mengajukan pengeluaran'})

                    amount = Decimal(str(body.get('amount') or 0))
                    category = (body.get('category') or 'Lainnya').strip()
                    description = (body.get('description') or '').strip()
                    proof_s3_key = (body.get('proof_s3_key') or '').strip()

                    if amount <= 0 or not description or not proof_s3_key:
                        return response(400, {'error': 'Nominal, deskripsi, dan foto barang/struk wajib diisi'})

                    cursor.execute("""
                        INSERT INTO organization_expenses
                        (org_id, requester_user_id, amount, category, description, proof_s3_key, status)
                        VALUES (%s, %s, %s, %s, %s, %s, 'pending')
                    """, (org_id, db_user_id_str, amount, category, description, proof_s3_key))
                    exp_id = cursor.lastrowid
                    post_system_message(cursor, org_id,
                        f"{user_display_name(cursor, db_user_id_str, name_col)} mengajukan pengeluaran "
                        f"{fmt_rp(amount)} - {description[:80]}",
                        {'kind': 'expense_request', 'expense_id': str(exp_id), 'amount': amount})
                    conn.commit()
                    return response(201, {'ok': True, 'id': exp_id, 'status': 'pending'})

                # POST /organizations/{orgId}/expenses/{expenseId}/respond
                if sub_route.startswith('expenses/') and sub_route.endswith('/respond') and method == 'POST':
                    if my_org_role != 'group_admin':
                        return response(403, {'error': 'Hanya Admin Grup yang dapat menyetujui pengeluaran'})

                    expense_id = sub_route.split('/')[1]
                    action = (body.get('action') or '').strip().lower()
                    review_note = (body.get('review_note') or '').strip()

                    conn.begin()
                    cursor.execute("SELECT * FROM organization_expenses WHERE id = %s AND org_id = %s FOR UPDATE", (expense_id, org_id))
                    exp = cursor.fetchone()
                    if not exp:
                        conn.rollback()
                        return response(404, {'error': 'Pengajuan pengeluaran tidak ditemukan'})
                    if exp['status'] != 'pending':
                        conn.rollback()
                        return response(400, {'error': f"Status pengeluaran sudah {exp['status']}"})

                    if action in ('approve', 'accept'):
                        cursor.execute("SELECT treasury_balance FROM organizations WHERE id = %s FOR UPDATE", (org_id,))
                        locked_org = cursor.fetchone()
                        bal_before = Decimal(str(locked_org['treasury_balance']))
                        amt = Decimal(str(exp['amount']))
                        if bal_before < amt:
                            conn.rollback()
                            return response(400, {'error': 'Saldo kas organisasi tidak mencukupi untuk pengeluaran ini'})

                        bal_after = bal_before - amt
                        cursor.execute("UPDATE organizations SET treasury_balance = %s WHERE id = %s", (bal_after, org_id))
                        cursor.execute("""
                            UPDATE organization_expenses
                            SET status = 'approved', reviewed_by = %s, reviewed_at = CURRENT_TIMESTAMP, review_note = %s
                            WHERE id = %s
                        """, (db_user_id_str, review_note, expense_id))
                        cursor.execute("""
                            INSERT INTO organization_treasury_logs
                            (org_id, actor_user_id, mutation_type, amount, balance_before, balance_after, reference_id, note)
                            VALUES (%s, %s, 'expense_out', %s, %s, %s, %s, %s)
                        """, (org_id, db_user_id_str, amt, bal_before, bal_after, expense_id, f"[{exp['category']}] {exp['description'][:120]}"))
                        post_system_message(cursor, org_id,
                            f"{user_display_name(cursor, db_user_id_str, name_col)} menyetujui pengeluaran {fmt_rp(amt)}",
                            {'kind': 'expense_approved', 'expense_id': str(expense_id), 'amount': amt})
                        conn.commit()
                        return response(200, {'ok': True, 'status': 'approved', 'treasury_balance': bal_after})
                    else:
                        cursor.execute("""
                            UPDATE organization_expenses
                            SET status = 'rejected', reviewed_by = %s, reviewed_at = CURRENT_TIMESTAMP, review_note = %s
                            WHERE id = %s
                        """, (db_user_id_str, review_note or 'Ditolak Admin Grup', expense_id))
                        post_system_message(cursor, org_id,
                            f"{user_display_name(cursor, db_user_id_str, name_col)} menolak pengeluaran {fmt_rp(exp['amount'])}",
                            {'kind': 'expense_rejected', 'expense_id': str(expense_id), 'amount': exp['amount']})
                        conn.commit()
                        return response(200, {'ok': True, 'status': 'rejected'})

                # POST /organizations/{orgId}/expenses/{expenseId}/undo-request
                if sub_route.startswith('expenses/') and sub_route.endswith('/undo-request') and method == 'POST':
                    if not membership:
                        return response(403, {'error': 'Akses ditolak'})
                    expense_id = sub_route.split('/')[1]
                    undo_reason = (body.get('undo_reason') or body.get('reason') or '').strip()
                    if not undo_reason:
                        return response(400, {'error': 'Alasan undo wajib diisi'})

                    cursor.execute("""
                        UPDATE organization_expenses
                        SET status = 'undo_pending', undo_reason = %s, undo_requested_by = %s
                        WHERE id = %s AND org_id = %s AND status = 'approved'
                    """, (undo_reason, db_user_id_str, expense_id, org_id))
                    if cursor.rowcount == 0:
                        return response(400, {'error': 'Hanya pengeluaran berstatus disetujui yang dapat diajukan undo'})
                    post_system_message(cursor, org_id,
                        f"{user_display_name(cursor, db_user_id_str, name_col)} mengajukan undo pengeluaran",
                        {'kind': 'undo_request', 'expense_id': str(expense_id)})
                    conn.commit()
                    return response(200, {'ok': True, 'status': 'undo_pending'})

                # POST /organizations/{orgId}/expenses/{expenseId}/undo-respond
                if sub_route.startswith('expenses/') and sub_route.endswith('/undo-respond') and method == 'POST':
                    if my_org_role != 'group_admin':
                        return response(403, {'error': 'Hanya Admin Grup yang dapat menyetujui undo pengeluaran'})
                    expense_id = sub_route.split('/')[1]
                    action = (body.get('action') or '').strip().lower()

                    conn.begin()
                    cursor.execute("SELECT * FROM organization_expenses WHERE id = %s AND org_id = %s FOR UPDATE", (expense_id, org_id))
                    exp = cursor.fetchone()
                    if not exp or exp['status'] != 'undo_pending':
                        conn.rollback()
                        return response(400, {'error': 'Permintaan undo tidak ditemukan atau sudah diproses'})

                    if action in ('approve', 'accept'):
                        cursor.execute("SELECT treasury_balance FROM organizations WHERE id = %s FOR UPDATE", (org_id,))
                        locked_org = cursor.fetchone()
                        bal_before = Decimal(str(locked_org['treasury_balance']))
                        amt = Decimal(str(exp['amount']))
                        bal_after = bal_before + amt

                        cursor.execute("UPDATE organizations SET treasury_balance = %s WHERE id = %s", (bal_after, org_id))
                        cursor.execute("""
                            UPDATE organization_expenses
                            SET status = 'undone', undo_approved_by = %s
                            WHERE id = %s
                        """, (db_user_id_str, expense_id))
                        cursor.execute("""
                            INSERT INTO organization_treasury_logs
                            (org_id, actor_user_id, mutation_type, amount, balance_before, balance_after, reference_id, note)
                            VALUES (%s, %s, 'expense_undo_in', %s, %s, %s, %s, %s)
                        """, (org_id, db_user_id_str, amt, bal_before, bal_after, expense_id, f"Undo: {exp['undo_reason'][:120]}"))
                        post_system_message(cursor, org_id,
                            f"{user_display_name(cursor, db_user_id_str, name_col)} menyetujui undo - {fmt_rp(amt)} kembali ke kas",
                            {'kind': 'undo_approved', 'expense_id': str(expense_id), 'amount': amt})
                        conn.commit()
                        return response(200, {'ok': True, 'status': 'undone', 'treasury_balance': bal_after})
                    else:
                        cursor.execute("UPDATE organization_expenses SET status = 'approved' WHERE id = %s", (expense_id,))
                        post_system_message(cursor, org_id,
                            f"{user_display_name(cursor, db_user_id_str, name_col)} menolak permintaan undo pengeluaran",
                            {'kind': 'undo_rejected', 'expense_id': str(expense_id)})
                        conn.commit()
                        return response(200, {'ok': True, 'status': 'approved'})

                # ─── CHAT GRUP ───
                if sub_route == 'chat' and method == 'GET':
                    params = event.get('queryStringParameters') or {}
                    after_raw = str(params.get('after_id') or '').strip()
                    base_sql = f"""
                        SELECT c.*, COALESCE(u.{name_col}, u.email) AS sender_name, mm.role AS sender_role
                        FROM organization_chat_messages c
                        LEFT JOIN users u ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = c.sender_user_id
                        LEFT JOIN organization_members mm ON mm.org_id = c.org_id AND mm.user_id = c.sender_user_id
                    """
                    if after_raw and after_raw != '0':
                        if not after_raw.isdigit():
                            return response(400, {'error': 'after_id tidak valid'})
                        cursor.execute(base_sql + " WHERE c.org_id = %s AND c.id > %s ORDER BY c.id ASC LIMIT 200",
                                       (org_id, int(after_raw)))
                        rows = list(cursor.fetchall())
                    else:
                        cursor.execute(base_sql + " WHERE c.org_id = %s ORDER BY c.id DESC LIMIT 150", (org_id,))
                        rows = list(reversed(cursor.fetchall()))
                    if rows and membership:
                        mark_chat_read(cursor, org_id, db_user_id_str, rows[-1]['id'])
                        conn.commit()
                    return response(200, {
                        'data': [serialize_chat(m, db_user_id_str) for m in rows],
                        'my_role': my_org_role
                    })

                if sub_route == 'chat' and method == 'POST':
                    if not membership or org['status'] != 'active':
                        return response(403, {'error': 'Hanya anggota grup aktif yang dapat mengirim pesan'})
                    msg = (body.get('message') or '').strip()
                    if not msg:
                        return response(400, {'error': 'Pesan tidak boleh kosong'})
                    if len(msg) > 1000:
                        return response(400, {'error': 'Pesan maksimal 1000 karakter'})
                    cursor.execute("""
                        INSERT INTO organization_chat_messages (org_id, sender_user_id, message, message_type)
                        VALUES (%s, %s, %s, 'text')
                    """, (org_id, db_user_id_str, msg))
                    msg_id = cursor.lastrowid
                    mark_chat_read(cursor, org_id, db_user_id_str, msg_id)
                    conn.commit()
                    cursor.execute(f"""
                        SELECT c.*, COALESCE(u.{name_col}, u.email) AS sender_name, mm.role AS sender_role
                        FROM organization_chat_messages c
                        LEFT JOIN users u ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = c.sender_user_id
                        LEFT JOIN organization_members mm ON mm.org_id = c.org_id AND mm.user_id = c.sender_user_id
                        WHERE c.id = %s
                    """, (msg_id,))
                    return response(201, {'message': serialize_chat(cursor.fetchone(), db_user_id_str)})

                # ─── RAB KEGIATAN: EDIT LIVE DENGAN IZIN ADMIN GRUP ───
                if sub_route == 'rabs':
                    if method == 'GET':
                        cursor.execute(f"""
                            SELECT r.*, COALESCE(u.{name_col}, u.email) AS creator_name,
                                   COALESCE(u.{name_col}, u.email) AS created_by_name
                            FROM organization_rabs r
                            LEFT JOIN users u ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = r.created_by
                            WHERE r.org_id = %s
                            ORDER BY r.updated_at DESC
                        """, (org_id,))
                        return response(200, {'data': cursor.fetchall()})

                    if method == 'POST':
                        if not membership or org['status'] != 'active':
                            return response(403, {'error': 'Hanya anggota grup aktif yang dapat membuat RAB'})
                        event_name = (body.get('event_name') or '').strip()
                        event_date = body.get('event_date') or None
                        description = (body.get('description') or '').strip()
                        if not event_name:
                            return response(400, {'error': 'Nama kegiatan RAB wajib diisi'})

                        cursor.execute("""
                            INSERT INTO organization_rabs (org_id, event_name, event_date, description, created_by)
                            VALUES (%s, %s, %s, %s, %s)
                        """, (org_id, event_name, event_date, description, db_user_id_str))
                        rab_id = cursor.lastrowid
                        post_system_message(cursor, org_id,
                            f'{user_display_name(cursor, db_user_id_str, name_col)} membuat RAB "{event_name}"',
                            {'kind': 'rab_created', 'rab_id': str(rab_id)})
                        conn.commit()
                        return response(201, {'ok': True, 'id': rab_id, 'rab': {'id': str(rab_id)}})

                if sub_route.startswith('rabs/'):
                    rab_parts = sub_route.split('/')
                    rab_id = rab_parts[1]
                    rab_action = '/'.join(rab_parts[2:])

                    cursor.execute("SELECT * FROM organization_rabs WHERE id = %s AND org_id = %s", (rab_id, org_id))
                    rab = cursor.fetchone()
                    if not rab:
                        return response(404, {'error': 'Dokumen RAB tidak ditemukan'})

                    # GET /organizations/{orgId}/rabs/{rabId}[?editing=1]
                    if rab_action == '' and method == 'GET':
                        can_edit_now = rab_can_edit(cursor, rab, my_org_role, db_user_id_str)
                        params = event.get('queryStringParameters') or {}
                        if can_edit_now and str(params.get('editing') or '') == '1':
                            cursor.execute("""
                                INSERT INTO organization_rab_presence (rab_id, user_id, last_seen_at)
                                VALUES (%s, %s, NOW())
                                ON DUPLICATE KEY UPDATE last_seen_at = NOW()
                            """, (rab_id, db_user_id_str))
                            conn.commit()

                        cursor.execute(f"""
                            SELECT r.*, COALESCE(u.{name_col}, u.email) AS created_by_name
                            FROM organization_rabs r
                            LEFT JOIN users u ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = r.created_by
                            WHERE r.id = %s
                        """, (rab_id,))
                        rab_row = cursor.fetchone()

                        cursor.execute(f"""
                            SELECT i.*, COALESCE(u.{name_col}, u.email) AS editor_name
                            FROM organization_rab_items i
                            LEFT JOIN users u ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = i.last_edited_by
                            WHERE i.rab_id = %s
                            ORDER BY i.id ASC
                        """, (rab_id,))
                        items = cursor.fetchall()

                        cursor.execute(f"""
                            SELECT er.id, er.requester_user_id, er.reason, er.status, er.created_at,
                                   COALESCE(u.{name_col}, u.email) AS requester_name
                            FROM organization_rab_edit_requests er
                            LEFT JOIN users u ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = er.requester_user_id
                            WHERE er.rab_id = %s
                              AND (er.status = 'pending'
                                   OR (er.status = 'approved' AND (er.expires_at IS NULL OR er.expires_at > NOW())))
                            ORDER BY er.created_at ASC
                        """, (rab_id,))
                        reqs = cursor.fetchall()

                        cursor.execute(f"""
                            SELECT p.user_id, p.last_seen_at, COALESCE(u.{name_col}, u.email) AS name
                            FROM organization_rab_presence p
                            LEFT JOIN users u ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = p.user_id
                            WHERE p.rab_id = %s AND p.last_seen_at >= (NOW() - INTERVAL 20 SECOND)
                        """, (rab_id,))
                        presence = cursor.fetchall()

                        def map_req(q):
                            return {
                                'id': int(q['id']),
                                'requester_id': str(q['requester_user_id']),
                                'requester_name': q.get('requester_name') or 'Anggota',
                                'reason': q.get('reason') or '',
                                'status': q['status'],
                                'created_at': iso_utc(q.get('created_at')),
                            }

                        can_see_requests = my_org_role in ('group_admin', 'system_admin')
                        return response(200, {
                            'rab': serialize_rab(rab_row),
                            'items': [serialize_rab_item(i) for i in items],
                            'my_role': my_org_role,
                            'can_edit_now': can_edit_now,
                            'has_pending_edit_request': any(
                                q['status'] == 'pending' and str(q['requester_user_id']) == db_user_id_str for q in reqs),
                            'pending_edit_requests': [map_req(q) for q in reqs if q['status'] == 'pending'] if can_see_requests else [],
                            'editors': [map_req(q) for q in reqs if q['status'] == 'approved'],
                            'active_editors': [{
                                'user_id': str(p['user_id']),
                                'name': p.get('name') or 'Anggota',
                                'is_me': str(p['user_id']) == db_user_id_str,
                                'last_seen_at': iso_utc(p.get('last_seen_at')),
                            } for p in presence],
                            'version': int(rab_row.get('version') or 1),
                        })

                    # POST .../edit-request (anggota minta izin edit ke Admin Grup)
                    if rab_action == 'edit-request' and method == 'POST':
                        if my_org_role == 'group_admin':
                            return response(200, {'ok': True, 'can_edit_now': True})
                        if not membership or org['status'] != 'active':
                            return response(403, {'error': 'Hanya anggota grup yang dapat meminta izin edit'})
                        if rab['status'] == 'finalized':
                            return response(409, {'error': 'RAB sudah final dan terkunci'})
                        reason = (body.get('reason') or 'Ingin memperbarui rincian anggaran RAB').strip()[:500]
                        cursor.execute("""
                            SELECT id FROM organization_rab_edit_requests
                            WHERE rab_id = %s AND requester_user_id = %s
                              AND (status = 'pending' OR (status = 'approved' AND (expires_at IS NULL OR expires_at > NOW())))
                        """, (rab_id, db_user_id_str))
                        if cursor.fetchone():
                            return response(200, {'ok': True, 'message': 'Permintaan izin edit sudah aktif atau menunggu persetujuan'})

                        cursor.execute("""
                            INSERT INTO organization_rab_edit_requests (rab_id, org_id, requester_user_id, reason, status)
                            VALUES (%s, %s, %s, %s, 'pending')
                        """, (rab_id, org_id, db_user_id_str, reason))
                        req_id = cursor.lastrowid
                        post_system_message(cursor, org_id,
                            f'{user_display_name(cursor, db_user_id_str, name_col)} meminta izin edit RAB "{rab["event_name"]}"',
                            {'kind': 'rab_edit_request', 'rab_id': str(rab_id)})
                        conn.commit()
                        return response(201, {'ok': True, 'status': 'pending', 'request_id': req_id})

                    # POST .../edit-respond (approve / reject / revoke oleh Admin Grup)
                    if rab_action == 'edit-respond' and method == 'POST':
                        if my_org_role != 'group_admin':
                            return response(403, {'error': 'Hanya Admin Grup yang dapat mengatur izin edit RAB'})
                        req_id = body.get('request_id')
                        action = (body.get('action') or '').strip().lower()
                        if action == 'accept':
                            action = 'approve'
                        if action not in ('approve', 'reject', 'revoke'):
                            return response(400, {'error': 'Aksi tidak valid'})
                        cursor.execute(
                            "SELECT * FROM organization_rab_edit_requests WHERE id = %s AND rab_id = %s",
                            (req_id, rab_id)
                        )
                        req = cursor.fetchone()
                        if not req:
                            return response(404, {'error': 'Permintaan izin tidak ditemukan'})
                        expected = 'approved' if action == 'revoke' else 'pending'
                        if req['status'] != expected:
                            return response(409, {'error': 'Status permintaan sudah berubah, muat ulang'})
                        new_status = {'approve': 'approved', 'reject': 'rejected', 'revoke': 'revoked'}[action]
                        if action == 'approve':
                            # Izin berlaku sampai dicabut Admin Grup atau RAB difinalisasi.
                            cursor.execute("""
                                UPDATE organization_rab_edit_requests
                                SET status = 'approved', reviewed_by = %s, expires_at = NULL
                                WHERE id = %s
                            """, (db_user_id_str, req_id))
                        else:
                            cursor.execute("""
                                UPDATE organization_rab_edit_requests SET status = %s, reviewed_by = %s WHERE id = %s
                            """, (new_status, db_user_id_str, req_id))
                        if action == 'revoke':
                            cursor.execute("DELETE FROM organization_rab_presence WHERE rab_id = %s AND user_id = %s",
                                           (rab_id, req['requester_user_id']))
                        admin_name = user_display_name(cursor, db_user_id_str, name_col)
                        member_name = user_display_name(cursor, req['requester_user_id'], name_col)
                        text = {
                            'approve': f'{admin_name} mengizinkan {member_name} mengedit RAB "{rab["event_name"]}"',
                            'reject': f'{admin_name} menolak izin edit RAB "{rab["event_name"]}" dari {member_name}',
                            'revoke': f'{admin_name} mencabut izin edit RAB "{rab["event_name"]}" dari {member_name}',
                        }[action]
                        post_system_message(cursor, org_id, text, {'kind': f'rab_edit_{new_status}', 'rab_id': str(rab_id)})
                        conn.commit()
                        return response(200, {'ok': True, 'status': new_status})

                    # POST .../items/upsert (simpan 1 baris secara live)
                    if rab_action == 'items/upsert' and method == 'POST':
                        if org['status'] != 'active':
                            return response(403, {'error': 'Grup belum aktif'})
                        try:
                            qty = Decimal(str(body.get('qty') if body.get('qty') is not None else 0))
                            unit_price = Decimal(str(body.get('unit_price') if body.get('unit_price') is not None else 0))
                        except Exception:
                            return response(400, {'error': 'Qty / harga satuan tidak valid'})
                        if not qty.is_finite() or qty < 0 or qty > Decimal('1000000'):
                            return response(400, {'error': 'Qty tidak valid'})
                        if not unit_price.is_finite() or unit_price < 0 or unit_price > Decimal('1000000000000'):
                            return response(400, {'error': 'Harga satuan tidak valid'})
                        item_name = str(body.get('item_name') or '').strip()[:160]
                        category = str(body.get('category') or '').strip()[:80]
                        unit = str(body.get('unit') or '').strip()[:40] or 'pcs'
                        notes = str(body.get('notes') or '').strip()[:255]
                        subtotal = (qty * unit_price).quantize(Decimal('0.01'))
                        item_id = str(body.get('item_id') or '').strip()

                        conn.begin()
                        cursor.execute("SELECT * FROM organization_rabs WHERE id = %s FOR UPDATE", (rab_id,))
                        locked_rab = cursor.fetchone()
                        if not rab_can_edit(cursor, locked_rab, my_org_role, db_user_id_str):
                            conn.rollback()
                            msg = ('RAB sudah final dan terkunci' if locked_rab['status'] == 'finalized'
                                   else 'Izin edit RAB belum diberikan Admin Grup')
                            return response(403, {'error': msg})

                        if item_id:
                            cursor.execute(
                                "SELECT id FROM organization_rab_items WHERE id = %s AND rab_id = %s FOR UPDATE",
                                (item_id, rab_id)
                            )
                            if not cursor.fetchone():
                                conn.rollback()
                                return response(409, {'error': 'Baris ini sudah dihapus oleh anggota lain'})
                            cursor.execute("""
                                UPDATE organization_rab_items
                                SET item_name = %s, category = %s, qty = %s, unit = %s, unit_price = %s,
                                    subtotal = %s, notes = %s, last_edited_by = %s
                                WHERE id = %s
                            """, (item_name, category, qty, unit, unit_price, subtotal, notes, db_user_id_str, item_id))
                        else:
                            cursor.execute("SELECT COUNT(*) AS n FROM organization_rab_items WHERE rab_id = %s", (rab_id,))
                            if int(cursor.fetchone()['n']) >= 300:
                                conn.rollback()
                                return response(400, {'error': 'Maksimal 300 baris per RAB'})
                            cursor.execute("""
                                INSERT INTO organization_rab_items
                                (rab_id, item_name, category, qty, unit, unit_price, subtotal, notes, last_edited_by)
                                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)
                            """, (rab_id, item_name, category, qty, unit, unit_price, subtotal, notes, db_user_id_str))
                            item_id = str(cursor.lastrowid)

                        version = rab_touch(cursor, rab_id)
                        cursor.execute(f"""
                            SELECT i.*, COALESCE(u.{name_col}, u.email) AS editor_name
                            FROM organization_rab_items i
                            LEFT JOIN users u ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = i.last_edited_by
                            WHERE i.id = %s
                        """, (item_id,))
                        saved = cursor.fetchone()
                        conn.commit()
                        return response(200, {'item': serialize_rab_item(saved), 'version': version})

                    # POST .../items/delete
                    if rab_action == 'items/delete' and method == 'POST':
                        if org['status'] != 'active':
                            return response(403, {'error': 'Grup belum aktif'})
                        item_id = str(body.get('item_id') or '').strip()
                        if not item_id:
                            return response(400, {'error': 'item_id wajib diisi'})
                        conn.begin()
                        cursor.execute("SELECT * FROM organization_rabs WHERE id = %s FOR UPDATE", (rab_id,))
                        locked_rab = cursor.fetchone()
                        if not rab_can_edit(cursor, locked_rab, my_org_role, db_user_id_str):
                            conn.rollback()
                            return response(403, {'error': 'Izin edit RAB belum diberikan Admin Grup'})
                        cursor.execute("DELETE FROM organization_rab_items WHERE id = %s AND rab_id = %s", (item_id, rab_id))
                        version = rab_touch(cursor, rab_id)
                        conn.commit()
                        return response(200, {'ok': True, 'version': version})

                    # POST .../status (finalisasi / buka kembali, Admin Grup)
                    if rab_action == 'status' and method == 'POST':
                        if my_org_role != 'group_admin':
                            return response(403, {'error': 'Hanya Admin Grup yang dapat memfinalisasi RAB'})
                        new_status = (body.get('status') or '').strip().lower()
                        if new_status not in ('finalized', 'draft'):
                            return response(400, {'error': 'Status tidak valid'})
                        if rab['status'] == new_status:
                            return response(200, {'ok': True, 'status': new_status})
                        cursor.execute(
                            "UPDATE organization_rabs SET status = %s, version = version + 1 WHERE id = %s",
                            (new_status, rab_id)
                        )
                        if new_status == 'finalized':
                            # Final = terkunci; izin anggota harus diminta ulang bila dibuka lagi.
                            cursor.execute("""
                                UPDATE organization_rab_edit_requests SET status = 'revoked', reviewed_by = %s
                                WHERE rab_id = %s AND status IN ('pending', 'approved')
                            """, (db_user_id_str, rab_id))
                            cursor.execute("DELETE FROM organization_rab_presence WHERE rab_id = %s", (rab_id,))
                        actor = user_display_name(cursor, db_user_id_str, name_col)
                        post_system_message(cursor, org_id,
                            f'{actor} memfinalisasi RAB "{rab["event_name"]}"' if new_status == 'finalized'
                            else f'{actor} membuka kembali RAB "{rab["event_name"]}" untuk diedit',
                            {'kind': 'rab_finalized' if new_status == 'finalized' else 'rab_reopened', 'rab_id': str(rab_id)})
                        conn.commit()
                        return response(200, {'ok': True, 'status': new_status})

            # ─── CS REPORT TICKETS ───
            if path == '/cs-tickets' or path.endswith('/cs-tickets'):
                if method == 'GET':
                    cursor.execute("""
                        SELECT * FROM cs_tickets
                        WHERE user_id = %s
                        ORDER BY created_at DESC
                    """, (db_user_id_str,))
                    tickets = attach_signed_urls(cursor.fetchall(), {'proof_s3_key': 'proof_url'})
                    return response(200, {'data': tickets})

                if method == 'POST':
                    category = (body.get('category') or 'Kendala Umum').strip()
                    subject = (body.get('subject') or '').strip()
                    description = (body.get('description') or '').strip()
                    proof_s3_key = (body.get('proof_s3_key') or '').strip() or None
                    if not subject or not description:
                        return response(400, {'error': 'Subjek dan deskripsi laporan wajib diisi'})

                    cursor.execute("""
                        INSERT INTO cs_tickets (user_id, category, subject, description, proof_s3_key, status)
                        VALUES (%s, %s, %s, %s, %s, 'open')
                    """, (db_user_id_str, category, subject, description, proof_s3_key))
                    ticket_id = cursor.lastrowid
                    cursor.execute("""
                        INSERT INTO cs_ticket_messages (ticket_id, sender_user_id, sender_role, message)
                        VALUES (%s, %s, 'user', %s)
                    """, (ticket_id, db_user_id_str, description))
                    conn.commit()
                    return response(201, {'ok': True, 'id': ticket_id})

            if '/cs-tickets/' in path:
                t_parts = path.split('/cs-tickets/')[-1].strip('/').split('/')
                ticket_id = t_parts[0]
                t_action = t_parts[1] if len(t_parts) > 1 else ''

                cursor.execute("SELECT * FROM cs_tickets WHERE id = %s", (ticket_id,))
                ticket = cursor.fetchone()
                if not ticket:
                    return response(404, {'error': 'Tiket CS tidak ditemukan'})
                if str(ticket['user_id']) != db_user_id_str and not is_admin:
                    return response(403, {'error': 'Akses ditolak'})

                if t_action == '' and method == 'GET':
                    attach_signed_urls([ticket], {'proof_s3_key': 'proof_url'})
                    cursor.execute(f"""
                        SELECT m.*, COALESCE(u.{name_col}, u.email) AS sender_name
                        FROM cs_ticket_messages m
                        LEFT JOIN users u ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = m.sender_user_id
                        WHERE m.ticket_id = %s
                        ORDER BY m.created_at ASC
                    """, (ticket_id,))
                    return response(200, {'ticket': ticket, 'messages': cursor.fetchall()})

                if t_action == 'reply' and method == 'POST':
                    msg = (body.get('message') or '').strip()
                    if not msg:
                        return response(400, {'error': 'Pesan balasan tidak boleh kosong'})
                    sender_role = 'admin' if is_admin else 'user'
                    cursor.execute("""
                        INSERT INTO cs_ticket_messages (ticket_id, sender_user_id, sender_role, message)
                        VALUES (%s, %s, %s, %s)
                    """, (ticket_id, db_user_id_str, sender_role, msg))
                    if is_admin and ticket['status'] == 'open':
                        cursor.execute("UPDATE cs_tickets SET status = 'in_progress' WHERE id = %s", (ticket_id,))
                    conn.commit()
                    return response(201, {'ok': True})

            # ─── SEARCH USERS, FRIENDS & UNFRIEND ───
            if path.endswith('/users/search') and method == 'GET':
                params = event.get('queryStringParameters') or {}
                q = (params.get('q') or params.get('query') or '').strip().lower()
                if len(q) < 1:
                    return response(200, {'data': []})

                like_q = f"%{q}%"
                cursor.execute(f"""
                    SELECT u.user_id, u.cognito_sub, u.email, u.{name_col} AS full_name, u.status
                    FROM users u
                    WHERE CAST(u.user_id AS CHAR) != %s
                      AND COALESCE(u.role, 'user') != 'admin'
                      AND COALESCE(u.status, 'pending') = 'active'
                      AND (LOWER(u.email) LIKE %s OR LOWER(COALESCE(u.{name_col}, '')) LIKE %s)
                    LIMIT 25
                """, (db_user_id_str, like_q, like_q))
                candidates = cursor.fetchall()

                for c in candidates:
                    cid = str(c['user_id'])
                    pair_a, pair_b = sorted([db_user_id_str, cid])
                    cursor.execute("SELECT id FROM friendships WHERE user_a = %s AND user_b = %s", (pair_a, pair_b))
                    if cursor.fetchone():
                        c['friendship_status'] = 'friend'
                        continue

                    cursor.execute("""
                        SELECT sender_user_id, receiver_user_id, status
                        FROM friend_requests
                        WHERE ((sender_user_id = %s AND receiver_user_id = %s)
                            OR (sender_user_id = %s AND receiver_user_id = %s))
                          AND status = 'pending'
                    """, (db_user_id_str, cid, cid, db_user_id_str))
                    req = cursor.fetchone()
                    if req:
                        c['friendship_status'] = 'pending_sent' if str(req['sender_user_id']) == db_user_id_str else 'pending_received'
                    else:
                        c['friendship_status'] = 'none'

                return response(200, {'data': candidates})

            if path.endswith('/friends') and method == 'GET':
                cursor.execute(f"""
                    SELECT u.user_id, u.cognito_sub, u.email, u.{name_col} AS full_name, f.created_at AS friends_since
                    FROM friendships f
                    JOIN users u
                      ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = (CASE WHEN f.user_a = %s THEN f.user_b ELSE f.user_a END)
                    WHERE f.user_a = %s OR f.user_b = %s
                    ORDER BY u.{name_col} ASC
                """, (db_user_id_str, db_user_id_str, db_user_id_str))
                return response(200, {'data': cursor.fetchall()})

            if '/friends/' in path and method == 'DELETE':
                raw_friend = path.rstrip('/').split('/friends/')[-1]
                friend_db_id = resolve_db_user_id(cursor, raw_friend)
                if not friend_db_id:
                    return response(404, {'error': 'Teman tidak ditemukan'})

                pair_a, pair_b = sorted([db_user_id_str, friend_db_id])
                cursor.execute("DELETE FROM friendships WHERE user_a = %s AND user_b = %s", (pair_a, pair_b))
                removed_count = cursor.rowcount
                cursor.execute("""
                    DELETE FROM friend_requests
                    WHERE (sender_user_id = %s AND receiver_user_id = %s)
                       OR (sender_user_id = %s AND receiver_user_id = %s)
                """, (db_user_id_str, friend_db_id, friend_db_id, db_user_id_str))
                conn.commit()
                if removed_count == 0:
                    return response(404, {'error': 'Relasi pertemanan tidak ditemukan'})
                return response(200, {'ok': True, 'message': 'Pertemanan berhasil dihapus', 'removed_user_id': friend_db_id})

            if path.endswith('/friends/requests') and method == 'GET':
                placeholders = ', '.join(['%s'] * len(my_id_candidates))
                cursor.execute(f"""
                    SELECT fr.id, fr.sender_user_id, fr.receiver_user_id, fr.status, fr.created_at,
                           u.user_id AS sender_db_user_id, u.cognito_sub AS sender_cognito_sub,
                           u.email AS sender_email, u.{name_col} AS sender_name, u.{name_col} AS full_name
                    FROM friend_requests fr
                    JOIN users u
                      ON ((CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = fr.sender_user_id
                       OR (u.cognito_sub COLLATE utf8mb4_unicode_ci) = fr.sender_user_id)
                    WHERE fr.receiver_user_id IN ({placeholders}) AND fr.status = 'pending'
                    ORDER BY fr.created_at DESC
                """, my_id_candidates)
                return response(200, {'data': cursor.fetchall()})

            if path.endswith('/friends/request') and method == 'POST':
                raw_target = body.get('receiver_user_id') or body.get('target_user_id') or body.get('user_id') or body.get('email')
                target_db_id = resolve_db_user_id(cursor, raw_target)
                if not target_db_id:
                    return response(404, {'error': 'User tujuan tidak ditemukan di database'})
                if target_db_id == db_user_id_str:
                    return response(400, {'error': 'Tidak bisa mengirim permintaan pertemanan ke diri sendiri'})

                pair_a, pair_b = sorted([db_user_id_str, target_db_id])
                cursor.execute("SELECT id FROM friendships WHERE user_a = %s AND user_b = %s", (pair_a, pair_b))
                if cursor.fetchone():
                    return response(200, {'message': 'Sudah berteman'})

                cursor.execute("""
                    INSERT INTO friend_requests (sender_user_id, receiver_user_id, status)
                    VALUES (%s, %s, 'pending')
                    ON DUPLICATE KEY UPDATE status = 'pending', updated_at = CURRENT_TIMESTAMP
                """, (db_user_id_str, target_db_id))
                conn.commit()
                return response(201, {'message': 'Permintaan pertemanan terkirim', 'sender_user_id': db_user_id_str, 'receiver_user_id': target_db_id})

            if path.endswith('/friends/respond') and method == 'POST':
                req_id = body.get('request_id') or body.get('id')
                raw_sender = body.get('sender_user_id') or body.get('user_id')
                resolved_sender_id = resolve_db_user_id(cursor, raw_sender)
                decision = (body.get('action') or body.get('status') or '').strip().lower()
                placeholders = ', '.join(['%s'] * len(my_id_candidates))

                if req_id:
                    cursor.execute(f"SELECT * FROM friend_requests WHERE id = %s AND receiver_user_id IN ({placeholders})", (req_id, *my_id_candidates))
                elif resolved_sender_id:
                    cursor.execute(f"SELECT * FROM friend_requests WHERE sender_user_id IN (%s, %s) AND receiver_user_id IN ({placeholders}) AND status = 'pending'", (resolved_sender_id, str(raw_sender).strip(), *my_id_candidates))
                else:
                    return response(400, {'error': 'request_id atau sender_user_id wajib diisi'})

                req_row = cursor.fetchone()
                if not req_row:
                    return response(404, {'error': 'Permintaan pertemanan tidak ditemukan'})

                canonical_sender = resolve_db_user_id(cursor, req_row['sender_user_id']) or str(req_row['sender_user_id'])
                canonical_receiver = resolve_db_user_id(cursor, req_row['receiver_user_id']) or db_user_id_str

                if decision in ('accept', 'accepted', 'terima'):
                    cursor.execute("UPDATE friend_requests SET status = 'accepted' WHERE id = %s", (req_row['id'],))
                    pair_a, pair_b = sorted([canonical_sender, canonical_receiver])
                    cursor.execute("INSERT IGNORE INTO friendships (user_a, user_b) VALUES (%s, %s)", (pair_a, pair_b))
                    conn.commit()
                    return response(200, {'message': 'Permintaan pertemanan diterima'})
                else:
                    cursor.execute("UPDATE friend_requests SET status = 'declined' WHERE id = %s", (req_row['id'],))
                    conn.commit()
                    return response(200, {'message': 'Permintaan pertemanan ditolak'})

            # ─── PERSISTENT CHAT ───
            if '/chats/' in path:
                raw_friend = path.rstrip('/').split('/chats/')[-1]
                friend_db_id = resolve_db_user_id(cursor, raw_friend)
                if not friend_db_id:
                    return response(404, {'error': 'Teman tidak ditemukan'})

                if method == 'GET':
                    params = event.get('queryStringParameters') or {}
                    raw_after = (params.get('after_id') or '').strip()
                    after_id = int(raw_after) if raw_after.isdigit() and int(raw_after) > 0 else 0

                    cursor.execute("""
                        UPDATE chat_messages SET is_read = 1
                        WHERE sender_user_id = %s AND receiver_user_id = %s AND is_read = 0
                    """, (friend_db_id, db_user_id_str))
                    conn.commit()

                    if after_id > 0:
                        cursor.execute("""
                            SELECT id, sender_user_id, receiver_user_id, message, message_type, metadata_json, is_read, created_at
                            FROM chat_messages
                            WHERE ((sender_user_id = %s AND receiver_user_id = %s) OR (sender_user_id = %s AND receiver_user_id = %s))
                              AND id > %s ORDER BY id ASC
                        """, (db_user_id_str, friend_db_id, friend_db_id, db_user_id_str, after_id))
                    else:
                        cursor.execute("""
                            SELECT id, sender_user_id, receiver_user_id, message, message_type, metadata_json, is_read, created_at
                            FROM chat_messages
                            WHERE (sender_user_id = %s AND receiver_user_id = %s) OR (sender_user_id = %s AND receiver_user_id = %s)
                            ORDER BY id ASC
                        """, (db_user_id_str, friend_db_id, friend_db_id, db_user_id_str))
                    return response(200, {'data': cursor.fetchall()})

                if method == 'POST':
                    msg = (body.get('message') or '').strip()
                    if not msg:
                        return response(400, {'error': 'Pesan tidak boleh kosong'})
                    msg_type = body.get('message_type') or 'text'
                    meta = json.dumps(body['metadata']) if body.get('metadata') else None
                    cursor.execute("""
                        INSERT INTO chat_messages (sender_user_id, receiver_user_id, message, message_type, metadata_json)
                        VALUES (%s, %s, %s, %s, %s)
                    """, (db_user_id_str, friend_db_id, msg, msg_type, meta))
                    new_id = cursor.lastrowid
                    conn.commit()
                    cursor.execute("SELECT * FROM chat_messages WHERE id = %s", (new_id,))
                    created_row = cursor.fetchone()
                    return response(201, {'ok': True, 'data': created_row, **created_row})

            # ─── SHARED SAVINGS ───
            if '/shared-savings' in path:
                if path.endswith('/shared-savings') and method == 'GET':
                    cursor.execute("""
                        SELECT ss.* FROM shared_savings ss
                        JOIN shared_saving_members m ON m.shared_saving_id = ss.id
                        WHERE m.user_id = %s ORDER BY ss.created_at DESC
                    """, (db_user_id_str,))
                    rows = cursor.fetchall()
                    for row in rows:
                        cursor.execute(f"""
                            SELECT m.user_id, COALESCE(u.{name_col}, u.email) AS full_name, m.contributed_amount
                            FROM shared_saving_members m
                            LEFT JOIN users u ON (CAST(u.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = m.user_id
                            WHERE m.shared_saving_id = %s
                        """, (row['id'],))
                        row['members'] = cursor.fetchall()
                    return response(200, {'data': rows})

                if path.endswith('/shared-savings') and method == 'POST':
                    title = (body.get('title') or '').strip()
                    target_amount = Decimal(str(body.get('target_amount') or 0))
                    target_date = body.get('target_date')
                    raw_friend = body.get('friend_user_id') or body.get('partner_user_id') or body.get('receiver_user_id')
                    friend_db_id = resolve_db_user_id(cursor, raw_friend)
                    if not title or target_amount <= 0 or not target_date or not friend_db_id:
                        return response(400, {'error': 'Data tabungan bersama tidak lengkap'})

                    cursor.execute("INSERT INTO shared_savings (title, target_amount, target_date, created_by) VALUES (%s, %s, %s, %s)", (title, target_amount, target_date, db_user_id_str))
                    saving_id = cursor.lastrowid
                    cursor.execute("INSERT INTO shared_saving_members (shared_saving_id, user_id) VALUES (%s, %s), (%s, %s)", (saving_id, db_user_id_str, saving_id, friend_db_id))
                    conn.commit()
                    return response(201, {'id': saving_id, 'ok': True})

                if path.endswith('/contribute') and method == 'POST':
                    saving_id = path.rstrip('/').split('/')[-2]
                    amount = Decimal(str(body.get('amount') or 0))
                    note = body.get('note')
                    if amount <= 0:
                        return response(400, {'error': 'Nominal harus > 0'})

                    cursor.execute("INSERT INTO shared_saving_contributions (shared_saving_id, user_id, amount, note) VALUES (%s, %s, %s, %s)", (saving_id, db_user_id_str, amount, note))
                    cursor.execute("UPDATE shared_saving_members SET contributed_amount = contributed_amount + %s WHERE shared_saving_id = %s AND user_id = %s", (amount, saving_id, db_user_id_str))
                    cursor.execute("UPDATE shared_savings SET current_amount = current_amount + %s WHERE id = %s", (amount, saving_id))
                    conn.commit()
                    return response(200, {'ok': True})

            # ─── PEER LOANS & DISPUTE REPORTING ───
            if '/loans' in path:
                if path.endswith('/loans') and method == 'GET':
                    cursor.execute(f"""
                        SELECT pl.*,
                               COALESCE(ul.{name_col}, ul.email) AS lender_name,
                               COALESCE(ub.{name_col}, ub.email) AS borrower_name
                        FROM peer_loans pl
                        LEFT JOIN users ul ON (CAST(ul.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = pl.lender_user_id
                        LEFT JOIN users ub ON (CAST(ub.user_id AS CHAR) COLLATE utf8mb4_unicode_ci) = pl.borrower_user_id
                        WHERE pl.lender_user_id = %s OR pl.borrower_user_id = %s
                        ORDER BY pl.created_at DESC
                    """, (db_user_id_str, db_user_id_str))
                    loans = attach_signed_urls(cursor.fetchall(), {'dispute_proof_s3_key': 'dispute_proof_url'})
                    return response(200, {'data': loans})

                if path.endswith('/loans') and method == 'POST':
                    raw_borrower = body.get('borrower_user_id') or body.get('friend_user_id')
                    borrower_db_id = resolve_db_user_id(cursor, raw_borrower)
                    amount = Decimal(str(body.get('amount') or 0))
                    note = (body.get('note') or '').strip()
                    agreed_days = int(body.get('agreed_days') or 7)
                    due_date = body.get('due_date') or (datetime.utcnow() + timedelta(days=agreed_days)).strftime('%Y-%m-%d')
                    referral_code = (body.get('referral_code') or f"LN-{uuid.uuid4().hex[:8].upper()}").strip()

                    if not borrower_db_id or amount <= 0:
                        return response(400, {'error': 'Data pinjaman teman tidak lengkap'})

                    cursor.execute("""
                        INSERT INTO peer_loans (lender_user_id, borrower_user_id, amount, note, agreed_days, due_date, referral_code)
                        VALUES (%s, %s, %s, %s, %s, %s, %s)
                    """, (db_user_id_str, borrower_db_id, amount, note, agreed_days, due_date, referral_code))
                    loan_id = cursor.lastrowid
                    conn.commit()
                    return response(201, {'id': loan_id, 'referral_code': referral_code, 'ok': True})

                if path.endswith('/pay') and method == 'POST':
                    loan_id = path.rstrip('/').split('/')[-2]
                    cursor.execute("""
                        UPDATE peer_loans SET status = 'paid', paid_at = CURRENT_TIMESTAMP
                        WHERE id = %s AND (lender_user_id = %s OR borrower_user_id = %s) AND status = 'not_yet_paid'
                    """, (loan_id, db_user_id_str, db_user_id_str))
                    conn.commit()
                    return response(200, {'ok': True, 'status': 'paid'})

                if path.endswith('/dispute') and method == 'POST':
                    loan_id = path.rstrip('/').split('/')[-2]
                    reason = (body.get('dispute_reason') or body.get('reason') or '').strip()
                    proof_key = (body.get('dispute_proof_s3_key') or body.get('proof_s3_key') or '').strip()
                    if not reason or not proof_key:
                        return response(400, {'error': 'Kronologi dan foto bukti transfer wajib disertakan'})

                    cursor.execute("""
                        UPDATE peer_loans
                        SET dispute_status = 'disputed',
                            dispute_reason = %s,
                            dispute_proof_s3_key = %s,
                            disputed_at = CURRENT_TIMESTAMP
                        WHERE id = %s AND borrower_user_id = %s AND status = 'not_yet_paid'
                    """, (reason, proof_key, loan_id, db_user_id_str))
                    if cursor.rowcount == 0:
                        return response(400, {'error': 'Hanya peminjam pada tagihan aktif yang dapat mengajukan laporan sengketa'})
                    conn.commit()
                    return response(200, {'ok': True, 'dispute_status': 'disputed'})

            # ─── WALLETS, TRANSACTIONS & ANTI-UNILATERAL CANCELLATION ───
            if path.endswith('/wallets') and method == 'GET':
                cursor.execute("SELECT * FROM wallets WHERE user_id = %s", (db_user_id,))
                return response(200, {'data': cursor.fetchall()})

            if path.endswith('/transactions'):
                if method == 'GET':
                    cursor.execute("""
                        SELECT t.*, c.category_name, c.icon, c.color, w.wallet_name
                        FROM transactions t
                        JOIN categories c ON t.category_id = c.category_id
                        JOIN wallets w ON t.wallet_id = w.wallet_id
                        WHERE t.user_id = %s
                        ORDER BY t.transaction_date DESC
                    """, (db_user_id,))
                    return response(200, {'data': cursor.fetchall()})

                elif method == 'POST':
                    wallet_id = body['wallet_id']
                    category_id = body['category_id']
                    tx_type = body['type']
                    amount = Decimal(str(body['amount']))
                    note = body.get('note', '')
                    tx_date = body['transaction_date']

                    cursor.execute("""
                        INSERT INTO transactions (user_id, wallet_id, category_id, type, amount, note, transaction_date, status)
                        VALUES (%s, %s, %s, %s, %s, %s, %s, 'approved')
                    """, (db_user_id, wallet_id, category_id, tx_type, amount, note, tx_date))

                    if tx_type == 'income':
                        cursor.execute("UPDATE wallets SET balance = balance + %s WHERE wallet_id = %s AND user_id = %s", (amount, wallet_id, db_user_id))
                    else:
                        cursor.execute("UPDATE wallets SET balance = balance - %s WHERE wallet_id = %s AND user_id = %s", (amount, wallet_id, db_user_id))

                    conn.commit()
                    return response(201, {'message': 'Transaksi berhasil dicatat'})

            if '/transactions/' in path:
                tx_parts = path.split('/transactions/')[-1].strip('/').split('/')
                tx_id = tx_parts[0]
                tx_action = tx_parts[1] if len(tx_parts) > 1 else ''

                if tx_action == '' and method == 'DELETE':
                    return response(403, {'error': 'Transaksi yang sudah disetujui tidak boleh dihapus sepihak. Gunakan fitur Ajukan Pembatalan ke Admin.'})

                if tx_action == 'cancel-request' and method == 'POST':
                    tx_source = (body.get('tx_source') or 'personal_tx').strip()
                    reason = (body.get('reason') or '').strip()
                    proof_s3_key = (body.get('proof_s3_key') or '').strip()
                    if not reason or not proof_s3_key:
                        return response(400, {'error': 'Alasan salah ketik/pembatalan dan bukti konkret wajib diisi'})

                    counterparty_id = None
                    consent_status = 'not_required'

                    if tx_source == 'peer_loan':
                        cursor.execute("SELECT * FROM peer_loans WHERE id = %s", (tx_id,))
                        loan = cursor.fetchone()
                        if not loan:
                            return response(404, {'error': 'Data pinjaman tidak ditemukan'})
                        if str(loan['lender_user_id']) == db_user_id_str:
                            counterparty_id = str(loan['borrower_user_id'])
                        elif str(loan['borrower_user_id']) == db_user_id_str:
                            counterparty_id = str(loan['lender_user_id'])
                        else:
                            return response(403, {'error': 'Akses ditolak'})
                        consent_status = 'pending'
                    else:
                        cursor.execute("SELECT * FROM transactions WHERE transaction_id = %s AND user_id = %s", (tx_id, db_user_id))
                        tx = cursor.fetchone()
                        if not tx:
                            return response(404, {'error': 'Transaksi tidak ditemukan'})
                        if tx.get('status') == 'cancelled':
                            return response(400, {'error': 'Transaksi sudah dibatalkan'})
                        cursor.execute("UPDATE transactions SET status = 'cancel_pending' WHERE transaction_id = %s", (tx_id,))

                    cursor.execute("""
                        INSERT INTO transaction_cancellations
                        (tx_source, reference_id, requester_user_id, counterparty_user_id, counterparty_consent, reason, proof_s3_key, admin_status)
                        VALUES (%s, %s, %s, %s, %s, %s, %s, 'pending')
                    """, (tx_source, tx_id, db_user_id_str, counterparty_id, consent_status, reason, proof_s3_key))
                    cancel_id = cursor.lastrowid
                    conn.commit()
                    return response(201, {'ok': True, 'id': cancel_id, 'counterparty_consent': consent_status})

                if tx_action == 'cancel-consent' and method == 'POST':
                    cancel_id = body.get('cancellation_id') or tx_id
                    decision = (body.get('action') or 'approve').strip().lower()
                    new_consent = 'approved' if decision in ('approve', 'accept') else 'rejected'

                    cursor.execute("""
                        UPDATE transaction_cancellations
                        SET counterparty_consent = %s
                        WHERE id = %s AND counterparty_user_id = %s AND counterparty_consent = 'pending'
                    """, (new_consent, cancel_id, db_user_id_str))
                    if cursor.rowcount == 0:
                        return response(400, {'error': 'Permintaan persetujuan tidak ditemukan atau sudah diproses'})
                    conn.commit()
                    return response(200, {'ok': True, 'counterparty_consent': new_consent})

            return response(404, {'error': f'Route {method} {path} tidak ditemukan'})

    except Exception as e:
        if conn:
            try:
                conn.rollback()
            except Exception:
                pass
        return response(500, {'error': str(e), 'trace': traceback.format_exc()})
    finally:
        if conn:
            conn.close()