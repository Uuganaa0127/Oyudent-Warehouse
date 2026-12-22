import 'services/count_storage_stub.dart'
    if (dart.library.js_interop) 'services/count_storage_web.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/material.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:async' show TimeoutException, Timer;

import 'package:flutter/services.dart'
    show rootBundle, Clipboard, ClipboardData;
import 'package:flutter/foundation.dart' show compute, kIsWeb;

import 'services/invoice_excel.dart';
import 'services/product_tools.dart';
import 'services/product_descriptions.dart';
import 'services/pc_stub.dart'
    if (dart.library.js_interop) 'services/pc_web.dart';
import 'services/box_photos_stub.dart'
    if (dart.library.js_interop) 'services/box_photos_web.dart';
import 'services/camera_scan_stub.dart'
    if (dart.library.js_interop) 'services/camera_scan_web.dart';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import 'services/releases.dart';
import 'services/release_link_stub.dart'
    if (dart.library.js_interop) 'services/release_link_web.dart';
import 'services/oyudent_api.dart';
import 'services/receipt_contract.dart';
import 'services/receiving_variants.dart';
import 'services/kimi_pi.dart';
import 'services/box_recognition.dart';
import 'services/timed_http.dart';
part 'models/product.dart';
part 'services/branch_scope.dart';
part 'services/transfer_records.dart';
part 'ui/app_version.dart';
part 'ui/shelf_page.dart';
part 'ui/app_theme.dart';
part 'ui/design_tokens.dart';
part 'ui/dialogs.dart';
part 'ui/dispatch_fields.dart';
part 'ui/incoming_invoice_page.dart';
part 'ui/incoming_stock.dart';
part 'ui/login_page.dart';
part 'ui/pi_import_panel.dart';
part 'ui/pi_review.dart';
part 'ui/product_pages.dart';
part 'ui/product_assistance.dart';
part 'ui/product_widgets.dart';
part 'ui/receive_picker.dart';
part 'ui/reference_page.dart';
part 'ui/shared_widgets.dart';
part 'ui/shipment_pricing.dart';
part 'ui/warehouse_dashboard.dart';
part 'ui/branch_overview.dart';
part 'ui/warehouse_count.dart';
part 'ui/count_shelves.dart';
part 'ui/count_review.dart';
part 'ui/box_request.dart';
part 'ui/box_inbox.dart';
part 'ui/live_invoices.dart';
part 'ui/warehouse_home.dart';
part 'ui/warehouse_lots.dart';
part 'ui/warehouse_operations.dart';
part 'ui/warehouse_search.dart';

void main() => runApp(const OyudentWarehouseApp());
