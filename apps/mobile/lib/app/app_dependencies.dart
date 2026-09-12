import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/assets/data/supabase_asset_repository.dart';
import '../features/warranties/data/supabase_warranty_repository.dart';
import '../features/warranties/domain/warranty_repository.dart';
import '../features/assets/domain/asset_repository.dart';
import '../features/auth/data/supabase_auth_repository.dart';
import '../features/auth/domain/auth_repository.dart';
import '../features/homes/data/supabase_home_repository.dart';
import '../features/homes/domain/home_repository.dart';

/// Composition root. Widgets receive ports, never the provider client, so tests
/// substitute fakes without a network or a Supabase instance.
class AppDependencies {
  const AppDependencies({
    required this.authRepository,
    required this.homeRepository,
    required this.assetRepository,
    required this.warrantyRepository,
  });

  factory AppDependencies.supabase(SupabaseClient client) => AppDependencies(
    authRepository: SupabaseAuthRepository(client),
    homeRepository: SupabaseHomeRepository(client),
    assetRepository: SupabaseAssetRepository(client),
    warrantyRepository: SupabaseWarrantyRepository(client),
  );

  final AuthRepository authRepository;
  final HomeRepository homeRepository;
  final AssetRepository assetRepository;
  final WarrantyRepository warrantyRepository;
}
