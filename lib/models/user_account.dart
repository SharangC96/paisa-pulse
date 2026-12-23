enum AccountType {
  savings('Savings'),
  current('Current'),
  creditCard('Credit Card'),
  wallet('Wallet');

  const AccountType(this.label);
  final String label;

  static AccountType fromStorage(String? value) {
    return AccountType.values.firstWhere(
      (t) => t.name == value,
      orElse: () => AccountType.savings,
    );
  }
}

class UserAccount {
  const UserAccount({
    required this.id,
    required this.label,
    required this.bankName,
    this.last4,
    this.upiVpa,
    this.holderAliases = const [],
    this.accountType = AccountType.savings,
  });

  final String id;
  final String label;
  final String bankName;
  final String? last4;
  final String? upiVpa;
  final List<String> holderAliases;
  final AccountType accountType;

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'label': label,
      'bank_name': bankName,
      'last4': last4,
      'upi_vpa': upiVpa,
      'holder_aliases': holderAliases.join(','),
      'account_type': accountType.name,
    };
  }

  factory UserAccount.fromMap(Map<String, Object?> map) {
    final rawAliases = (map['holder_aliases'] as String?) ?? '';
    return UserAccount(
      id: map['id']! as String,
      label: map['label']! as String,
      bankName: map['bank_name']! as String,
      last4: map['last4'] as String?,
      upiVpa: map['upi_vpa'] as String?,
      holderAliases: rawAliases
          .split(',')
          .map((a) => a.trim())
          .where((a) => a.isNotEmpty)
          .toList(),
      accountType: AccountType.fromStorage(map['account_type'] as String?),
    );
  }
}
