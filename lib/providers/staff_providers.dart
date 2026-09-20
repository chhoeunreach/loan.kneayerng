import '../models/customer_model.dart';
import '../models/staff_dashboard_model.dart';
import '../repositories/staff_repository.dart';
import 'customer_providers.dart';

class StaffDashboardProvider extends AsyncStateProvider<StaffDashboardModel> {
  StaffDashboardProvider(this._repo);
  final StaffRepository _repo;

  @override
  Future<StaffDashboardModel> fetch() => _repo.getDashboard();

  @override
  StaffDashboardModel? sampleData() => StaffDashboardModel(
        activeCustomers: 0,
        todayNewCustomers: 0,
        todayNewCustomerPayments: 0,
        todayNewCustomerDate: '',
        lateCustomers: 0,
        activeLoans: 0,
        todayCollection: 0,
        monthlyCollection: 0,
        unreadChats: 0,
      );
}

class StaffCustomersProvider extends AsyncStateProvider<List<CustomerModel>> {
  StaffCustomersProvider(this._repo);
  final StaffRepository _repo;

  @override
  Future<List<CustomerModel>> fetch() => _repo.getCustomers();

  @override
  List<CustomerModel>? sampleData() => const [];
}

class StaffLateCustomersProvider
    extends AsyncStateProvider<List<CustomerModel>> {
  StaffLateCustomersProvider(this._repo);
  final StaffRepository _repo;

  @override
  Future<List<CustomerModel>> fetch() => _repo.getLateCustomers();

  @override
  List<CustomerModel>? sampleData() => const [];
}
