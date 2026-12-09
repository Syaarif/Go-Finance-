import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_finance/core/services/aws_api_service.dart';
import 'package:go_finance/core/theme/app_colors.dart';
import 'package:go_finance/core/utils/date_locale_init.dart';
import 'package:go_finance/core/widgets/gf_components.dart';
import 'package:go_finance/features/bills/models/peer_loan.dart';
import 'package:go_finance/features/governance/models/governance_models.dart';
import 'package:go_finance/features/governance/providers/governance_provider.dart';
import 'package:go_finance/features/organization/models/organization_models.dart';
import 'package:go_finance/features/admin/pages/admin_dashboard_page.dart';
import 'package:go_finance/features/governance/pages/create_cs_ticket_page.dart';
import 'package:go_finance/features/governance/pages/cs_report_list_page.dart';
import 'package:go_finance/features/governance/pages/cs_ticket_detail_page.dart';
import 'package:go_finance/features/governance/pages/transaction_cancel_page.dart';
import 'package:go_finance/features/organization/pages/create_organization_page.dart';
import 'package:go_finance/features/organization/pages/expense_detail_page.dart';
import 'package:go_finance/features/organization/pages/organization_detail_page.dart';
import 'package:go_finance/features/organization/pages/organization_list_page.dart';
import 'package:go_finance/features/organization/pages/organization_pending_page.dart';
import 'package:go_finance/features/organization/pages/rab_editor_page.dart';
import 'package:go_finance/features/organization/pages/request_expense_page.dart';
import 'package:go_finance/features/organization/pages/treasury_history_page.dart';
import 'package:go_finance/features/organization/providers/organization_provider.dart';
import 'package:go_finance/features/transactions/models/transaction_model.dart';
import 'package:go_finance/features/transactions/pages/transactions_page.dart';
import 'package:go_finance/features/transactions/providers/transaction_provider.dart';
import 'package:go_finance/l10n/generated/app_localizations.dart';

/// API palsu: mencatat setiap panggilan dan mengembalikan data statis.
class FakeApi extends AwsApiService {
  FakeApi() : super.forTesting();

  final List<String> calls = [];
  String myRole = 'group_admin';
  bool canEditNow = false;
  bool hasPendingEditRequest = false;
  double balance = 5250000;
  Completer<void>? depositGate;
  Map<String, dynamic> overview = const {};

  @override
  Future<List<dynamic>> getOrganizations() async {
    calls.add('getOrganizations');
    return [
      {
        'id': 1,
        'name': 'OSIS SMKN 8',
        'status': 'active',
        'my_role': myRole,
        'member_count': 32,
        'treasury_balance': balance,
      },
      {
        'id': 2,
        'name': 'Panitia Class Meeting',
        'status': 'pending_admin_approval',
        'my_role': 'member',
        'member_count': 12,
      },
    ];
  }

  @override
  Future<JsonMap> getOrganizationDetail(String orgId) async {
    calls.add('getOrganizationDetail:$orgId');
    return {
      'organization': {
        'id': orgId,
        'name': 'OSIS SMKN 8',
        'status': 'active',
        'my_role': myRole,
        'treasury_balance': balance,
      },
      'members': [
        {'user_id': 'u1', 'full_name': 'Leon Nayottama', 'role': 'group_admin'},
        {'user_id': 'u2', 'full_name': 'Rizky Ramadhan', 'role': 'member'},
      ],
      'treasury_logs': [
        {'id': 1, 'type': 'deposit', 'amount': 6800000, 'note': 'Iuran'},
        {'id': 2, 'type': 'expense', 'amount': '1550000', 'note': 'Banner'},
      ],
    };
  }

  @override
  Future<List<dynamic>> getOrganizationExpenses(String orgId) async {
    calls.add('getOrganizationExpenses:$orgId');
    return [
      {
        'id': 10,
        'requester_name': 'Rizky Ramadhan',
        'amount': 300000,
        'category': 'Equipment',
        'description': 'Cetak Banner Utama',
        'status': 'pending',
      },
    ];
  }

  @override
  Future<List<dynamic>> getRabs(String orgId) async {
    calls.add('getRabs:$orgId');
    return [];
  }

  @override
  Future<JsonMap> depositTreasury({
    required String orgId,
    required double amount,
    String note = '',
  }) async {
    calls.add('deposit:$orgId:$amount');
    if (depositGate != null) await depositGate!.future;
    balance += amount;
    return {'ok': true};
  }

  @override
  Future<JsonMap> respondOrganizationExpense({
    required String orgId,
    required String expenseId,
    required String action,
    String reviewNote = '',
  }) async {
    calls.add('respondExpense:$expenseId:$action');
    return {};
  }

  @override
  Future<JsonMap> getRabDetail({
    required String orgId,
    required String rabId,
  }) async {
    calls.add('getRabDetail:$rabId');
    return {
      'rab': {'id': rabId, 'event_name': 'Class Meeting 2027'},
      'items': [
        {'item_name': 'Banner', 'qty': 2, 'unit_price': 150000},
      ],
      'my_role': myRole,
      'can_edit_now': canEditNow,
      'has_pending_edit_request': hasPendingEditRequest,
      'pending_edit_requests': [],
    };
  }

  @override
  Future<JsonMap> saveRabItems({
    required String orgId,
    required String rabId,
    required String status,
    required List<Map<String, dynamic>> items,
  }) async {
    calls.add('saveRab:$rabId:$status:${items.length}');
    return {};
  }

  @override
  Future<JsonMap> requestRabEdit({
    required String orgId,
    required String rabId,
    required String reason,
  }) async {
    calls.add('requestRabEdit:$rabId');
    hasPendingEditRequest = true;
    return {};
  }

  @override
  Future<JsonMap> respondRabEdit({
    required String orgId,
    required String rabId,
    required int requestId,
    required String action,
  }) async {
    calls.add('respondRabEdit:$requestId:$action');
    return {};
  }

  @override
  Future<JsonMap> addOrganizationMember({
    required String orgId,
    required String userId,
  }) async {
    calls.add('addMember:$userId');
    return {};
  }

  // ── Governance ──

  @override
  Future<JsonMap> disputePeerLoan({
    required String loanId,
    required String disputeReason,
    required String disputeProofS3Key,
  }) async {
    calls.add('dispute:$loanId:$disputeProofS3Key');
    return {};
  }

  @override
  Future<JsonMap> requestTransactionCancellation({
    required String txId,
    required String txSource,
    required String reason,
    required String proofS3Key,
  }) async {
    calls.add('cancelRequest:$txSource:$txId');
    return {'cancellation_id': 309};
  }

  @override
  Future<JsonMap> consentTransactionCancellation({
    required String txId,
    required int cancellationId,
    required String action,
  }) async {
    calls.add('consent:$cancellationId:$action');
    return {};
  }

  @override
  Future<JsonMap> getGovernanceOverview() async {
    calls.add('overview');
    return Map<String, dynamic>.from(overview);
  }

  @override
  Future<JsonMap> adminReviewOrganization({
    required String orgId,
    required String action,
    String reason = '',
  }) async {
    calls.add('adminOrg:$orgId:$action');
    return {};
  }

  @override
  Future<JsonMap> adminForceCompleteLoan(String loanId) async {
    calls.add('forceComplete:$loanId');
    return {};
  }

  @override
  Future<JsonMap> adminConfirmCancellation({
    required String cancelId,
    required String action,
    String adminNote = '',
  }) async {
    calls.add('confirmCancel:$cancelId:$action');
    return {};
  }

  @override
  Future<JsonMap> adminResolveCsTicket(String ticketId) async {
    calls.add('resolve:$ticketId');
    return {};
  }

  @override
  Future<JsonMap> getCsTicketDetail(String ticketId) async {
    calls.add('ticketDetail:$ticketId');
    return {
      'ticket': {'id': ticketId, 'subject': 'Bukti transfer', 'status': 'resolved'},
      'messages': [],
    };
  }

  @override
  Future<JsonMap> createCsTicket({
    required String category,
    required String subject,
    required String description,
    String? proofS3Key,
  }) async {
    calls.add('createTicket:$category');
    return {'id': 2041};
  }

  @override
  Future<List<dynamic>> getCsTickets() async {
    calls.add('getCsTickets');
    return [
      {'id': 2041, 'subject': 'Bukti transfer belum dikonfirmasi', 'status': 'in_progress'},
    ];
  }
}

OrgExpense _expense(ExpenseStatus status) => OrgExpense(
      id: '10',
      requesterName: 'Rizky',
      amount: 300000,
      status: status,
    );

void main() {
  setUpAll(() async {
    await initializeIndonesianDateFormatting();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  // ─────────────────────────── Parsing model ───────────────────────────

  group('Parsing model organisasi', () {
    test('OrganizationModel membaca snake_case & angka berupa string', () {
      final o = OrganizationModel.fromJson({
        'id': 7,
        'name': 'OSIS SMKN 8',
        'org_type': 'School Organization',
        'status': 'active',
        'my_role': 'group_admin',
        'member_count': '32',
        'treasury_balance': '5250000.00',
        'proof_url': 'https://s3/orgs/a.jpg?sig=1',
        'created_at': '2026-12-08T14:20:00Z',
      });
      expect(o.id, '7');
      expect(o.isActive, isTrue);
      expect(o.isGroupAdmin, isTrue);
      expect(o.memberCount, 32);
      expect(o.treasuryBalance, 5250000);
      expect(o.proofUrl, contains('s3'));
      expect(o.initials, 'OS');
    });

    test('OrganizationModel membaca camelCase & status pending', () {
      final o = OrganizationModel.fromJson({
        'orgId': 'abc',
        'orgName': 'Panitia Class Meeting',
        'orgType': 'Student Committee',
        'orgStatus': 'pending_admin_approval',
        'myRole': 'member',
        'memberCount': 12,
        'treasuryBalance': 0,
      });
      expect(o.id, 'abc');
      expect(o.isPending, isTrue);
      expect(o.isGroupAdmin, isFalse);
      expect(o.statusLabel, 'PENDING_ADMIN_APPROVAL');
      expect(o.initials, 'PC');
    });

    test('OrganizationDetail menghitung total masuk/keluar dari treasury_logs',
        () {
      final d = OrganizationDetail.fromJson({
        'organization': {'id': 1, 'name': 'OSIS', 'my_role': 'admin'},
        'members': [
          {'user_id': 'u1', 'full_name': 'Leon', 'role': 'group_admin'},
          {'userId': 'u2', 'name': 'Rizky', 'role': 'member'},
        ],
        'treasury_logs': [
          {'type': 'deposit', 'amount': 1200000},
          {'type': 'expense', 'amount': 450000},
          {'type': 'undo_refund', 'amount': 50000},
        ],
      });
      expect(d.organization.myRole, OrgRoles.groupAdmin);
      expect(d.organization.memberCount, 2);
      expect(d.members.first.isGroupAdmin, isTrue);
      expect(d.members.last.userId, 'u2');
      expect(d.totalIn, 1250000);
      expect(d.totalOut, 450000);
      expect(d.treasuryLogs[2].type, TreasuryLogType.undoRefund);
      expect(d.treasuryLogs[2].isInflow, isTrue);
    });

    test('OrgExpense memetakan seluruh status & nama file bukti', () {
      final e = OrgExpense.fromJson({
        'id': 3,
        'requester_name': 'Nadia Safitri',
        'amount': '185000',
        'category': 'Food & Bev',
        'description': 'Konsumsi Rapat',
        'proof_url': 'https://bucket.s3.amazonaws.com/expenses/struk_bakery.jpg?X-Amz=1',
        'status': 'undo_pending',
        'undo_reason': 'Batal beli',
      });
      expect(e.amount, 185000);
      expect(e.status, ExpenseStatus.undoPending);
      expect(e.statusLabel, 'Menunggu Undo');
      expect(e.proofFileName, 'struk_bakery.jpg');
      expect(parseExpenseStatus('approved'), ExpenseStatus.approved);
      expect(parseExpenseStatus('rejected'), ExpenseStatus.rejected);
      expect(parseExpenseStatus('undone'), ExpenseStatus.undone);
      expect(parseExpenseStatus('apapun'), ExpenseStatus.pending);

      final camel = OrgExpense.fromJson({
        'expenseId': 'x1',
        'requesterName': 'Ayu',
        'amount': 1,
        'proofUrl': 'u',
        'reviewNote': 'ok',
      });
      expect(camel.id, 'x1');
      expect(camel.reviewNote, 'ok');
    });

    test('RabDetail, RabItem & RabEditRequest (snake & camel)', () {
      final d = RabDetail.fromJson({
        'rab': {
          'id': 5,
          'event_name': 'Class Meeting 2027',
          'event_date': '2027-01-10',
          'status': 'finalized',
        },
        'items': [
          {'item_name': 'Banner', 'qty': 2, 'unit_price': 150000},
          {'itemName': 'Konsumsi', 'quantity': '30', 'unitPrice': '15000'},
        ],
        'my_role': 'member',
        'can_edit_now': 1,
        'has_pending_edit_request': false,
        'pending_edit_requests': [
          {'request_id': '9', 'requester_name': 'Rizky', 'reason': 'Revisi'},
        ],
      });
      expect(d.rab.isFinalized, isTrue);
      expect(d.rab.eventDate, DateTime(2027, 1, 10));
      expect(d.items, hasLength(2));
      expect(d.items[1].qty, 30);
      expect(d.total, 300000 + 450000);
      expect(d.canEditNow, isTrue);
      expect(d.isGroupAdmin, isFalse);
      expect(d.pendingEditRequests.single.id, 9);

      final json = const RabItem(itemName: 'Dekorasi', qty: 1, unitPrice: 200000)
          .toJson();
      expect(json['item_name'], 'Dekorasi');
      expect(json['qty'], 1);
      expect(json['unit_price'], 200000);
    });
  });

  group('Parsing model governance', () {
    test('CsTicket, CsMessage & CsTicketDetail', () {
      final d = CsTicketDetail.fromJson({
        'ticket': {
          'id': 2041,
          'category': 'Tagihan & Utang',
          'subject': 'Bukti transfer belum dikonfirmasi',
          'status': 'in_progress',
          'proof_url': 'https://s3/cs/a.png',
        },
        'messages': [
          {'id': 1, 'sender_role': 'admin', 'message': 'Sedang diverifikasi'},
          {'id': 2, 'isAdmin': false, 'message': 'Terima kasih'},
        ],
      });
      expect(d.ticket.code, '#SUP-2041');
      expect(d.ticket.status, CsTicketStatus.inProgress);
      expect(d.ticket.statusCode, 'IN_PROGRESS');
      expect(d.messages.first.isAdmin, isTrue);
      expect(d.messages.last.isAdmin, isFalse);
      expect(parseCsTicketStatus('resolved'), CsTicketStatus.resolved);
    });

    test('TransactionCancellation menghitung status persetujuan ganda', () {
      final pending = TransactionCancellation.fromJson({
        'id': 309,
        'tx_id': 90214,
        'tx_source': 'peer_loan',
        'amount': '420000',
        'party_a_consent': 'agreed',
        'party_b_consent': 'pending',
        'status': 'pending_consent',
      });
      expect(pending.code, '#CXL-309');
      expect(pending.isPeerLoan, isTrue);
      expect(pending.isDualAgreed, isFalse);
      expect(pending.isFinal, isFalse);

      final agreed = TransactionCancellation.fromJson({
        'cancellationId': 310,
        'txId': 'a',
        'txSource': 'peer_loan',
        'partyAConsent': true,
        'partyBConsent': 'approved',
        'status': 'dual_agreed',
      });
      expect(agreed.isDualAgreed, isTrue);

      final personal = TransactionCancellation.fromJson(
          {'id': 1, 'tx_id': 5, 'tx_source': 'personal_tx'});
      expect(personal.isDualAgreed, isTrue,
          reason: 'transaksi pribadi tidak butuh Party B');
    });

    test('GovernanceOverview membaca 4 antrean dan menghitung yang terbuka', () {
      final o = GovernanceOverview.fromJson({
        'organizations': [
          {'id': 1, 'name': 'A', 'status': 'pending_admin_approval'},
          {'id': 2, 'name': 'B', 'status': 'active'},
        ],
        'loan_disputes': [
          {
            'id': 109,
            'lender_name': 'Alya',
            'borrower_name': 'Syaarif',
            'amount': 350000,
            'dispute_proof_url': 'https://s3/d.jpg',
          },
        ],
        'transaction_cancellations': [
          {'id': 1, 'status': 'pending'},
          {'id': 2, 'status': 'approved'},
        ],
        'cs_tickets': [
          {'id': 1, 'status': 'open'},
          {'id': 2, 'status': 'resolved'},
        ],
      });
      expect(o.pendingOrganizations, hasLength(1));
      expect(o.loanDisputes.single.code, '#DSP-109');
      expect(o.loanDisputes.single.disputeProofUrl, isNotNull);
      expect(o.openCancellations, hasLength(1));
      expect(o.openTickets, hasLength(1));
    });

    test('PeerLoan membaca dispute_status & status pembatalan', () {
      final base = {
        'id': '7',
        'lenderId': 'a',
        'borrowerId': 'b',
        'amount': 350000,
        'dueDate': '2026-12-14',
        'referralCode': 'GF-LN-1',
        'status': 'not_yet_paid',
        'isBorrower': true,
      };
      final fresh = PeerLoan.fromJson(base);
      expect(fresh.disputeStatus, 'none');
      expect(fresh.canReportTransfer, isTrue);

      final disputed =
          PeerLoan.fromJson({...base, 'dispute_status': 'disputed'});
      expect(disputed.isDisputed, isTrue);
      expect(disputed.canReportTransfer, isFalse);

      final consent = PeerLoan.fromJson({
        ...base,
        'cancellation_id': '309',
        'cancellation_status': 'pending_consent',
        'cancellationRequestedByMe': false,
      });
      expect(consent.awaitsMyCancellationConsent, isTrue);
      expect(consent.hasActiveCancellation, isTrue);

      // round-trip cache tetap menyimpan field baru
      final again = PeerLoan.fromJson(consent.toJson());
      expect(again.cancellationId, 309);
      expect(again.awaitsMyCancellationConsent, isTrue);
    });

    test('Format & parse Rupiah', () {
      expect(formatRupiah(5250000), 'Rp 5.250.000');
      expect(formatRupiah(500000, signed: true), '+Rp 500.000');
      expect(formatRupiah(450000, signed: true, positive: false), '-Rp 450.000');
      expect(parseRupiah('Rp 1.200.000'), 1200000);
    });
  });

  // ─────────────────────────── RBAC ───────────────────────────

  group('OrgPermissions (RBAC)', () {
    test('member vs group_admin untuk kas, pengeluaran & anggota', () {
      expect(OrgPermissions.canDeposit('group_admin'), isTrue);
      expect(OrgPermissions.canDeposit('member'), isFalse);
      expect(OrgPermissions.canRequestExpense('member'), isTrue);
      expect(OrgPermissions.canManageMembers('member'), isFalse);
      expect(OrgPermissions.canManageMembers('group_admin'), isTrue);

      final pending = _expense(ExpenseStatus.pending);
      expect(OrgPermissions.canReviewExpense('group_admin', pending), isTrue);
      expect(OrgPermissions.canReviewExpense('member', pending), isFalse);
      expect(
          OrgPermissions.canReviewExpense(
              'group_admin', _expense(ExpenseStatus.approved)),
          isFalse,
          reason: 'tidak boleh double-approve');

      expect(OrgPermissions.canRequestUndo(_expense(ExpenseStatus.approved)),
          isTrue);
      expect(OrgPermissions.canRequestUndo(pending), isFalse);
      expect(
          OrgPermissions.canReviewUndo(
              'group_admin', _expense(ExpenseStatus.undoPending)),
          isTrue);
      expect(
          OrgPermissions.canReviewUndo(
              'member', _expense(ExpenseStatus.undoPending)),
          isFalse);
    });

    test('kunci edit RAB', () {
      expect(OrgPermissions.canEditRab('group_admin', canEditNow: false),
          isTrue);
      expect(OrgPermissions.canEditRab('member', canEditNow: false), isFalse);
      expect(OrgPermissions.canEditRab('member', canEditNow: true), isTrue);
      expect(
          OrgPermissions.canRequestRabEdit('member',
              canEditNow: false, hasPendingRequest: false),
          isTrue);
      expect(
          OrgPermissions.canRequestRabEdit('member',
              canEditNow: false, hasPendingRequest: true),
          isFalse);
      expect(
          OrgPermissions.canRequestRabEdit('group_admin',
              canEditNow: false, hasPendingRequest: false),
          isFalse);
      expect(OrgPermissions.canFinalizeRab('member'), isFalse);
      expect(OrgRoles.normalize('admin'), OrgRoles.groupAdmin);
      expect(OrgRoles.normalize(null), OrgRoles.member);
    });
  });

  group('OrganizationProvider', () {
    test('memuat daftar organisasi aktif & pending', () async {
      final api = FakeApi();
      final p = OrganizationProvider(api: api);
      await p.loadOrganizations();
      expect(p.organizations, hasLength(2));
      expect(p.activeOrganizations.single.name, 'OSIS SMKN 8');
      expect(p.pendingOrganizations.single.isPending, isTrue);
    });

    test('member ditolak mengisi saldo tanpa memanggil API', () async {
      final api = FakeApi()..myRole = 'member';
      final p = OrganizationProvider(api: api);
      await p.loadDetail('1');
      final ok = await p.deposit(orgId: '1', amount: 100000);
      expect(ok, isFalse);
      expect(p.error, contains('Admin Grup'));
      expect(api.calls.where((c) => c.startsWith('deposit')), isEmpty);
    });

    test('group_admin mengisi saldo & saldo dimuat ulang', () async {
      final api = FakeApi();
      final p = OrganizationProvider(api: api);
      await p.loadDetail('1');
      final ok = await p.deposit(orgId: '1', amount: 500000, note: 'Iuran');
      expect(ok, isTrue);
      expect(api.calls, contains('deposit:1:500000.0'));
      expect(p.detailOf('1')!.organization.treasuryBalance, 5750000);
    });

    test('anti double-submit: dua tap cepat hanya 1 panggilan API', () async {
      final api = FakeApi()..depositGate = Completer<void>();
      final p = OrganizationProvider(api: api);
      await p.loadDetail('1');
      final first = p.deposit(orgId: '1', amount: 1000);
      expect(p.isBusy('deposit_1'), isTrue);
      final second = await p.deposit(orgId: '1', amount: 1000);
      expect(second, isFalse);
      api.depositGate!.complete();
      expect(await first, isTrue);
      expect(api.calls.where((c) => c.startsWith('deposit')), hasLength(1));
    });

    test('approve/reject pengeluaran hanya untuk admin & status pending',
        () async {
      final api = FakeApi()..myRole = 'member';
      final p = OrganizationProvider(api: api);
      await p.loadAll('1');
      final e = p.expensesOf('1').single;
      expect(await p.respondExpense(orgId: '1', expense: e, approve: true),
          isFalse);
      expect(api.calls.where((c) => c.startsWith('respondExpense')), isEmpty);

      api.myRole = 'group_admin';
      await p.loadDetail('1');
      expect(await p.respondExpense(orgId: '1', expense: e, approve: true),
          isTrue);
      expect(api.calls, contains('respondExpense:10:approve'));
    });

    test('tambah anggota ditolak untuk member', () async {
      final api = FakeApi()..myRole = 'member';
      final p = OrganizationProvider(api: api);
      await p.loadDetail('1');
      expect(await p.addMember(orgId: '1', userId: 'u9'), isFalse);
      api.myRole = 'group_admin';
      await p.loadDetail('1');
      expect(await p.addMember(orgId: '1', userId: 'u9'), isTrue);
      expect(api.calls, contains('addMember:u9'));
    });

    test('RAB terkunci untuk member tanpa izin; terbuka 1x dengan izin',
        () async {
      final api = FakeApi()..myRole = 'member';
      final p = OrganizationProvider(api: api);
      await p.loadRabDetail(orgId: '1', rabId: '5');
      const items = [RabItem(itemName: 'Banner', qty: 2, unitPrice: 150000)];

      expect(await p.saveRabItems(orgId: '1', rabId: '5', items: items),
          isFalse);
      expect(api.calls.where((c) => c.startsWith('saveRab')), isEmpty);

      // minta izin -> pending -> tidak boleh minta lagi
      expect(
          await p.requestRabEdit(orgId: '1', rabId: '5', reason: 'Revisi'),
          isTrue);
      expect(p.rabDetailOf('5')!.hasPendingEditRequest, isTrue);
      expect(
          await p.requestRabEdit(orgId: '1', rabId: '5', reason: 'Lagi'),
          isFalse);

      // admin mengizinkan -> member dapat menyimpan (draft), tidak boleh finalisasi
      api.canEditNow = true;
      await p.loadRabDetail(orgId: '1', rabId: '5');
      expect(
          await p.saveRabItems(
              orgId: '1', rabId: '5', items: items, finalize: true),
          isFalse);
      expect(await p.saveRabItems(orgId: '1', rabId: '5', items: items),
          isTrue);
      expect(api.calls, contains('saveRab:5:draft:1'));

      // member tidak boleh menyetujui izin edit
      expect(
          await p.respondRabEdit(
              orgId: '1', rabId: '5', requestId: 9, approve: true),
          isFalse);
    });

    test('group_admin dapat finalisasi RAB & menyetujui izin edit', () async {
      final api = FakeApi();
      final p = OrganizationProvider(api: api);
      await p.loadRabDetail(orgId: '1', rabId: '5');
      expect(
          await p.saveRabItems(
            orgId: '1',
            rabId: '5',
            items: const [
              RabItem(itemName: 'Banner', unitPrice: 1),
              RabItem(itemName: '   '),
            ],
            finalize: true,
          ),
          isTrue);
      expect(api.calls, contains('saveRab:5:finalized:1'),
          reason: 'baris kosong dibuang');
      expect(
          await p.respondRabEdit(
              orgId: '1', rabId: '5', requestId: 9, approve: true),
          isTrue);
      expect(api.calls, contains('respondRabEdit:9:approve'));
    });
  });

  // ─────────────────────────── Governance ───────────────────────────

  group('GovernanceProvider', () {
    test('sengketa pinjaman wajib bukti transfer & kronologi', () async {
      final api = FakeApi();
      final g = GovernanceProvider(api: api);
      expect(
          await g.disputeLoan(loanId: '7', reason: 'Sudah transfer', proofS3Key: ''),
          isFalse);
      expect(await g.disputeLoan(loanId: '7', reason: ' ', proofS3Key: 'k'),
          isFalse);
      expect(
          await g.disputeLoan(
              loanId: '7', reason: 'Sudah transfer', proofS3Key: 'disputes/a.jpg'),
          isTrue);
      expect(api.calls, ['dispute:7:disputes/a.jpg']);
    });

    test('pembatalan transaksi: validasi, id kembali, dan consent', () async {
      final api = FakeApi();
      final g = GovernanceProvider(api: api);
      expect(
          await g.requestCancellation(
              txId: '1', txSource: 'hack', reason: 'x', proofS3Key: 'k'),
          isNull);
      expect(
          await g.requestCancellation(
              txId: '1', txSource: 'peer_loan', reason: 'Salah ketik', proofS3Key: ''),
          isNull);
      final id = await g.requestCancellation(
          txId: '90214',
          txSource: 'peer_loan',
          reason: 'Salah ketik nominal',
          proofS3Key: 'cancellations/inv.jpg');
      expect(id, 309);
      expect(api.calls, contains('cancelRequest:peer_loan:90214'));

      expect(
          await g.consentCancellation(
              txId: '90214', cancellationId: 0, approve: true),
          isFalse);
      expect(
          await g.consentCancellation(
              txId: '90214', cancellationId: 309, approve: true),
          isTrue);
      expect(api.calls, contains('consent:309:approve'));
    });

    test('Global Admin: overview, approve grup, force-complete & cancel',
        () async {
      final api = FakeApi()
        ..overview = {
          'organizations': [
            {'id': 1, 'name': 'Panitia', 'status': 'pending_admin_approval'},
          ],
          'loan_disputes': [
            {'id': 109, 'amount': 350000},
          ],
          'transaction_cancellations': [
            {
              'id': 1,
              'tx_source': 'peer_loan',
              'party_a_consent': 'agreed',
              'party_b_consent': 'pending',
            },
          ],
          'cs_tickets': [
            {'id': 5, 'status': 'open'},
          ],
        };
      final g = GovernanceProvider(api: api);
      await g.loadOverview();
      expect(g.pendingOrganizationCount, 1);
      expect(g.openDisputeCount, 1);
      expect(g.openCancellationCount, 1);
      expect(g.openTicketCount, 1);

      // tolak grup wajib alasan
      expect(await g.reviewOrganization(orgId: '1', approve: false), isFalse);
      expect(await g.reviewOrganization(orgId: '1', approve: true), isTrue);
      expect(api.calls, contains('adminOrg:1:approve'));

      expect(await g.forceCompleteLoan('109'), isTrue);
      expect(api.calls, contains('forceComplete:109'));

      // tidak boleh konfirmasi batal sebelum Party B setuju
      final c = g.overview.cancellations.single;
      expect(await g.confirmCancellation(cancellation: c, approve: true),
          isFalse);
      expect(api.calls.where((x) => x.startsWith('confirmCancel')), isEmpty);
      expect(await g.confirmCancellation(cancellation: c, approve: false),
          isTrue);
      expect(api.calls, contains('confirmCancel:1:reject'));

      expect(await g.resolveTicket('5'), isTrue);
      expect(api.calls, contains('resolve:5'));
      expect(g.ticketDetailOf('5')!.ticket.isResolved, isTrue);
      expect(await g.replyTicket(ticketId: '5', message: 'halo'), isFalse,
          reason: 'tiket selesai tidak bisa dibalas');
    });

    test('CS report: buat & muat tiket', () async {
      final api = FakeApi();
      final g = GovernanceProvider(api: api);
      expect(
          await g.createTicket(
              category: 'Transaksi', subject: '', description: 'x'),
          isFalse);
      expect(
          await g.createTicket(
              category: 'Tagihan & Utang',
              subject: 'Konfirmasi pelunasan',
              description: 'Sudah transfer'),
          isTrue);
      expect(g.tickets.single.code, '#SUP-2041');
    });
  });

  // ─────────────────────────── Transaksi terkunci ───────────────────────────

  group('Transaksi APPROVED terkunci', () {
    test('transaksi pinjaman teman tidak dapat dihapus sepihak', () {
      final lend = TransactionModel(
        id: 'peer_loan_lend_42',
        title: 'Pinjaman ke Dimas',
        subtitle: 'belum dilunasi',
        amount: 420000,
        type: TransactionType.pengeluaran,
        category: TransactionCategory.transfer,
        date: DateTime.now(),
      );
      expect(lend.linkedPeerLoanId, '42');
      expect(lend.isLockedApproved, isTrue);
      expect(
          TransactionModel(
            id: 'loan_pay_42_1733700000000',
            title: 'Bayar',
            subtitle: '',
            amount: 1,
            type: TransactionType.pengeluaran,
            category: TransactionCategory.tagihan,
            date: DateTime.now(),
          ).linkedPeerLoanId,
          '42');

      final provider = TransactionProvider();
      provider.addTransaction(lend);
      expect(provider.undoTransaction(lend), isFalse);
      expect(provider.allTransactions.any((t) => t.id == lend.id), isTrue);
    });

    testWidgets('detail transaksi terkunci menampilkan Ajukan Pembatalan',
        (tester) async {
      final provider = TransactionProvider();
      provider.addTransaction(TransactionModel(
        id: 'peer_loan_lend_42',
        title: 'Pinjaman ke Dimas',
        subtitle: 'belum dilunasi',
        amount: 420000,
        type: TransactionType.pengeluaran,
        category: TransactionCategory.transfer,
        date: DateTime.now(),
      ));
      await tester.pumpWidget(
        ChangeNotifierProvider<TransactionProvider>.value(
          value: provider,
          child: MaterialApp(
            locale: const Locale('id'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: ThemeData(extensions: const [AppPalette.light]),
            home: const TransactionsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pinjaman ke Dimas'));
      await tester.pumpAndSettle();

      expect(find.text('Ajukan Pembatalan'), findsOneWidget);
      expect(find.text('Hapus'), findsNothing);
    });
  });

  // ─────────────────────────── Widget RBAC ───────────────────────────

  group('OrganizationDetailPage RBAC', () {
    Future<void> pumpDetail(WidgetTester tester, FakeApi api) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider<OrganizationProvider>(
          create: (_) => OrganizationProvider(api: api),
          child: MaterialApp(
            theme: ThemeData(extensions: const [AppPalette.light]),
            home: const OrganizationDetailPage(orgId: '1'),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('group_admin melihat Isi Saldo & aksi Setujui/Tolak',
        (tester) async {
      await pumpDetail(tester, FakeApi());
      expect(find.text('Isi Saldo'), findsOneWidget);
      expect(find.text('Ajukan Pengeluaran'), findsOneWidget);
      expect(find.text('Setujui'), findsOneWidget);
      expect(find.text('ADMIN'), findsOneWidget);
      expect(find.text('Rp 5.250.000'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('member tidak melihat Isi Saldo maupun tombol approve',
        (tester) async {
      await pumpDetail(tester, FakeApi()..myRole = 'member');
      expect(find.text('Isi Saldo'), findsNothing);
      expect(find.text('Ajukan Pengeluaran'), findsOneWidget);
      expect(find.text('Setujui'), findsNothing);
      expect(find.text('ANGGOTA'), findsOneWidget);

      await tester.tap(find.text('Anggota'));
      await tester.pumpAndSettle();
      expect(find.text('Tambah Anggota'), findsNothing);
      expect(find.text('Rizky Ramadhan'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  // ─────────────────────────── Smoke test 393x852 (tanpa overflow) ───────────────────────────

  group('Layar baru tampil tanpa overflow pada 393x852', () {
    Future<void> pumpScreen(
      WidgetTester tester,
      Widget screen, {
      FakeApi? api,
    }) async {
      await tester.binding.setSurfaceSize(const Size(393, 852));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final fake = api ?? FakeApi();
      await tester.pumpWidget(
        MultiProvider(
          key: UniqueKey(),
          providers: [
            ChangeNotifierProvider<OrganizationProvider>(
                create: (_) => OrganizationProvider(api: fake)),
            ChangeNotifierProvider<GovernanceProvider>(
                create: (_) => GovernanceProvider(api: fake)),
          ],
          child: MaterialApp(
            locale: const Locale('id'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            theme: ThemeData(extensions: const [AppPalette.light]),
            home: screen,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final error = tester.takeException();
      expect(error, isNull,
          reason: error is FlutterError ? error.toStringDeep() : '$error');
    }

    testWidgets('daftar, buat & status grup', (tester) async {
      await pumpScreen(tester, const OrganizationListPage());
      expect(find.text('OSIS SMKN 8'), findsOneWidget);
      expect(find.text('PENDING_ADMIN_APPROVAL'), findsOneWidget);
      expect(find.text('Buat Grup Organisasi'), findsOneWidget);

      await pumpScreen(tester, const CreateOrganizationPage());
      expect(find.text('Ajukan Pembuatan Grup'), findsOneWidget);

      await pumpScreen(
        tester,
        OrganizationPendingPage(
          organization: OrganizationModel.fromJson({
            'id': 2,
            'name': 'Panitia Class Meeting',
            'org_type': 'Student Committee',
            'status': 'pending_admin_approval',
          }),
        ),
      );
      expect(find.text('Menunggu Persetujuan Admin'), findsOneWidget);
    });

    testWidgets('pengeluaran, detail & riwayat kas', (tester) async {
      await pumpScreen(
          tester, const RequestExpensePage(orgId: '1', currentBalance: 5250000));
      expect(find.text('Kirim Pengajuan'), findsOneWidget);

      await pumpScreen(
          tester, const ExpenseDetailPage(orgId: '1', expenseId: '10'));
      expect(find.text('NOMINAL PENGAJUAN'), findsOneWidget);
      expect(find.text('Setujui'), findsOneWidget);

      await pumpScreen(tester, const TreasuryHistoryPage(orgId: '1'));
      expect(find.text('Riwayat Kas'), findsOneWidget);
      expect(find.text('Banner'), findsOneWidget);
    });

    testWidgets('RAB: admin dapat edit, member terkunci', (tester) async {
      await pumpScreen(tester, const RabEditorPage(orgId: '1', rabId: '5'));
      expect(find.text('Simpan Perubahan RAB'), findsOneWidget);
      expect(find.text('Tambah Baris'), findsOneWidget);

      await pumpScreen(tester, const RabEditorPage(orgId: '1', rabId: '5'),
          api: FakeApi()..myRole = 'member');
      expect(find.text('Simpan Perubahan RAB'), findsNothing);
      expect(find.text('Minta Izin Edit ke Admin'), findsOneWidget);
    });

    testWidgets('Pusat Bantuan, buat laporan & detail tiket', (tester) async {
      await pumpScreen(tester, const CsReportListPage());
      expect(find.text('#SUP-2041'), findsOneWidget);
      await pumpScreen(tester, const CreateCsTicketPage());
      expect(find.text('Kirim Laporan'), findsOneWidget);
      await pumpScreen(
          tester, const CsTicketDetailPage(ticketId: '5', isAdmin: true));
      expect(find.text('Bukti transfer'), findsOneWidget);
    });

    testWidgets('form & consent pembatalan transaksi', (tester) async {
      const target = CancelTarget(
        txId: '90214',
        txSource: 'peer_loan',
        title: 'Pembayaran Catering Rapat',
        amount: 420000,
        partyBName: 'Dimas Pratama',
      );
      await pumpScreen(tester, const TransactionCancelPage(target: target));
      expect(find.text('Kirim Permintaan'), findsOneWidget);
      expect(find.text('Dimas Pratama'), findsOneWidget);

      await pumpScreen(
          tester,
          const TransactionCancelPage.consent(
              target: target, cancellationId: 309));
      expect(find.text('Setujui Pembatalan'), findsOneWidget);
    });

    testWidgets('Admin governance: tab grup, sengketa, pembatalan & CS',
        (tester) async {
      final api = FakeApi()
        ..overview = {
          'organizations': [
            {
              'id': 1,
              'name': 'Panitia Class Meeting',
              'status': 'pending_admin_approval',
              'creator_name': 'Leon Nayottama',
            },
          ],
          'loan_disputes': [
            {'id': 109, 'amount': 350000, 'borrower_name': 'Muhammad Syaarif'},
          ],
          'transaction_cancellations': [
            {'id': 309, 'tx_id': 90214, 'amount': 420000, 'tx_source': 'peer_loan'},
          ],
          'cs_tickets': [
            {'id': 2041, 'subject': 'Bukti transfer', 'status': 'open'},
          ],
        };
      await pumpScreen(tester, const AdminDashboardPage(), api: api);
      expect(find.text('Governance Center'), findsOneWidget);
      for (final tab in [
        'Grup Organisasi',
        'Sengketa Pinjaman',
        'Pembatalan Transaksi',
        'CS Report',
      ]) {
        await tester.ensureVisible(find.text(tab));
        await tester.pumpAndSettle();
        await tester.tap(find.text(tab));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: tab);
      }
      expect(find.text('#SUP-2041'), findsOneWidget);
    });
  });
}
