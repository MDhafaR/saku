import 'package:drift/drift.dart';
import '../database/app_database.dart';
import '../database/tables/category_table.dart';

part 'category_dao.g.dart';

/// Data Access Object for category operations
@DriftAccessor(tables: [Categories])
class CategoryDao extends DatabaseAccessor<AppDatabase>
    with _$CategoryDaoMixin {
  CategoryDao(super.db);

  /// Get all categories
  Future<List<Category>> getAllCategories() => (select(
    categories,
  )..orderBy([(t) => OrderingTerm(expression: t.sortOrder)])).get();

  /// Get categories by type (income/expense)
  Future<List<Category>> getCategoriesByType(String type) =>
      (select(categories)
            ..where((tbl) => tbl.type.equals(type))
            ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
          .get();

  /// Get expense categories
  Future<List<Category>> getExpenseCategories() =>
      getCategoriesByType('expense');

  /// Get income categories
  Future<List<Category>> getIncomeCategories() => getCategoriesByType('income');

  /// Get category by ID
  Future<Category?> getCategoryById(int id) =>
      (select(categories)..where((tbl) => tbl.id.equals(id))).getSingleOrNull();

  /// Get parent categories (no parent)
  Future<List<Category>> getParentCategories(String type) =>
      (select(categories)
            ..where((tbl) => tbl.type.equals(type) & tbl.parentId.isNull())
            ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
          .get();

  /// Get sub-categories by parent ID
  Future<List<Category>> getSubCategories(int parentId) =>
      (select(categories)..where((tbl) => tbl.parentId.equals(parentId))).get();

  /// Watch categories by type for real-time updates
  Stream<List<Category>> watchCategoriesByType(String type) =>
      (select(categories)
            ..where((tbl) => tbl.type.equals(type))
            ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
          .watch();

  /// Watch all categories for real-time updates
  Stream<List<Category>> watchAllCategories() => (select(
    categories,
  )..orderBy([(t) => OrderingTerm(expression: t.sortOrder)])).watch();

  /// Create a new category
  Future<int> createCategory(CategoriesCompanion entry) =>
      into(categories).insert(entry);

  /// Update existing category
  Future<bool> updateCategory(Category entry) =>
      update(categories).replace(entry);

  /// Update order of categories
  Future<void> updateCategoryOrder(List<Category> entries) async {
    await batch((batch) {
      for (var i = 0; i < entries.length; i++) {
        final entry = entries[i];
        batch.update(
          categories,
          CategoriesCompanion(sortOrder: Value(i)),
          where: (tbl) => tbl.id.equals(entry.id),
        );
      }
    });
  }

  /// Delete category (only user-created)
  Future<int> deleteCategory(int id) => (delete(
    categories,
  )..where((tbl) => tbl.id.equals(id) & tbl.isDefault.equals(false))).go();

  /// Reassign all transactions from one category to another
  Future<int> reassignTransactions(int fromCategoryId, int toCategoryId) {
    final txns = attachedDatabase.transactions;
    return (update(txns)..where((tbl) => tbl.categoryId.equals(fromCategoryId)))
        .write(TransactionsCompanion(categoryId: Value(toCategoryId)));
  }

  /// Shared lookup-or-create helper resilient to duplicate or multilingual category rows.
  Future<Category> _getOrCreateCategory({
    required String type,
    required List<String> candidateNames,
    required String fallbackName,
    required String icon,
    required int iconColor,
    required int sortOrder,
    String? preferredName,
  }) async {
    final existingOfType = await getCategoriesByType(type);
    final normalizedPreferred = preferredName?.trim();
    final safePreferred =
        (normalizedPreferred != null && normalizedPreferred.isNotEmpty)
        ? normalizedPreferred
        : null;

    if (safePreferred != null) {
      final preferredLower = safePreferred.toLowerCase();
      for (final category in existingOfType) {
        if (category.name.trim().toLowerCase() == preferredLower) {
          return category;
        }
      }
    }

    final candidateSet = candidateNames.map((n) => n.toLowerCase()).toSet();
    for (final category in existingOfType) {
      if (candidateSet.contains(category.name.trim().toLowerCase())) {
        return category;
      }
    }

    final rawName = safePreferred ?? fallbackName;
    final insertName = rawName.length > 100
        ? rawName.substring(0, 100)
        : rawName;

    final id = await into(categories).insert(
      CategoriesCompanion.insert(
        name: insertName,
        type: type,
        icon: Value(icon),
        iconColor: Value(iconColor),
        isDefault: const Value(true),
        sortOrder: Value(sortOrder),
      ),
    );

    return (select(categories)..where((tbl) => tbl.id.equals(id))).getSingle();
  }

  /// Get or create an 'Uncategorized' category for a given type
  Future<Category> getOrCreateUncategorizedCategory(String type) =>
      _getOrCreateCategory(
        type: type,
        candidateNames: const ['Uncategorized'],
        fallbackName: 'Uncategorized',
        icon: 'category',
        iconColor: 0xFF9E9E9E,
        sortOrder: 999,
      );

  /// Delete a category and reassign its transactions.
  /// If [targetCategoryId] is null, reassign to 'Uncategorized'.
  /// If [targetCategoryId] is provided, reassign to that category.
  Future<void> deleteCategoryAndReassign(
    int categoryId,
    String type, {
    int? targetCategoryId,
  }) async {
    final targetId =
        targetCategoryId ?? (await getOrCreateUncategorizedCategory(type)).id;

    await reassignTransactions(categoryId, targetId);
    await (delete(categories)..where((tbl) => tbl.id.equals(categoryId))).go();
  }

  /// Get or create a 'Penyesuaian Saldo' category for a given type (income/expense)
  Future<Category> getOrCreateAdjustmentCategory(String type) {
    final isIncome = type == 'income';
    return _getOrCreateCategory(
      type: type,
      candidateNames: const [
        'Penyesuaian Saldo',
        'Penyesuaian',
        'Ngepasin Saldo',
        'Adjustment',
        'Balance Adjustment',
      ],
      fallbackName: 'Penyesuaian Saldo',
      icon: 'tune',
      iconColor: isIncome ? 0xFF10B981 : 0xFFEF4444,
      sortOrder: 998,
    );
  }

  /// Get or create a 'Bills & Utilities' category for expense
  Future<Category> getOrCreateBillsCategory() => _getOrCreateCategory(
    type: 'expense',
    candidateNames: const [
      'Bills & Utilities',
      'Tagihan & Utilitas',
      'Tagihan',
      'Bills',
    ],
    fallbackName: 'Bills & Utilities',
    icon: 'receipt',
    iconColor: 0xFF607D8B,
    sortOrder: 3,
  );

  /// Get or create a 'Salary' / 'Gaji' or general income category for inflows
  Future<Category> getOrCreateIncomeCategory({String? preferredName}) =>
      _getOrCreateCategory(
        type: 'income',
        candidateNames: const ['Salary', 'Gaji', 'Income', 'Pemasukan'],
        fallbackName: 'Gaji',
        preferredName: preferredName,
        icon: 'payments',
        iconColor: 0xFF10B981,
        sortOrder: 1,
      );
}
