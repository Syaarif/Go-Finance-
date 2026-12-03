const mysql = require('mysql2/promise');
const crypto = require('crypto');

let pool;
function getPool() {
  if (!pool) {
    pool = mysql.createPool({
      host: process.env.RDS_HOST,
      port: Number(process.env.RDS_PORT || 3306),
      user: process.env.RDS_USER,
      password: process.env.RDS_PASSWORD,
      database: process.env.RDS_DATABASE,
      waitForConnections: true,
      connectionLimit: 5,
    });
  }
  return pool;
}

function json(statusCode, body) {
  return {
    statusCode,
    headers: {
      'Content-Type': 'application/json',
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Headers': 'Content-Type,Authorization',
      'Access-Control-Allow-Methods': 'GET,POST,OPTIONS',
    },
    body: JSON.stringify(body),
  };
}

function getUserSub(event) {
  const claims =
    event.requestContext?.authorizer?.jwt?.claims ||
    event.requestContext?.authorizer?.claims ||
    {};
  return claims.sub || claims['cognito:username'] || null;
}

function generateReferralCode() {
  const rand = crypto.randomBytes(3).toString('hex').toUpperCase();
  return `GF-LN-${rand}`;
}

let userCols;
async function getUserColumns(db) {
  if (!userCols) {
    const [cols] = await db.query('SHOW COLUMNS FROM users');
    const names = new Set(cols.map((c) => c.Field));
    const idCol = names.has('cognito_sub')
      ? 'cognito_sub'
      : names.has('user_id')
      ? 'user_id'
      : 'id';
    const nameCol = names.has('full_name')
      ? 'full_name'
      : names.has('name')
      ? 'name'
      : 'email';
    userCols = { idCol, nameCol };
  }
  return userCols;
}

exports.handler = async (event) => {
  const method = event.requestContext?.http?.method || event.httpMethod || 'GET';
  if (method === 'OPTIONS') return json(200, { ok: true });

  const userId = getUserSub(event);
  if (!userId) return json(401, { error: 'Unauthorized' });

  const path = event.rawPath || event.path || '/';
  const body = event.body ? JSON.parse(event.body) : {};
  const db = getPool();

  try {
    const { idCol, nameCol } = await getUserColumns(db);

    // 1. Cari user berdasarkan nama atau email
    if (method === 'GET' && path.endsWith('/users/search')) {
      const q = (event.queryStringParameters?.q || '').trim();
      if (!q) return json(200, { data: [] });
      const like = `%${q}%`;
      const [rows] = await db.query(
        `SELECT CAST(${idCol} AS CHAR) AS id, COALESCE(${nameCol}, email) AS name, email
         FROM users
         WHERE CAST(${idCol} AS CHAR) <> ?
           AND (${nameCol} LIKE ? OR email LIKE ?)
         LIMIT 25`,
        [userId, like, like]
      );
      return json(200, { data: rows });
    }

    // 2. Daftar teman yang sudah diterima
    if (method === 'GET' && path.endsWith('/friends')) {
      const [rows] = await db.query(
        `SELECT CAST(u.${idCol} AS CHAR) AS id, COALESCE(u.${nameCol}, u.email) AS name, u.email,
                (SELECT COUNT(*) FROM chat_messages m
                 WHERE m.sender_user_id = CAST(u.${idCol} AS CHAR)
                   AND m.receiver_user_id = ? AND m.is_read = 0) AS unread_count
         FROM friendships f
         JOIN users u
           ON CAST(u.${idCol} AS CHAR) = IF(f.user_a = ?, f.user_b, f.user_a)
         WHERE f.user_a = ? OR f.user_b = ?
         ORDER BY name ASC`,
        [userId, userId, userId, userId]
      );
      return json(200, { data: rows });
    }

    // 3. Daftar permintaan pertemanan (masuk & keluar)
    if (method === 'GET' && path.endsWith('/friends/requests')) {
      const [rows] = await db.query(
        `SELECT fr.id, fr.sender_user_id, fr.receiver_user_id, fr.status, fr.created_at,
                COALESCE(su.${nameCol}, su.email) AS sender_name, su.email AS sender_email,
                COALESCE(ru.${nameCol}, ru.email) AS receiver_name, ru.email AS receiver_email
         FROM friend_requests fr
         LEFT JOIN users su ON CAST(su.${idCol} AS CHAR) = fr.sender_user_id
         LEFT JOIN users ru ON CAST(ru.${idCol} AS CHAR) = fr.receiver_user_id
         WHERE (fr.receiver_user_id = ? OR fr.sender_user_id = ?)
           AND fr.status = 'pending'
         ORDER BY fr.created_at DESC`,
        [userId, userId]
      );
      return json(200, { data: rows });
    }

    // 4. Kirim permintaan pertemanan
    if (method === 'POST' && path.endsWith('/friends/request')) {
      const targetUserId = body.target_user_id;
      if (!targetUserId || targetUserId === userId) {
        return json(400, { error: 'target_user_id tidak valid' });
      }
      await db.query(
        `INSERT INTO friend_requests (sender_user_id, receiver_user_id, status)
         VALUES (?, ?, 'pending')
         ON DUPLICATE KEY UPDATE status = 'pending', updated_at = CURRENT_TIMESTAMP`,
        [userId, targetUserId]
      );
      return json(201, { ok: true });
    }

    // 5. Terima / tolak permintaan pertemanan
    if (method === 'POST' && path.endsWith('/friends/respond')) {
      const { request_id, accept } = body;
      const [reqRows] = await db.query(
        `SELECT * FROM friend_requests WHERE id = ? AND receiver_user_id = ?`,
        [request_id, userId]
      );
      if (!reqRows.length) return json(404, { error: 'Permintaan tidak ditemukan' });

      const reqRow = reqRows[0];
      const newStatus = accept ? 'accepted' : 'declined';
      await db.query(`UPDATE friend_requests SET status = ? WHERE id = ?`, [
        newStatus,
        request_id,
      ]);

      if (accept) {
        const [userA, userB] = [reqRow.sender_user_id, reqRow.receiver_user_id].sort();
        await db.query(
          `INSERT IGNORE INTO friendships (user_a, user_b) VALUES (?, ?)`,
          [userA, userB]
        );
      }
      return json(200, { ok: true, status: newStatus });
    }

    // 6. Ambil & kirim pesan chat persisten
    const chatMatch = path.match(/\/chats\/([^/]+)$/);
    if (chatMatch) {
      const friendId = decodeURIComponent(chatMatch[1]);
      if (method === 'GET') {
        await db.query(
          `UPDATE chat_messages SET is_read = 1
           WHERE sender_user_id = ? AND receiver_user_id = ? AND is_read = 0`,
          [friendId, userId]
        );
        const [rows] = await db.query(
          `SELECT id, sender_user_id, receiver_user_id, message, message_type,
                  metadata_json, is_read, created_at
           FROM chat_messages
           WHERE (sender_user_id = ? AND receiver_user_id = ?)
              OR (sender_user_id = ? AND receiver_user_id = ?)
           ORDER BY created_at ASC`,
          [userId, friendId, friendId, userId]
        );
        return json(200, { data: rows });
      }
      if (method === 'POST') {
        const msg = (body.message || '').trim();
        if (!msg) return json(400, { error: 'Pesan kosong' });
        const msgType = body.message_type || 'text';
        const meta = body.metadata ? JSON.stringify(body.metadata) : null;
        const [res] = await db.query(
          `INSERT INTO chat_messages
           (sender_user_id, receiver_user_id, message, message_type, metadata_json)
           VALUES (?, ?, ?, ?, ?)`,
          [userId, friendId, msg, msgType, meta]
        );
        return json(201, { id: res.insertId, ok: true });
      }
    }

    // 7. Tabungan Bersama (Shared Savings)
    if (method === 'GET' && path.endsWith('/shared-savings')) {
      const [rows] = await db.query(
        `SELECT ss.* FROM shared_savings ss
         JOIN shared_saving_members m ON m.shared_saving_id = ss.id
         WHERE m.user_id = ?
         ORDER BY ss.created_at DESC`,
        [userId]
      );
      for (const row of rows) {
        const [members] = await db.query(
          `SELECT m.user_id, u.full_name AS name, m.contributed_amount
           FROM shared_saving_members m
           LEFT JOIN users u ON u.cognito_sub = m.user_id
           WHERE m.shared_saving_id = ?`,
          [row.id]
        );
        row.members = members;
      }
      return json(200, { data: rows });
    }

    if (method === 'POST' && path.endsWith('/shared-savings')) {
      const { title, target_amount, target_date, friend_user_id } = body;
      const [res] = await db.query(
        `INSERT INTO shared_savings (title, target_amount, target_date, created_by)
         VALUES (?, ?, ?, ?)`,
        [title, target_amount, target_date, userId]
      );
      const savingId = res.insertId;
      await db.query(
        `INSERT INTO shared_saving_members (shared_saving_id, user_id) VALUES (?, ?), (?, ?)`,
        [savingId, userId, savingId, friend_user_id]
      );
      return json(201, { id: savingId, ok: true });
    }

    const contribMatch = path.match(/\/shared-savings\/(\d+)\/contribute$/);
    if (method === 'POST' && contribMatch) {
      const savingId = Number(contribMatch[1]);
      const amount = Number(body.amount || 0);
      if (amount <= 0) return json(400, { error: 'Nominal harus > 0' });

      await db.query(
        `INSERT INTO shared_saving_contributions (shared_saving_id, user_id, amount, note)
         VALUES (?, ?, ?, ?)`,
        [savingId, userId, amount, body.note || null]
      );
      await db.query(
        `UPDATE shared_saving_members
         SET contributed_amount = contributed_amount + ?
         WHERE shared_saving_id = ? AND user_id = ?`,
        [amount, savingId, userId]
      );
      await db.query(
        `UPDATE shared_savings
         SET current_amount = current_amount + ?
         WHERE id = ?`,
        [amount, savingId]
      );
      return json(200, { ok: true });
    }

    // 8. Pinjaman Teman (Peer Loans) & Verifikasi Kode Referral
    if (method === 'GET' && path.endsWith('/loans')) {
      const [rows] = await db.query(
        `SELECT l.*,
                lu.full_name AS lender_name,
                bu.full_name AS borrower_name
         FROM peer_loans l
         LEFT JOIN users lu ON lu.cognito_sub = l.lender_user_id
         LEFT JOIN users bu ON bu.cognito_sub = l.borrower_user_id
         WHERE l.lender_user_id = ? OR l.borrower_user_id = ?
         ORDER BY l.status ASC, l.due_date ASC`,
        [userId, userId]
      );
      return json(200, { data: rows });
    }

    if (method === 'POST' && path.endsWith('/loans')) {
      const { borrower_user_id, amount, note, agreed_days } = body;
      const days = Math.max(1, Number(agreed_days || 7));
      const referralCode = generateReferralCode();
      const [res] = await db.query(
        `INSERT INTO peer_loans
         (lender_user_id, borrower_user_id, amount, note, agreed_days, due_date, referral_code)
         VALUES (?, ?, ?, ?, ?, DATE_ADD(CURDATE(), INTERVAL ? DAY), ?)`,
        [userId, borrower_user_id, amount, note || '', days, days, referralCode]
      );
      return json(201, { id: res.insertId, referral_code: referralCode, ok: true });
    }

    const payLoanMatch = path.match(/\/loans\/(\d+)\/pay$/);
    if (method === 'POST' && payLoanMatch) {
      const loanId = Number(payLoanMatch[1]);
      const scannedCode = (body.referral_code || '').trim().toUpperCase();
      const [rows] = await db.query(`SELECT * FROM peer_loans WHERE id = ?`, [
        loanId,
      ]);
      if (!rows.length) return json(404, { error: 'Tagihan pinjaman tidak ditemukan' });

      const loan = rows[0];
      if (loan.status === 'paid') {
        return json(400, { error: 'Pinjaman sudah lunas' });
      }
      if (loan.referral_code.toUpperCase() !== scannedCode) {
        return json(400, { error: 'Kode referral tidak cocok' });
      }

      await db.query(
        `UPDATE peer_loans SET status = 'paid', paid_at = CURRENT_TIMESTAMP WHERE id = ?`,
        [loanId]
      );
      return json(200, { ok: true, status: 'paid' });
    }

    return json(404, { error: `Route tidak ditemukan: ${method} ${path}` });
  } catch (err) {
    console.error(err);
    return json(500, { error: err.message });
  }
};
