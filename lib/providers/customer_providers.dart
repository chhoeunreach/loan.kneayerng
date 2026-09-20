import 'package:flutter/foundation.dart';

import '../features/customer/data/repositories/customer_repository.dart';
import '../features/customer/data/repositories/loan_repository.dart';
import '../features/customer/data/repositories/payment_repository.dart';
import '../features/customer/domain/models/customer_dashboard_model.dart';
import '../features/customer/domain/models/customer_profile_model.dart';
import '../features/customer/domain/models/loan_model.dart';

abstract class AsyncStateProvider<T> extends ChangeNotifier {
  AsyncStateProvider();

  bool _loading = false;
  String? _error;
  String? _warning;
  T? _data;
  bool _usingSampleData = false;

  bool get loading => _loading;
  String? get error => _error;
  String? get warning => _warning;
  T? get data => _data;
  bool get usingSampleData => _usingSampleData;

  @protected
  Future<T> fetch();

  @protected
  T? sampleData() => null;

  Future<void> refresh() async {
    _loading = true;
    _error = null;
    _warning = null;
    _usingSampleData = false;
    notifyListeners();

    try {
      _data = await fetch();
    } catch (e, stack) {
      debugPrint('API failed: $e');
      debugPrint(stack.toString());

      final sample = sampleData();
      if (kDebugMode && sample != null) {
        _data = sample;
        _usingSampleData = true;
        _warning = e.toString();
      } else {
        _error = e.toString();
      }
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}

class CustomerProfileProvider extends AsyncStateProvider<CustomerProfileModel> {
  CustomerProfileProvider(this._repo);
  final CustomerRepository _repo;

  @override
  Future<CustomerProfileModel> fetch() => _repo.getProfile();

  @override
  CustomerProfileModel? sampleData() => CustomerProfileModel(
        id: 1,
        customerCode: 'CUST-0001',
        name: 'Sample Customer',
        khmerName: 'អតិថិជន គំរូ',
        phone: '012345678',
        alternatePhone: '',
        loginPhone: '012345678',
        username: 'sample',
        email: '',
        gender: 'unknown',
        dob: '',
        idCardNumber: '',
        passportNumber: '',
        address: '',
        province: '',
        district: '',
        commune: '',
        village: '',
        workplace: '',
        monthlyIncome: 0,
        customerType: '',
        status: 'active',
        blacklistStatus: '',
        canLogin: true,
        gpsAllowed: false,
        lastLogin: '',
        photo: '',
      );
}

class CustomerDashboardProvider extends AsyncStateProvider<CustomerDashboardModel> {
  CustomerDashboardProvider(this._repo);
  final CustomerRepository _repo;

  @override
  Future<CustomerDashboardModel> fetch() => _repo.getDashboard();

  @override
  CustomerDashboardModel? sampleData() => CustomerDashboardModel(
        activeLoans: 1,
        totalBalance: 500,
        totalPaid: 200,
        lateAmount: 0,
        nextDueDate: '',
        lastPaymentAmount: 50,
        lastPaymentDate: '',
        unreadChats: 0,
      );
}

class CustomerLoansProvider extends AsyncStateProvider<List<LoanModel>> {
  CustomerLoansProvider(this._repo);
  final LoanRepository _repo;

  @override
  Future<List<LoanModel>> fetch() => _repo.getCustomerLoans();

  @override
  List<LoanModel>? sampleData() => [
        LoanModel(
          id: 1,
          loanNumber: 'LN-0001',
          status: 'active',
          loanDate: '',
          principalAmount: 300,
          totalPayable: 500,
          paidAmount: 200,
          balanceAmount: 300,
          overdueAmount: 0,
          currency: 'USD',
          nextDueDate: '',
        )
      ];
}

class LoanDetailProvider extends AsyncStateProvider<LoanModel> {
  LoanDetailProvider(this._repo);
  final LoanRepository _repo;

  int _loanId = 0;
  int get loanId => _loanId;

  void setLoanId(int id) {
    if (_loanId == id) return;
    _loanId = id;
    refresh();
  }

  @override
  Future<LoanModel> fetch() => _repo.getLoanDetail(_loanId);

  @override
  LoanModel? sampleData() => LoanModel(
        id: _loanId,
        loanNumber: 'LN-${_loanId.toString().padLeft(4, '0')}',
        status: 'active',
        loanDate: '',
        principalAmount: 300,
        totalPayable: 500,
        paidAmount: 200,
        balanceAmount: 300,
        overdueAmount: 0,
        currency: 'USD',
        nextDueDate: '',
      );
}

class RecentPaymentsProvider extends AsyncStateProvider<List<PaymentModel>> {
  RecentPaymentsProvider(this._repo);
  final PaymentRepository _repo;

  @override
  Future<List<PaymentModel>> fetch() => _repo.getCustomerPayments();

  @override
  List<PaymentModel>? sampleData() => const [];
}
