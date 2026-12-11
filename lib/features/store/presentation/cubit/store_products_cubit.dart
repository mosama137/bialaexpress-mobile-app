import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/result.dart';
import '../../data/datasources/store_remote_datasource.dart';
import '../../data/models/store_models.dart';

class StoreProductsState extends Equatable {
  final List<StoreProductModel> products;
  final List<StoreSubcategoryModel> subcategories;
  final bool loading;
  final String? error;

  const StoreProductsState({
    this.products = const [],
    this.subcategories = const [],
    this.loading = false,
    this.error,
  });

  StoreProductsState copyWith({
    List<StoreProductModel>? products,
    List<StoreSubcategoryModel>? subcategories,
    bool? loading,
    String? error,
    bool clearError = false,
  }) => StoreProductsState(
    products: products ?? this.products,
    subcategories: subcategories ?? this.subcategories,
    loading: loading ?? this.loading,
    error: clearError ? null : (error ?? this.error),
  );

  @override
  List<Object?> get props => [products, subcategories, loading, error];
}

class StoreProductsCubit extends Cubit<StoreProductsState> {
  final StoreRemoteDataSource _dataSource;

  StoreProductsCubit(this._dataSource) : super(const StoreProductsState());

  Future<void> load({bool silent = false}) async {
    if (!silent) {
      emit(state.copyWith(loading: true, clearError: true));
    }
    final results = await Future.wait([
      _dataSource.getProducts(),
      _dataSource.getSubcategories(),
    ]);
    if (isClosed) return;

    final productsRes = results[0] as Result<List<StoreProductModel>>;
    final subcatsRes = results[1] as Result<List<StoreSubcategoryModel>>;

    final subcategories = subcatsRes is Success<List<StoreSubcategoryModel>>
        ? subcatsRes.data
        : state.subcategories;

    switch (productsRes) {
      case Success(data: final products):
        emit(
          state.copyWith(
            products: products,
            subcategories: subcategories,
            loading: false,
            clearError: true,
          ),
        );
      case Failure(message: final message):
        emit(
          state.copyWith(
            subcategories: subcategories,
            loading: false,
            error: message,
          ),
        );
    }
  }

  Future<String?> createProduct({
    required String name,
    String? price,
    String? compareAtPrice,
    int? subcategoryId,
    bool isActive = true,
    String? imagePath,
  }) async {
    final res = await _dataSource.createProduct(
      name: name,
      price: price,
      compareAtPrice: compareAtPrice,
      subcategoryId: subcategoryId,
      isActive: isActive,
      imagePath: imagePath,
    );
    if (res is Failure<void>) return res.message;
    await load(silent: true);
    return null;
  }

  Future<String?> updateProduct(
    int id, {
    required String name,
    String? price,
    String? compareAtPrice,
    int? subcategoryId,
    bool? isActive,
    String? imagePath,
    bool removeImage = false,
  }) async {
    final res = await _dataSource.updateProduct(
      id,
      name: name,
      price: price,
      compareAtPrice: compareAtPrice,
      subcategoryId: subcategoryId,
      isActive: isActive,
      imagePath: imagePath,
      removeImage: removeImage,
    );
    if (res is Failure<void>) return res.message;
    await load(silent: true);
    return null;
  }

  Future<String?> toggleStatus(int id, bool isActive) async {
    bool? previousActive;
    for (final p in state.products) {
      if (p.id == id) {
        previousActive = p.isActive;
        break;
      }
    }
    final optimistic = state.products
        .map((p) => p.id == id ? p.copyWith(isActive: isActive) : p)
        .toList();
    emit(state.copyWith(products: optimistic));

    final res = await _dataSource.toggleProductStatus(id, isActive);
    if (isClosed) return null;
    if (res is Failure<void>) {
      if (previousActive != null) {
        final rolledBack = state.products
            .map((p) => p.id == id ? p.copyWith(isActive: previousActive) : p)
            .toList();
        emit(state.copyWith(products: rolledBack));
      }
      return res.message;
    }
    return null;
  }

  Future<String?> setOffer(
    int id, {
    required String offerPrice,
    DateTime? offerExpiresAt,
  }) async {
    final res = await _dataSource.setProductOffer(
      id,
      offerPrice: offerPrice,
      offerExpiresAt: offerExpiresAt,
    );
    if (res is Failure<void>) return res.message;
    await load(silent: true);
    return null;
  }

  Future<String?> deleteOffer(int id) async {
    final res = await _dataSource.deleteProductOffer(id);
    if (res is Failure<void>) return res.message;
    await load(silent: true);
    return null;
  }

  Future<String?> deleteProduct(int id) async {
    final res = await _dataSource.deleteProduct(id);
    if (res is Failure<void>) return res.message;
    await load(silent: true);
    return null;
  }
}
