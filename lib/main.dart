import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/material.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:async' show TimeoutException;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/foundation.dart' show compute, kIsWeb;

import 'services/invoice_excel.dart';
import 'services/camera_scan_stub.dart'
    if (dart.library.js_interop) 'services/camera_scan_web.dart';

import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;

import 'services/oyudent_api.dart';
import 'services/receipt_contract.dart';
import 'services/receiving_variants.dart';
import 'services/kimi_pi.dart';
import 'services/timed_http.dart';
part 'models/product.dart';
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
part 'ui/product_widgets.dart';
part 'ui/receive_picker.dart';
part 'ui/reference_page.dart';
part 'ui/shared_widgets.dart';
part 'ui/shipment_pricing.dart';
part 'ui/warehouse_dashboard.dart';
part 'ui/warehouse_examples.dart';
part 'ui/warehouse_receipts.dart';
part 'ui/warehouse_home.dart';
part 'ui/warehouse_lots.dart';
part 'ui/warehouse_operations.dart';
part 'ui/warehouse_search.dart';

void main() => runApp(const OyudentWarehouseApp());
