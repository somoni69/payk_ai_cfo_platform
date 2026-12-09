import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/models/ui_feedback.dart';
import '../../../core/network/user_facing_error.dart';
import '../domain/warehouse_models.dart';
import '../domain/warehouse_repository.dart';
import 'warehouse_event.dart';
import 'warehouse_state.dart';

class WarehouseBloc extends Bloc<WarehouseEvent, WarehouseState> {
  final WarehouseRepository _repository;
  int _loadGeneration = 0;
  int _pdfNonce = 0;
  int _refreshNonce = 0;

  WarehouseBloc(this._repository) : super(WarehouseLoading()) {
    on<LoadWarehouseData>(_onLoadWarehouseData, transformer: restartable());
    on<CreateProductRequested>(
      _onCreateProductRequested,
      transformer: sequential(),
    );
    on<CreateMovementRequested>(
      _onCreateMovementRequested,
      transformer: sequential(),
    );
    on<UpdateProductRequested>(
      _onUpdateProductRequested,
      transformer: sequential(),
    );
    on<DeleteProductRequested>(
      _onDeleteProductRequested,
      transformer: sequential(),
    );
    on<ZeroOutProductRequested>(
      _onZeroOutProductRequested,
      transformer: sequential(),
    );
    on<LoadBatchesRequested>(
      _onLoadBatchesRequested,
      transformer: restartable(),
    );
    on<CreateBatchRequested>(
      _onCreateBatchRequested,
      transformer: sequential(),
    );
    on<UpdateBatchRequested>(
      _onUpdateBatchRequested,
      transformer: sequential(),
    );
    on<DeleteBatchRequested>(
      _onDeleteBatchRequested,
      transformer: sequential(),
    );
    on<ApplyBatchDiscountRequested>(
      _onApplyBatchDiscountRequested,
      transformer: sequential(),
    );
    on<RunStockAnalysisRequested>(_onRunStockAnalysisRequested);
    on<RunExpiryCheckRequested>(
      _onRunExpiryCheckRequested,
      transformer: sequential(),
    );
    on<AssignProductBarcodeRequested>(
      _onAssignProductBarcodeRequested,
      transformer: sequential(),
    );
    on<AssignMissingBarcodesRequested>(
      _onAssignMissingBarcodesRequested,
      transformer: sequential(),
    );
    on<DownloadBarcodeLabelsPdfRequested>(_onDownloadBarcodeLabelsPdfRequested);
  }

  Future<void> _onLoadWarehouseData(
    LoadWarehouseData event,
    Emitter<WarehouseState> emit,
  ) async {
    final generation = ++_loadGeneration;
    final currentLoaded = (!event.clearCache && state is WarehouseLoaded)
        ? state as WarehouseLoaded
        : null;

    if (event.clearCache || currentLoaded == null) {
      emit(WarehouseLoading());
    }

    try {
      final expiringOnly = event.clearCache
          ? false
          : (currentLoaded?.batchesExpiringOnly ?? false);
      final results = await Future.wait<Object>([
        _repository.getProducts(),
        _repository.getMovements(),
        _repository.getSummary(),
        _repository.getBatches(expiringOnly: expiringOnly),
      ]);
      if (generation != _loadGeneration) return;

      final products = (results[0] as List).cast<WarehouseProduct>();
      final movements = (results[1] as List).cast<WarehouseMovement>();
      final summary = results[2] as WarehouseSummaryData;
      final batches = (results[3] as List).cast<WarehouseBatch>();
      final latest = (!event.clearCache && state is WarehouseLoaded)
          ? state as WarehouseLoaded
          : currentLoaded;

      emit(
        WarehouseLoaded(
          products: products,
          movements: movements,
          summary: summary,
          batches: batches,
          batchesExpiringOnly: expiringOnly,
          stockAnalysis: event.clearCache ? null : latest?.stockAnalysis,
          isAnalysisLoading: event.clearCache
              ? false
              : (latest?.isAnalysisLoading ?? false),
          analysisError: event.clearCache ? null : latest?.analysisError,
          pdfNonce: _pdfNonce,
          refreshNonce: ++_refreshNonce,
        ),
      );
    } catch (e) {
      if (generation != _loadGeneration) return;
      final message = userFacingError(e, fallback: ErrorKeys.loadFailed);
      final latest = (!event.clearCache && state is WarehouseLoaded)
          ? state as WarehouseLoaded
          : currentLoaded;
      if (latest != null) {
        emit(
          latest.copyWith(
            errorMessage: message,
            refreshNonce: ++_refreshNonce,
            clearPdf: true,
          ),
        );
      } else {
        emit(WarehouseError(message));
      }
    }
  }

  Future<void> _onCreateProductRequested(
    CreateProductRequested event,
    Emitter<WarehouseState> emit,
  ) async {
    if (state is! WarehouseLoaded) return;
    final current = state as WarehouseLoaded;
    try {
      final newProduct = await _repository.createProduct(event.product);
      if (state is! WarehouseLoaded) return;
      final base = state as WarehouseLoaded;
      final products = [...base.products, newProduct];
      WarehouseSummaryData summary;
      try {
        summary = await _repository.getSummary();
        if (summary.productsCount < products.length) {
          summary = summary.copyWith(
            productsCount: products.length,
            totalStockValue: products.fold<double>(
              0.0,
              (sum, p) => sum + (p.stockQty * p.price),
            ),
          );
        }
      } catch (_) {
        summary = base.summary.copyWith(
          productsCount: products.length,
          totalStockValue: products.fold<double>(
            0.0,
            (sum, p) => sum + (p.stockQty * p.price),
          ),
        );
      }
      if (state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      emit(
        latest.copyWith(
          products: products,
          summary: summary,
          successMessage: 'warehouse_product_created',
          feedback: const LocalizedFeedback('warehouse_product_created'),
          clearError: true,
          clearPdf: true,
        ),
      );
    } catch (e) {
      final latest = state is WarehouseLoaded
          ? state as WarehouseLoaded
          : current;
      emit(
        latest.copyWith(
          errorMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          clearSuccess: true,
          clearFeedback: true,
          clearPdf: true,
        ),
      );
    }
  }

  Future<void> _onCreateMovementRequested(
    CreateMovementRequested event,
    Emitter<WarehouseState> emit,
  ) async {
    if (state is! WarehouseLoaded) return;
    final current = state as WarehouseLoaded;

    // Оптимистичное обновление локальных остатков
    final delta = event.direction == 'income' ? event.qty : -event.qty;
    final optimisticProducts = current.products.map((p) {
      if (p.id == event.productId) {
        return p.copyWith(
          stockQty: (p.stockQty + delta).clamp(0.0, double.infinity),
        );
      }
      return p;
    }).toList();
    emit(
      current.copyWith(
        products: optimisticProducts,
        clearError: true,
        clearFeedback: true,
        clearPdf: true,
      ),
    );

    try {
      final newMovement = await _repository.createMovement(
        event.productId,
        event.direction,
        event.qty,
        event.amount,
        event.note,
      );

      final results = await Future.wait<Object>([
        _repository.getProducts(),
        _repository.getSummary(),
        _repository.getBatches(expiringOnly: current.batchesExpiringOnly),
      ]);

      if (state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      final products = (results[0] as List).cast<WarehouseProduct>();
      final summary = results[1] as WarehouseSummaryData;
      final batches = (results[2] as List).cast<WarehouseBatch>();
      final movements = [newMovement, ...latest.movements];

      emit(
        latest.copyWith(
          movements: movements,
          products: products,
          summary: summary,
          batches: batches,
          successMessage: 'warehouse_movement_created',
          feedback: const LocalizedFeedback('warehouse_movement_created'),
          clearError: true,
          clearPdf: true,
        ),
      );
    } catch (e) {
      // Откат к исходным товарам при ошибке
      final latest = state is WarehouseLoaded
          ? state as WarehouseLoaded
          : current;
      emit(
        latest.copyWith(
          products: current.products,
          errorMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          clearSuccess: true,
          clearFeedback: true,
          clearPdf: true,
        ),
      );
    }
  }

  Future<void> _onUpdateProductRequested(
    UpdateProductRequested event,
    Emitter<WarehouseState> emit,
  ) async {
    if (state is! WarehouseLoaded) return;
    final current = state as WarehouseLoaded;
    try {
      final updated = await _repository.updateProduct(event.product);
      final summary = await _repository.getSummary();
      if (state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      final products = [
        for (final p in latest.products) p.id == updated.id ? updated : p,
      ];
      emit(
        latest.copyWith(
          products: products,
          summary: summary,
          successMessage: 'warehouse_product_updated',
          feedback: const LocalizedFeedback('warehouse_product_updated'),
          clearError: true,
          clearPdf: true,
        ),
      );
    } catch (e) {
      final latest = state is WarehouseLoaded
          ? state as WarehouseLoaded
          : current;
      emit(
        latest.copyWith(
          errorMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          clearSuccess: true,
          clearFeedback: true,
          clearPdf: true,
        ),
      );
    }
  }

  Future<void> _onDeleteProductRequested(
    DeleteProductRequested event,
    Emitter<WarehouseState> emit,
  ) async {
    if (state is! WarehouseLoaded) return;
    final current = state as WarehouseLoaded;
    try {
      await _repository.deleteProduct(event.id);
      final summary = await _repository.getSummary();
      if (state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      final products = latest.products
          .where((p) => p.id != event.id)
          .toList(growable: false);
      emit(
        latest.copyWith(
          products: products,
          summary: summary,
          successMessage: 'warehouse_product_deleted',
          feedback: const LocalizedFeedback('warehouse_product_deleted'),
          clearError: true,
          clearPdf: true,
        ),
      );
    } catch (e) {
      final latest = state is WarehouseLoaded
          ? state as WarehouseLoaded
          : current;
      emit(
        latest.copyWith(
          errorMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          clearSuccess: true,
          clearFeedback: true,
          clearPdf: true,
        ),
      );
    }
  }

  Future<void> _onZeroOutProductRequested(
    ZeroOutProductRequested event,
    Emitter<WarehouseState> emit,
  ) async {
    if (state is! WarehouseLoaded) return;
    final current = state as WarehouseLoaded;
    try {
      await _repository.zeroOutProduct(event.id);
      final results = await Future.wait<Object>([
        _repository.getProducts(),
        _repository.getSummary(),
      ]);
      if (state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      emit(
        latest.copyWith(
          products: (results[0] as List).cast<WarehouseProduct>(),
          summary: results[1] as WarehouseSummaryData,
          successMessage: 'warehouse_stock_zeroed',
          feedback: const LocalizedFeedback('warehouse_stock_zeroed'),
          clearError: true,
          clearPdf: true,
        ),
      );
    } catch (e) {
      final latest = state is WarehouseLoaded
          ? state as WarehouseLoaded
          : current;
      emit(
        latest.copyWith(
          errorMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          clearSuccess: true,
          clearFeedback: true,
          clearPdf: true,
        ),
      );
    }
  }

  Future<void> _onLoadBatchesRequested(
    LoadBatchesRequested event,
    Emitter<WarehouseState> emit,
  ) async {
    if (state is! WarehouseLoaded) return;
    final current = state as WarehouseLoaded;
    try {
      final batches = await _repository.getBatches(
        expiringOnly: event.expiringOnly,
      );
      if (state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      emit(
        latest.copyWith(
          batches: batches,
          batchesExpiringOnly: event.expiringOnly,
          refreshNonce: ++_refreshNonce,
          clearError: true,
          clearPdf: true,
        ),
      );
    } catch (e) {
      final latest = state is WarehouseLoaded
          ? state as WarehouseLoaded
          : current;
      emit(
        latest.copyWith(
          errorMessage: userFacingError(e, fallback: ErrorKeys.loadFailed),
          refreshNonce: ++_refreshNonce,
          clearPdf: true,
        ),
      );
    }
  }

  Future<void> _onCreateBatchRequested(
    CreateBatchRequested event,
    Emitter<WarehouseState> emit,
  ) async {
    if (state is! WarehouseLoaded) return;
    final current = state as WarehouseLoaded;
    try {
      final batch = await _repository.createBatch(
        productId: event.productId,
        qty: event.qty,
        expiryDate: event.expiryDate,
        code: event.code,
        note: event.note,
      );
      final results = await Future.wait<Object>([
        _repository.getProducts(),
        _repository.getSummary(),
      ]);
      if (state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      emit(
        latest.copyWith(
          batches: [batch, ...latest.batches],
          products: (results[0] as List).cast<WarehouseProduct>(),
          summary: results[1] as WarehouseSummaryData,
          successMessage: 'warehouse_batch_created',
          feedback: const LocalizedFeedback('warehouse_batch_created'),
          clearError: true,
          clearPdf: true,
        ),
      );
    } catch (e) {
      final latest = state is WarehouseLoaded
          ? state as WarehouseLoaded
          : current;
      emit(
        latest.copyWith(
          errorMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          clearSuccess: true,
          clearFeedback: true,
          clearPdf: true,
        ),
      );
    }
  }

  Future<void> _onUpdateBatchRequested(
    UpdateBatchRequested event,
    Emitter<WarehouseState> emit,
  ) async {
    if (state is! WarehouseLoaded) return;
    final current = state as WarehouseLoaded;
    try {
      final updated = await _repository.updateBatch(
        id: event.id,
        qty: event.qty,
        expiryDate: event.expiryDate,
        receivedAt: event.receivedAt,
        code: event.code,
        note: event.note,
      );
      final results = await Future.wait<Object>([
        _repository.getProducts(),
        _repository.getSummary(),
      ]);
      if (state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      final batches = [
        for (final b in latest.batches) b.id == updated.id ? updated : b,
      ];
      emit(
        latest.copyWith(
          batches: batches,
          products: (results[0] as List).cast<WarehouseProduct>(),
          summary: results[1] as WarehouseSummaryData,
          successMessage: 'warehouse_batch_saved',
          feedback: const LocalizedFeedback('warehouse_batch_saved'),
          clearError: true,
          clearPdf: true,
        ),
      );
    } catch (e) {
      final latest = state is WarehouseLoaded
          ? state as WarehouseLoaded
          : current;
      emit(
        latest.copyWith(
          errorMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          clearSuccess: true,
          clearFeedback: true,
          clearPdf: true,
        ),
      );
    }
  }

  Future<void> _onDeleteBatchRequested(
    DeleteBatchRequested event,
    Emitter<WarehouseState> emit,
  ) async {
    if (state is! WarehouseLoaded) return;
    final current = state as WarehouseLoaded;
    try {
      await _repository.deleteBatch(event.id);
      final results = await Future.wait<Object>([
        _repository.getProducts(),
        _repository.getSummary(),
      ]);
      if (state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      final batches = latest.batches
          .where((b) => b.id != event.id)
          .toList(growable: false);
      emit(
        latest.copyWith(
          batches: batches,
          products: (results[0] as List).cast<WarehouseProduct>(),
          summary: results[1] as WarehouseSummaryData,
          successMessage: 'warehouse_batch_deleted',
          feedback: const LocalizedFeedback('warehouse_batch_deleted'),
          clearError: true,
          clearPdf: true,
        ),
      );
    } catch (e) {
      final latest = state is WarehouseLoaded
          ? state as WarehouseLoaded
          : current;
      emit(
        latest.copyWith(
          errorMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          clearSuccess: true,
          clearFeedback: true,
          clearPdf: true,
        ),
      );
    }
  }

  Future<void> _onApplyBatchDiscountRequested(
    ApplyBatchDiscountRequested event,
    Emitter<WarehouseState> emit,
  ) async {
    if (state is! WarehouseLoaded) return;
    final current = state as WarehouseLoaded;
    try {
      await _repository.applyBatchDiscount(event.batchId, event.percent);
      final results = await Future.wait<Object>([
        _repository.getBatches(expiringOnly: current.batchesExpiringOnly),
        _repository.getProducts(),
        _repository.getSummary(),
      ]);
      if (state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      emit(
        latest.copyWith(
          batches: (results[0] as List).cast<WarehouseBatch>(),
          products: (results[1] as List).cast<WarehouseProduct>(),
          summary: results[2] as WarehouseSummaryData,
          successMessage: 'warehouse_discount_applied',
          feedback: const LocalizedFeedback('warehouse_discount_applied'),
          clearError: true,
          clearPdf: true,
        ),
      );
    } catch (e) {
      final latest = state is WarehouseLoaded
          ? state as WarehouseLoaded
          : current;
      emit(
        latest.copyWith(
          errorMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          clearSuccess: true,
          clearFeedback: true,
          clearPdf: true,
        ),
      );
    }
  }

  Future<void> _onRunExpiryCheckRequested(
    RunExpiryCheckRequested event,
    Emitter<WarehouseState> emit,
  ) async {
    if (state is! WarehouseLoaded) return;
    final current = state as WarehouseLoaded;
    try {
      final created = await _repository.runExpiryCheck();
      final batches = await _repository.getBatches(
        expiringOnly: current.batchesExpiringOnly,
      );
      if (state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      final feedback = created > 0
          ? WarehouseActionFeedback(action: 'expiry_check', count: created)
          : const LocalizedFeedback('warehouse_expiry_check_none');

      emit(
        latest.copyWith(
          batches: batches,
          feedback: feedback,
          successMessage: feedback.translationKey,
          clearError: true,
          clearPdf: true,
        ),
      );
    } catch (e) {
      final latest = state is WarehouseLoaded
          ? state as WarehouseLoaded
          : current;
      emit(
        latest.copyWith(
          errorMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          clearSuccess: true,
          clearFeedback: true,
          clearPdf: true,
        ),
      );
    }
  }

  Future<void> _onRunStockAnalysisRequested(
    RunStockAnalysisRequested event,
    Emitter<WarehouseState> emit,
  ) async {
    if (state is! WarehouseLoaded) return;
    final current = state as WarehouseLoaded;
    if (current.isAnalysisLoading) return;
    final loadGen = _loadGeneration;
    emit(
      current.copyWith(
        isAnalysisLoading: true,
        clearAnalysisError: true,
        clearError: true,
        clearPdf: true,
      ),
    );
    try {
      final analysis = await _repository.getStockAnalysis();
      if (loadGen != _loadGeneration || state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      emit(
        latest.copyWith(
          stockAnalysis: analysis,
          isAnalysisLoading: false,
          clearAnalysisError: true,
          clearPdf: true,
        ),
      );
    } catch (e) {
      if (loadGen != _loadGeneration || state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      emit(
        latest.copyWith(
          isAnalysisLoading: false,
          analysisError: userFacingError(e, fallback: ErrorKeys.loadFailed),
          clearPdf: true,
        ),
      );
    }
  }

  Future<void> _onAssignProductBarcodeRequested(
    AssignProductBarcodeRequested event,
    Emitter<WarehouseState> emit,
  ) async {
    if (state is! WarehouseLoaded) return;
    final current = state as WarehouseLoaded;
    try {
      final updated = await _repository.assignBarcode(event.productId);
      if (state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      final products = [
        for (final p in latest.products) p.id == updated.id ? updated : p,
      ];
      emit(
        latest.copyWith(
          products: products,
          successMessage: 'warehouse_barcode_assigned',
          feedback: const LocalizedFeedback('warehouse_barcode_assigned'),
          clearError: true,
          clearPdf: true,
        ),
      );
    } catch (e) {
      final latest = state is WarehouseLoaded
          ? state as WarehouseLoaded
          : current;
      emit(
        latest.copyWith(
          errorMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          clearSuccess: true,
          clearFeedback: true,
          clearPdf: true,
        ),
      );
    }
  }

  Future<void> _onAssignMissingBarcodesRequested(
    AssignMissingBarcodesRequested event,
    Emitter<WarehouseState> emit,
  ) async {
    if (state is! WarehouseLoaded) return;
    final current = state as WarehouseLoaded;
    try {
      final count = await _repository.assignMissingBarcodes();
      final products = await _repository.getProducts();
      if (state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      final feedback = WarehouseActionFeedback(
        action: 'barcodes_generated',
        count: count,
      );
      emit(
        latest.copyWith(
          products: products,
          feedback: feedback,
          successMessage: feedback.translationKey,
          clearError: true,
          clearPdf: true,
        ),
      );
    } catch (e) {
      final latest = state is WarehouseLoaded
          ? state as WarehouseLoaded
          : current;
      emit(
        latest.copyWith(
          errorMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          clearSuccess: true,
          clearFeedback: true,
          clearPdf: true,
        ),
      );
    }
  }

  Future<void> _onDownloadBarcodeLabelsPdfRequested(
    DownloadBarcodeLabelsPdfRequested event,
    Emitter<WarehouseState> emit,
  ) async {
    if (state is! WarehouseLoaded) return;
    final current = state as WarehouseLoaded;
    if (current.isPdfDownloading) return;
    emit(
      current.copyWith(
        isPdfDownloading: true,
        clearError: true,
        clearPdf: true,
      ),
    );
    try {
      final bytes = await _repository.downloadBarcodeLabelsPdf(
        productIds: event.productIds,
        sheet: event.sheet,
        copies: event.copies,
      );
      if (state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      emit(
        latest.copyWith(
          isPdfDownloading: false,
          pdfBytes: bytes,
          pdfNonce: ++_pdfNonce,
          feedback: const LocalizedFeedback('warehouse_pdf_ready'),
        ),
      );
    } catch (e) {
      if (state is! WarehouseLoaded) return;
      final latest = state as WarehouseLoaded;
      emit(
        latest.copyWith(
          isPdfDownloading: false,
          errorMessage: userFacingError(e, fallback: ErrorKeys.loadFailed),
          clearPdf: true,
        ),
      );
    }
  }
}
