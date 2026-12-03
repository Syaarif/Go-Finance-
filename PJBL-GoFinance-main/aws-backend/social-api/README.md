# Go Finance Social, Chat, Shared Savings & Peer Loans AWS Backend

Folder ini berisi skema database RDS MySQL (`rds_social_schema.sql`) dan handler AWS Lambda (`index.js`) untuk fitur:
- Pencarian user & Friend Request (`friend_requests`, `friendships`)
- Chat persisten antar teman (`chat_messages`)
- Tabungan Bersama (`shared_savings`, `shared_saving_members`, `shared_saving_contributions`)
- Pinjaman Teman dengan verifikasi kode referral unik (`peer_loans`)

## Langkah Setup di AWS
1. **RDS MySQL**: Jalankan `rds_social_schema.sql` pada database RDS yang sama dengan tabel `users`, `wallets`, dan `transactions`.
2. **AWS Lambda**:
   - Deploy `index.js` + `node_modules` (`npm install --production`) ke Lambda baru di region `us-east-1` pada **VPC & Security Group yang sama** dengan Lambda utama agar bisa mengakses RDS.
   - Set Environment Variables: `RDS_HOST`, `RDS_PORT`, `RDS_USER`, `RDS_PASSWORD`, `RDS_DATABASE`.
3. **API Gateway (`f60yfb7vcj`)**:
   - Tambahkan route dengan Cognito JWT Authorizer yang sama:
     - `GET /users/search`
     - `GET /friends`, `GET /friends/requests`, `POST /friends/request`, `POST /friends/respond`
     - `GET /chats/{friendId}`, `POST /chats/{friendId}`
     - `GET /shared-savings`, `POST /shared-savings`, `POST /shared-savings/{id}/contribute`
     - `GET /loans`, `POST /loans`, `POST /loans/{id}/pay`
