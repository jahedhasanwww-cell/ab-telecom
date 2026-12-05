class WalletBalance {
  final String accountId;
  final String currency;
  final int ledgerBalanceMinor;
  final int pendingHoldMinor;
  final int availableBalanceMinor;

  WalletBalance({
    required this.accountId,
    required this.currency,
    required this.ledgerBalanceMinor,
    required this.pendingHoldMinor,
    required this.availableBalanceMinor,
  });

  double get availableMajor => availableBalanceMinor / 100.0;
  double get pendingHoldMajor => pendingHoldMinor / 100.0;

  factory WalletBalance.fromJson(Map<String, dynamic> json) {
    return WalletBalance(
      accountId: json['accountId'] ?? '',
      currency: json['currency'] ?? 'BDT',
      ledgerBalanceMinor: (json['ledgerBalanceMinor'] ?? 0) as int,
      pendingHoldMinor: (json['pendingHoldMinor'] ?? 0) as int,
      availableBalanceMinor: (json['availableBalanceMinor'] ?? 0) as int,
    );
  }
}

class TransactionItem {
  final String id;
  final String txType;
  final String status; // PENDING, SUCCESS, REJECTED
  final String recipientName;
  final String recipientPhone;
  final int amountMinor;
  final int feeMinor;
  final String? rejectionReason;
  final DateTime createdAt;

  TransactionItem({
    required this.id,
    required this.txType,
    required this.status,
    required this.recipientName,
    required this.recipientPhone,
    required this.amountMinor,
    required this.feeMinor,
    required this.createdAt,
    this.rejectionReason,
  });

  double get amountMajor => amountMinor / 100.0;

  factory TransactionItem.fromJson(Map<String, dynamic> json) {
    return TransactionItem(
      id: json['id'] ?? '',
      txType: json['tx_type'] ?? 'TRANSFER_REQUEST',
      status: json['status'] ?? 'PENDING',
      recipientName: json['recipient_name'] ?? 'Wallet Transfer',
      recipientPhone: json['recipient_phone'] ?? '',
      amountMinor: int.tryParse('${json['amount_minor'] ?? 0}') ?? 0,
      feeMinor: int.tryParse('${json['fee_minor'] ?? 0}') ?? 0,
      rejectionReason: json['rejection_reason'],
      createdAt: DateTime.tryParse('${json['created_at']}') ?? DateTime.now(),
    );
  }
}
