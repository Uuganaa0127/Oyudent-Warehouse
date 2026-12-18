# Oyudent Warehouse

A separate browser app for Тойм, Бараа, Орлого, Туслах утга, and Хяналт. Sign in with an existing Oyudent admin account. Both phone and desktop use the same API and branch stock as the POS. An internet connection is required.

## Run locally

Use Flutter with Dart 3.13.2 or a compatible later 3.x release. Run these commands from the repository root.

    flutter pub get
    flutter run -d chrome

To test and build the web app, run

    flutter test
    flutter build web --no-web-resources-cdn

To serve the build on your computer, run

    python3 -m http.server 8781 --bind 127.0.0.1 --directory build/web

On Windows, use `py -3` in place of `python3`. Open [the sign-in page](http://localhost:8781/) or [the example warehouse](http://localhost:8781/?demo=1).

## Receive sample stock

In the example warehouse, open **Орлого → Орлого нэмэх**. On phones, open **Цэс** first. Search for a product, SKU or lot. Enter quantities for one or more unexpired lots. Select **Шалгах**, then **Орлого хадгалах**. Expand the new receipt to check the before and after quantities. The overview, lot trace and movement history use the updated example balance. Reloading resets the example. No receipt is submitted to the live API in this mode.

## Give staff access on phones and PCs

Serve the contents of `build/web` at the root of an HTTPS website that staff can reach. Open that website in Safari, Chrome, or Edge. On phones use the bottom navigation to switch modules. On larger screens use the left navigation. The branch selector controls the product stock view and the initial receiving branch.

## Scan a label

In **Бараа**, tap the scanner next to search. In **Орлого → Орлого нэмэх**, open **Баркод уншуулах / бараа хайж нэмэх** and tap the camera next to the search field. Allow camera access and center one label in view. The scanner closes after each successful read. In receiving, an exact unique code adds one unit to the selection. Choose the variant when multiple variants share a code, then tap **Нэмэх** to add the selection to the draft.

QR labels should contain the registered barcode, SKU or product reference as plain text. The scanner uses the local camera and decodes frames on the device. Phone camera access requires HTTPS. On the host computer, localhost works as well.

Barcode decoding uses the bundled @zxing/library 0.21.3. Its license is in web/vendor/zxing/LICENSE in the source and vendor/zxing/LICENSE in the built site.

## Stock overview

**Тойм** lists the selected branch's stock by row, including catalog products with no remaining stock. Tap a summary to filter by low quantity, expiry within 30 days or expired stock. A row can meet multiple conditions. The low threshold defaults to five units per row. **Шүүлт** changes the threshold, location, status and sort order. Tap a row to see its details. **CSV татах** exports only the filtered rows. **Шинэчлэх** refreshes current branch stock.

Use **Агуулахын жишээ үзэх** or open **/?demo=1** for a session with sample data. Open **Цэс** on a phone for all example tools.

## Warehouse controls

Open **Хяналт** after sign-in. To try all six tools with sample inventory, select **Агуулахын жишээ үзэх** on the sign-in screen. All example screens say **ЖИШЭЭ**. Example changes last for the current preview or signed-in session.

| Tool | Data and actions |
| --- | --- |
| Тооллого | Live shelf counts after sign-in. Record expected and counted quantities without posting stock corrections. |
| Хугацааны хяналт | Live selected-branch stock after sign-in. Filter expired stock or active lots expiring within 30, 60 or 90 days. The earliest usable dated lot by variant is marked for picking. |
| Барааны хөдөлгөөн | Live shelf history. Shows the latest 200 shelf changes and counts for the selected branch. |
| Тавиурын байршил | Live. Create and rename shelves, print QR labels, scan a barcode or QR and move part of a lot within one warehouse. |
| Нөхөн захиалга | Example. Per-SKU suggestions use demand during supplier lead time, safety stock, usable inventory and open purchase orders. |
| Цувралын мөрдөлт | Live after sign-in. Enter an exact lot number to search available stock at authorized branches and recorded lots in delivered order details. In the example, try L-A201. |

## Shelf rollout

Deploy admin-back first. The startup migration installs three tables, a summary view and a stock trigger in PostgreSQL. Run the migration as the schema owner and check GET and POST permissions for /warehouse/locations. Deploy admin-front and the Warehouse web build afterwards.

Use Агуулах in Admin or Хяналт → Тавиурын байршил in Warehouse. Select a warehouse and create codes such as A-01. Select a code to print its stable QR. Existing stock starts under Оноогоогүй. Move stock to assign a shelf. For a new receipt split one lot across lines with matching prices and expiry in Flutter or enter per-shelf quantities in Admin. Use the location screen for subsequent moves.

The ledger keeps its original quantities and costs. Only assigned quantities are stored. The difference, including any negative stock, remains unassigned. Within each FIFO lot stock reductions consume shelves by code before unassigned stock. Returns and increases without explicit placements become unassigned. The checklist beside the refresh button previews a pending order without reservation. Check the list again if stock changes. Expiry warnings are advisory.

## Receiving API compatibility

Receiving uses the canonical admin-back `batch_number` field. Each existing receipt line carries its `stock_id`; this keeps two lots of the same product, variant and warehouse independent, including lots with different prices or expiry dates. The stock endpoint must return `batch_number` for live lot display and search. Older POS `lot_number`/`lot_no` aliases remain readable.

When editing, the form uses `first_quantity` (original receipt quantity), not `quantity` (remaining stock after sales). For example, receiving 100 units and issuing 30 leaves 70; saving the original receipt unchanged preserves 70. Changing the original receipt to 120 leaves 90. Removing a receipt line reverses the original receipt and retains the subsequent issue history; stock may become negative. A receipt's branch is fixed after creation. Reopen the receipt after saving to see its updated original quantities.

The save response accepts the backend's UUID string in `data` and older object responses. The app uses that ID to check the specific receipt's stock. Product, variant or warehouse changes create a new line instead of reusing another location's stock ID. Existing stock-report inclusion flags are preserved.

Deploy the matching admin-back, Warehouse web build and admin-front receipt editor together. The shelf migration above is required.

`flutter test` includes receipt contract and sold-receipt editing regressions. For cross-language integration, run the backend package tests with `WAREHOUSE_TEST_DSN` pointing to a disposable PostgreSQL database and `WAREHOUSE_APP_DIR` pointing to this checkout. The backend tests then invoke `tools/receipt_contract_payload.dart`, which uses the exact payload builder used by the screen, before executing real Go receipt handlers. Tests use a temporary schema and roll it back; production data is not used.
