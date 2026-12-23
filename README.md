# Oyudent Warehouse

A Windows desktop and web app for Тойм, Агуулах, Бараа, Орлого, Тооллого, Туслах утга, and Хяналт. Sign in with an existing Oyudent admin account. Both phone and desktop use the same API and branch stock as the POS. Live inventory and admin sign-in require an internet connection. You can work on saved product drafts and exported stock lists offline on the PC.

## Products and local tools

**Бараа** combines the current branch’s registered products and local drafts. Search by name, REF, barcode, lot or invoice number. The four filters show all, in stock, zero balance and local drafts. A product with several receipts shows all known printed numbers. Open the row to see each lot.

- Use **Бараа нэмэх → Зураг, бичвэрээс бөглөх** or edit a product. Read a label with Windows OCR, paste the source text or select an image or text from a PDF. Check the suggested name, REF, packaging, barcode and translation before saving. The existing **Орлого** flow handles receiving.
- **Ноорог хадгалах** saves a local draft. **Бараа хадгалах** registers the product and variants after review. When offline, choose **Бараа · Офлайн ажиллах** at sign-in. After login, select the correct branch and use **Барааны хэрэгслүүд → Офлайн ноорог оруулах** to explicitly open an unassigned draft.
- **CSV тооллого** on the offline page reads a branch stock export on this PC. Open a product to see its variants and shelves. Use REF, SKU or a barcode to narrow the list. Older CSVs and drafts are supported. Save the draft or download the differences before closing it. CSV counts never post changes to live stock.
- The PC toolbar in **Бараа** has **PC AI**, **Вэб хайлт**, **AI сургалт** and **Экспорт**. Use **Вэб хайлт** to research a product online, check the source and apply the result to the current form. Turning on PC AI alone does not search websites. Other tools include file import and the glossary.
- Edit **Монгол тайлбар** and **Англи тайлбар** together. For older APIs with one description field the app writes labeled MN and EN sections. Existing descriptions stay untouched if neither text changes.
- To save a training example, add the source text, Mongolian name and both descriptions. Review the text, select **AI сургалтад батлах**, then save the draft or product. Editing the text clears that selection for another review. **AI сургалт** shows learning and corrections. **Экспорт** offers reviewed records by brand, including JSONL for training. Approval and export work with PC AI off. Saving examples does not train or replace the model by itself.
- **Энэ компьютерын AI** and **Вэб хайлт ба таталт** under **AI ба холболт** are independent switches. Both default to off. The server checks the NVIDIA driver at startup. Supported GeForce RTX families are 3060–3090, 4060–4090 and 5060–5090, including their Ti, SUPER and Laptop versions. The card determines eligibility. Actual free memory, runtime, driver and installed model determine which workloads work. PCs without a supported GPU can still use manual tools.
- For translation, enable PC AI on a compatible PC. Connect local Unsloth Studio, or on Windows x64 enable Вэб хайлт ба таталт, select **Set up Qwen3**, choose 4B (2.5 GB) or 8B (5.03 GB) and confirm the model and runtime download. Choose 4B first on an 8 GB card. Turn Вэб хайлт ба таталт off after setup to use the installed translator offline. Optional training requires Unsloth, suitable GPU memory and the correct training base. Cache that base first for offline training.
- Local product tools are available on the host PC. Supplier research and downloads require the web switch. Live Warehouse API requests, update checks and optional Kimi invoice and box recognition use separate settings.
- The Windows app stores local product data in `%LOCALAPPDATA%/Oyudent/Warehouse/data/assistant`. A development server uses `.warehouse/assistant`. Each branch has its own local drafts and learning data. The operating system account shares hardware settings and installed models. Protect and back up this folder. The local product process never receives the admin token.

## Windows desktop

For a normal per-user installation, close Warehouse and run **Oyudent-Warehouse-1.7.3-Setup-x64.exe**. Setup adds a Start menu entry and offers a desktop shortcut. Updates replace the installed program. Your data stays in the separate Warehouse data directory. The Windows installer workflow builds and verifies the portable program, installs it, compares file hashes, tests uninstallation and uploads the setup EXE on pushes to main.

Close the previous launcher with **Stop and exit** before opening the 1.7.3 x64 EXE. It opens a resizable Windows application window with an embedded Microsoft Edge WebView2 control. Warehouse starts its own loopback service on port 8781. No browser tab is needed. Close the window and confirm to exit. Reopening the same build while it is running brings the window to the front.

Install the [Microsoft WebView2 Evergreen Runtime](https://developer.microsoft.com/microsoft-edge/webview2/) if the runtime is missing. The package includes the loader. Data stays under `%LOCALAPPDATA%/Oyudent/Warehouse`. The desktop profile is separate from browser storage. Finish or export any unsent browser drafts before switching. Local box requests are shared only by clients connected to the same warehouse server.

## Versions and updates

The sign-in screen and navigation menu show the installed version. Select **Шинэчлэлт шалгах** to see the build number and check for a Windows download. Warehouse also checks once after sign-in. Only the public GitHub release API is queried, without the Oyudent login token or product details. A failed check leaves warehouse operations available.

A published stable release needs the tag `vX.Y.Z` and the uploaded file `Oyudent-Warehouse-X.Y.Z-Windows-x64.exe` in this repository. A commit, a Git tag alone or a draft release does not trigger an update. The download starts only when selected. Save your work, close the app, then open the new EXE. Inbox data stays in `%LOCALAPPDATA%/Oyudent/Warehouse/data`. Keep the old EXE and back up data before changing versions. **Хувилбарын түүх** opens published releases.

### Building a versioned Windows executable

Set `version: X.Y.Z+N` in `pubspec.yaml`. Increase N for every build and X.Y.Z for every new stable release. Each of the four numbers must fit in 16 bits. Flutter, the launcher and Windows file details use the same version. The following example uses Flutter 3.47.2, Go 1.27, Python 3.9+ and go-winres on the build machine. Put the Go bin directory on PATH. Use the official [Windows embeddable Python archive](https://www.python.org/ftp/python/3.14.11/python-3.14.11-embed-amd64.zip) as the runtime input. Download the [Microsoft WebView2 SDK NuGet package](https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/1.0.3650.58/microsoft.web.webview2.1.0.3650.58.nupkg) as `webview.nupkg`. Download [Node.js 24.24.0 for Windows x64](https://nodejs.org/dist/v24.24.0/node-v24.24.0-win-x64.zip) as the third build input. The packager verifies all three checksums, the COM method slots and callback IDs. Node.js 24.2 or later is also required on the development machine for assistant tests. Set OY_NODE to its absolute executable path if it is outside PATH.

    go install github.com/tc-hib/go-winres@v0.3.3
    flutter pub get
    (cd assistant && node --test)
    node --test tools/test_pc_count.cjs
    flutter test --dart-define=WAREHOUSE_INBOX=true --dart-define=WAREHOUSE_PC=true
    flutter build web --no-web-resources-cdn --dart-define=WAREHOUSE_INBOX=true --dart-define=WAREHOUSE_PC=true
    python3 tools/windows/build.py python-3.14.11-embed-amd64.zip webview.nupkg node-v24.24.0-win-x64.zip build/Oyudent-Warehouse-1.7.3-Windows-x64.exe
    python3 tools/windows/check.py build/Oyudent-Warehouse-1.7.3-Windows-x64.exe

The package check compares Windows version resources with the embedded web build and tests the bundled server on loopback. Before publishing, run the EXE on Windows x64. Check sign-in, maximize, minimize, restore, a second launch, CSV download and exit. Confirm the server shuts down with the window. No step here publishes files or tags.

## Run locally

Use Flutter with Dart 3.13.2 or a compatible later 3.x release and Python 3.9+. From this directory, run

    flutter pub get
    flutter test --dart-define=WAREHOUSE_SERVER=true
    python3 -B -m unittest discover -s tools -p 'test_*.py'
    flutter build web --no-web-resources-cdn --dart-define=WAREHOUSE_SERVER=true --dart-define=WAREHOUSE_PC=true
    python3 tools/warehouse_server.py

Open [the sign-in page](http://127.0.0.1:8781/). On Windows, use `py -3` for Python.

The local server binds to loopback. It forwards the warehouse app's admin calls to the fixed Oyudent HTTPS API, without storing login credentials. Receiving and editing records affect actual inventory. New count reports go to admin-back PostgreSQL via `/warehouse/counts` in both build modes. The local SQLite file still holds box requests and any legacy reports. Keep it private and backed up. Legacy reports are not automatically imported or approved. Each report belongs to the verified user and branch. A retry with unchanged count rows returns the original report.

## Static deployment

For a separate static deployment, build without `--dart-define=WAREHOUSE_SERVER=true` and serve `build/web` over HTTPS. The API must allow the site's origin and Authorization header. This mode supports browser drafts and CSV, with no local report service. The static build uses the manual photo-sharing flow. To retain direct Oyudent login and enable just the shared inbox, build with `--dart-define=WAREHOUSE_INBOX=true` and serve it with the warehouse Python server.

## Warehouses and shelves

Select the branch in the upper right and open **Агуулах**. Warehouses, shelf balances, movements, products, receipts, counts and notifications follow that choice. The comparison view is a separate read-only action. Select a warehouse name to filter stock and shelves. **Агуулах нэмэх** saves the name and address through the same warehouse endpoint as Admin. The API manages warehouse visibility. **Тавиур нэмэх** creates a shelf in the selected warehouse. On small phones, **Бусад** opens the remaining controls and reference settings.

**AI нэхэмжлэх таних** in **Агуулах** and **Орлого** opens supplier invoice review. For PDF, image or pasted text, provide a Kimi API key. Choosing the Kimi action sends the selected invoice to Kimi for recognition. A prepared `.oyupi.xlsx` file is read locally without a key. Check matched products, variants and pricing before confirming the receipt.

## Invoices

Choose the branch in the upper right first. **Орлого нэмэх** locks that branch and requires the printed invoice number for new receipts. After selecting a warehouse, choose **Тавиурын дугаар** from the branch location API. Changing warehouses clears the shelf. Leaving it empty receives unassigned stock. The editor displays existing shelf assignments. Move existing stock through **Агуулах**.

Stock without a printed number uses a receipt ID to look up its number in that branch. A missing number stays missing. Dashboard and count CSV filenames include the branch.

Use **Нэхэмжлэх** on **Тойм** or open **Орлого**. Pick **Орлогын баримт** or **Зарлагын баримт**. Search by number, company or date and click a row to see its products, quantity and lot. Incoming lines show the original received quantity when available. Use the separate edit action only to change a receipt.

## Compare Oyudent and Centech

Open **Салбар харьцуулах** on the dashboard. The comparison is read-only. Use **Үлдэгдэл** to search both inventories and expand a product to see the lots and locations behind its totals. **Агуулах** lists warehouse locations by branch. Open **Шилжүүлэг** and select **Нэхэмжлэх** to see transfer invoices or **Бараа** to see their product lines. Filter by direction, then search by invoice, product, barcode or lot. Select an invoice to see its products. Every refresh checks the transfer report, both branches’ outgoing orders and their incoming receipts. A linked order or receipt can fill gaps in the report. Only verified interbranch directions are included. A shipment and its linked receipt are counted once. The receiving fallback uses the original received quantity when available. A warning indicates unavailable lists or invoice details. Incomplete paginated lists retry in standard paging mode with the branch and filters preserved.

If the server interrupts a list again, the comparison keeps the records it could verify, checks the POS document list for both authorized branches and marks the result incomplete. Select **Эх сурвалж харах** beside the totals to check which list was interrupted. Buyer matching uses the customer directory and explicit branch links. The comparison checks order details and all linked receipts, including split deliveries. It excludes other customers, unverified directions and canceled orders. The regular invoice list also marks partial results. Stock updates and counting still require complete data.

The signed-in view uses the account’s branch references, available stock, warehouse references and internal transfer report. A dash means a branch was unavailable. Zero means the branch loaded but had no available units for that row. Unassigned locations are only shown when the branch stock identifies them. A missing linked invoice number or unavailable product detail is shown as missing.

## Scan a label

In **Бараа**, tap the scanner next to search. In **Орлого → Орлого нэмэх**, open **Баркод уншуулах / бараа хайж нэмэх** and tap the camera next to the search field. Allow camera access and center one label in view. The scanner closes after each successful read. In receiving, an exact unique code adds one unit to the selection. Choose the variant when multiple variants share a code, then tap **Нэмэх** to add the selection to the draft.

QR labels should contain the registered barcode, SKU or product reference as plain text. The scanner uses the local camera and decodes frames on the device. Phone camera access requires HTTPS. On the host computer, localhost works as well.

Barcode decoding uses the bundled @zxing/library 0.21.3. Its license is in web/vendor/zxing/LICENSE in the source and vendor/zxing/LICENSE in the built site.

## Stock overview

**Тойм** lists the selected branch's stock by row, including empty products explicitly assigned to this branch. Shared catalog entries are available for registration and receiving. Tap a summary to filter by low quantity, expiry within 30 days or expired stock. A row can meet multiple conditions. The low threshold defaults to five units per row. **Шүүлт** changes the threshold, location, status and sort order. Tap a row to see its details. **CSV татах** exports only the filtered rows. **Шинэчлэх** refreshes current branch stock.

**Нийт өртөг** uses the full branch's available quantities multiplied by acquisition unit cost. Missing costs are looked up in the branch's receipt details by stock or receipt, product, variant and warehouse. An ambiguous or unavailable cost is excluded and flagged. Sale prices are never substituted. The dashboard filters affect the product list only.

## Reviewing counts in Warehouse

Sign in again after permission changes. Open **Тооллого хянах** in the navigation menu. Search reports in the selected branch by number or employee, open a pending report and check its branch, lots and differences. **Батлах** applies the differences after confirmation. **Буцаах** requires a reason and leaves stock unchanged. Both clients use the same decision API. If another reviewer has already acted, reopen the list to see the outcome.

Review requires GET_API_V1_WAREHOUSE_COUNTS_REVIEW. Decisions also require POST_API_V1_WAREHOUSE_COUNTS_DECISION. SUPER_ADMIN can perform both.

## Quick counts and missing items

Counts include branch lots and registered catalog variants without balances. The app follows paginated responses and keeps the branch filter on each request. Entries marked **Зөвхөн CSV** lack a unique stock ID. They remain in the local branch draft after other entries are submitted. Export them for review. The app looks up printed invoice numbers by verified receipt or stock ID within this branch. A dash means no unambiguous printed number was available.

Choose **Тооллого** in navigation or **Тоолох** on the dashboard after signing in. Products appear first. Expand a product to choose its variant, shelf and lot. Search by product name, variant name, REF, SKU, code, barcode, lot or invoice. Search results expand to show matching variants. Scanning a unique code or pressing Enter opens count entry. A product with only a single plain lot opens directly. Enter the physical count, including zero for an empty shelf. Press Enter or **Хадгалаад үргэлжлүүлэх** for the next item. Check **Зөрүү хянах** to compare the count with the branch stock snapshot.

Each line in **Тооллого** identifies the current variant, lot, shelf and known shelf balance. If one barcode matches multiple shelves, scan a shelf QR or choose the shelf and lot. Count each separately. The draft and CSV keep each shelf’s result. For a split lot the quick report sends one total for the stock ID after all placements have counts, the shelf balances match the branch snapshot and the counted dates agree. Missing counts and inconsistent data stay in review. Use **Тавиурын тооллого** to correct how quantities are distributed between shelves.

The date beside each expanded variant belongs to its lot. Expired dates appear in red. Dates within 30 days appear in amber. If a lot has no date, **Хувилбарын дуусах огноо** shows the catalogue reference separately. Check the packaging before entering a date. The reference alone never changes the count report. **Бүртгээгүй** means no valid date was found.

Confirm or change **Дуусах огноо** in the count dialog. The original date and counted date are preserved separately in draft review and CSV. A nonempty counted date is sent as `expiration_date` to `/warehouse/counts`. The server must store and return it for submitted history. Counting does not directly edit a receipt.

Drafts are separate for each user and branch. Reopening a count after refreshing live stock discards changed rows for recounting. **Тооллого CSV татах** exports the current draft. **Батлуулахаар илгээх** sends the report to admin-back. Only confirmed submissions clear the draft. Use **Миний тооллогууд** to see status and rejection reasons. Virtual zero-stock rows without a receipt are excluded. Use receiving to establish a new lot.

Deploy admin-back first, then Admin and Warehouse. The backend installs `inventory_count` with the shelf schema. Admin → Агуулах → Тооллогын тайлан (`/inventory-counts`) uses GET `/warehouse/counts/review`. Grant POST_API_V1_WAREHOUSE_COUNTS_DECISION only to designated approvers. SUPER_ADMIN already has access. The decision endpoint applies all lot differences together through the existing ledger. Rejection requires a reason and leaves stock unchanged. If balances changed, return the report and recount after refreshing. For a whole lot, increases go to unassigned stock and reductions follow shelf code order. For a specific shelf use Тавиурын тооллого instead.

### Registering an unfamiliar product from a box

1. Open **Тооллого → Барааны хүсэлт** or use the missing product action after a search. Attach one to four photos of a single product and variant, up to 20 MB each. Include the front and a clear label. LOT is optional.
2. Tap **Админд илгээх**. The server verifies your account and branch, saves the pictures and returns a request number. A failed send keeps the form available for retry. The app tries to read barcodes locally. When Kimi is enabled, the worker sends the pictures to Kimi and fills the draft in the background. Values entered by the counter take priority.
3. Signed-in admins receive a badge and in-app alert. The bell checks every 15 seconds for the current branch. Tap **Маягт бэлэн** to open the photos and prefilled registration form. When recognition is unavailable, the photos and entered details remain available for manual review or **AI-аар унших**.
4. Check the product, barcode, category and manufacturer. Select **Бараа хадгалах** to register. LOT and expiry remain in the request for receiving. If registration is interrupted, verify the actual catalogue before closing or reopening a claimed request. Other authorized admins can resolve an abandoned claim after 30 minutes.

### Requests from POS

In Oyudent POS 1.0.16 or later, choose the branch in **Борлуулалт** and select **Хүсэлт илгээх** beside search or under an empty result. The cashier can send one to four JPG or PNG box photos (20 MB combined), with an optional LOT and shelf. The same branch inbox and approval flow handle these requests. Neither stock nor the current sale changes when a request is sent.

The desktop POS expects Warehouse on the same PC at `http://127.0.0.1:8781`. For different computers, build POS with `--dart-define=WAREHOUSE_ORIGIN=https://<trusted-warehouse-host>` and configure the shared Warehouse server below. Only use your own trusted host because it receives the Oyudent login token and product photos.

### Shared inbox setup

Run one instance of `tools/warehouse_server.py` with persistent storage. The counter and admin must use the same host. For multiple devices, put it behind an HTTPS reverse proxy, preserve the original Host and Origin, allow 28 MB request bodies and set `WAREHOUSE_ORIGIN` to the exact external HTTPS origin. The Python process listens on loopback. Protect and back up `.warehouse/counts.sqlite3` because it includes photos and staff details.

Set `WAREHOUSE_ADMIN_IDS` to a comma-separated list of verified Oyudent account IDs to restrict reviewers. Otherwise the server recognizes the admin flags and admin, superadmin, super_admin or warehouse_admin roles reported by `/admin-user/info`. Each request also checks `/branch/ref`. The server needs access to the Oyudent API. The optional `MOONSHOT_API_KEY` server environment variable enables automatic label recognition. Alternatively, an admin can expand **AI танилтыг идэвхжүүлэх** in the bell and enter a shared Kimi key for the life of the server process. Do not put keys in the web build.

For a static site, share photos or the JPG manually. The recipient can open **Бараа → Бараа нэмэх → Хүсэлтээс бөглөх** and paste the request text or select the received photos.


## Warehouse controls

Under **Хяналт**, choose **Тавиурын тооллого** to record a shelf count in the Oyudent API. **Барааны хөдөлгөөн** displays up to 200 recent shelf changes and counts. Use **Тавиурын байршил** to manage locations and print QR codes, **Хугацааны хяналт** to check expiry dates and **Цувралын мөрдөлт** to trace a lot through the selected branch and its delivered orders.

The **Тооллого** page also links to **Тавиурын тооллого**. This action opens the shelf workflow. It does not send existing draft rows. A shelf count uses the exact stock ID, location and expected quantity from the live shelf list. Submitting a shelf count sends a single-line report for approval. Approval adjusts that shelf and the lot total together.

## Shelf rollout

Deploy admin-back first. The startup migration installs three tables, a summary view and a stock trigger in PostgreSQL. Run the migration as the schema owner and check GET and POST permissions for /warehouse/locations. Deploy admin-front and the Warehouse web build afterwards.

Use **Агуулах** in Admin or Warehouse. Select a warehouse and create codes such as A-01. Select a code to print its stable QR. Existing stock starts under Оноогоогүй. Move stock to assign a shelf. For a new receipt split one lot across lines with matching prices and expiry in Flutter or enter per-shelf quantities in Admin. Use the location screen for subsequent moves.

The ledger keeps its original quantities and costs. Only assigned quantities are stored. The difference, including any negative stock, remains unassigned. Within each FIFO lot stock reductions consume shelves by code before unassigned stock. Returns and increases without explicit placements become unassigned. The checklist beside the refresh button previews a pending order without reservation. Check the list again if stock changes. Expiry warnings are advisory.

## Receiving API compatibility

Receiving uses the canonical admin-back `batch_number` field. Each existing receipt line carries its `stock_id`; this keeps two lots of the same product, variant and warehouse independent, including lots with different prices or expiry dates. The stock endpoint must return `batch_number` for live lot display and search. Older POS `lot_number`/`lot_no` aliases remain readable.

When editing, the form uses `first_quantity` (original receipt quantity), not `quantity` (remaining stock after sales). For example, receiving 100 units and issuing 30 leaves 70; saving the original receipt unchanged preserves 70. Changing the original receipt to 120 leaves 90. Removing a receipt line reverses the original receipt and retains the subsequent issue history; stock may become negative. A receipt's branch is fixed after creation. Reopen the receipt after saving to see its updated original quantities.

The save response accepts the backend's UUID string in `data` and older object responses. The app uses that ID to check the specific receipt's stock. Product, variant or warehouse changes create a new line instead of reusing another location's stock ID. Existing stock-report inclusion flags are preserved.

Deploy the matching admin-back, Warehouse web build and admin-front receipt editor together. The shelf migration above is required.

`flutter test` includes receipt contract and sold-receipt editing regressions. For cross-language integration, run the backend package tests with `WAREHOUSE_TEST_DSN` pointing to a disposable PostgreSQL database and `WAREHOUSE_APP_DIR` pointing to this checkout. The backend tests then invoke `tools/receipt_contract_payload.dart`, which uses the exact payload builder used by the screen, before executing real Go receipt handlers. Tests use a temporary schema and roll it back; production data is not used.
