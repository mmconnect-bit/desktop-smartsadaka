# Smart Sadaka for Windows

A native Windows app for church staff. Every screen is built in Flutter and gets its data from the church's Smart Sadaka server through its API (`/api/v1`). No web page runs inside the app.

The menu has the same sections and permissions as the website sidebar: dashboard, members, goals, pledges, stewardship, receipts, money requests, expenditure, expenses, other income, foreign currency, employees, payroll, ministries, reports, announcements, messages, settings, users and roles, purchases, accounting, and messaging settings (super admin). Each user sees only the sections their role allows. Forms send the same fields as the website, and the server checks them the same way.

The app also does three things the website can't:

- **Contributions without internet.** "Record contribution" saves to this PC (shared_preferences) and sends to the server when the connection is back. Each contribution carries a `client_uuid`, so a retry is never saved twice.
- **Direct receipt printing.** In Receipts, "Print selected" (or the print button on a row) prints straight to the 80mm or 58mm receipt printer as ESC/POS, with **a paper cut after every receipt**. No PDF is involved.
- **Printer settings.** "This computer > Receipt printer" lists the printers on this PC, receipt printers first. It has buttons for Bluetooth pairing and Windows "Printers & scanners", a choice of paper width and cut type, and a test page.

## First start

1. Enter the church site address, for example `ilalasda.smartsadaka.co.tz`.
2. Log in with your Smart Sadaka e-mail and password, then enter the code sent by SMS/e-mail (the same OTP as the website).
3. Open **This computer > Receipt printer**, choose the receipt printer, then press **Print test page**.

The login is kept on this PC (a Sanctum token) until you log out. A user who is deactivated on the website is logged out of the app at the next request. To use a different church site, choose "Church address" in the account menu (top right).

## Server requirements

The Laravel app must include the desktop API:

- `routes/staff.php`. The staff routes moved out of `web.php`. They load for the website (session login) and under `/api/v1` (token login).
- `DesktopApiMode` middleware. It turns website pages into `{view, data}` JSON and form redirects into `{ok, message, errors}`. Exports and PDFs pass through unchanged.
- `API\DesktopAuthController`. It provides login, OTP, `me` and logout at `/api/v1/auth/*`.
- `DesktopController`. It serves `/desktop/bootstrap`, `/desktop/receipts`, `/desktop/permissions` and `/desktop/settings`.
- `ReceiptPrintData`, plus the JSON responses in `StewardShipController@store`.
- `HasApiTokens` on `User`.
- The migrations `2026_12_19_000001_add_client_uuid_to_stewardships_table` and `2026_12_20_000001_create_personal_access_tokens_table`.

Run `php artisan migrate` after deploying. The website itself is unchanged.

## Build

On a Windows 10/11 PC with Flutter and Visual Studio 2022 (workload "Desktop development with C++"):

```
flutter pub get
flutter test
flutter build windows --release
```

The app is in `build\windows\x64\runner\Release\`. Copy the whole folder, not only the `.exe`.

To make an installer, open `installer\smart_sadaka.iss` in [Inno Setup 6](https://jrsoftware.org/isinfo.php) and press Compile. The installer is written to `installer\output\SmartSadakaSetup-1.0.0.exe`.

### Optional screen check against real data

`test/sections_smoke_test.dart` opens every menu section against saved server answers. It runs only when `SHAPES_DIR` points at a folder of saved answers. Each file is named after its path (`members.json`, `accounting__journal.json`) and holds `{"shape": <server JSON>}`. Without `SHAPES_DIR` the test is skipped. Don't commit that folder, because it contains church data.

## Printer notes

- The printer must be installed in Windows, so it appears in Printers & scanners. The app sends RAW ESC/POS to it through the Windows spooler, so USB, network and Bluetooth printers all work the same way.
- Bluetooth: pair the printer in Windows Settings (the PIN is usually `0000` or `1234`). Then add it as a printer if Windows doesn't add it itself.
- If the cut is too close to the text, raise "Extra space before cut".
- If no receipt printer is chosen, printing offers to open the printer settings.

## Code map

| Path | What it does |
| --- | --- |
| `lib/main.dart` | Start-up: setup screen, login, or the main window |
| `lib/app_state.dart` | Login, profile and permissions, shared services (`AppScope`) |
| `lib/api/api_client.dart` | Calls `/api/v1`: pages, form submits (PHP-style fields, `_method`), downloads, errors |
| `lib/screens/login_screen.dart` | E-mail/password, then OTP |
| `lib/screens/shell.dart` | Main window: top bar, side menu, online/offline and queue status |
| `lib/sections/registry.dart` | The menu: sections, groups and the website permission for each |
| `lib/sections/*.dart` | One file per menu group: lists, filters, forms and actions |
| `lib/screens/contribution_screen.dart` | Offline contribution form and waiting list; verified contributions |
| `lib/screens/printer_settings_screen.dart` | Find, choose and test the printer |
| `lib/ui/` | Shared widgets: `ApiPage`, `DataGrid`, `showFormDialog`, formatting |
| `lib/services/offline_queue.dart` | Offline queue and sync |
| `lib/services/print_service.dart` | Fetches receipt lines and prints them |
| `lib/printing/` | ESC/POS builder, receipt layout, Windows RAW printing |
# desktop-smartsadaka
