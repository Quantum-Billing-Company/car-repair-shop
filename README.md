# Quantum Car Repair: free offline car repair workshop POS

A point of sale and management app for car repair workshops and garages on Android and Windows. It runs fully offline: job cards, vehicles, customers and the price list stay in a database on the phone, tablet or PC, and one Windows PC can serve the workshop's other devices on the local network.

**Website:** [docs/](docs/index.html), for https://quantum-billing-company.github.io/car-repair-shop/ · [Privacy policy](docs/privacy.html)

**Languages:** English and العربية (right-to-left), for the screens and for every printout.

## Features

- **Check-in**
  - Find the car by its plate, or add it with the VIN (checked), make, model, year, colour, engine and fuel.
  - Mileage, fuel level, the customer's complaint with common complaints one tap away, and a quick inspection (OK, soon, now) of fluids, brakes, tyres, lights, wipers, belts and more.
  - Notes on dents and scratches, the bay, the service advisor, the mechanic, the promised time and urgent jobs. A key tag can print at check-in.
  - Check a car in straight from its booking.
- **Job cards**
  - Status from received to diagnosis, waiting approval, in repair, waiting parts, ready and delivered. Late and urgent cars come first.
  - Parts, labour and other lines on each job, each with its mechanic and warranty.
  - Find a job by its number, its barcode or the plate.
  - Comeback jobs are linked to the first job, for work under warranty.
- **Estimates and invoices**
  - Send the estimate by WhatsApp or print it as an A4 job card with the customer's signature line, then mark each line approved or declined.
  - The invoice takes only the approved lines. Declined work stays on the car's history.
  - Part payments, the rest at hand-over, and counter sales of parts without a job card.
- **Price list:** labour by hours at the workshop's rate or at a fixed price, parts by part number and brand with cost, stock and a low-stock warning, fluids and other items, and a warranty by months or kilometres on any line. A sample price list is added on the first start, in Arabic or English.
- **Vehicles:** every job and invoice a car ever had, what is still under warranty, the next service set at hand-over, a list of cars that are due, and a printed history.
- **Printing**
  - 80 mm or 58 mm thermal receipts with the logo, the job and the plate, in one to three copies.
  - A4 job cards, estimates, tax invoices, vehicle histories and customer statements, and key tags.
  - Direct printing to a network receipt printer (ESC/POS on port 9100), with a test print and the cash drawer.
- **Bookings:** services, pickups and deliveries by time and staff member, with a clash check, and confirmations and reminders by WhatsApp or email.
- **Customers**
  - Found by phone, with a duplicate check, their vehicles, jobs, invoices and bookings, a discount, and business details (CR and VAT number, checked) for fleets and companies.
  - Payments on account and a statement.
  - WhatsApp messages when a car is received, the estimate is ready, the car is ready or a service is due, in the workshop's own words.
- **Shop server for several devices**
  - Turn on the shop server on the Windows PC in Settings › Shop server. It shows its addresses, a pairing code and a QR code.
  - The counter, tablets in the bays and advisors' phones on the same network connect by scanning the code, finding the server on the network or typing its address. They then read and write the PC's database, so every device sees the same job cards.
  - ZATCA signing and reporting run on the server for every device.
- **Staff:** managers, service advisors, mechanics, electricians, body workers, cashiers and drivers with working hours, salary and commission on their work. With one person, nothing asks for staff.
- **Saudi Arabia (ZATCA)**
  - Tax invoices with the QR code.
  - Phase 2 (Fatoora): connect the device with an OTP, each invoice is signed and reported, and voiding a signed invoice issues a credit note, as in Quantum POS.
- **Reports** with PDF export: job cards, work done, mechanics, vehicles, bookings, staff, customers, sales, parts profit, tax, expenses, purchases, receivables, payables and stock.
- **Purchases and expenses** with workshop expense categories, and suppliers.
- **Backup and restore** of the whole database to a single file.

## Windows

- **Install:** `quantum-car-repair-setup.exe` installs for the current user, with no admin prompt.
- **Data:** the database is in `%APPDATA%\QuantumCarRepair`, never in the program folder. Upgrades keep it, and uninstalling asks before it deletes it.
- **Updates:** the app checks the latest GitHub release and offers the new version.
- **Shop server:** listens on port 8787 (changeable) and answers discovery on UDP 8788. Windows may ask to allow it through the firewall the first time.
- `QUANTUM_CAR_REPAIR_DB` set to a file path makes the app use that database file instead.

## License

[PolyForm Shield 1.0.0](LICENSE), Copyright (c) 2026 Quantum Billing, LLC.

Bundled fonts are under the SIL Open Font License: [Cairo](assets/fonts/Cairo-OFL.txt) for body text and [Lalezar](assets/fonts/Lalezar-OFL.txt) for Arabic headings.

You can use the app for free, including to run a workshop or business. You may not sell it, or use its code to provide a product that competes with it.

Need branches, accounting or more users? See [Quantum Billing](https://www.quantum-billing.com/en), from the same team.

## Building

No local Flutter install is needed. The GitHub Actions workflows handle it:

- [`.github/workflows/android.yml`](.github/workflows/android.yml) runs `flutter create`, builds the APK and AAB and uploads them as artifacts. A `v*` tag publishes to Google Play when the Play key is set.
- [`.github/workflows/windows.yml`](.github/workflows/windows.yml) builds the Windows app, the zip and the Inno Setup installer ([`installer/quantum-car-repair.iss`](installer/quantum-car-repair.iss)), then checks that an upgrade and an uninstall keep the data.
- [`.github/workflows/zatca.yml`](.github/workflows/zatca.yml) runs the tests, including a live onboarding and reporting with ZATCA's developer portal.
- [`.github/workflows/screenshots.yml`](.github/workflows/screenshots.yml) takes the store and website screenshots on an Android emulator, in English and Arabic.

To build locally instead (use `--platforms windows` for Windows):

```sh
flutter create --org com.quantumbilling --project-name car_repair_manager --platforms android .
flutter pub get
flutter run
```
