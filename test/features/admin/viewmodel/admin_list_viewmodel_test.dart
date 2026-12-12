import 'dart:async';

import 'package:app_mobilicat/features/admin/model/admin_models.dart';
import 'package:app_mobilicat/features/admin/services/admin_api_service.dart';
import 'package:app_mobilicat/features/admin/viewmodel/admin_list_viewmodel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// Una llista de [total] números en pàgines, com les del backend.
  AdminPageLoader<int> numbers(int Function() total) => (page) async {
    final start = (page - 1) * AdminApiService.pageSize;
    return AdminPage(
      items: [
        for (var i = start; i < total(); i++)
          if (i < start + AdminApiService.pageSize) i,
      ],
      total: total(),
    );
  };

  test('compta les pàgines i en canvia', () async {
    final list = AdminListViewModel<int>(numbers(() => 41));
    addTearDown(list.dispose);
    await list.refresh();
    expect((list.items.length, list.pageCount, list.page), (20, 3, 1));
    await list.goTo(3);
    expect(list.items, [40]);
  });

  test('en buidar-se l’última pàgina, va a l’anterior', () async {
    var total = 41;
    final list = AdminListViewModel<int>(numbers(() => total));
    addTearDown(list.dispose);
    await list.goTo(3);
    total = 40;
    await list.refresh();
    expect((list.page, list.items.length), (2, 20));
  });

  test('un filtre nou descarta la resposta de l’anterior', () async {
    final slow = Completer<AdminPage<int>>();
    final list = AdminListViewModel<int>((_) => slow.future);
    addTearDown(list.dispose);
    final first = list.refresh();
    await list.reset((_) async => const AdminPage(items: [2], total: 1));
    slow.complete(const AdminPage(items: [1], total: 1));
    await first;
    expect(list.items, [2]);
    expect(list.isLoading, isFalse);
  });

  test('si falla, ho diu i es pot repetir', () async {
    var fails = true;
    final list = AdminListViewModel<int>((_) async {
      if (fails) throw const AdminException(AdminErrorKind.server);
      return const AdminPage(items: [1], total: 1);
    });
    addTearDown(list.dispose);
    await list.refresh();
    expect(list.errorMessage, isNotNull);
    fails = false;
    await list.refresh();
    expect(list.errorMessage, isNull);
    expect(list.items, [1]);
  });
}
