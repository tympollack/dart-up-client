// =============================================================================
// gladiator_drop_listener.dart
//
// Spec export path for live audience Gladiator intervention handling
// (`solar_flare`, `drone_swarm`, `supply_crate`).
// =============================================================================

export 'package:sd_client/services/gladiator_and_cosmetics_service.dart'
    show
        GladiatorDropType,
        GladiatorDropEvent,
        GladiatorSpawnRecord,
        GladiatorMatchListener;

import 'package:sd_client/services/gladiator_and_cosmetics_service.dart';

/// Convenience alias matching the spec symbol name.
typedef GladiatorDropListener = GladiatorMatchListener;
