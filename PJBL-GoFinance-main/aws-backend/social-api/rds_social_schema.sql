-- ============================================================================
-- Go Finance Social, Chat, Shared Savings & Peer Loan Schema (MySQL 8 / RDS)
-- Jalankan script ini pada database RDS MySQL yang sudah ada.
-- ============================================================================

-- 1. Permintaan Pertemanan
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

-- 2. Daftar Pertemanan (Accepted)
-- Disimpan terurut user_a < user_b agar tidak ada duplikat.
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

-- 3. Pesan Chat Persisten antar Teman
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

-- 4. Tabungan Bersama (Shared Saving Journey)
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

-- 5. Pinjaman Teman / Peer Loans dengan Kode Referral Unik
CREATE TABLE IF NOT EXISTS peer_loans (
  id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  lender_user_id VARCHAR(128) NOT NULL,
  borrower_user_id VARCHAR(128) NOT NULL,
  amount DECIMAL(15, 2) NOT NULL,
  note VARCHAR(255) NULL,
  agreed_days INT NOT NULL,
  due_date DATE NOT NULL,
  referral_code VARCHAR(32) NOT NULL,
  status ENUM('not_yet_paid', 'paid') NOT NULL DEFAULT 'not_yet_paid',
  paid_at TIMESTAMP NULL,
  created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (id),
  UNIQUE KEY uq_peer_loan_referral (referral_code),
  INDEX idx_peer_loan_lender (lender_user_id, status),
  INDEX idx_peer_loan_borrower (borrower_user_id, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
