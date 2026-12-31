import "dart:io";

import "package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart";
import "package:photos/src/rust/frb_generated.dart";

final _library = Platform.environment["ENTE_PHOTOS_FRB_LIBRARY"] ?? "";

String? get rustTestSkipReason =>
    _library.isEmpty ? "Set ENTE_PHOTOS_FRB_LIBRARY to run against Rust" : null;

Future<void> initializeTestRust() =>
    EntePhotosRust.init(externalLibrary: ExternalLibrary.open(_library));
